import 'dart:convert';
import 'dart:io';

import '../models/nearby_device.dart';
import '../models/pairing_info.dart';
import '../models/remote_entry.dart';
import '../services/discovery_service.dart';

class RemoteException implements Exception {
  const RemoteException(this.message, [this.status]);

  final String message;
  final int? status;

  bool get accessRemoved => status == HttpStatus.unauthorized;

  @override
  String toString() => message;
}

/// HTTP client that always talks directly to the other device.
HttpClient newLanClient() => HttpClient()
  ..connectionTimeout = const Duration(seconds: 4)
  ..findProxy = (_) => 'DIRECT';

/// A connection to one host, with this device's own access token.
class RemoteClient {
  RemoteClient._(
    this._host,
    this._port,
    this._token,
    this.deviceName,
    this._knownHosts,
  );

  final HttpClient _client = newLanClient();
  String _host;
  final List<String> _knownHosts;
  final int _port;
  final String _token;
  final String deviceName;

  Map<String, String> get headers => {
        HttpHeaders.authorizationHeader: 'Bearer $_token',
      };

  /// Uses a scanned or pasted invitation, trying each address in turn.
  static Future<RemoteClient> join(PairingInfo invite, String myName) async {
    var refused = false;
    for (final host in invite.hosts) {
      try {
        final token = await _post(
          Uri(
            scheme: 'http',
            host: host,
            port: invite.port,
            path: '/join',
            queryParameters: {'name': myName},
          ),
          auth: 'Invite ${invite.code}',
          limit: const Duration(seconds: 8),
        );
        return RemoteClient._(
          host,
          invite.port,
          token,
          invite.name,
          invite.hosts,
        );
      } on RemoteException {
        refused = true;
      } catch (_) {
        // Try the next address.
      }
    }
    throw RemoteException(
      refused
          ? 'That code is no longer valid. Scan or copy the new one.'
          : 'Could not reach the device. Check that both are on the same '
              'network and that sharing is still on.',
    );
  }

  /// Asks a nearby device for access. Its user has to press Allow.
  static Future<RemoteClient> request(
    NearbyDevice device,
    String myName,
  ) async {
    try {
      final token = await _post(
        Uri(
          scheme: 'http',
          host: device.address,
          port: device.port,
          path: '/pair',
          queryParameters: {'name': myName},
        ),
        limit: const Duration(seconds: 40),
      );
      return RemoteClient._(
        device.address,
        device.port,
        token,
        device.name,
        [device.address],
      );
    } on RemoteException {
      throw const RemoteException('The other device did not allow it.');
    } catch (_) {
      throw const RemoteException('No answer from that device.');
    }
  }

  static Future<String> _post(
    Uri uri, {
    String? auth,
    required Duration limit,
  }) async {
    final client = newLanClient();
    try {
      final request = await client.postUrl(uri).timeout(limit);
      if (auth != null) {
        request.headers.set(HttpHeaders.authorizationHeader, auth);
      }
      final response = await request.close().timeout(limit);
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != HttpStatus.ok) {
        throw RemoteException('Refused.', response.statusCode);
      }
      return body;
    } finally {
      client.close(force: true);
    }
  }

  Uri fileUri(String path) => _uri('/file', path);

  Future<void> ping() => _get(_uri('/ping'));

  Future<List<RemoteEntry>> list(String path) async {
    final body = await _get(_uri('/list', path));
    return [
      for (final item in jsonDecode(body) as List<dynamic>)
        RemoteEntry.fromJson(item as Map<String, dynamic>),
    ];
  }

  /// Finds the device again after a network change, even at a new address.
  Future<bool> reconnect() async {
    for (final host in {_host, ..._knownHosts}) {
      if (await _answers(host)) return true;
    }
    final found = <String>{};
    final finder = DeviceFinder((devices) {
      found.addAll([
        for (final d in devices)
          if (d.port == _port && d.name == deviceName) d.address,
      ]);
    });
    try {
      await finder.start();
      await Future<void>.delayed(const Duration(seconds: 3));
    } catch (_) {
      return false;
    } finally {
      finder.stop();
    }
    for (final host in found) {
      if (await _answers(host)) return true;
    }
    return false;
  }

  Future<bool> _answers(String host) async {
    final previous = _host;
    _host = host;
    try {
      await ping().timeout(const Duration(seconds: 3));
      return true;
    } catch (_) {
      _host = previous;
      return false;
    }
  }

  /// For small text files such as subtitles.
  Future<String> readText(String path) => _get(fileUri(path));

  void close() => _client.close(force: true);

  Uri _uri(String endpoint, [String? path]) => Uri(
        scheme: 'http',
        host: _host,
        port: _port,
        path: endpoint,
        queryParameters: path == null ? null : {'path': path},
      );

  Future<String> _get(Uri uri) async {
    const limit = Duration(seconds: 15);
    final request = await _client.getUrl(uri).timeout(limit);
    headers.forEach(request.headers.set);
    final response = await request.close().timeout(limit);
    final bytes = <int>[];
    await for (final chunk in response.timeout(limit)) {
      bytes.addAll(chunk);
      if (bytes.length > 8 * 1024 * 1024) {
        throw const RemoteException('The reply is too large.');
      }
    }
    if (response.statusCode != HttpStatus.ok) {
      throw RemoteException(
        response.statusCode == HttpStatus.unauthorized
            ? 'The other device removed your access.'
            : 'The device replied ${response.statusCode}.',
        response.statusCode,
      );
    }
    return utf8.decode(bytes, allowMalformed: true);
  }
}
