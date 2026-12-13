import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/network_rules.dart';
import '../core/random_token.dart';
import '../models/pairing_info.dart';
import '../models/receive_info.dart';

/// Waits for one share sent by a device that scanned this device's code.
class OfferReceiver {
  OfferReceiver._(this._server, this.key) {
    _server.listen(_handle);
  }

  final HttpServer _server;
  final String key;
  final _offer = Completer<PairingInfo>();

  Future<PairingInfo> get offer => _offer.future;

  static Future<OfferReceiver> start() async => OfferReceiver._(
        await HttpServer.bind(InternetAddress.anyIPv4, 0),
        randomToken(),
      );

  ReceiveInfo info(List<String> hosts) =>
      ReceiveInfo(hosts: hosts, port: _server.port, key: key);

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
      if (share == null) request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      if (share != null && !_offer.isCompleted) _offer.complete(share);
    } catch (_) {
      // The sender went away.
    }
  }
}
