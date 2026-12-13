import 'dart:async';

import 'package:flutter/foundation.dart';

import '../client/pairing_requests.dart';
import '../client/remote_client.dart';
import '../host/host_server.dart';
import '../models/pairing_info.dart';
import '../models/receive_info.dart';
import '../services/device_name.dart';
import '../services/discovery_service.dart';
import '../services/network_service.dart';
import '../services/storage_service.dart';

/// A nearby device waiting for this user to press Allow or Deny.
class PairRequest {
  PairRequest(this.name, this.address);

  final String name;
  final String address;
  final _answer = Completer<bool>();

  Future<bool> get answer => _answer.future;

  void reply(bool allow) {
    if (!_answer.isCompleted) _answer.complete(allow);
  }
}

/// Starts and stops sharing. Sharing continues while other screens are open.
class HostController extends ChangeNotifier {
  HostServer? _server;
  DiscoveryResponder? _responder;

  /// Separate from [notifyListeners] so a request does not rebuild screens.
  final pairRequest = ValueNotifier<PairRequest?>(null);
  bool _disposed = false;

  PairingInfo? pairing;
  String? folder;
  String? error;
  bool busy = false;

  bool get isSharing => pairing != null;

  Future<void> start(Future<String?> Function() pickFolder) async {
    if (busy) return;
    busy = true;
    error = null;
    _notify();
    HostServer? server;
    try {
      if (!await ensureStorageAccess()) {
        error = 'Storage permission is needed to share files.';
        return;
      }
      final picked = await pickFolder();
      if (picked == null) return;
      final addresses = await localAddresses();
      if (addresses.isEmpty) {
        error = 'Connect to Wi-Fi first.';
        return;
      }
      server = await HostServer.start(picked, approve: _approve);
      if (_disposed) {
        await server.stop();
        return;
      }
      await _server?.stop();
      _server = server;
      folder = picked;
      pairing = PairingInfo(
        hosts: addresses,
        port: server.port,
        token: server.token,
        name: deviceName(),
      );
      _responder?.stop();
      _responder = null;
      try {
        _responder = await DiscoveryResponder.start(
          name: deviceName(),
          serverPort: server.port,
        );
      } catch (_) {
        // QR code and link still work without discovery.
        error = 'Nearby discovery is unavailable. Use the QR code.';
      }
    } catch (e) {
      await server?.stop();
      error = 'Could not start sharing: $e';
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<bool> _approve(String name, String address) async {
    final request = PairRequest(name, address);
    pairRequest.value = request;
    final allow = await request.answer.timeout(
      const Duration(seconds: 30),
      onTimeout: () => false,
    );
    request.reply(false);
    if (!_disposed) pairRequest.value = null;
    return allow;
  }

  /// Sends the current share to a device showing a receive code.
  Future<String> sendTo(ReceiveInfo target) async {
    final share = pairing;
    if (share == null) return 'Start sharing first.';
    try {
      await sendOffer(target, share);
      return 'Connected. Check the other device.';
    } on RemoteException catch (e) {
      return e.message;
    }
  }

  Future<void> stop() async {
    _responder?.stop();
    _responder = null;
    await _server?.stop();
    _server = null;
    pairing = null;
    folder = null;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _responder?.stop();
    _server?.stop();
    pairRequest.dispose();
    super.dispose();
  }
}
