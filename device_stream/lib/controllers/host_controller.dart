import 'dart:io';

import 'package:flutter/foundation.dart';

import '../host/host_server.dart';
import '../models/pairing_info.dart';
import '../services/network_service.dart';
import '../services/storage_service.dart';

/// Starts and stops sharing. Sharing continues while other screens are open.
class HostController extends ChangeNotifier {
  HostServer? _server;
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
      server = await HostServer.start(picked);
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
        name: Platform.localHostname,
      );
    } catch (e) {
      await server?.stop();
      error = 'Could not start sharing: $e';
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<void> stop() async {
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
    _server?.stop();
    super.dispose();
  }
}
