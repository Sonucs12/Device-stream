import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../client/offer_sender.dart';
import '../client/remote_client.dart';
import '../core/events.dart';
import '../core/tls_identity.dart';
import '../host/host_server.dart';
import '../host/session_registry.dart';
import '../models/pairing_info.dart';
import '../models/shared_item.dart';
import '../models/receive_info.dart';
import '../services/android_bridge.dart';
import '../services/discovery_service.dart';
import '../services/identity_store.dart';
import '../services/network_service.dart';
import '../services/storage_service.dart';
import 'settings_controller.dart';

/// What is about to be shared, and how to describe it.
typedef _Selection = ({String label, String folder, List<String> files});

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
  HostController(this.settings) {
    AndroidBridge.onStopRequested(stop);
  }

  final SettingsController settings;

  HostServer? _server;
  DiscoveryResponder? _responder;
  Timer? _addressTimer;
  List<String> _addresses = const [];
  String _name = '';
  String _fingerprint = '';
  bool _disposed = false;

  /// Separate from [notifyListeners] so these do not rebuild other screens.
  final pairRequest = ValueNotifier<PairRequest?>(null);
  final devices = ValueNotifier<List<ClientSession>>(const []);
  final sendReceipt = ValueNotifier<SendReceipt?>(null);

  String? folder;
  List<String> _sharedItems = const [];
  List<SharedItem> _shareDisplayItems = const [];
  List<SharedItem> get shareDisplayItems => _shareDisplayItems;
  List<String> get sharedItems => _sharedItems;
  List<String> deviceSharedItems(ClientSession device) => device.sharedItems ?? _sharedItems;
  String? error;
  bool busy = false;

  /// Told when a viewer connects or disconnects, and when the network drops.
  EventHandler? onEvent;
  final _active = <String, bool>{};
  bool _offline = false;
  final _expiry = OfflineShareExpiry();
  bool _startingResponder = false;
  bool _checkingAddresses = false;

  bool get isSharing => _server != null;
  bool get hasLiveViewers => _server?.registry.hasLiveViewers ?? false;
  bool _sending = false;
  bool get hasTargetedOffers => _server?.registry.sessions.any((s) => s.transferGuard != null) ?? false;
  bool get isSending => isSharing && (_sending || hasTargetedOffers);
  bool get hasPublicSend => isSharing && _sending;
  bool get hasBrowsableShare => isSharing && ((!_sending && _sharedItems.isNotEmpty) ||
      devices.value.any((device) => !device.revoked && (device.sharedItems?.isNotEmpty ?? false)));

  // Paused and interrupted sends remain cancellable.
  bool _isSendTransfer(OutgoingTransfer transfer) =>
      transfer.directTransfer;
  bool get hasActiveSends => _server?.registry.sessions.any((session) =>
      !session.revoked && (session.acceptedSends.isNotEmpty || session.outgoing.any((transfer) =>
        !transfer.finished && !transfer.cancelled && _isSendTransfer(transfer)))) ?? false;
  String get sendingLabel {
    final targeted = _server?.registry.sessions.where((s) => s.transferLabel != null).toList() ?? [];
    if (targeted.isNotEmpty) {
      return targeted.map((s) => '${s.transferLabel} → ${s.name}').join(' · ');
    }
    return folder ?? '';
  }

  bool get allowDownloads => _server?.registry.allowDownloads ?? true;
  bool canDownload(ClientSession session) => _server?.registry.canDownload(session) ?? false;
  void setAllowDownloads(bool allowed) => _server?.registry.setAllowDownloads(allowed);
  void setDeviceDownloads(ClientSession session, bool allowed) =>
      _server?.registry.setDeviceDownloads(session, allowed);

  String deviceShareLabel(ClientSession device) => device.shareLabel ?? folder ?? '';

  Future<String?> replaceDeviceShare(ClientSession device, {
    Future<String?> Function()? pickFolder,
    Future<List<String>> Function()? pickFiles,
  }) async {
    final server = _server;
    if (server == null || busy || device.revoked) return null;
    busy = true;
    _notify();
    try {
      final files = await pickFiles?.call() ?? const <String>[];
      final selectedFolder = await pickFolder?.call();
      if (files.isEmpty && selectedFolder == null) return null;
      if (selectedFolder != null && !await ensureStorageAccess()) return 'Storage permission is needed.';
      if (_server != server || device.revoked) return null;
      final label = selectedFolder ?? (files.length == 1 ? p.basename(files.single) : '${files.length} selected files');
      await server.replaceDeviceShare(device, folder: selectedFolder ?? '', files: files, label: label);
      return 'Shared files updated for ${device.name}.';
    } catch (_) {
      return 'Could not change the shared files.';
    } finally {
      busy = false;
      _notify();
    }
  }

  bool resendShare(ClientSession device) => _server?.requestShare(device) ?? false;

  /// Shown when a nearby device asks, so both people can compare it.
  String get code =>
      _fingerprint.isEmpty ? '' : verificationCode(_fingerprint);

  PairingInfo? get pairing {
    final server = _server;
    if (server == null) return null;
    return PairingInfo(
      hosts: _addresses,
      port: server.port,
      code: server.registry.inviteCode,
      name: _name,
      fingerprint: _fingerprint,
    );
  }

  /// Shares a whole folder.
  Future<void> start(Future<String?> Function() pickFolder) => _start(() async {
        final folder = await pickFolder();
        return folder == null
            ? null
            : (label: folder, folder: folder, files: const <String>[]);
      });

  /// Shares only the chosen files.
  Future<void> startFiles(Future<List<String>> Function() pickFiles, {bool forTransfer = false}) =>
      _start(() async {
        final files = await pickFiles();
        if (files.isEmpty) return null;
        final label = files.length == 1
            ? p.basename(files.single)
            : '${files.length} selected files';
        return (label: label, folder: '', files: files);
      }, forTransfer: forTransfer);

  Directory? _emptyShare;

  /// Pair with a private empty folder first.
  Future<void> connectFirst() async {
    if (busy || isSharing) return;
    Directory? created;
    await _start(() async {
      final directory = await Directory.systemTemp.createTemp('devicestream-pair-');
      created = directory;
      return (label: 'No files selected', folder: directory.path, files: const <String>[]);
    }, connectionOnly: true);
    if (isSharing) {
      _emptyShare = created;
    } else {
      try { await created?.delete(); } catch (_) {}
    }
  }

  Future<void> _start(Future<_Selection?> Function() pick, {bool forTransfer = false, bool connectionOnly = false}) async {
    if (busy) return;
    busy = true;
    error = null;
    _notify();
    try {
      final options = settings.value;
      // Said before choosing files, not after waiting for them.
      final addresses = await localAddresses(allowVpn: options.allowVpn);
      if (addresses.isEmpty) {
        error = 'Connect to Wi-Fi or turn on your hotspot first.';
        return;
      }
      final picked = await pick();
      if (picked == null) return;
      // Chosen files were already handed to the app; a folder needs access.
      if (!connectionOnly && picked.files.isEmpty && !await ensureStorageAccess()) {
        error = 'Storage permission is needed to share files.';
        return;
      }
      await _shutDown();
      final identity = await IdentityStore.instance.load();
      _fingerprint = identity.fingerprint;
      final server = await HostServer.start(
        picked.folder,
        files: picked.files,
        identity: identity,
        approve: _approve,
        cancelApproval: () => pairRequest.value?.reply(false),
        onDevicesChanged: _onDevicesChanged,
        onSendReceipt: _onSendReceipt,
        port: options.port,
        allowVpn: options.allowVpn,
        maxDevices: () => settings.value.maxDevices,
        rejectSelfConnections: true,
        forTransfer: forTransfer,
        requireAcceptance: !connectionOnly,
        onAccepted: (device, sharing) {
          if (!_disposed) onEvent?.call('${device.name} accepted the ${sharing ? 'share' : 'send'} request.');
        },
        onDeclined: (device, sharing) {
          if (!_disposed) onEvent?.call('${device.name} declined the ${sharing ? 'share' : 'send'} request.');
        },
      );
      if (_disposed) {
        await server.stop();
        return;
      }
      _server = server;
      _sending = forTransfer;
      _addresses = addresses;
      _name = options.deviceName;
      folder = picked.label;
      _sharedItems = connectionOnly ? const [] : List.unmodifiable(picked.files.isEmpty ? [picked.folder] : picked.files.map(p.basename));
      _shareDisplayItems = connectionOnly || forTransfer ? const [] : server.shareDisplayItems;
      await AndroidBridge.requestNotifications();
      if (_disposed || _server != server) return;
      _addressTimer?.cancel();
      _addressTimer = Timer.periodic(const Duration(seconds: 2), (_) {
        server.registry.expireInactive();
        if (_reportViewers()) {
          devices.value = server.registry.sessions;
          _notify();
        }
        unawaited(_refreshAddresses());
      });
      await _ensureResponder();
    } catch (e) {
      error = 'Could not start sharing: $e';
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<String> offerToConnected(ClientSession device, Future<List<String>> Function() pickFiles) async {
    final server = _server;
    if (server == null || busy || device.revoked || !device.isActive) return 'Device is not connected.';
    if (!server.registry.canDownload(device)) return 'Downloads are disabled for this device.';
    busy = true;
    _notify();
    try {
      final files = await pickFiles();
      if (files.isEmpty) return '';
      if (_server != server || !device.isActive || device.revoked) return 'Device is no longer connected.';
      final label = files.length == 1 ? p.basename(files.single) : '${files.length} selected files';
      await server.offerFiles(device, files, label);
      // Keep the original server/share alive; the new send is targeted only.
      return 'Send request sent to ${device.name}.';
    } catch (_) {
      return 'Could not prepare these files.';
    } finally {
      busy = false;
      _notify();
    }
  }

  /// Withdraw pending send requests while keeping Watch and existing sessions.
  void withdrawSendRequests({bool cancelAccepted = false}) {
    final server = _server;
    if (server == null || (!_sending && !hasTargetedOffers && !(cancelAccepted && hasActiveSends))) return;
    if (_sending) {
      _sending = false;
      _sharedItems = const [];
      folder = 'No files selected';
    }
    server.clearOffers(cancelAccepted: cancelAccepted);
    _notify();
  }

  Future<void> stopSending() async => withdrawSendRequests(cancelAccepted: true);

  void pauseOutgoing(ClientSession session, OutgoingTransfer transfer) =>
      _server?.registry.pauseOutgoing(session, transfer);

  void resumeOutgoing(ClientSession session, OutgoingTransfer transfer) =>
      _server?.registry.resumeOutgoing(session, transfer);

  void cancelOutgoing(ClientSession session, OutgoingTransfer transfer) =>
      _server?.registry.cancelOutgoing(session, transfer);

  /// Takes away one device's access and replaces the QR code.
  void remove(ClientSession session) => _server?.registry.revoke(session);

  Future<void> stop() async {
    await _shutDown();
    _notify();
  }

  /// Sends the current share to a device showing a receive code.
  Future<String> sendTo(ReceiveInfo target, {bool nearby = false}) async {
    final share = pairing;
    if (share == null) return 'Start sharing first.';
    try {
      await sendOffer(target, share, nearby: nearby);
      return 'Invitation sent. Waiting for acceptance.';
    } on RemoteException catch (e) {
      return e.message;
    }
  }

  Future<void> _ensureResponder() async {
    final server = _server;
    if (server == null || _startingResponder) return;
    if (!settings.value.discoverable) {
      _responder?.stop();
      _responder = null;
      return;
    }
    if (_responder != null) return;
    _startingResponder = true;
    try {
      final responder = await DiscoveryResponder.start(name: _name, serverPort: server.port, fingerprint: _fingerprint);
      if (_server != server || _disposed) {
        responder.stop();
      } else {
        _responder = responder;
      }
    } catch (_) {
      // Retry on the existing host address check, without starting a second timer.
    } finally {
      _startingResponder = false;
    }
  }

  /// The QR code must follow when Wi-Fi or hotspot gives a new address.
  Future<void> _refreshAddresses() async {
    final server = _server;
    if (server == null || _checkingAddresses || _disposed) return;
    _checkingAddresses = true;
    try {
      final found = await localAddresses(allowVpn: settings.value.allowVpn);
      if (_server != server || _disposed) return;
      if (found.isEmpty != _offline) {
        _offline = found.isEmpty;
        if (_offline) {
          server.registry.markNetworkLost();
          _responder?.stop();
          _responder = null;
          _addresses = const [];
          onEvent?.call(hasBrowsableShare
              ? 'Network is off. Sharing will stop in 5 minutes unless you reconnect.'
              : 'Network is off. Other devices cannot reach this one.', error: true);
          _notify();
        } else {
          onEvent?.call('Network is back.');
        }
      }
      // Use the existing poll so expiry always has a fresh network check.
      if (_expiry.check(offline: found.isEmpty, sharing: hasBrowsableShare,
          connected: hasLiveViewers)) {
        await stop();
        if (!_disposed) onEvent?.call('Sharing stopped after 5 minutes offline.');
        return;
      }
      if (found.isEmpty) return;
      if (!listEquals(found, _addresses)) {
        _responder?.stop();
        _responder = null;
      }
      await _ensureResponder();
      if (_server != server || _disposed || listEquals(found, _addresses)) return;
      _addresses = found;
      _notify();
    } catch (_) {
      // A transient interface lookup failure is not a disconnect.
    } finally { _checkingAddresses = false; }
  }

  Future<void> _shutDown() async {
    pairRequest.value?.reply(false);
    _addressTimer?.cancel();
    _responder?.stop();
    _responder = null;
    await _server?.stop();
    _server = null;
    try { await _emptyShare?.delete(); } catch (_) {}
    _emptyShare = null;
    _sending = false;
    folder = null;
    _sharedItems = const [];
    _shareDisplayItems = const [];
    _active.clear();
    _offline = false;
    _expiry.reset();
    if (!_disposed) devices.value = const [];
  }

  void _onSendReceipt(SendReceipt receipt) {
    if (_disposed) return;
    sendReceipt.value = receipt;
    onEvent?.call(receipt.message);
  }

  void _onDevicesChanged() {
    if (_disposed) return;
    if (_sending && _server?.hasPublicOffer == false) {
      _sending = false;
      _sharedItems = const [];
      folder = 'No files selected';
    }
    devices.value = _server?.registry.sessions ?? const [];
    if (hasLiveViewers) _expiry.reset();
    _reportViewers();
    _notify();
  }

  bool _reportViewers() {
    if (_disposed) return false;
    var changed = false;
    for (final session in _server?.registry.sessions ?? <ClientSession>[]) {
      final active = session.isActive;
      final before = _active[session.token] ?? false;
      _active[session.token] = active;
      if (active == before) continue;
      changed = true;
      if (active) {
        onEvent?.call('${session.name} connected.');
      } else {
        onEvent?.call('${session.name} disconnected.', error: true);
      }
    }
    return changed;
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

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    pairRequest.value?.reply(false);
    _addressTimer?.cancel();
    _responder?.stop();
    _server?.stop();
    pairRequest.dispose();
    devices.dispose();
    sendReceipt.dispose();
    super.dispose();
  }
}

/// Tracks a continuous outage for browsable shares only. A fresh host starts
/// with a full grace period even if the previous one was stopped offline.
class OfflineShareExpiry {
  DateTime? _since;

  void reset() => _since = null;

  bool check({
    required bool offline,
    required bool sharing,
    required bool connected,
    DateTime? now,
  }) {
    if (!offline || !sharing || connected) {
      reset();
      return false;
    }
    final current = now ?? DateTime.now();
    _since ??= current;
    return current.difference(_since!) >= const Duration(minutes: 5);
  }
}
