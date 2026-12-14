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
  OfferReceiver._(this._server, this.key, this._fingerprint) {
    _server.listen(_handle);
  }

  final HttpServer _server;
  final String key;
  final String _fingerprint;
  final _offer = Completer<PairingInfo>();

  Future<PairingInfo> get offer => _offer.future;

  static Future<OfferReceiver> start(TlsIdentity identity) async =>
      OfferReceiver._(
        await HttpServer.bindSecure(
          InternetAddress.anyIPv4,
          0,
          identity.serverContext,
        ),
        randomToken(),
        identity.fingerprint,
      );

  ReceiveInfo info(List<String> hosts) => ReceiveInfo(
        hosts: hosts,
        port: _server.port,
        key: key,
        fingerprint: _fingerprint,
      );

  Future<void> stop() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    try {
      PairingInfo? share;
      final from = request.connectionInfo?.remoteAddress.address ?? '';
      if (request.method == 'POST' &&
          isAllowedAddress(from, allowVpn: true) &&
          request.uri.path == '/offer' &&
          request.uri.queryParameters['key'] == key &&
          request.contentLength >= 0 &&
          request.contentLength < 4096) {
        share = PairingInfo.tryParse(await utf8.decoder.bind(request).join());
      }
      if (share?.fingerprint == _fingerprint) share = null;
      if (share == null) request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      if (share != null && !_offer.isCompleted) _offer.complete(share);
    } catch (_) {
      // The sender went away.
    }
  }
}
