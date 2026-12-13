import 'package:flutter/foundation.dart';

import '../client/remote_client.dart';
import '../models/remote_entry.dart';

/// Folder navigation for one connected host.
class BrowserController extends ChangeNotifier {
  BrowserController(this.client) {
    _load();
  }

  final RemoteClient client;

  List<RemoteEntry> entries = const [];
  String path = '';
  String? error;
  bool loading = false;

  int _request = 0;
  bool _disposed = false;

  bool get isRoot => path.isEmpty;

  String get title => isRoot ? client.deviceName : path.split('/').last;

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

  Future<void> _load() async {
    final request = ++_request;
    loading = true;
    error = null;
    entries = const [];
    _notify();
    try {
      final result = await client.list(path);
      // Ignore a slow reply for a folder the user has already left.
      if (request != _request) return;
      entries = result;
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
    client.close();
    super.dispose();
  }
}
