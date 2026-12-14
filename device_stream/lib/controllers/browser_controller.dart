import 'package:flutter/foundation.dart';

import '../client/remote_client.dart';
import '../models/remote_entry.dart';

/// Folder navigation and search for one connected host.
class BrowserController extends ChangeNotifier {
  BrowserController(this.client) {
    client.shareRevision.addListener(_shareChanged);
    _load();
  }

  final RemoteClient client;

  List<RemoteEntry> _all = const [];
  // Folders already seen appear at once on going back, then refresh quietly.
  final _cache = <String, List<RemoteEntry>>{};
  String _query = '';
  String path = '';
  String? error;
  bool loading = false;

  int _request = 0;
  bool _disposed = false;

  bool get isRoot => path.isEmpty;

  String get title => isRoot ? client.deviceName : path.split('/').last;
  String get displayPath => path.replaceFirst(RegExp(r'^@share-[^/]+/'), '');

  void _shareChanged() {
    _cache.clear();
    path = '';
    _load();
  }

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
    if (path.startsWith('@share-') && !path.contains('/')) path = '';
    return _load();
  }

  Future<void> refresh() => _load();

  Future<void> _load() async {
    final request = ++_request;
    final folder = path;
    final known = _cache[folder];
    loading = known == null;
    error = null;
    _all = known ?? const [];
    _query = '';
    _notify();
    try {
      final result = await client.list(folder);
      // Ignore a slow reply for a folder the user has already left.
      if (request != _request) return;
      _all = _cache[folder] = result;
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
    client.shareRevision.removeListener(_shareChanged);
    _disposed = true;
    super.dispose();
  }
}
