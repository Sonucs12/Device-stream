import 'dart:convert';
import 'dart:io';

import '../core/tls_identity.dart';
import '../models/pairing_info.dart';
import '../models/receive_info.dart';
import 'remote_client.dart';

/// Sends this device's share to a device whose receive code was scanned.
Future<void> sendOffer(ReceiveInfo target, PairingInfo share, {bool nearby = false}) async {
  if (target.fingerprint == share.fingerprint) {
    throw const RemoteException('You cannot send files to this device itself.');
  }
  final body = utf8.encode(share.encode());
  for (final host in target.hosts) {
    final client = newPinnedClient(target.fingerprint);
    try {
      final request = await client.postUrl(
        Uri(
          scheme: 'https',
          host: host,
          port: target.port,
          path: nearby ? '/nearby-offer' : '/offer',
          queryParameters: nearby ? null : {'key': target.key},
        ),
      );
      request.contentLength = body.length;
      request.add(body);
      final response =
          await request.close().timeout(const Duration(seconds: 45));
      await response.drain<void>();
      if (response.statusCode == HttpStatus.ok) return;
      if (response.statusCode == HttpStatus.forbidden) {
        throw const RemoteException('The other device did not accept the request.');
      }
    } on RemoteException {
      rethrow;
    } catch (_) {
      // Try the next address.
    } finally {
      client.close(force: true);
    }
  }
  throw const RemoteException(
    'Could not reach that device. Check that both are on the same network.',
  );
}
