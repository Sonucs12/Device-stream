import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/network_rules.dart';
import '../core/pairing_cancellation.dart';
import '../core/random_token.dart';
import '../core/tls_identity.dart';
import '../models/nearby_device.dart';
import '../models/device_kind.dart';
import '../services/discovery_service.dart';
import '../services/identity_store.dart';
import '../services/network_service.dart';
import '../services/android_bridge.dart';
import '../services/storage_service.dart';
import '../services/download_library.dart';
import '../services/image_clipboard.dart';
import '../services/windows_clipboard_image.dart';
import '../core/capture_profile.dart';
import '../services/windows_screen_capture.dart';
import 'screen_share_controller.dart';
import 'settings_controller.dart';

enum EcosystemKind { text, link, screenshot }

class EcosystemItem {
  const EcosystemItem(this.id, this.kind, this.value, this.source, this.time,
      {this.file, this.size = 0, this.sent = false, this.sessionEpoch});
  final String id;
  final EcosystemKind kind;
  final String value;
  final String source;
  final DateTime time;
  final File? file;
  final int size;
  final bool sent;
  // Only the original authenticated pairing can retract this screenshot.
  final int? sessionEpoch;
}

bool isEcosystemLink(String text) {
  final uri = Uri.tryParse(text.trim());
  return uri != null && (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.hasAuthority && uri.host.isNotEmpty && uri.userInfo.isEmpty &&
      !RegExp(r'\s').hasMatch(text.trim());
}

/// Best-effort filtering only: arbitrary passwords cannot be recognised.
bool isSensitiveClipboard(String text) =>
    RegExp(r'^\s*\d{4,8}\s*$').hasMatch(text) ||
    RegExp(r'(password|passcode|otp|verification code|secret key)\s*[:=]', caseSensitive: false).hasMatch(text);

/// One explicitly approved peer, with a separate local-only discovery port.
/// Pairing grants ecosystem messages only; never grants access to folders.
class EcosystemController extends ChangeNotifier {
  EcosystemController(this._name, {SettingsController? settings,
    Future<List<String>> Function()? linkAddresses})
      : _settings = settings, _linkAddresses = linkAddresses ?? discoveryAddresses {
    _settings?.addListener(_changed);
    if (Platform.isAndroid) {
      _native.setMethodCallHandler(_nativeEvent);
      unawaited(_takeShare());
      unawaited(_takeSharedImage());
    }
  }

  static const _native = MethodChannel('devicestream/ecosystem');

  /// Screen sharing over this same verified connection. Frames and prompts
  /// have their own notifiers, so they never rebuild the history cards.
  late final WindowsScreenCapture _windowsCapture = WindowsScreenCapture(onFrame: (bytes) => screen.onCapturedFrame(bytes),
    onStopped: () => screen.onCaptureStopped(), canSend: () => screen.canSendFrame);
  late final ScreenShareController screen = ScreenShareController(
    canShare: Platform.isAndroid || Platform.isWindows,
    connected: () => connected && enabled && !syncPaused,
    peerName: () => peer ?? 'Connected device',
    sendText: (text) => _socket?.add(text),
    sendBinary: (bytes) => _socket?.add(bytes),
    startCapture: () async => Platform.isWindows ? _windowsCapture.start() :
      (await _native.invokeMethod<bool>('startScreenCapture') ?? false),
    stopCapture: () => Platform.isWindows ? _windowsCapture.stop() : _native.invokeMethod<void>('stopScreenCapture'),
    tune: (level) {
      final profile = CaptureProfile.of(level);
      if (Platform.isWindows) {
        _windowsCapture.tune(profile);
      } else if (Platform.isAndroid) {
        unawaited(_native.invokeMethod<void>('tuneScreenCapture', {
          'quality': profile.quality,
          'maxSide': profile.maxSide,
          'interval': profile.interval.inMilliseconds,
        }).catchError((Object _) {}));
      }
    },
  );
  static const nearbyPort = 45455;
  static const _maxImage = 8 * 1024 * 1024;
  final String Function() _name;
  final SettingsController? _settings;
  final Future<List<String>> Function() _linkAddresses;
  bool _clipboardPreference = true;
  bool _screenshotPreference = true;
  bool _reconnectPreference = true;
  bool _copyReceivedPreference = true;
  bool get copyReceived => _settings?.value.ecosystemCopyReceived ?? _copyReceivedPreference;

  Future<void> setCopyReceived(bool value) async {
    _copyReceivedPreference = value;
    final settings = _settings;
    if (settings != null) {
      await settings.update(settings.value.copyWith(ecosystemCopyReceived: value));
    }
    _changed();
  }
  bool get _wantClipboard => _settings?.value.ecosystemClipboardSync ?? _clipboardPreference;
  bool get _wantScreenshots => _settings?.value.ecosystemScreenshotSync ?? _screenshotPreference;
  bool get clipboardSyncSelected => enabled ? clipboardSync : _wantClipboard;
  bool get screenshotSyncSelected => enabled ? screenshots : _wantScreenshots;
  HttpServer? _server;
  DiscoveryResponder? _responder;
  TlsIdentity? _identity;
  WebSocket? _socket;
  Timer? _linkTimer;
  StreamSubscription<dynamic>? _socketSubscription;
  bool _checkingLink = false;

  void _stopLinkWatch() {
    _linkTimer?.cancel();
    _linkTimer = null;
    final subscription = _socketSubscription;
    _socketSubscription = null;
    if (subscription != null) unawaited(subscription.cancel().catchError((Object _) {}));
  }

  Future<void> _checkLocalLink(WebSocket socket) async {
    if (_checkingLink || _disposed || _socket != socket) return;
    _checkingLink = true;
    try {
      final addresses = await _linkAddresses();
      if (!_disposed && _socket == socket && addresses.isEmpty) _lost(socket);
    } catch (_) {
      // Interface enumeration may fail transiently; the socket heartbeat
      // independently detects a dead peer.
    } finally { _checkingLink = false; }
  }

  void _closeSocket(WebSocket socket, [int? code, String? reason]) {
    unawaited(socket.close(code, reason).timeout(const Duration(seconds: 3))
        .then<void>((_) {}, onError: (Object _) {}));
  }
  HttpClient? _client;
  HttpClient? _pairClient;
  HttpClient? _openingClient;
  String? _hostToken;
  String? _clientToken;
  NearbyDevice? _target;
  Completer<bool>? _approval;
  Object? get pendingApproval => _approval;
  String? _incomingRequestId;
  String? _incomingAddress;
  Timer? _retry;
  Timer? _reconnectExpiry;
  DeviceFinder? _retryFinder;
  Timer? _clipboardTimer;
  int Function()? _sequence;
  int _clipboardSequence = 0;
  String? _lastClipboard;
  bool _readingClipboard = false;
  bool _writingClipboard = false;
  Future<void> _clipboardWrites = Future<void>.value();
  bool _disposed = false;
  bool _stopping = false;
  bool _opening = false;
  Future<void> _incoming = Future<void>.value();
  int _queued = 0;
  int _epoch = 0;

  bool enabled = false;
  bool busy = false;
  bool screenshots = false;
  bool screenshotBusy = false;
  String? screenshotStatus;
  bool clipboardSync = false;
  bool get autoReconnect => _settings?.value.ecosystemAutoReconnect ?? _reconnectPreference;
  String? peer;
  final _peerKind = ValueNotifier(DeviceKind.unknown);
  ValueListenable<DeviceKind> get peerKindListenable => _peerKind;
  final _peerCanShare = ValueNotifier(false);
  ValueListenable<bool> get peerCanShareListenable => _peerCanShare;
  String? pendingPeer;
  String? pendingCode;
  String? status;
  String? sharedText;
  final List<EcosystemItem> _items = [];
  final _removedScreenshots = <String>{};
  final _pendingScreenshotRemovals = <String>{};
  List<EcosystemItem> get items => List.unmodifiable(_items);
  bool get connected => _socket != null;

  // Sync state has its own listenable: changing it does not rebuild history,
  // image thumbnails, the device graphic or the rest of the page.
  final _syncPaused = ValueNotifier<bool>(false);
  ValueListenable<bool> get syncPausedListenable => _syncPaused;
  bool get syncPaused => _syncPaused.value;
  int _syncEpoch = 0;

  void toggleSync() {
    if (!enabled || !connected || _disposed) return;
    _setSyncPaused(!syncPaused);
    _sendSyncState();
  }

  void _setSyncPaused(bool value) {
    if (_disposed || syncPaused == value) return;
    if (value) screen.reset();
    _syncEpoch++;
    ignoreCurrentClipboard();
    _syncPaused.value = value;
  }

  void _sendSyncState() {
    try { _socket?.add(jsonEncode({'kind': 'sync-state', 'paused': syncPaused})); }
    catch (_) { /* Reconnect keeps the local pause state. */ }
  }
  bool get paired => _hostToken != null || _clientToken != null;
  bool get reconnecting => enabled && !connected && paired && autoReconnect;
  // A retained reconnect token must not block a fresh verified pairing.
  bool get canPair => enabled && !connected && !busy &&
      _approval == null && !_stopping && !_disposed;

  void _changed() { if (!_disposed) notifyListeners(); }

  Future<void> enable() async {
    if (enabled || busy || _stopping || _disposed) return;
    busy = true;
    status = null;
    _changed();
    final epoch = ++_epoch;
    HttpServer? server;
    DiscoveryResponder? responder;
    try {
      final identity = await IdentityStore.instance.load();
      server = await HttpServer.bindSecure(InternetAddress.anyIPv4, 0, identity.serverContext);
      responder = await DiscoveryResponder.start(name: _name(), serverPort: server.port,
          fingerprint: identity.fingerprint, listenPort: nearbyPort);
      if (_disposed || epoch != _epoch) return;
      _identity = identity;
      _server = server;
      _responder = responder;
      server.listen((request) => unawaited(_route(request)));
      enabled = true;
      server = null;
      responder = null;
      await AndroidBridge.requestNotifications();
      if (_disposed || epoch != _epoch || !enabled) return;
      await _applyClipboardSync(_wantClipboard);
      if (_disposed || epoch != _epoch || !enabled) return;
      await _applyScreenshotSync(_wantScreenshots);
    } catch (_) {
      status = 'Could not start Ecosystem. Check the local network.';
    } finally {
      responder?.stop();
      await server?.close(force: true);
      if (epoch == _epoch) {
        busy = false;
        _changed();
      }
    }
  }

  Future<void> _route(HttpRequest request) async {
    final response = request.response;
    var upgraded = false;
    try {
      final address = request.connectionInfo?.remoteAddress.address ?? '';
      if (!enabled || !isAllowedAddress(address, allowVpn: false)) {
        response.statusCode = HttpStatus.forbidden;
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/pair/cancel') {
        final id = request.uri.queryParameters['request'];
        if (validPairRequestId(id) && id == _incomingRequestId && address == _incomingAddress) {
          if (_approval != null) approve(false);
          else if (!connected && _hostToken != null) {
            _forgetPairing(message: 'Pairing cancelled');
            _changed();
          }
        }
        response.statusCode = HttpStatus.noContent;
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/pair') {
        final fingerprint = request.uri.queryParameters['fp'] ?? '';
        if (!canPair || !RegExp(r'^[a-f0-9]{64}$').hasMatch(fingerprint) ||
            fingerprint == _identity?.fingerprint ||
            await isOwnNetworkAddress(address) || !canPair) {
          response.statusCode = HttpStatus.conflict;
          return;
        }
        // Replace only a disconnected session, never a live peer. Cancel
        // outstanding retries before accepting a new verification request.
        _forgetPairing();
        // User verifies the displayed certificate code before granting a token.
        final raw = request.uri.queryParameters['name'] ?? 'Nearby device';
        final name = raw.length > 80 ? raw.substring(0, 80) : raw;
        final approval = Completer<bool>();
        _approval = approval;
        _incomingRequestId = request.uri.queryParameters['request'];
        _incomingAddress = address;
        pendingPeer = name;
        pendingCode = verificationCode(_identity!.fingerprint);
        _changed();
        final allowed = await approval.future.timeout(const Duration(seconds: 30), onTimeout: () => false);
        if (_approval != approval || !enabled) {
          response.statusCode = HttpStatus.forbidden;
          return;
        }
        _approval = null;
        pendingPeer = null;
        pendingCode = null;
        if (!allowed) {
          _incomingRequestId = null;
          _incomingAddress = null;
          response.statusCode = HttpStatus.forbidden;
        } else {
          _hostToken = randomToken();
          peer = name;
          _startReconnectWindow();
          response.write(_hostToken);
        }
        _changed();
        return;
      }
      if (request.uri.path == '/sync' && WebSocketTransformer.isUpgradeRequest(request) &&
          _hostToken != null && request.headers.value(HttpHeaders.authorizationHeader) == 'Bearer $_hostToken') {
        final epoch = _epoch;
        final token = _hostToken;
        final socket = await WebSocketTransformer.upgrade(request,
            compression: CompressionOptions.compressionOff);
        upgraded = true;
        if (!enabled || epoch != _epoch || _hostToken != token) {
          await socket.close();
          return;
        }
        _attach(socket);
        return;
      }
      response.statusCode = HttpStatus.unauthorized;
    } catch (_) {
      if (!upgraded) response.statusCode = HttpStatus.badRequest;
    } finally {
      if (!upgraded) { try { await response.close(); } catch (_) {} }
    }
  }

  void approve(bool allow) {
    final request = _approval;
    if (request != null && !request.isCompleted) request.complete(allow);
  }

  Future<bool> connect(NearbyDevice device, {PairingCancellation? cancellation}) async {
    if (!canPair || cancellation?.cancelled == true) return false;
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(device.fingerprint) ||
        device.fingerprint == _identity?.fingerprint ||
        !isAllowedAddress(device.address, allowVpn: false) ||
        device.port <= 0 || device.port > 65535) return false;
    _forgetPairing();
    final epoch = _epoch;
    busy = true;
    pendingCode = verificationCode(device.fingerprint);
    status = 'Waiting for approval on ${device.name}';
    _changed();
    final http = newPinnedClient(device.fingerprint);
    _pairClient = http;
    try {
      cancellation?.attach(device, http);
      final request = await http.postUrl(Uri(scheme: 'https', host: device.address,
          port: device.port, path: '/pair', queryParameters: {'name': _name(), 'fp': _identity!.fingerprint, 'request': ?cancellation?.id}));
      request.followRedirects = false;
      final response = await request.close().timeout(const Duration(seconds: 40));
      final token = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 5));
      if (_disposed || epoch != _epoch || !enabled) return false;
      if (response.statusCode == HttpStatus.conflict) {
        status = 'Other device is busy or still connected. Try again when ready.';
        return false;
      }
      if (response.statusCode != HttpStatus.ok || !RegExp(r'^[A-Za-z0-9_-]{32}$').hasMatch(token)) {
        status = 'Pairing was not approved.';
        return false;
      }
      _clientToken = token;
      _target = device;
      peer = device.name;
      _startReconnectWindow();
      final opened = await _openClient(device);
      if (epoch != _epoch || !enabled) return false;
      if (!opened && !autoReconnect) {
        _forgetPairing(message: 'Could not connect. Try Nearby again.');
        _changed();
        return false;
      }
      return opened || reconnecting;
    } catch (_) {
      if (epoch == _epoch) status = 'Connection not approved or device unreachable.';
      return false;
    } finally {
      http.close(force: true);
      if (identical(_pairClient, http)) _pairClient = null;
      if (epoch == _epoch) {
        busy = false;
        pendingCode = null;
        _changed();
      }
    }
  }

  Future<bool> _openClient(NearbyDevice device) async {
    if (_opening || !enabled || _clientToken == null || _disposed) return false;
    _opening = true;
    final epoch = _epoch;
    final token = _clientToken;
    final http = newPinnedClient(device.fingerprint);
    _openingClient = http;
    try {
      final socket = await WebSocket.connect(Uri(scheme: 'wss', host: device.address,
          port: device.port, path: '/sync').toString(),
          headers: {HttpHeaders.authorizationHeader: 'Bearer $token'},
          customClient: http, compression: CompressionOptions.compressionOff)
          .timeout(const Duration(seconds: 6));
      if (_disposed || epoch != _epoch || !enabled || _clientToken != token) {
        await socket.close();
        http.close(force: true);
        return false;
      }
      _client?.close(force: true);
      _client = http;
      _target = device;
      _attach(socket);
      return true;
    } catch (_) {
      http.close(force: true);
      if (epoch == _epoch && enabled) {
        status = 'Connection lost';
        _scheduleRetry();
      }
      return false;
    } finally {
      if (identical(_openingClient, http)) _openingClient = null;
      if (epoch == _epoch) {
        _opening = false;
        _changed();
      }
    }
  }

  @visibleForTesting
  void attachTestSocket(WebSocket socket) {
    assert(enabled && !_disposed);
    _attach(socket);
  }

  void _attach(WebSocket socket) {
    final old = _socket;
    _stopLinkWatch();
    if (old != null && old != socket) {
      screen.reset();
      _syncEpoch++;
      _closeSocket(old);
    }
    _socket = socket;
    // WebSocket ping/pong is automatic, including when sync is paused.
    socket.pingInterval = const Duration(seconds: 3);
    _linkTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      unawaited(_checkLocalLink(socket));
    });
    unawaited(_checkLocalLink(socket));
    status = null;
    if (syncPaused) _sendSyncState();
    try { socket.add(jsonEncode({'kind': 'device-kind', 'type': DeviceKind.local.name, 'screenCapture': screen.canShare})); }
    catch (_) { /* Older peers may not report a device type. */ }
    for (final id in _pendingScreenshotRemovals) {
      _sendScreenshotControl('remove-screenshot', id);
    }
    if (Platform.isAndroid && clipboardSync && !syncPaused) {
      unawaited(_native.invokeMethod<void>('checkClipboard').catchError((Object _) {}));
    }
    if (Platform.isAndroid && screenshots && !syncPaused) {
      unawaited(_native.invokeMethod<void>('refreshScreenshots').catchError((Object _) {}));
    }
    _cancelReconnectWork();
    _socketSubscription = socket.listen((message) {
      if (_socket != socket) return;
      // Tiny control frames bypass the bounded image/data queue. Applying
      // them before the next payload arrives also preserves resume ordering.
      if (message is! String) {
        if (message is List<int>) screen.handleBinary(message);
        return;
      }
      if (message.length <= 64 && _isDisconnect(message)) {
        _endSocket(socket, explicit: true);
        return;
      }
      if (_handleSyncState(message) || _handleDeviceKind(message) || _handleScreenshotControl(message) ||
          screen.handleText(message)) return;
      if (_queued >= 12) return;
      _queued++;
      final syncEpoch = _syncEpoch;
      _incoming = _incoming.then((_) => _receive(message, socket, syncEpoch)).whenComplete(() { _queued--; });
    }, onDone: () => _lost(socket), onError: (Object _) => _lost(socket), cancelOnError: true);
    _changed();
  }

  bool _handleDeviceKind(dynamic message) {
    if (message is! String || message.length > 128) return false;
    try {
      final data = jsonDecode(message);
      if (data is Map && data['kind'] == 'device-kind') {
        if (!_disposed) {
          _peerKind.value = DeviceKind.parse(data['type']);
          _peerCanShare.value = data['screenCapture'] is bool ? data['screenCapture'] as bool :
            _peerKind.value == DeviceKind.phone;
        }
        return true;
      }
    } catch (_) {}
    return false;
  }

  bool _handleSyncState(dynamic message) {
    if (message is! String || message.length > 128) return false;
    try {
      final data = jsonDecode(message);
      if (data is Map && data['kind'] == 'sync-state') {
        final paused = data['paused'];
        if (paused is bool) _setSyncPaused(paused);
        return true;
      }
    } catch (_) {}
    return false;
  }

  void _sendScreenshotControl(String kind, String id) {
    try { _socket?.add(jsonEncode({'kind': kind, 'id': id})); }
    catch (_) { /* A pending removal is retried on the same pairing. */ }
  }

  bool _handleScreenshotControl(dynamic message) {
    if (message is! String || message.length > 128) return false;
    try {
      final data = jsonDecode(message);
      if (data is! Map) return false;
      final kind = data['kind'];
      if (kind != 'remove-screenshot' && kind != 'screenshot-removed') return false;
      final id = data['id'];
      if (!enabled || !validPairRequestId(id is String ? id : null)) return true;
      if (id is! String) return true;
      if (kind == 'screenshot-removed') {
        _pendingScreenshotRemovals.remove(id);
        return true;
      }
      // Control frames bypass the bounded image queue, even while sync is
      // paused. A tombstone prevents an already queued image reappearing.
      final item = _items.where((x) => x.id == id).firstOrNull;
      if (item != null && (item.sent || item.kind != EcosystemKind.screenshot ||
          item.sessionEpoch != _epoch)) return true;
      _removedScreenshots.add(id);
      if (_removedScreenshots.length > 128) _removedScreenshots.remove(_removedScreenshots.first);
      if (item != null) _removeCachedScreenshot(item);
      _sendScreenshotControl('screenshot-removed', id);
      return true;
    } catch (_) { return false; }
  }

  /// Remove a sent image from history, not the source photo or saved copies.
  /// Return whether removal was requested from the original paired peer.
  bool removeSentScreenshot(EcosystemItem item) {
    if (_disposed || !item.sent || item.kind != EcosystemKind.screenshot ||
        !_items.contains(item)) return false;
    final sync = paired && item.sessionEpoch == _epoch;
    _removeCachedScreenshot(item);
    if (sync) {
      _pendingScreenshotRemovals.add(item.id);
      if (_pendingScreenshotRemovals.length > 128) {
        _pendingScreenshotRemovals.remove(_pendingScreenshotRemovals.first);
      }
      _sendScreenshotControl('remove-screenshot', item.id);
    }
    return sync;
  }

  void _removeCachedScreenshot(EcosystemItem item) {
    if (!_items.remove(item)) return;
    final file = item.file;
    if (file != null) {
      unawaited(file.delete().then<void>((_) {}, onError: (Object _) {}));
    }
    _changed();
  }

  static bool _isDisconnect(String message) {
    try {
      final data = jsonDecode(message);
      return data is Map && data['kind'] == 'disconnect';
    } catch (_) { return false; }
  }

  void _lost(WebSocket socket) => _endSocket(socket,
      explicit: socket.closeCode == 1000 && socket.closeReason == 'Disconnected');

  void _endSocket(WebSocket socket, {required bool explicit}) {
    if (_socket != socket || _disposed) return;
    _socket = null; // Invalidate all old callbacks before changing UI.
    _stopLinkWatch();
    _syncEpoch++;
    screen.reset();
    _peerKind.value = DeviceKind.unknown;
    _peerCanShare.value = false;
    _closeSocket(socket, explicit ? 1000 : 1001, explicit ? 'Disconnected' : 'Connection lost');
    _client?.close(force: true);
    _client = null;
    if (explicit || !autoReconnect) {
      _forgetPairing(message: explicit ? 'Device disconnected' : 'Connection lost');
    } else {
      status = 'Connection lost';
      _startReconnectWindow();
      _scheduleRetry();
    }
    _changed();
  }

  void _cancelReconnectWork() {
    _retry?.cancel();
    _retry = null;
    _reconnectExpiry?.cancel();
    _reconnectExpiry = null;
    _retryFinder?.stop();
    _retryFinder = null;
  }

  // The responder may wait for a previously approved peer for a short time,
  // but stale credentials never keep the UI stuck indefinitely.
  void _startReconnectWindow() {
    _reconnectExpiry?.cancel();
    final epoch = _epoch;
    _reconnectExpiry = Timer(const Duration(seconds: 60), () {
      if (epoch != _epoch || connected || !paired) return;
      _forgetPairing(message: 'Connection lost. Pair again using Nearby.');
      _changed();
    });
  }

  void _scheduleRetry() {
    if (_disposed || !enabled || !autoReconnect || _clientToken == null ||
        connected || _retry != null || _retryFinder != null) return;
    final epoch = _epoch;
    _retry = Timer(const Duration(seconds: 8), () async {
      _retry = null;
      final target = _target;
      if (epoch != _epoch || !enabled || !autoReconnect || target == null || connected) return;
      // Avoid discovery while the local network is unavailable.
      try {
        if ((await discoveryAddresses()).isEmpty) {
          if (epoch == _epoch && !connected) _scheduleRetry();
          return;
        }
      } catch (_) {
        if (epoch == _epoch && !connected) _scheduleRetry();
        return;
      }
      if (epoch != _epoch || !enabled || !autoReconnect || connected) return;
      // Discover only the previously approved certificate after an address change.
      NearbyDevice? found;
      final finder = DeviceFinder((devices) {
        for (final device in devices) {
          if (device.fingerprint == target.fingerprint) found = device;
        }
      }, port: nearbyPort);
      _retryFinder = finder;
      await finder.start();
      if (identical(_retryFinder, finder)) _retryFinder = null;
      if (epoch == _epoch && enabled && autoReconnect && !connected && _clientToken != null) {
        await _openClient(found ?? target);
      }
    });
  }

  // Invalidate asynchronous operations before releasing the old credentials.
  // An old HTTP or WebSocket completion cannot change a new pairing's state.
  void _forgetPairing({String? message}) {
    screen.reset();
    _epoch++;
    _removedScreenshots.clear();
    _pendingScreenshotRemovals.clear();
    _setSyncPaused(false);
    approve(false);
    _approval = null;
    _incomingRequestId = null;
    _incomingAddress = null;
    pendingPeer = null;
    pendingCode = null;
    _cancelReconnectWork();
    _pairClient?.close(force: true);
    _pairClient = null;
    _openingClient?.close(force: true);
    _openingClient = null;
    _opening = false;
    busy = false;
    _hostToken = null;
    _clientToken = null;
    _target = null;
    peer = null;
    if (!_disposed) { _peerKind.value = DeviceKind.unknown; _peerCanShare.value = false; }
    status = message;
  }

  Future<void> setAutoReconnect(bool value) async {
    _reconnectPreference = value;
    final settings = _settings;
    if (settings != null) {
      unawaited(settings.update(settings.value.copyWith(ecosystemAutoReconnect: value)));
    }
    if (!value && !connected && paired && !busy) {
      _forgetPairing(message: 'Connection lost');
    } else if (value) {
      _scheduleRetry();
    }
    _changed();
  }

  Future<void> disconnect() async {
    screen.reset();
    final socket = _socket;
    final http = _client;
    // Send the explicit disconnect before cancelling the socket listener.
    try { socket?.add(jsonEncode({'kind': 'disconnect'})); } catch (_) {}
    _socket = null;
    _client = null;
    _stopLinkWatch();
    _syncEpoch++;
    _forgetPairing();
    _changed(); // Update the button immediately, even if the network is gone.
    if (socket != null) {
      try {
        await socket.close(1000, 'Disconnected').timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    http?.close(force: true);
  }

  Future<void> disable() async {
    if (_stopping) return;
    _stopping = true;
    enabled = false;
    _responder?.stop();
    _responder = null;
    await disconnect();
    await _applyScreenshotSync(false);
    await _applyClipboardSync(false);
    await _server?.close(force: true);
    _server = null;
    _stopping = false;
    _changed();
  }

  Future<void> setScreenshotSync(bool value) async {
    _screenshotPreference = value;
    final settings = _settings;
    if (settings != null) {
      unawaited(settings.update(settings.value.copyWith(ecosystemScreenshotSync: value)));
    }
    await _applyScreenshotSync(value);
  }

  Future<void> _applyScreenshotSync(bool value) async {
    if (Platform.isWindows) {
      screenshots = value && enabled;
      _configureWindowsClipboard();
      _changed();
      return;
    }
    if (!Platform.isAndroid || (value && (!enabled || screenshotBusy))) return;
    screenshotBusy = true;
    screenshotStatus = null;
    _changed();
    try {
      if (value) {
        var granted = await _native.invokeMethod<bool>('startScreenshots') ?? false;
        if (!granted) {
          // Newer Android uses Photos, older Android uses Storage.
          // Recheck native permission after either request.
          await Permission.photos.request();
          granted = await _native.invokeMethod<bool>('startScreenshots') ?? false;
          if (!granted) {
            await Permission.storage.request();
            granted = await _native.invokeMethod<bool>('startScreenshots') ?? false;
          }
        }
        screenshots = granted && enabled;
        if (!screenshots) {
          await _native.invokeMethod<void>('stopScreenshots');
          if (enabled) screenshotStatus = 'Allow photo access to sync new screenshots.';
        }
      } else {
        screenshots = false;
        await _native.invokeMethod<void>('stopScreenshots');
      }
    } catch (_) {
      screenshots = false;
      if (enabled) screenshotStatus = 'Could not start screenshot sync. Check permissions.';
    } finally {
      screenshotBusy = false;
      _changed();
    }
  }

  Future<void> setClipboardSync(bool value) async {
    _clipboardPreference = value;
    final settings = _settings;
    if (settings != null) {
      unawaited(settings.update(settings.value.copyWith(ecosystemClipboardSync: value)));
    }
    await _applyClipboardSync(value);
  }

  Future<void> _applyClipboardSync(bool value) async {
    clipboardSync = value && enabled;
    _clipboardTimer?.cancel();
    _clipboardTimer = null;
    _lastClipboard = null;
    try {
      if (Platform.isAndroid) {
        await _native.invokeMethod<void>('clipboardEnabled', clipboardSync);
      } else if (Platform.isWindows) {
        _configureWindowsClipboard();
      }
    } catch (_) {
      clipboardSync = false;
    }
    _changed();
  }

  void _configureWindowsClipboard() {
    _clipboardTimer?.cancel();
    _clipboardTimer = null;
    if (!Platform.isWindows || !enabled || (!clipboardSync && !screenshots)) return;
    _sequence ??= DynamicLibrary.open('user32.dll')
        .lookupFunction<Uint32 Function(), int Function()>('GetClipboardSequenceNumber');
    _clipboardSequence = _sequence!();
    _clipboardTimer = Timer.periodic(const Duration(milliseconds: 750), (_) => unawaited(_pollClipboard()));
  }

  /// Copying an item locally must not send it straight back to its source.
  /// Puts the picture itself on this device's clipboard.
  Future<void> copyImage(EcosystemItem item, {bool Function()? allowed}) =>
      _writeClipboard(() async {
        final file = item.file;
        if (file == null) throw StateError('Not an image');
        if (allowed?.call() == false) return;
        if (Platform.isWindows) {
          await copyImageToWindowsClipboard(file, allowed: allowed);
        } else if (Platform.isAndroid) {
          // Keep the clipboard's URI separate from the ten-item history.
          // Otherwise clearing history or receiving more images breaks paste.
          final root = await getTemporaryDirectory();
          final folder = Directory(p.join(root.path, 'ecosystem-clipboard'));
          await folder.create(recursive: true);
          final target = await file.copy(p.join(folder.path,
            '${randomToken()}${p.extension(file.path)}'));
          try {
            if (allowed?.call() == false) {
              await target.delete();
              return;
            }
            if (await _native.invokeMethod<bool>('copyImage', target.path) != true) {
              throw StateError('Could not copy image');
            }
          } catch (_) {
            try { await target.delete(); } catch (_) {}
            rethrow;
          }
          // Only the most recently published image remains in this cache.
          await for (final old in folder.list()) {
            if (old is File && old.path != target.path) {
              try { await old.delete(); } catch (_) {}
            }
          }
        } else {
          throw UnsupportedError('Image clipboard unavailable');
        }
      });

  // Serialize manual and automatic clipboard writes. Windows polling must
  // not observe our own writes before the sequence number is acknowledged.
  Future<void> _writeClipboard(Future<void> Function() write) {
    final next = _clipboardWrites.then((_) async {
      if (_disposed) return;
      _writingClipboard = true;
      try {
        await write();
      } finally {
        ignoreCurrentClipboard();
        _writingClipboard = false;
      }
    });
    _clipboardWrites = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  void ignoreCurrentClipboard() {
    if (_sequence != null) _clipboardSequence = _sequence!();
  }

  Future<void> _pollClipboard() async {
    if ((!clipboardSync && !screenshots) || _readingClipboard || _writingClipboard || _sequence == null) return;
    final now = _sequence!();
    if (now == _clipboardSequence) return;
    _clipboardSequence = now;
    if (!connected || syncPaused) return;
    final syncEpoch = _syncEpoch;
    _readingClipboard = true;
    try {
      if (clipboardSync) {
        final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
        if (_writingClipboard || _sequence!() != now || !connected || !clipboardSync || syncPaused || syncEpoch != _syncEpoch) return;
        if (text != null && text.isNotEmpty) {
          if (text != _lastClipboard && !isSensitiveClipboard(text)) sendText(text);
          return;
        }
      }
      if (screenshots) {
        final bytes = await readWindowsClipboardImage();
        if (bytes != null && !_writingClipboard && _sequence!() == now && connected && screenshots && !syncPaused && syncEpoch == _syncEpoch) {
          await sendScreenshot('Screenshot_${DateTime.now().millisecondsSinceEpoch}.png', bytes);
        }
      }
    } catch (_) {} finally { _readingClipboard = false; }
  }

  Future<void> copyText(String text, {bool Function()? allowed}) =>
      _writeClipboard(() async {
        if (allowed?.call() == false) return;
        _lastClipboard = text;
        if (Platform.isAndroid) {
          // Mark the value in the native observer BEFORE writing, so a later
          // focus change cannot re-send this received text to its source.
          if (await _native.invokeMethod<bool>('copyText', text) != true) {
            throw StateError('Could not copy text');
          }
        } else {
          await Clipboard.setData(ClipboardData(text: text));
        }
      });

  Future<void> _copyReceivedItem(EcosystemItem item, WebSocket socket) async {
    final syncEpoch = _syncEpoch;
    bool allowed() => !_disposed && enabled && !syncPaused && syncEpoch == _syncEpoch && _socket == socket && copyReceived && _items.contains(item);
    if (!allowed() || item.sent) return;
    try {
      if (item.kind == EcosystemKind.screenshot) {
        await copyImage(item, allowed: allowed);
      } else {
        // Never automatically propagate likely passwords or OTPs, even
        // when an older peer sends one explicitly.
        if (isSensitiveClipboard(item.value)) return;
        await copyText(item.value, allowed: allowed);
      }
    } catch (_) {
      // The history is the fallback if the OS or clipboard denies a write.
      if (allowed()) {
        status = 'Could not copy received item automatically. Copy it from history.';
        _changed();
      }
    }
  }

  Future<void> _takeShare() async {
    try {
      final text = await _native.invokeMethod<String>('takeShare');
      if (_disposed || text == null || text.trim().isEmpty) return;
      // Explicit share is held for confirmation if not connected.
      if (!sendText(text)) { sharedText = text; _changed(); }
    } catch (_) {}
  }

  /// A picture chosen in another app's share sheet. Sent at once or not at all.
  Future<void> _takeSharedImage() async {
    try {
      final data = await _native.invokeMapMethod<String, Object?>('takeSharedImage');
      if (_disposed || data == null) return;
      final bytes = data['bytes'];
      if (bytes is! Uint8List) {
        status = 'That image is too large or could not be read (8 MB limit).';
      } else if (syncPaused) {
        status = 'Resume sync before sharing an image.';
      } else if (!connected) {
        status = 'Connect a device in Ecosystem, then share the image again.';
      } else {
        status = null;
        await sendScreenshot(data['name'] as String? ?? 'image', bytes, automatic: false);
      }
      _changed();
    } catch (_) {}
  }

  Future<void> _nativeEvent(MethodCall call) async {
    if (_disposed) return;
    if (call.method == 'sharedText') { await _takeShare(); return; }
    if (call.method == 'sharedImage') { await _takeSharedImage(); return; }
    if (call.method == 'screenFrame') {
      final bytes = call.arguments;
      if (bytes is Uint8List) screen.onCapturedFrame(bytes);
      return;
    }
    if (call.method == 'screenStopped') { screen.onCaptureStopped(); return; }
    if (syncPaused) return;
    if (call.method == 'screenshotStatus' && screenshots) {
      screenshotStatus = call.arguments as String?;
      _changed();
      return;
    }
    if (call.method == 'clipboard' && clipboardSync && connected && !_writingClipboard) {
      final text = call.arguments;
      if (text is String && text != _lastClipboard && !isSensitiveClipboard(text)) sendText(text);
    }
    if (call.method == 'screenshot' && screenshots && connected) {
      final data = call.arguments;
      if (data is Map && data['bytes'] is Uint8List && data['name'] is String) {
        await sendScreenshot(data['name'] as String, data['bytes'] as Uint8List);
      }
    }
  }

  bool sendText(String text) {
    final socket = _socket;
    if (socket == null || !enabled || syncPaused || text.trim().isEmpty || text.length > 16000) return false;
    final kind = isEcosystemLink(text) ? EcosystemKind.link : EcosystemKind.text;
    final id = randomToken();
    _lastClipboard = text;
    try {
      socket.add(jsonEncode({'kind': kind.name, 'id': id, 'text': text}));
    } catch (_) { return false; }
    _add(EcosystemItem(id, kind, text, _name(), DateTime.now(), sent: true));
    if (sharedText == text) sharedText = null;
    _changed();
    return true;
  }

  Future<void> sendScreenshot(String name, Uint8List bytes, {bool automatic = true}) async {
    final socket = _socket;
    if (!enabled || syncPaused || socket == null || bytes.isEmpty || bytes.length > _maxImage) return;
    final syncEpoch = _syncEpoch;
    if (_imageExtension(bytes) == null) {
      screenshotStatus = 'Unsupported screenshot image format.';
      _changed();
      return;
    }
    final id = randomToken();
    final message = await Isolate.run(() => jsonEncode({'kind': 'screenshot', 'id': id,
      'name': name, 'data': base64Encode(bytes)}));
    if (!enabled || syncPaused || syncEpoch != _syncEpoch || _socket != socket || (automatic && !screenshots)) return;
    try { socket.add(message); } catch (_) { return; }
    await _storeImage(id, name, bytes, _name(), sent: true, syncEpoch: syncEpoch);
  }

  static String? _imageExtension(Uint8List bytes) {
    if (bytes.length >= 8 && listEquals(bytes.sublist(0, 8), [137,80,78,71,13,10,26,10])) return '.png';
    if (bytes.length >= 3 && bytes[0] == 255 && bytes[1] == 216 && bytes[2] == 255) return '.jpg';
    if (bytes.length >= 12 && listEquals(bytes.sublist(0, 4), [82,73,70,70]) &&
        listEquals(bytes.sublist(8, 12), [87,69,66,80])) return '.webp';
    return null;
  }

  Future<void> _receive(dynamic message, WebSocket socket, int syncEpoch) async {
    if (_socket != socket || !enabled || message is! String || message.length > 12 * 1024 * 1024) return;
    try {
      final data = await Isolate.run(() => jsonDecode(message));
      if (_socket != socket || !enabled || data is! Map) return;
      final kind = data['kind'];
      if (kind == 'disconnect') {
        _endSocket(socket, explicit: true);
        return;
      }
      if (kind == 'sync-state' || kind == 'remove-screenshot' || kind == 'screenshot-removed') return;
      if (syncPaused || syncEpoch != _syncEpoch) return;
      final id = data['id'];
      if (id is! String || !RegExp(r'^[A-Za-z0-9_-]{32}$').hasMatch(id) || _items.any((x) => x.id == id)) return;
      final source = peer ?? 'Connected device';
      if (kind == 'text' || kind == 'link') {
        final text = data['text'];
        if (text is! String || text.trim().isEmpty || text.length > 16000) return;
        final item = EcosystemItem(id, isEcosystemLink(text) ? EcosystemKind.link : EcosystemKind.text, text, source, DateTime.now());
        _add(item);
        await _copyReceivedItem(item, socket);
      } else if (kind == 'screenshot') {
        if (_removedScreenshots.contains(id)) return;
        final encoded = data['data'];
        final name = data['name'];
        if (encoded is! String || name is! String || encoded.length > (_maxImage * 4 ~/ 3 + 4)) return;
        final bytes = await Isolate.run(() => base64Decode(encoded));
        if (_socket != socket || !enabled || syncPaused || syncEpoch != _syncEpoch || bytes.length > _maxImage || _imageExtension(bytes) == null) return;
        final item = await _storeImage(id, name, bytes, source, syncEpoch: syncEpoch);
        if (item != null) await _copyReceivedItem(item, socket);
      }
    } catch (_) {}
  }

  Directory? _cache;
  Future<EcosystemItem?> _storeImage(String id, String name, Uint8List bytes, String source, {bool sent = false, int? syncEpoch}) async {
    final extension = _imageExtension(bytes);
    if (extension == null || _disposed || (!sent && _removedScreenshots.contains(id))) return null;
    final epoch = _epoch;
    final root = await getTemporaryDirectory();
    final folder = _cache ??= Directory(p.join(root.path, 'ecosystem-${randomToken()}'));
    await folder.create(recursive: true);
    final safe = p.basename(name.replaceAll('\\', '/')).replaceAll(RegExp(r'[^a-zA-Z0-9_. -]'), '_');
    final label = safe.isEmpty || safe.length > 150 ? 'Screenshot$extension' : '${p.basenameWithoutExtension(safe)}$extension';
    final file = File(p.join(folder.path, '$id$extension'));
    await file.writeAsBytes(bytes, flush: true);
    if (_disposed || epoch != _epoch || syncPaused || (syncEpoch != null && syncEpoch != _syncEpoch) || (!sent && _removedScreenshots.contains(id))) { await file.delete(); return null; }
    final item = EcosystemItem(id, EcosystemKind.screenshot, label, source, DateTime.now(), file: file, size: bytes.length, sent: sent, sessionEpoch: epoch);
    _add(item);
    return item;
  }

  void _add(EcosystemItem item) {
    if (_disposed || _items.any((x) => x.id == item.id)) return;
    _items.insert(0, item);
    // Bounded session history: 10 images and 50 text/link entries.
    final same = _items.where((x) => (x.kind == EcosystemKind.screenshot) == (item.kind == EcosystemKind.screenshot)).toList();
    final limit = item.kind == EcosystemKind.screenshot ? 10 : 50;
    for (final old in same.skip(limit)) {
      _items.remove(old);
      if (old.file != null) unawaited(old.file!.delete().then<void>((_) {}, onError: (Object _) {}));
    }
    _changed();
  }

  Future<void> clear() async {
    final old = List<EcosystemItem>.of(_items);
    _items.clear();
    sharedText = null;
    _changed();
    for (final item in old) { try { await item.file?.delete(); } catch (_) {} }
  }

  /// Open a cached screenshot without saving a second copy to Downloads.
  Future<bool> openImage(EcosystemItem item) async {
    final file = item.file;
    if (item.kind != EcosystemKind.screenshot || file == null || !await file.exists()) return false;
    if (!const ['.png', '.jpg', '.webp'].contains(p.extension(file.path).toLowerCase())) return false;
    if (Platform.isAndroid) {
      return await _native.invokeMethod<bool>('openImage', file.path) ?? false;
    }
    if (Platform.isWindows) return await openDownload(file.path) == null;
    return false;
  }

  Future<File> save(EcosystemItem item) async {
    if (item.file == null) throw StateError('Not an image');
    if (!await ensureStorageAccess()) throw StateError('Storage permission required');
    final dir = await downloadDirectory();
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, item.value));
    final target = await file.exists() ? File(p.join(dir.path, '${p.basenameWithoutExtension(item.value)}_${DateTime.now().millisecondsSinceEpoch}${p.extension(item.value)}')) : file;
    return item.file!.copy(target.path);
  }

  Future<bool> openLink(String text) async {
    if (!isEcosystemLink(text)) return false;
    if (Platform.isAndroid) return await _native.invokeMethod<bool>('openLink', text.trim()) ?? false;
    if (Platform.isWindows) {
      // Direct executable invocation, never interpolate a URL into a shell.
      await Process.start('rundll32.exe', ['url.dll,FileProtocolHandler', text.trim()], mode: ProcessStartMode.detached);
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    _disposed = true;
    _stopLinkWatch();
    screen.dispose();
    _syncPaused.dispose();
    _peerKind.dispose();
    _peerCanShare.dispose();
    _settings?.removeListener(_changed);
    _retry?.cancel();
    _clipboardTimer?.cancel();
    if (Platform.isAndroid) _native.setMethodCallHandler(null);
    unawaited(disable());
    unawaited(clear().whenComplete(() async { try { await _cache?.delete(recursive: true); } catch (_) {} }));
    super.dispose();
  }
}
