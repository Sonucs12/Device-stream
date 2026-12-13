import 'dart:convert';
import 'dart:io';

import '../models/nearby_device.dart';
import '../models/pairing_info.dart';
import '../models/receive_info.dart';
import 'remote_client.dart';

/// Asks a nearby device for access. Its user has to press Allow.
Future<PairingInfo> requestAccess(NearbyDevice device, String myName) async {
  final client = newLanClient();
  try {
    final request = await client.postUrl(
      Uri(
        scheme: 'http',
        host: device.address,
        port: device.port,
        path: '/pair',
        queryParameters: {'name': myName},
      ),
    );
    final response = await request.close().timeout(const Duration(seconds: 40));
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode != HttpStatus.ok) {
      throw const RemoteException('The other device did not allow it.');
    }
    return PairingInfo(
      hosts: [device.address],
      port: device.port,
      token: body,
      name: device.name,
    );
  } on RemoteException {
    rethrow;
  } catch (_) {
    throw const RemoteException('No answer from that device.');
  } finally {
    client.close(force: true);
  }
}

/// Sends this device's share to a device whose receive code was scanned.
Future<void> sendOffer(ReceiveInfo target, PairingInfo share) async {
  for (final host in target.hosts) {
    final client = newLanClient();
    try {
      final request = await client.postUrl(
        Uri(
          scheme: 'http',
          host: host,
          port: target.port,
          path: '/offer',
          queryParameters: {'key': target.key},
        ),
      );
      final body = utf8.encode(share.encode());
      request.contentLength = body.length;
      request.add(body);
      final response =
          await request.close().timeout(const Duration(seconds: 5));
      await response.drain<void>();
      if (response.statusCode == HttpStatus.ok) return;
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
