import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/download_permission.dart';
import '../core/pairing_cancellation.dart';
import '../core/tls_identity.dart';
import '../models/nearby_device.dart';
import '../models/device_kind.dart';
import '../models/pairing_info.dart';
import '../models/remote_entry.dart';
import '../services/discovery_service.dart';
import '../services/identity_store.dart';
import '../services/network_service.dart';
import 'local_proxy.dart';

class RemoteException implements Exception {
  const RemoteException(this.message, [this.status]);

  final String message;
  final int? status;

  bool get accessRemoved => status == HttpStatus.unauthorized;
  bool get limitReached => status == HttpStatus.serviceUnavailable;

  static const limitMessage =
      'That device has reached its limit of connected devices.';

  @override
  String toString() => message;
}

/// An encrypted connection to one host, with this device's own access token.
class PairingCancelled extends RemoteException {
  const PairingCancelled() : super('Pairing cancelled.');
}

class RemoteClient {
  RemoteClient._(
    this._host,
    this._port,
    this._token,
    this.deviceName,
    this._knownHosts,
    this._fingerprint,
    String? permission,
    this.deviceKind,
  ) : _permissionProtocol = permission != null,
       downloadsAllowed = ValueNotifier(permission != 'blocked');

  late final HttpClient _client = newClient();
  late final LocalProxy _proxy;
  String _host;
  String? _searchedNetwork;
  Future<bool>? _reconnecting;
  final List<String> _knownHosts;
  final int _port;
  final String _token;
  final String _fingerprint;
  final String deviceName;
  bool _permissionProtocol;
  final ValueNotifier<bool> downloadsAllowed;
  final shareRevision = ValueNotifier<String>('original');
  String transferOffer = '';
  String shareRequest = '';
  bool shareAccepted = true;
  int _requestSequence = 0;
  int _offerSequence = 0;
  final _consumedOffers = <String>{};
  DeviceKind deviceKind;

  void _updatePermission(String? permission) {
    if (permission == null) return;
    _permissionProtocol = true;
    downloadsAllowed.value = permission != 'blocked';
  }

  String get fingerprint => _fingerprint;
  int get port => _port;

  /// The address currently used to reach the device.
  String get host => _host;

  Map<String, String> get headers => {
        HttpHeaders.authorizationHeader: 'Bearer $_token',
      };

  Map<String, String> get previewHeaders => {...headers, mediaPreviewHeader: '1'};

  HttpClient newClient() => newPinnedClient(_fingerprint);

  Future<RemoteClient> _withProxy() async {
    _proxy = await LocalProxy.start(
      upstream: secureFileUri,
      headers: previewHeaders,
      newClient: newClient,
    );
    return this;
  }

  /// Uses a scanned or pasted invitation, trying each address in turn.
  static Future<RemoteClient> join(
    PairingInfo invite,
    String myName, {
    String? deviceId,
  }) async {
    if (IdentityStore.instance.isOwnFingerprint(invite.fingerprint)) {
      throw const RemoteException('You cannot connect to this device itself.');
    }
    var refused = false;
    var full = false;
    for (final host in invite.hosts) {
      try {
        final grant = await _post(
          Uri(
            scheme: 'https',
            host: host,
            port: invite.port,
            path: '/join',
            queryParameters: {'name': myName, 'id': ?deviceId},
          ),
          fingerprint: invite.fingerprint,
          auth: 'Invite ${invite.code}',
          limit: const Duration(seconds: 8),
        );
        return RemoteClient._(
          host,
          invite.port,
          grant.token,
          invite.name,
          invite.hosts,
          invite.fingerprint,
          grant.permission,
          grant.kind,
        )._withProxy();
      } on RemoteException catch (e) {
        refused = true;
        full = full || e.limitReached;
      } catch (_) {
        // Try the next address.
      }
    }
    if (full) {
      throw const RemoteException(RemoteException.limitMessage);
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
    String myName, {
    String? deviceId,
    PairingCancellation? cancellation,
  }) async {
    if (IdentityStore.instance.isOwnFingerprint(device.fingerprint)) {
      throw const RemoteException('You cannot connect to this device itself.');
    }
    if (cancellation?.cancelled == true) throw const PairingCancelled();
    try {
      final grant = await _post(
        Uri(
          scheme: 'https',
          host: device.address,
          port: device.port,
          path: '/pair',
          queryParameters: {'name': myName, 'id': ?deviceId, 'request': ?cancellation?.id},
        ),
        fingerprint: device.fingerprint,
        limit: const Duration(seconds: 40),
        onClient: (http) => cancellation?.attach(device, http),
      );
      final remote = await RemoteClient._(
        device.address,
        device.port,
        grant.token,
        device.name,
        [device.address],
        device.fingerprint,
        grant.permission,
          grant.kind,
      )._withProxy();
      if (cancellation?.cancelled == true) {
        await remote.leave();
        remote.close();
        throw const PairingCancelled();
      }
      return remote;
    } on RemoteException catch (e) {
      if (cancellation?.cancelled == true) throw const PairingCancelled();
      throw RemoteException(
        e.limitReached
            ? RemoteException.limitMessage
            : 'The other device did not allow it.',
      );
    } catch (_) {
      if (cancellation?.cancelled == true) throw const PairingCancelled();
      throw const RemoteException('No answer from that device.');
    }
  }

  static Future<({String token, String? permission, DeviceKind kind})> _post(
    Uri uri, {
    required String fingerprint,
    String? auth,
    required Duration limit,
    void Function(HttpClient)? onClient,
  }) async {
    final client = newPinnedClient(fingerprint);
    try {
      onClient?.call(client);
      final request = await client.postUrl(uri).timeout(limit);
      if (auth != null) {
        request.headers.set(HttpHeaders.authorizationHeader, auth);
      }
      final response = await request.close().timeout(limit);
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != HttpStatus.ok) {
        throw RemoteException('Refused.', response.statusCode);
      }
      return (token: body, permission: response.headers.value(downloadPermissionHeader),
        kind: DeviceKind.parse(response.headers.value('x-devicestream-device-kind')));
    } finally {
      client.close(force: true);
    }
  }

  /// For the player and images: a local address served by [LocalProxy].
  Uri fileUri(String path) => _proxy.uri(path);

  /// The encrypted address on the host itself.
  Uri secureFileUri(String path) => _uri('/file', path);

  /// Older hosts have only /file. Updated hosts enforce /download separately.
  Uri secureDownloadUri(String path, {bool offer = false}) =>
      _uri(offer ? '/transfer-download' : _permissionProtocol ? '/download' : '/file', path);

  Future<void> ping() async {
    await _get(_uri('/ping'));
    _searchedNetwork = null;
  }

  Future<List<RemoteEntry>> list(String path) async {
    final body = await _get(_uri('/list', path));
    return [
      for (final item in jsonDecode(body) as List<dynamic>)
        RemoteEntry.fromJson(item as Map<String, dynamic>),
    ];
  }

  /// Returns targeted files, if any, without changing the normal Watch list.
  Future<List<RemoteEntry>> listTransferFiles() async {
    try {
      final body = await _get(_uri('/transfer-list'));
      return [
        for (final item in jsonDecode(body) as List<dynamic>)
          RemoteEntry.fromJson(item as Map<String, dynamic>, transferOffer: true),
      ];
    } on RemoteException catch (e) {
      if (e.status == HttpStatus.notFound || e.status == HttpStatus.forbidden) return [];
      rethrow;
    }
  }

  /// Accept selected paths or decline (empty list) without closing the session.
  Future<void> decideTransferOffer(String revision, List<String> paths) async {
    try {
      await _get(_uri('/transfer-decision').replace(queryParameters: {
        'revision': revision,
      }), decisionPaths: paths);
      _consumedOffers.add(revision);
      if (_consumedOffers.length > 32) _consumedOffers.remove(_consumedOffers.first);
      if (transferOffer == revision) transferOffer = '';
    } on RemoteException catch (e) {
      if (e.status == HttpStatus.conflict) {
        throw const RemoteException('This request has changed or expired. Ask the sender to send again.', HttpStatus.conflict);
      }
      rethrow;
    }
  }

  Future<void> decideShare(String revision, {required bool accept}) async {
    await _get(_uri('/share-decision').replace(queryParameters: {
      'revision': revision, 'action': accept ? 'accept' : 'decline',
    }), decisionPaths: const []);
  }

  /// Finds the device again after a network change, even at a new address.
  Future<bool> reconnect({bool discover = true}) =>
      _reconnecting ??= _reconnect(discover: discover).whenComplete(() => _reconnecting = null);

  Future<bool> _reconnect({required bool discover}) async {
    for (final host in {_host, ..._knownHosts}) {
      if (await _answers(host)) return true;
    }
    if (!discover) return false;
    List<String> addresses;
    try {
      addresses = await discoveryAddresses();
    } catch (_) {
      return false;
    }
    if (addresses.isEmpty) {
      _searchedNetwork = null;
      return false;
    }
    final network = (addresses.toSet().toList()..sort()).join(',');
    if (_searchedNetwork == network) return false;
    _searchedNetwork = network;
    final found = <String>{};
    final finder = DeviceFinder((devices) {
      found.addAll([
        for (final d in devices)
          if (d.port == _port && d.fingerprint == _fingerprint) d.address,
      ]);
    });
    try {
      await finder.start();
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
  Future<String> readText(String path) => _get(secureFileUri(path), preview: true);

  /// Tells the host this device is disconnecting, so it can say so.
  Future<void> leave() async {
    const limit = Duration(seconds: 2);
    try {
      final request = await _client.postUrl(_uri('/leave')).timeout(limit);
      headers.forEach(request.headers.set);
      final response = await request.close().timeout(limit);
      await response.drain<void>().timeout(limit);
    } catch (_) {
      // The host notices by itself a little later.
    }
  }

  void close() {
    _client.close(force: true);
    _proxy.stop();
  }

  Uri _uri(String endpoint, [String? path]) => Uri(
        scheme: 'https',
        host: _host,
        port: _port,
        path: endpoint,
        queryParameters: path == null ? null : {'path': path},
      );

  Future<String> _get(Uri uri, {bool preview = false, List<String>? decisionPaths}) async {
    const limit = Duration(seconds: 15);
    final sequence = ++_requestSequence;
    final request = await (decisionPaths == null ? _client.getUrl(uri) : _client.postUrl(uri)).timeout(limit);
    (preview ? previewHeaders : headers).forEach(request.headers.set);
    if (decisionPaths != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(decisionPaths));
    }
    final response = await request.close().timeout(limit);
    _updatePermission(response.headers.value(downloadPermissionHeader));
    deviceKind = DeviceKind.parse(response.headers.value('x-devicestream-device-kind'));
    final revision = response.headers.value('x-devicestream-share');
    if (revision != null) shareRevision.value = revision;
    // An older in-flight ping cannot bring a consumed request back.
    if (sequence >= _offerSequence) {
      _offerSequence = sequence;
      final shareAccess = response.headers.value('x-devicestream-share-access');
      if (shareAccess != null) {
        shareAccepted = shareAccess == 'accepted';
        shareRequest = response.headers.value('x-devicestream-share-request') ?? '';
      }
      final pending = response.headers.value('x-devicestream-transfer') ?? '';
      transferOffer = _consumedOffers.contains(pending) ? '' : pending;
    }
    final bytes = <int>[];
    await for (final chunk in response.timeout(limit)) {
      bytes.addAll(chunk);
      if (bytes.length > 8 * 1024 * 1024) {
        throw const RemoteException('The reply is too large.');
      }
    }
    if (response.statusCode != HttpStatus.ok) {
      throw RemoteException(
        switch (response.statusCode) {
          HttpStatus.unauthorized => 'The other device removed your access.',
          HttpStatus.serviceUnavailable => RemoteException.limitMessage,
          final status => 'The device replied $status.',
        },
        response.statusCode,
      );
    }
    return utf8.decode(bytes, allowMalformed: true);
  }
}
