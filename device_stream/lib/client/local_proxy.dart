import 'dart:io';

import '../core/random_token.dart';

/// The video player cannot check our certificate itself. It reads from this
/// proxy, which listens only inside this device and forwards each request over
/// the verified, encrypted connection.
class LocalProxy {
  LocalProxy._(this._server, this._upstream, this._headers, this._newClient) {
    _server.listen(_handle);
  }

  final HttpServer _server;
  final Uri Function(String path) _upstream;
  final Map<String, String> _headers;
  final HttpClient Function() _newClient;

  // Stops other apps on this device from using the proxy.
  final _secret = randomToken().replaceAll('=', '');

  static Future<LocalProxy> start({
    required Uri Function(String path) upstream,
    required Map<String, String> headers,
    required HttpClient Function() newClient,
  }) async =>
      LocalProxy._(
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
        upstream,
        headers,
        newClient,
      );

  Uri uri(String path) => Uri(
        scheme: 'http',
        host: InternetAddress.loopbackIPv4.address,
        port: _server.port,
        path: '/$_secret',
        queryParameters: {'path': path},
      );

  Future<void> stop() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    final client = _newClient();
    try {
      final allowed = request.uri.path == '/$_secret' &&
          (request.method == 'GET' || request.method == 'HEAD');
      if (!allowed) {
        response.statusCode = HttpStatus.notFound;
        await response.close();
        return;
      }
      final outgoing = await client.openUrl(
        request.method,
        _upstream(request.uri.queryParameters['path'] ?? ''),
      );
      _headers.forEach(outgoing.headers.set);
      final range = request.headers.value(HttpHeaders.rangeHeader);
      if (range != null) {
        outgoing.headers.set(HttpHeaders.rangeHeader, range);
      }
      final incoming = await outgoing.close();

      response.statusCode = incoming.statusCode;
      response.bufferOutput = false;
      response.contentLength = incoming.contentLength;
      for (final name in const [
        HttpHeaders.contentTypeHeader,
        HttpHeaders.contentRangeHeader,
        HttpHeaders.acceptRangesHeader,
      ]) {
        final value = incoming.headers.value(name);
        if (value != null) response.headers.set(name, value);
      }
      // Seeking closes the connection; stop reading from the host then.
      response.done.then(
        (_) => client.close(force: true),
        onError: (Object _) => client.close(force: true),
      );
      await response.addStream(incoming);
      await response.close();
    } catch (_) {
      try {
        await response.close();
      } catch (_) {}
    } finally {
      client.close(force: true);
    }
  }
}
