import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/network_rules.dart';
import '../core/random_token.dart';
import '../core/tls_identity.dart';
import '../models/pairing_info.dart';
import '../models/receive_info.dart';

/// Waits for one share sent by a device that scanned this device's code.
class OfferReceiver {
  OfferReceiver._(this._server, this.key, this._fingerprint, this._approveNearby, this._approveQr) {
    _server.listen(_handle);
  }

  final HttpServer _server;
  final String key;
  final String _fingerprint;
  final Future<bool> Function(PairingInfo)? _approveNearby;
  final Future<bool> Function(PairingInfo)? _approveQr;
  bool _pending = false;
  final _offer = Completer<PairingInfo>();

  Future<PairingInfo> get offer => _offer.future;

  static Future<OfferReceiver> start(TlsIdentity identity, {
    Future<bool> Function(PairingInfo)? approveNearby,
    Future<bool> Function(PairingInfo)? approveQr,
  }) async =>
      OfferReceiver._(
        await HttpServer.bindSecure(
          InternetAddress.anyIPv4,
          0,
          identity.serverContext,
        ),
        randomToken(),
        identity.fingerprint,
        approveNearby,
        approveQr,
      );

  ReceiveInfo info(List<String> hosts) => ReceiveInfo(
        hosts: hosts,
        port: _server.port,
        key: key,
        fingerprint: _fingerprint,
      );

  Future<void> stop() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    if (_pending || _offer.isCompleted) {
      request.response.statusCode = HttpStatus.conflict;
      await request.response.close();
      return;
    }
    final from = request.connectionInfo?.remoteAddress.address ?? '';
    final nearby = request.uri.path == '/nearby-offer';
    final authorized = nearby
        ? _approveNearby != null
        : request.uri.path == '/offer' && request.uri.queryParameters['key'] == key;
    if (request.method != 'POST' || !isAllowedAddress(from, allowVpn: true) ||
        !authorized || request.contentLength < 0 || request.contentLength >= 4096) {
      request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      return;
    }
    _pending = true;
    try {
      var share = PairingInfo.tryParse(await utf8.decoder.bind(request).join().timeout(const Duration(seconds: 5)));
      if (share?.fingerprint == _fingerprint) share = null;
      if (share != null && (nearby || _approveQr != null)) {
        // No QR credential is broadcast. A person at the receiver must
        // explicitly approve this offer before its invitation is consumed.
        final approve = nearby ? _approveNearby! : _approveQr!;
        if (!await approve(share)) share = null;
      }
      if (share == null) request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      if (share != null && !_offer.isCompleted) _offer.complete(share);
    } catch (_) {
      try { await request.response.close(); } catch (_) {}
    } finally {
      _pending = false;
    }
  }
}
