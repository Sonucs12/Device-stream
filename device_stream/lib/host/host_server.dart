import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../core/media_types.dart';
import '../core/random_token.dart';
import '../models/remote_entry.dart';
import 'byte_range.dart';
import 'path_guard.dart';

/// Read-only HTTP server for one shared folder.
///
/// Every request except `/pair` needs the session token, and `/pair` hands the
/// token out only after [approve] says yes.
/// Traffic is not encrypted, so it is
/// meant for a trusted local network only.
class HostServer {
  HostServer._(this._server, this._guard, this.token, this.approve) {
    _server.listen(_handle);
  }

  final HttpServer _server;
  final PathGuard _guard;
  final String token;
  final Future<bool> Function(String name, String address)? approve;
  bool _asking = false;

  int get port => _server.port;

  static Future<HostServer> start(
    String folder, {
    Future<bool> Function(String name, String address)? approve,
  }) async {
    final guard = await PathGuard.create(folder);
    final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    return HostServer._(server, guard, randomToken(), approve);
  }

  Future<void> stop() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      final auth = request.headers.value(HttpHeaders.authorizationHeader);
      if (request.method == 'POST' && request.uri.path == '/pair') {
        await _pair(request);
      } else if (auth != 'Bearer $token') {
        response.statusCode = HttpStatus.unauthorized;
      } else if (request.method != 'GET' && request.method != 'HEAD') {
        response.statusCode = HttpStatus.methodNotAllowed;
      } else {
        final path = request.uri.queryParameters['path'] ?? '';
        switch (request.uri.path) {
          case '/ping':
            response.write('ok');
          case '/list':
            await _list(request, path);
          case '/file':
            await _file(request, path);
          default:
            response.statusCode = HttpStatus.notFound;
        }
      }
      await response.close();
    } catch (_) {
      // The viewer closed the connection (normal when seeking) or the file
      // became unreadable. Drop this response and keep serving.
      try {
        await response.close();
      } catch (_) {}
    }
  }

  Future<void> _pair(HttpRequest request) async {
    final ask = approve;
    // One question at a time, so nobody can flood the screen with dialogs.
    if (ask == null || _asking) {
      request.response.statusCode = HttpStatus.forbidden;
      return;
    }
    _asking = true;
    try {
      var name = request.uri.queryParameters['name'] ?? 'Unknown device';
      if (name.length > 40) name = name.substring(0, 40);
      final address = request.connectionInfo?.remoteAddress.address ?? '';
      if (await ask(name, address)) {
        request.response.write(token);
      } else {
        request.response.statusCode = HttpStatus.forbidden;
      }
    } finally {
      _asking = false;
    }
  }

  Future<void> _list(HttpRequest request, String path) async {
    final real = await _guard.resolve(path);
    if (real == null || !await Directory(real).exists()) {
      request.response.statusCode = HttpStatus.notFound;
      return;
    }

    final entries = <RemoteEntry>[];
    await for (final item in Directory(real).list(followLinks: false)) {
      final name = p.basename(item.path);
      if (name.startsWith('.') || item is Link) continue;
      final stat = await item.stat();
      entries.add(
        RemoteEntry(
          name: name,
          path: path.isEmpty ? name : '$path/$name',
          isDirectory: item is Directory,
          size: item is Directory ? 0 : stat.size,
          modified: stat.modified.millisecondsSinceEpoch,
        ),
      );
    }
    entries.sort((a, b) {
      if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode([for (final e in entries) e.toJson()]));
  }

  Future<void> _file(HttpRequest request, String path) async {
    final response = request.response;
    final real = await _guard.resolve(path);
    if (real == null || !await File(real).exists()) {
      response.statusCode = HttpStatus.notFound;
      return;
    }

    final file = File(real);
    final length = await file.length();
    final range = ByteRange.parse(
      request.headers.value(HttpHeaders.rangeHeader),
      length,
    );
    response.headers
      ..set(HttpHeaders.acceptRangesHeader, 'bytes')
      ..set(HttpHeaders.contentTypeHeader, mimeTypeFor(real));

    if (range != null && !range.isSatisfiable) {
      response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      response.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$length');
      return;
    }
    if (range != null) {
      response.statusCode = HttpStatus.partialContent;
      response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes ${range.start}-${range.end}/$length',
      );
    }
    response.contentLength = range?.length ?? length;

    if (request.method == 'GET' && length > 0) {
      await response.addStream(
        file.openRead(range?.start ?? 0, range == null ? length : range.end + 1),
      );
    }
  }
}
