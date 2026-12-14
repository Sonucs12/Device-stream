import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../client/remote_client.dart';
import '../models/remote_entry.dart';

/// Small copies of remote pictures kept on disk, so going back to a folder
/// does not load them again.
class ThumbnailCache {
  ThumbnailCache._();

  static final instance = ThumbnailCache._();

  static const _width = 360;
  static const _parallel = 3;
  static const _maxSource = 40 * 1024 * 1024;
  static const _keep = 1500;

  final _ready = <String, File>{};
  final _loading = <String, Future<File?>>{};
  final _waiting = <void Function()>[];
  Future<Directory>? _directory;
  int _active = 0;

  String _key(RemoteClient client, RemoteEntry entry) => sha1
      .convert(
        utf8.encode(
          '${client.fingerprint}|${entry.path}|${entry.size}|${entry.modified}',
        ),
      )
      .toString();

  /// The thumbnail if it is already known, without waiting.
  File? ready(RemoteClient client, RemoteEntry entry) =>
      _ready[_key(client, entry)];

  Future<File?> load(RemoteClient client, RemoteEntry entry) {
    final key = _key(client, entry);
    return _loading[key] ??= _create(client, entry, key).whenComplete(
      () => _loading.remove(key),
    );
  }

  Future<File?> _create(
    RemoteClient client,
    RemoteEntry entry,
    String key,
  ) async {
    try {
      final directory = await (_directory ??= _open());
      final file = File(p.join(directory.path, '$key.png'));
      if (!await file.exists()) {
        if (entry.size > _maxSource) return null;
        await _turn();
        try {
          await _make(client, entry, file);
        } finally {
          _next();
        }
      }
      return _ready[key] = file;
    } catch (_) {
      return null;
    }
  }

  Future<void> _make(
    RemoteClient client,
    RemoteEntry entry,
    File target,
  ) async {
    final http = client.newClient();
    try {
      final request = await http.getUrl(client.secureFileUri(entry.path));
      client.previewHeaders.forEach(request.headers.set);
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw const RemoteException('No picture.');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk
          in response.timeout(const Duration(seconds: 20))) {
        bytes.add(chunk);
        if (bytes.length > _maxSource) {
          throw const RemoteException('Too large.');
        }
      }
      final codec = await ui.instantiateImageCodec(
        bytes.takeBytes(),
        targetWidth: _width,
        allowUpscaling: false,
      );
      final image = (await codec.getNextFrame()).image;
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      codec.dispose();
      // Renaming means a half written file is never shown.
      final part = File('${target.path}.part');
      await part.writeAsBytes(png!.buffer.asUint8List());
      await part.rename(target.path);
    } finally {
      http.close(force: true);
    }
  }

  Future<void> _turn() async {
    while (_active >= _parallel) {
      final wait = Completer<void>();
      _waiting.add(wait.complete);
      await wait.future;
    }
    _active++;
  }

  void _next() {
    _active--;
    if (_waiting.isNotEmpty) _waiting.removeLast()();
  }

  Future<Directory> _open() async {
    final temporary = await getTemporaryDirectory();
    final directory = Directory(p.join(temporary.path, 'devicestream_thumbs'));
    await directory.create(recursive: true);
    // Keeps the folder from growing forever.
    final files = await directory.list().toList();
    if (files.length > _keep) {
      for (final file in files) {
        await file.delete();
      }
    }
    return directory;
  }
}
