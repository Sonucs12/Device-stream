import 'dart:async';

import 'package:flutter/foundation.dart';

import '../client/remote_client.dart';
import '../core/events.dart';

/// A device whose files this one is viewing.
class Connection {
  Connection(this.client) : downloadsAllowed = client.downloadsAllowed.value;

  final RemoteClient client;
  String? watching;
  bool online = true;
  bool downloadsAllowed;
}

/// Keeps connections open while the app runs, so going back to a device does
/// not need pairing again.
class ConnectionsController extends ChangeNotifier {
  ConnectionsController() {
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _ping());
  }

  final _items = <Connection>[];
  late final Timer _timer;
  bool _pinging = false;
  bool _disposed = false;

  /// Told when a device connects, is lost, comes back or removes this one.
  EventHandler? onEvent;
  EventHandler? onPermissionChanged;

  List<Connection> get items => List.unmodifiable(_items);

  Connection? find(String fingerprint) {
    for (final item in _items) {
      if (item.client.fingerprint == fingerprint) return item;
    }
    return null;
  }

  bool contains(RemoteClient client) => _items.any((c) => c.client == client);

  void add(RemoteClient client) {
    final old = find(client.fingerprint);
    if (old?.client == client) return;
    // No goodbye here: the host sees the same device connecting again.
    if (old != null) _drop(old);
    _items.add(Connection(client));
    onEvent?.call('Connected to ${client.deviceName}.');
    notifyListeners();
  }

  void disconnect(RemoteClient client) {
    for (final item in items) {
      if (item.client != client) continue;
      _items.remove(item);
      client.leave().whenComplete(client.close);
      onEvent?.call('Disconnected from ${client.deviceName}.');
    }
    notifyListeners();
  }

  /// Safe to call while widgets are being built or removed.
  void setWatching(RemoteClient client, String? name) => scheduleMicrotask(() {
        if (_disposed) return;
        for (final item in _items) {
          if (item.client == client && item.watching != name) {
            item.watching = name;
            notifyListeners();
          }
        }
      });

  void _drop(Connection item) {
    _items.remove(item);
    item.client.close();
  }

  Future<void> _ping() async {
    if (_pinging) return;
    _pinging = true;
    await Future.wait([for (final item in items) _check(item)]);
    _pinging = false;
  }

  Future<void> _check(Connection item) async {
    final name = item.client.deviceName;
    try {
      await item.client.ping().timeout(const Duration(seconds: 4));
    } on RemoteException catch (e) {
      if (!_still(item)) return;
      if (e.accessRemoved) {
        _drop(item);
        onEvent?.call('$name removed your access.', error: true);
        notifyListeners();
      } else {
        _setOnline(item, false);
      }
      return;
    } catch (_) {
      if (!_still(item)) return;
      // Say so at once, then look for the device again.
      _setOnline(item, false);
      // Check known addresses only; background health checks do not broadcast.
      final found = await item.client.reconnect(discover: false);
      if (found && _still(item)) {
        _setOnline(item, true);
        _checkDownloadPermission(item);
      }
      return;
    }
    if (_still(item)) {
      _setOnline(item, true);
      _checkDownloadPermission(item);
    }
  }

  void _checkDownloadPermission(Connection item) {
    final allowed = item.client.downloadsAllowed.value;
    if (item.downloadsAllowed == allowed) return;
    item.downloadsAllowed = allowed;
    onPermissionChanged?.call('${item.client.deviceName} ${allowed ? 'allowed' : 'disabled'} downloads.');
    notifyListeners();
  }

  bool _still(Connection item) => !_disposed && _items.contains(item);

  void _setOnline(Connection item, bool online) {
    if (item.online == online) return;
    item.online = online;
    final name = item.client.deviceName;
    if (online) {
      onEvent?.call('Reconnected to $name.');
    } else {
      onEvent?.call('Lost connection to $name.', error: true);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer.cancel();
    for (final item in _items) {
      item.client.close();
    }
    super.dispose();
  }
}
