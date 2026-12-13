import 'dart:async';

import 'package:flutter/foundation.dart';

import '../client/remote_client.dart';
import '../models/remote_entry.dart';

/// Folder navigation and search for one connected host.
class BrowserController extends ChangeNotifier {
  BrowserController(this.client) {
    _heartbeat = Timer.periodic(const Duration(seconds: 10), (_) => _ping());
    _load();
  }

  final RemoteClient client;
  late final Timer _heartbeat;

  List<RemoteEntry> _all = const [];
  String _query = '';
  String path = '';
  String? error;
  bool loading = false;

  int _request = 0;
  bool _disposed = false;

  bool get isRoot => path.isEmpty;

  String get title => isRoot ? client.deviceName : path.split('/').last;

  List<RemoteEntry> get entries => _query.isEmpty
      ? _all
      : _all.where((e) => e.name.toLowerCase().contains(_query)).toList();

  void search(String text) {
    _query = text.trim().toLowerCase();
    _notify();
  }

  Future<void> open(RemoteEntry folder) {
    path = folder.path;
    return _load();
  }

  Future<void> up() {
    final slash = path.lastIndexOf('/');
    path = slash < 0 ? '' : path.substring(0, slash);
    return _load();
  }

  Future<void> refresh() => _load();

  Future<void> _ping() async {
    try {
      await client.ping();
    } on RemoteException catch (e) {
      if (!e.accessRemoved) return;
      _heartbeat.cancel();
      _all = const [];
      error = e.message;
      _notify();
    } catch (_) {
      // The network changed; look for the device again.
      if (!_disposed) await client.reconnect();
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    loading = true;
    error = null;
    _all = const [];
    _query = '';
    _notify();
    try {
      final result = await client.list(path);
      // Ignore a slow reply for a folder the user has already left.
      if (request != _request) return;
      _all = result;
    } catch (e) {
      if (request != _request) return;
      error = 'Could not open this folder. $e';
    }
    loading = false;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _heartbeat.cancel();
    client.close();
    super.dispose();
  }
}
