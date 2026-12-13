import 'dart:convert';
import 'dart:io';

import '../models/pairing_info.dart';
import '../models/remote_entry.dart';

class RemoteException implements Exception {
  const RemoteException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// HTTP client that always talks directly to the local device.
HttpClient newLanClient() => HttpClient()
  ..connectionTimeout = const Duration(seconds: 4)
  ..findProxy = (_) => 'DIRECT';

/// A connection to one host.
class RemoteClient {
  RemoteClient._(this._client, this._host, this._pairing);

  final HttpClient _client;
  final String _host;
  final PairingInfo _pairing;

  String get deviceName => _pairing.name;

  Map<String, String> get headers => {
        HttpHeaders.authorizationHeader: 'Bearer ${_pairing.token}',
      };

  /// Tries each advertised address and keeps the first that answers.
  static Future<RemoteClient> connect(PairingInfo pairing) async {
    for (final host in pairing.hosts) {
      final client = RemoteClient._(newLanClient(), host, pairing);
      try {
        await client._get(client._uri('/ping'));
        return client;
      } catch (_) {
        client.close();
      }
    }
    throw const RemoteException(
      'Could not reach the device. Check that both are on the same Wi-Fi '
      'and that sharing is still on.',
    );
  }

  Uri fileUri(String path) => _uri('/file', path);

  Future<List<RemoteEntry>> list(String path) async {
    final body = await _get(_uri('/list', path));
    return [
      for (final item in jsonDecode(body) as List<dynamic>)
        RemoteEntry.fromJson(item as Map<String, dynamic>),
    ];
  }

  void close() => _client.close(force: true);

  Uri _uri(String endpoint, [String? path]) => Uri(
        scheme: 'http',
        host: _host,
        port: _pairing.port,
        path: endpoint,
        queryParameters: path == null ? null : {'path': path},
      );

  Future<String> _get(Uri uri) async {
    const limit = Duration(seconds: 10);
    final request = await _client.getUrl(uri).timeout(limit);
    headers.forEach(request.headers.set);
    final response = await request.close().timeout(limit);
    final body = await response.transform(utf8.decoder).join().timeout(limit);
    if (response.statusCode != HttpStatus.ok) {
      throw RemoteException('The device replied ${response.statusCode}.');
    }
    return body;
  }
}
