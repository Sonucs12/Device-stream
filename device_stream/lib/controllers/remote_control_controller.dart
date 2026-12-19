import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

enum ControlAction { down, move, up, cancel }

enum RemoteControlState {
  off,

  /// This device asked to control the other one and waits for its answer.
  requesting,

  /// This device sends touches and clicks.
  controlling,

  /// The other device may touch and click here until it is stopped.
  controlled,
}

/// Remote control for an active screen share. The shown device must allow
/// every session, and either side can end it at any time.
class RemoteControlController {
  RemoteControlController({
    required this.canBeControlled,
    required bool Function() connected,
    required bool Function() viewing,
    required bool Function() sharing,
    required Listenable screenState,
    required String Function() peerName,
    required void Function(String) sendText,
    /// Null when this device can be controlled, otherwise what the user must do.
    required Future<String?> Function() prepare,
    required void Function(ControlAction action, double x, double y) inject,
    required void Function() release,
  })  : _connected = connected,
        _viewing = viewing,
        _sharing = sharing,
        _screenState = screenState,
        _peerName = peerName,
        _sendText = sendText,
        _prepare = prepare,
        _inject = inject,
        _release = release {
    _screenState.addListener(_screenChanged);
  }

  /// Android with the accessibility service, or Windows.
  final bool canBeControlled;
  final bool Function() _connected;
  final bool Function() _viewing;
  final bool Function() _sharing;
  final Listenable _screenState;
  final String Function() _peerName;
  final void Function(String) _sendText;
  final Future<String?> Function() _prepare;
  final void Function(ControlAction, double, double) _inject;
  final void Function() _release;

  static const _answerWindow = Duration(seconds: 60);
  static const _moveGap = Duration(milliseconds: 25);

  final state = ValueNotifier(RemoteControlState.off);

  /// Name of the device asking to control this one.
  final prompt = ValueNotifier<String?>(null);
  final notice = ValueNotifier<String?>(null);

  Timer? _timer;
  bool _disposed = false;
  int _session = 0;
  final _clock = Stopwatch()..start();
  int _lastMove = -1000;

  bool get controlling => state.value == RemoteControlState.controlling;
  bool get controlled => state.value == RemoteControlState.controlled;

  void _set(RemoteControlState next) {
    if (!_disposed && state.value != next) state.value = next;
  }

  void _send(String kind, [Map<String, dynamic> fields = const {}]) {
    try { _sendText(jsonEncode({'kind': kind, ...fields})); } catch (_) {}
  }

  void _screenChanged() {
    final current = state.value;
    if ((current == RemoteControlState.controlled && !_sharing()) ||
        ((current == RemoteControlState.controlling || current == RemoteControlState.requesting) && !_viewing())) {
      _end(null);
    }
  }

  /// Ask to control the device whose screen is shown here.
  void request() {
    if (_disposed || state.value != RemoteControlState.off || !_connected() || !_viewing()) return;
    final session = ++_session;
    notice.value = null;
    _set(RemoteControlState.requesting);
    _send('control-request');
    _timer?.cancel();
    _timer = Timer(_answerWindow, () {
      if (session != _session || state.value != RemoteControlState.requesting) return;
      _send('control-stop');
      _end('No answer from the other device.');
    });
  }

  /// The user's answer to [prompt].
  Future<void> answer(bool allow) async {
    if (_disposed || prompt.value == null) return;
    prompt.value = null;
    _timer?.cancel();
    if (!_connected() || !_sharing() || state.value != RemoteControlState.off) {
      _send('control-decline');
      return;
    }
    if (!allow) {
      _send('control-decline');
      return;
    }
    final session = ++_session;
    String? problem = 'Control could not be started.';
    try { problem = await _prepare(); } catch (_) {}
    if (_disposed || session != _session) return;
    if (problem != null || !_connected() || !_sharing()) {
      if (problem != null) notice.value = problem;
      _send('control-decline');
      return;
    }
    _set(RemoteControlState.controlled);
    _send('control-accept');
  }

  /// A touch or click on the shown screen, as a position from 0 to 1.
  void send(ControlAction action, double x, double y) {
    if (_disposed || !controlling || !_connected() || !x.isFinite || !y.isFinite) return;
    if (action == ControlAction.move) {
      final now = _clock.elapsedMilliseconds;
      if (now - _lastMove < _moveGap.inMilliseconds) return;
      _lastMove = now;
    }
    String round(double v) => v.clamp(0.0, 1.0).toStringAsFixed(4);
    _send('control-input', {'a': action.name[0], 'x': double.parse(round(x)), 'y': double.parse(round(y))});
  }

  /// Ends control from either side.
  void stop() {
    if (_disposed || (state.value == RemoteControlState.off && prompt.value == null)) return;
    _send('control-stop');
    _end(null);
  }

  bool handleText(String message) {
    if (_disposed || message.length > 128 || !message.startsWith('{"kind":"control-')) return false;
    Object? data;
    try { data = jsonDecode(message); } catch (_) { return false; }
    if (data is! Map) return false;
    switch (data['kind']) {
      case 'control-request':
        if (!canBeControlled || !_connected() || !_sharing() ||
            state.value != RemoteControlState.off || prompt.value != null) {
          _send('control-decline');
          break;
        }
        prompt.value = _peerName();
        final session = ++_session;
        _timer?.cancel();
        _timer = Timer(_answerWindow, () {
          if (session != _session || prompt.value == null) return;
          prompt.value = null;
          _send('control-decline');
        });
      case 'control-accept':
        if (state.value == RemoteControlState.requesting && _viewing()) {
          _timer?.cancel();
          _set(RemoteControlState.controlling);
        }
      case 'control-decline':
        if (state.value == RemoteControlState.requesting) _end('The other device declined control.');
      case 'control-input':
        if (state.value != RemoteControlState.controlled) break;
        final a = switch (data['a']) {
          'd' => ControlAction.down,
          'm' => ControlAction.move,
          'u' => ControlAction.up,
          'c' => ControlAction.cancel,
          _ => null,
        };
        final x = data['x'], y = data['y'];
        if (a == null || x is! num || y is! num || !x.isFinite || !y.isFinite) break;
        _inject(a, x.toDouble().clamp(0.0, 1.0).toDouble(), y.toDouble().clamp(0.0, 1.0).toDouble());
      case 'control-stop':
        if (state.value != RemoteControlState.off || prompt.value != null) {
          _end(state.value == RemoteControlState.controlling ? 'Control ended.' : null);
        }
    }
    return true;
  }

  void _end(String? message) {
    final wasControlled = state.value == RemoteControlState.controlled;
    _session++;
    _timer?.cancel();
    _timer = null;
    if (wasControlled) { try { _release(); } catch (_) {} }
    if (_disposed) return;
    prompt.value = null;
    notice.value = message;
    _set(RemoteControlState.off);
  }

  /// The connection ended: stop quietly.
  void reset() {
    if (_disposed || (state.value == RemoteControlState.off && prompt.value == null)) return;
    _end(null);
  }

  void dispose() {
    if (_disposed) return;
    final wasControlled = state.value == RemoteControlState.controlled;
    _disposed = true;
    _timer?.cancel();
    _screenState.removeListener(_screenChanged);
    if (wasControlled) { try { _release(); } catch (_) {} }
    state.dispose();
    prompt.dispose();
    notice.dispose();
  }
}
