import 'dart:async';

import 'package:flutter/foundation.dart';

import '../client/remote_client.dart';
import '../core/events.dart';
import '../models/device_kind.dart';
import '../services/network_service.dart';

/// A device whose files this one is viewing.
class Connection {
  Connection(this.client) : downloadsAllowed = client.downloadsAllowed.value, deviceKind = client.deviceKind, transferOffer = client.transferOffer, shareRequest = client.shareRequest, shareAccepted = client.shareAccepted;

  final RemoteClient client;
  String? watching;
  bool online = true;
  bool downloadsAllowed;
  DeviceKind deviceKind;
  String transferOffer;
  String shareRequest;
  bool shareAccepted;
}

/// Retains clients to avoid pairing again.
class ConnectionsController extends ChangeNotifier {
  ConnectionsController({Future<List<String>> Function()? addresses})
      : _addresses = addresses ?? (() => localAddresses(allowVpn: true)) {
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _ping());
  }

  final Future<List<String>> Function() _addresses;

  final _items = <Connection>[];
  final _connecting = <String, Future<RemoteClient>>{};
  final _retrying = <Connection>{};
  int _networkEpoch = 0;
  bool _networkAvailable = true;
  late final Timer _timer;
  bool _pinging = false;
  bool _disposed = false;

  /// Told when a device connects, is lost, comes back or removes this one.
  EventHandler? onEvent;
  EventHandler? onPermissionChanged;
  EventHandler? onIncomingOffer;
  EventHandler? onIncomingShare;

  List<Connection> get items => List.unmodifiable(_items);

  Connection? find(String fingerprint) {
    for (final item in _items) {
      if (item.client.fingerprint == fingerprint) return item;
    }
    return null;
  }

  bool contains(RemoteClient client) => _items.any((c) => c.client == client);

  /// Share one client per certificate and coalesce connection attempts.
  Future<RemoteClient> connect(String fingerprint, Future<RemoteClient> Function() pair, {int? port}) {
    return _connecting.putIfAbsent(fingerprint, () =>
        _connect(fingerprint, pair, port).whenComplete(() {
          _connecting.remove(fingerprint);
        }));
  }

  Future<RemoteClient> _connect(String fingerprint, Future<RemoteClient> Function() pair, int? port) async {
    final existing = find(fingerprint);
    if (existing != null) {
      try {
        await existing.client.ping().timeout(const Duration(seconds: 4));
        if (_still(existing)) {
          _setOnline(existing, true);
          _checkDownloadPermission(existing);
          return existing.client;
        }
        throw const RemoteException('Connection closed.');
      } on RemoteException catch (e) {
        if (!e.accessRemoved) rethrow;
        if (_still(existing)) {
          _drop(existing);
          notifyListeners();
        }
      } catch (_) {
        if (_still(existing) && await existing.client.reconnect() && _still(existing)) {
          _setOnline(existing, true);
          _checkDownloadPermission(existing);
          return existing.client;
        }
        if (!_still(existing)) throw const RemoteException('Connection closed.');
        // Only a changed server port permits a fresh pairing.
        if (port == null || port == existing.client.port) {
          throw const RemoteException('Device is not reachable. Try again when it is online.');
        }
      }
    }
    if (_disposed) throw const RemoteException('Connection closed.');
    final client = await pair();
    if (_disposed) {
      client.close();
      throw const RemoteException('Connection closed.');
    }
    add(client);
    return client;
  }

  void add(RemoteClient client) {
    final old = find(client.fingerprint);
    if (old?.client == client) return;
    // No goodbye here: the host sees the same device connecting again.
    if (old != null) _drop(old);
    _items.add(Connection(client));
    onEvent?.call('Connected to ${client.deviceName}.');
    if (client.shareRequest.isNotEmpty) {
      onIncomingShare?.call('${client.deviceName} wants to share files. Open Watch to review.');
    }
    if (client.transferOffer.isNotEmpty) {
      onIncomingOffer?.call('${client.deviceName} has files for you. Open Transfers.');
    }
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
    if (_pinging || _disposed || _items.isEmpty) return;
    _pinging = true;
    try {
      // An interface check is local; no requests or discovery when offline.
      try {
        final available = (await _addresses()).isNotEmpty;
        if (available != _networkAvailable) {
          _networkAvailable = available;
          _networkEpoch++;
        }
        if (!available) {
          for (final item in items) {
            if (_still(item)) _setOnline(item, false);
          }
          return;
        }
      } catch (_) { /* Fall back to the authenticated peer ping. */ }
      if (!_disposed) await Future.wait([for (final item in items) _check(item)]);
    } finally { _pinging = false; }
  }

  Future<void> _check(Connection item) async {
    if (_retrying.contains(item)) return;
    final name = item.client.deviceName;
    try {
      await item.client.ping().timeout(const Duration(seconds: 3));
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
      // Retry known addresses independently, without discovery.
      _retryKnown(item);
      return;
    }
    if (_still(item)) {
      _setOnline(item, true);
      _checkDownloadPermission(item);
    }
  }

  void _retryKnown(Connection item) {
    if (!_networkAvailable || !_still(item) || !_retrying.add(item)) return;
    final epoch = _networkEpoch;
    unawaited(item.client.reconnect(discover: false).then<void>((found) {
      if (found && _still(item) && _networkAvailable && epoch == _networkEpoch) {
        _setOnline(item, true);
        _checkDownloadPermission(item);
      }
    }, onError: (Object _) {}).whenComplete(() => _retrying.remove(item)));
  }

  /// Update the connected-device row immediately after an offer decision.
  void refreshOfferState(RemoteClient client) {
    final item = find(client.fingerprint);
    if (item != null && identical(item.client, client) && _still(item)) {
      _checkDownloadPermission(item);
    }
  }

  void _checkDownloadPermission(Connection item) {
    var changed = false;
    if (item.deviceKind != item.client.deviceKind) {
      item.deviceKind = item.client.deviceKind;
      changed = true;
    }
    final offer = item.client.transferOffer;
    if (item.transferOffer != offer) {
      item.transferOffer = offer;
      if (offer.isNotEmpty) {
        (onIncomingOffer ?? onEvent)?.call('${item.client.deviceName} has files for you. Open Transfers.');
      }
      changed = true;
    }
    if (item.shareRequest != item.client.shareRequest || item.shareAccepted != item.client.shareAccepted) {
      if (item.shareRequest != item.client.shareRequest && item.client.shareRequest.isNotEmpty) {
        onIncomingShare?.call('${item.client.deviceName} wants to share files. Open Watch to review.');
      }
      item.shareRequest = item.client.shareRequest;
      item.shareAccepted = item.client.shareAccepted;
      changed = true;
    }
    final allowed = item.client.downloadsAllowed.value;
    if (item.downloadsAllowed != allowed) {
      item.downloadsAllowed = allowed;
      onPermissionChanged?.call('${item.client.deviceName} ${allowed ? 'allowed' : 'disabled'} downloads.');
      changed = true;
    }
    if (changed) notifyListeners();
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
