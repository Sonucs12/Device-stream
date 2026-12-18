import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../core/capture_profile.dart';
import '../core/frame_playout.dart';

enum ScreenShareState {
  idle,

  /// A request or offer was sent, or accepted, and the other side must answer.
  waiting,

  /// Android is showing its own capture prompt.
  starting,

  /// This device is the source.
  sharing,

  /// This device shows the other device's screen.
  viewing,
}

enum ScreenPromptKind {
  /// The other device wants to show its screen here.
  offer,

  /// The other device asks to see this device's screen.
  request,
}

typedef ScreenPrompt = ({ScreenPromptKind kind, String peer});

/// Screen sharing over the already paired and verified Ecosystem connection.
/// Nothing is shown or captured without an explicit answer on the device whose
/// screen is shared, plus Android's own capture prompt. Each part of the UI
/// listens to one of the notifiers below, so a frame never rebuilds a page.
class ScreenShareController {
  ScreenShareController({
    required this.canShare,
    required bool Function() connected,
    required String Function() peerName,
    required void Function(String) sendText,
    required void Function(Uint8List) sendBinary,
    required Future<bool> Function() startCapture,
    required Future<void> Function() stopCapture,
    this.stopTimeout = const Duration(seconds: 5),
    void Function(int level)? tune,
  })  : _connected = connected,
        _peerName = peerName,
        _sendText = sendText,
        _sendBinary = sendBinary,
        _startCapture = startCapture,
        _stopCapture = stopCapture,
        _tune = tune {
    _playout = FramePlayout(onFrame: (bytes) {
      if (!_disposed) frame.value = bytes;
    });
  }

  /// Android and Windows can capture; any paired device can view.
  final bool canShare;

  final void Function(int level)? _tune;
  late final FramePlayout _playout;

  /// A native stop that never returns must not block sharing forever.
  final Duration stopTimeout;
  final bool Function() _connected;
  final String Function() _peerName;
  final void Function(String) _sendText;
  final void Function(Uint8List) _sendBinary;
  final Future<bool> Function() _startCapture;
  final Future<void> Function() _stopCapture;

  static const maxFrame = 2 * 1024 * 1024;
  static const _answerWindow = Duration(seconds: 60);
  static const _maxOutstanding = 4;
  // 'D', 'S', then the frame time on the sender as a 32-bit millisecond count.
  static const _headerLength = 6;

  final state = ValueNotifier(ScreenShareState.idle);
  final quality = ValueNotifier(ScreenQuality.high);
  ScreenQuality _preferredQuality = ScreenQuality.high;
  bool _explicitQuality = false;
  bool _peerQualitySupported = false;

  /// A selection is local before sharing, and a live request when viewing.
  /// The source applies it without reopening its capture permission.
  void setQuality(ScreenQuality value) {
    if (_disposed) return;
    _preferredQuality = value;
    _explicitQuality = true;
    if (state.value == ScreenShareState.viewing) {
      if (!_peerQualitySupported) {
        notice.value = 'Update the sharing device to change stream quality.';
        return;
      }
      // Always send the latest choice, even if an earlier request is still in flight.
      _send('screen-quality', {'quality': value.name});
    } else if (state.value == ScreenShareState.sharing) {
      _applyQuality(value);
      _send('screen-quality-state', {'quality': quality.value.name});
    } else {
      quality.value = value;
    }
  }

  void _applyQuality(ScreenQuality value) {
    if (quality.value == value) return;
    quality.value = value;
    _rtt = null;
    _setLevel(CaptureProfile.start, _sendClock.elapsedMilliseconds);
  }

  static ScreenQuality? _parseQuality(Object? raw) => switch (raw) {
    'high' => ScreenQuality.high,
    'low' => ScreenQuality.low,
    _ => null,
  };
  final frame = ValueNotifier<Uint8List?>(null);
  final prompt = ValueNotifier<ScreenPrompt?>(null);

  /// The last thing worth telling the user, such as "Declined".
  final notice = ValueNotifier<String?>(null);

  bool _expectView = false;
  bool _offered = false;
  int _outstanding = 0;
  DateTime _lastAck = DateTime.now();
  Timer? _answerTimer;
  int _session = 0;
  bool _disposed = false;
  final _sendClock = Stopwatch();
  final _sentAt = Queue<int>();
  double? _rtt;
  int _level = CaptureProfile.start;
  int _goodAcks = 0;
  int _lastTuned = -100000;
  bool _captureStarting = false;
  Future<void>? _captureStopping;
  bool get _captureBusy => _captureStarting || _captureStopping != null;

  Future<void> _releaseCapture() {
    final existing = _captureStopping;
    if (existing != null) return existing;
    late final Future<void> work;
    work = Future<void>.sync(_stopCapture)
        .timeout(stopTimeout, onTimeout: () {})
        .catchError((Object _) {})
        .whenComplete(() {
      if (identical(_captureStopping, work)) _captureStopping = null;
    });
    _captureStopping = work;
    return work;
  }

  bool get active => state.value != ScreenShareState.idle;
  bool get viewingRemote => _expectView || state.value == ScreenShareState.viewing;
  bool get canSendFrame => !_disposed && state.value == ScreenShareState.sharing && _connected() &&
    (_outstanding < _maxOutstanding || DateTime.now().difference(_lastAck) >= const Duration(seconds: 3));
  String get peer => _peerName();

  void _set(ScreenShareState next) {
    if (!_disposed && state.value != next) state.value = next;
  }

  void _send(String kind, [Map<String, dynamic> fields = const {}]) {
    try { _sendText(jsonEncode({'kind': kind, ...fields})); } catch (_) {}
  }

  void _waitForAnswer() {
    _answerTimer?.cancel();
    final session = _session;
    _answerTimer = Timer(_answerWindow, () {
      if (session != _session || state.value != ScreenShareState.waiting) return;
      _send('screen-stop');
      _finish('No answer from the other device.');
    });
  }

  /// This device offers its screen; the other device must allow it first.
  void offer() {
    if (_disposed || !canShare || !_connected() || active || prompt.value != null) return;
    if (_captureBusy) { notice.value = 'Previous screen capture is stopping.'; return; }
    _session++;
    _offered = true;
    _expectView = false;
    notice.value = null;
    _set(ScreenShareState.waiting);
    _send('screen-offer');
    _waitForAnswer();
  }

  /// Ask the other device to show its screen here. It must allow it.
  void requestView() {
    if (_disposed || !_connected() || active || prompt.value != null) return;
    // Viewing does not open a capture resource. The old capture's frames
    // are already rejected by state, so native teardown can finish in parallel.
    // Still wait for an outstanding local OS permission prompt to settle.
    if (_captureStarting) { notice.value = 'Screen capture is still starting.'; return; }
    _session++;
    _offered = false;
    _expectView = true;
    notice.value = null;
    _set(ScreenShareState.waiting);
    _send('screen-request');
    _waitForAnswer();
  }

  /// The user's answer to [prompt].
  Future<void> answer(bool allow) async {
    if (_disposed) return;
    final current = prompt.value;
    if (current == null) return;
    prompt.value = null;
    if (!_connected() || state.value != ScreenShareState.idle) return;
    final busy = _captureStarting ||
        (current.kind == ScreenPromptKind.request && _captureStopping != null);
    if (!allow || busy) {
      if (allow && busy) notice.value = 'Previous screen capture is still stopping. Try again.';
      _send('screen-decline');
      return;
    }
    if (current.kind == ScreenPromptKind.offer) {
      _session++;
      _offered = false;
      _expectView = true;
      _set(ScreenShareState.waiting);
      _send('screen-accept');
      _waitForAnswer();
    } else {
      await _begin();
    }
  }

  Future<void> _begin() async {
    final session = ++_session;
    _answerTimer?.cancel();
    _captureStarting = true;
    _set(ScreenShareState.starting);
    var granted = false;
    try { granted = await _startCapture(); } catch (_) {}
    if (session != _session || _disposed) {
      // Wait for late OS consent to settle before allowing another capture.
      if (granted) await _releaseCapture();
      _captureStarting = false;
      return;
    }
    _captureStarting = false;
    if (!granted || !_connected()) {
      if (granted) unawaited(_releaseCapture());
      _send('screen-decline');
      _finish('Screen sharing was not started.');
      return;
    }
    _outstanding = 0;
    _lastAck = DateTime.now();
    _sendClock..reset()..start();
    _sentAt.clear();
    _rtt = null;
    _goodAcks = 0;
    quality.value = _preferredQuality;
    _level = CaptureProfile.start;
    _lastTuned = -100000;
    _tune?.call(CaptureProfile.index(quality.value, _level));
    _set(ScreenShareState.sharing);
    _send('screen-start', {'quality': quality.value.name});
  }

  /// A frame from Android's capture. Dropped when the viewer is behind.
  void onCapturedFrame(Uint8List bytes) {
    if (!canSendFrame || bytes.length < 4 || bytes.length > maxFrame ||
        bytes[0] != 0xFF || bytes[1] != 0xD8 || bytes[2] != 0xFF) return;
    if (_outstanding >= _maxOutstanding) {
      if (DateTime.now().difference(_lastAck) < const Duration(seconds: 3)) return;
      _outstanding = 0;
      _sentAt.clear();
    }
    final stamped = Uint8List(_headerLength + bytes.length);
    stamped[0] = 0x44;
    stamped[1] = 0x53;
    ByteData.sublistView(stamped).setUint32(2, _sendClock.elapsedMilliseconds & 0xFFFFFFFF, Endian.little);
    stamped.setRange(_headerLength, stamped.length, bytes);
    _outstanding++;
    try {
      _sendBinary(stamped);
      _sentAt.add(_sendClock.elapsedMilliseconds);
    } catch (_) { _outstanding--; }
  }

  /// The viewer confirmed a frame: measure how long it took and adjust effort.
  void _onAck() {
    if (_outstanding > 0) _outstanding--;
    _lastAck = DateTime.now();
    if (_sentAt.isEmpty) return;
    final now = _sendClock.elapsedMilliseconds;
    final sample = (now - _sentAt.removeFirst()).toDouble();
    final rtt = _rtt = _rtt == null ? sample : _rtt! * 0.7 + sample * 0.3;
    if (_tune == null || now - _lastTuned < 1500) return;
    if (rtt > 220 && _level < CaptureProfile.tiers - 1) {
      _setLevel(_level + 1, now);
    } else if (rtt < 80) {
      if (++_goodAcks >= 25 && _level > 0) _setLevel(_level - 1, now);
    } else {
      _goodAcks = 0;
    }
  }

  void _setLevel(int level, int now) {
    _level = level;
    _goodAcks = 0;
    _lastTuned = now;
    _tune?.call(CaptureProfile.index(quality.value, level));
  }

  /// The capture ended on this phone, for example from its notification.
  void onCaptureStopped() {
    if (_disposed || (state.value != ScreenShareState.sharing && state.value != ScreenShareState.starting)) return;
    _send('screen-stop');
    _finish('Screen sharing stopped.');
  }

  /// The viewer shows the latest frame and is ready for another.
  void ack() {
    if (!_disposed && state.value == ScreenShareState.viewing) _send('screen-ack');
  }

  /// Stops sharing or viewing from this device.
  Future<void> stop() async {
    if (_disposed || !active) return;
    final wasSharing = state.value == ScreenShareState.sharing ||
        state.value == ScreenShareState.starting;
    _send('screen-stop');
    _finish(null);
    if (wasSharing) await _releaseCapture();
  }

  /// Control messages from the other device. Returns true if it was one of ours.
  bool handleText(String message) {
    if (_disposed || message.length > 128 || !message.startsWith('{"kind":"screen-')) return false;
    Object? data;
    try { data = jsonDecode(message); } catch (_) { return false; }
    if (data is! Map) return false;
    switch (data['kind']) {
      case 'screen-offer':
        if (_connected()) { _incoming(ScreenPromptKind.offer); } else { _send('screen-decline'); }
      case 'screen-request':
        if (!canShare || !_connected()) {
          _send('screen-decline');
        } else {
          _incoming(ScreenPromptKind.request);
        }
      case 'screen-accept':
        if (state.value == ScreenShareState.waiting && _offered) {
          _offered = false;
          unawaited(_begin());
        }
      case 'screen-start':
        if (_connected() && state.value == ScreenShareState.waiting && _expectView) {
          _answerTimer?.cancel();
          frame.value = null;
          final mode = _parseQuality(data['quality']);
          _peerQualitySupported = mode != null;
          if (mode != null) quality.value = mode;
          _set(ScreenShareState.viewing);
          if (_peerQualitySupported && _explicitQuality && mode != _preferredQuality) {
            _send('screen-quality', {'quality': _preferredQuality.name});
          }
        }
      case 'screen-quality':
        final mode = _parseQuality(data['quality']);
        if (_connected() && state.value == ScreenShareState.sharing && mode != null) {
          _applyQuality(mode);
          _send('screen-quality-state', {'quality': quality.value.name});
        }
      case 'screen-quality-state':
        final confirmed = _parseQuality(data['quality']);
        if (_connected() && state.value == ScreenShareState.viewing && confirmed != null) {
          _peerQualitySupported = true;
          quality.value = confirmed;
        }
      case 'screen-decline':
        if (state.value == ScreenShareState.waiting) _finish('The other device declined.');
      case 'screen-ack':
        if (state.value == ScreenShareState.sharing) _onAck();
      case 'screen-stop':
        final wasSharing = state.value == ScreenShareState.sharing ||
            state.value == ScreenShareState.starting;
        final wasViewing = state.value == ScreenShareState.viewing;
        if (prompt.value != null) prompt.value = null;
        if (active) _finish(wasViewing ? 'Screen sharing ended.' : null);
        if (wasSharing) unawaited(_releaseCapture());
    }
    return true;
  }

  void _incoming(ScreenPromptKind kind) {
    // One request at a time; anything else is refused without showing UI.
    if (_captureStarting || (kind == ScreenPromptKind.request && _captureStopping != null) ||
        state.value != ScreenShareState.idle || prompt.value != null) {
      _send('screen-decline');
      return;
    }
    prompt.value = (kind: kind, peer: _peerName());
    final session = _session;
    _answerTimer?.cancel();
    _answerTimer = Timer(_answerWindow, () {
      if (session != _session || prompt.value == null) return;
      prompt.value = null;
      _send('screen-decline');
    });
  }

  /// A JPEG frame from the paired source; ignored unless we agreed to view.
  void handleBinary(List<int> data) {
    if (_disposed || !_connected() || state.value != ScreenShareState.viewing) return;
    if (data.length < 4 || data.length > maxFrame + _headerLength) return;
    var offset = 0;
    int? sourceMs;
    if (data.length > _headerLength + 3 && data[0] == 0x44 && data[1] == 0x53) {
      sourceMs = data[2] | data[3] << 8 | data[4] << 16 | data[5] << 24;
      offset = _headerLength;
    }
    if (data.length - offset > maxFrame) return;
    if (data[offset] != 0xFF || data[offset + 1] != 0xD8 || data[offset + 2] != 0xFF) return;
    final jpeg = data is Uint8List
        ? Uint8List.sublistView(data, offset)
        : Uint8List.fromList(data.sublist(offset));
    // Confirm on arrival so the sender keeps a few frames in flight; the
    // latest-frame pacing prevents bursts from creating a playback backlog.
    ack();
    _playout.add(jpeg, sourceMs);
  }

  void _finish(String? message) {
    _session++;
    _answerTimer?.cancel();
    _answerTimer = null;
    _offered = false;
    _expectView = false;
    _outstanding = 0;
    _sentAt.clear();
    _playout.clear();
    if (_disposed) return;
    _peerQualitySupported = false;
    quality.value = _preferredQuality;
    notice.value = message;
    frame.value = null;
    prompt.value = null;
    _set(ScreenShareState.idle);
  }

  /// The connection ended or sync was paused: stop everything quietly.
  void reset() {
    if (_disposed || (!active && prompt.value == null)) return;
    final wasSharing = state.value == ScreenShareState.sharing ||
        state.value == ScreenShareState.starting;
    _finish(state.value == ScreenShareState.viewing ? 'Screen sharing ended.' : null);
    if (wasSharing) unawaited(_releaseCapture());
  }

  void dispose() {
    if (_disposed) return;
    final wasSharing = state.value == ScreenShareState.sharing || state.value == ScreenShareState.starting;
    _disposed = true;
    _answerTimer?.cancel();
    if (wasSharing) unawaited(_releaseCapture());
    _playout.dispose();
    state.dispose();
    frame.dispose();
    quality.dispose();
    prompt.dispose();
    notice.dispose();
  }
}
