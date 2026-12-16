import 'dart:async';
import 'dart:io';

import '../models/nearby_device.dart';
import 'random_token.dart';
import 'tls_identity.dart';

/// A random per-request capability, never a reusable pairing credential.
class PairingCancellation {
  final String id = randomToken();
  bool cancelled = false;
  HttpClient? _client;
  NearbyDevice? _device;

  void attach(NearbyDevice device, HttpClient client) {
    if (cancelled) {
      client.close(force: true);
      throw StateError('Pairing cancelled');
    }
    _device = device;
    _client = client;
  }

  void cancel() {
    if (cancelled) return;
    cancelled = true;
    _client?.close(force: true);
    final device = _device;
    if (device != null) unawaited(_notifyPeer(device));
  }

  Future<void> _notifyPeer(NearbyDevice device) async {
    final http = newPinnedClient(device.fingerprint);
    const limit = Duration(seconds: 3);
    try {
      final request = await http.postUrl(Uri(scheme: 'https', host: device.address,
        port: device.port, path: '/pair/cancel', queryParameters: {'request': id})).timeout(limit);
      request.followRedirects = false;
      final response = await request.close().timeout(limit);
      await response.drain<void>().timeout(limit);
    } catch (_) {
      // An unreachable peer will expire its pending request.
    } finally {
      http.close(force: true);
    }
  }
}

bool validPairRequestId(String? id) =>
    id != null && RegExp(r'^[A-Za-z0-9_-]{32}$').hasMatch(id);
