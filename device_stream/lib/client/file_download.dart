import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../core/safe_name.dart';
import '../core/random_token.dart';
import '../core/download_permission.dart';
import '../models/remote_entry.dart';
import 'remote_client.dart';

/// Downloads one file into [directory]. Calling [run] again after a failure or
/// [cancel] continues from the partial file.
class FileDownload {
  FileDownload({
    required this.uri,
    required this.headers,
    required this.entry,
    required this.directory,
    required this.newClient,
    String? transferId,
  }) : transferId = transferId ?? randomToken();

  final String transferId;

  /// A separate authenticated request works even when the data stream is paused.
  /// Null means the host has no record yet (or predates this protocol).
  Future<String?> control([String? action]) async {
    final client = newClient();
    const limit = Duration(seconds: 3);
    try {
      final target = uri.replace(path: '/transfer-control', queryParameters: {
        'id': transferId,
        if (action != null) 'action': action,
      });
      final request = await (action == null ? client.getUrl(target) : client.postUrl(target)).timeout(limit);
      headers.forEach(request.headers.set);
      final response = await request.close().timeout(limit);
      final body = await response.transform(utf8.decoder).join().timeout(limit);
      if (response.statusCode == HttpStatus.notFound) return null;
      if (response.statusCode != HttpStatus.ok) throw const RemoteException('Could not synchronize transfer.');
      return body;
    } finally {
      client.close(force: true);
    }
  }

  final Uri uri;
  final Map<String, String> headers;
  final RemoteEntry entry;
  final Directory directory;
  final HttpClient Function() newClient;

  // The other device chooses the name, so it is never trusted as a path.
  String get _name => safeFileName(entry.name);

  HttpClient? _client;
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    _client?.close(force: true);
  }

  File get partialFile {
    final key = '${entry.size}-${entry.modified}-${_hash(entry.path)}';
    return File(p.join(directory.path, '$_name.$key.part'));
  }

  /// Call only once the running download has closed its file handle.
  Future<void> discardPartial() async {
    final part = partialFile;
    if (await part.exists()) await part.delete();
  }

  /// Returns the path of the saved file.
  Future<String> run(void Function(int received) onProgress) async {
    _cancelled = false;
    await directory.create(recursive: true);

    // Size, date and path are in the name so that a changed or different
    // remote file is never appended to an old partial one.
    final part = partialFile;
    var received = await part.exists() ? await part.length() : 0;
    if (received > entry.size) {
      await part.delete();
      received = 0;
    }

    if (received < entry.size || entry.size == 0) {
      final client = _client = newClient();
      IOSink? sink;
      try {
        if (_cancelled) throw const RemoteException('Paused');
        final request = await client.getUrl(uri);
        headers.forEach(request.headers.set);
        request.headers.set('x-devicestream-transfer-id', transferId);
        onProgress(received);
        if (received > 0) {
          request.headers.set(HttpHeaders.rangeHeader, 'bytes=$received-');
        }
        final response = await request.close();
        final resumed = response.statusCode == HttpStatus.partialContent;
        if (!resumed && response.statusCode != HttpStatus.ok) {
          final state = response.headers.value('x-devicestream-transfer-state');
          if (state == 'paused') throw const RemoteException('Paused');
          if (state == 'cancelled') throw const RemoteException('Cancelled by sender');
          throw RemoteException(
            response.statusCode == HttpStatus.forbidden &&
                    response.headers.value(downloadPermissionHeader) == 'blocked'
                ? downloadDeniedMessage
                : 'The device replied ${response.statusCode}.',
            response.statusCode,
          );
        }
        if (!resumed) received = 0;

        sink = part.openWrite(
          mode: resumed ? FileMode.append : FileMode.write,
        );
        await sink.addStream(
          response.timeout(const Duration(seconds: 20)).map((chunk) {
            if (_cancelled) throw const RemoteException('Paused');
            received += chunk.length;
            onProgress(received);
            return chunk;
          }),
        );
      } finally {
        client.close(force: true);
        await sink?.close();
      }
    }

    if (_cancelled) throw const RemoteException('Paused');
    if (await part.length() != entry.size) {
      throw const RemoteException('The download is incomplete. Try again.');
    }
    final target = await _freePath();
    if (_cancelled) throw const RemoteException('Paused');
    await part.rename(target);
    onProgress(entry.size);
    return target;
  }

  Future<String> _freePath() async {
    final base = p.basenameWithoutExtension(_name);
    final extension = p.extension(_name);
    var path = p.join(directory.path, _name);
    for (var i = 1; await File(path).exists(); i++) {
      path = p.join(directory.path, '$base ($i)$extension');
    }
    return path;
  }

  static String _hash(String text) {
    var hash = 0x811c9dc5;
    for (final unit in text.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16);
  }
}
