import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

enum ControlAction { down, move, up, cancel }

/// Keys the other device may press. Anything else is ignored.
const controlKeys = {
  'backspace', 'delete', 'enter', 'tab', 'escape', 'left', 'right', 'up', 'down',
  'pageup', 'pagedown', 'line-start', 'line-end',
  // Phone buttons; a PC maps them to the nearest shortcut.
  'nav-back', 'nav-home', 'nav-recents',
  // Laptop gestures from the phone trackpad.
  'task-view', 'show-desktop', 'alt-tab', 'alt-shift-tab',
};

/// What this device does when the other one controls it.
abstract interface class RemoteInput {
  /// Null when ready, otherwise what the user must do first.
  Future<String?> prepare();
  void pointer(ControlAction action, double x, double y);
  void key(String name);
  void text(String text);

  /// Mouse-wheel style scrolling at a position; positive [notches] scrolls down.
  void scroll(double x, double y, double notches);

  /// Whether a phone can use this device through the trackpad page.
  bool get supportsTrackpad;

  /// Move the pointer by an amount, like a trackpad.
  void relative(double dx, double dy);

  /// [button] is 'l' or 'r'; [action] is 'd' (press), 'u' (release) or 'c' (click).
  void button(String button, String action);

  /// Pinch zoom; positive zooms in.
  void zoom(double notches);

  /// Drop anything half done, such as a pressed mouse button.
  void release();
}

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
    required RemoteInput? input,
    required bool Function() connected,
    required bool Function() viewing,
    required bool Function() sharing,
    required Listenable screenState,
    required String Function() peerName,
    required void Function(String) sendText,
  })  : _input = input,
        _connected = connected,
        _viewing = viewing,
        _sharing = sharing,
        _screenState = screenState,
        _peerName = peerName,
        _sendText = sendText {
    _screenState.addListener(_screenChanged);
  }

  /// Android with the accessibility service, or Windows.
  final RemoteInput? _input;
  bool get canBeControlled => _input != null;
  final bool Function() _connected;
  final bool Function() _viewing;
  final bool Function() _sharing;
  final Listenable _screenState;
  final String Function() _peerName;
  final void Function(String) _sendText;

  static const _answerWindow = Duration(seconds: 60);
  static const _moveGap = Duration(milliseconds: 25);

  final state = ValueNotifier(RemoteControlState.off);

  /// Name of the device asking to control this one.
  final prompt = ValueNotifier<String?>(null);
  final notice = ValueNotifier<String?>(null);

  Timer? _timer;
  bool _disposed = false;

  /// The session uses the phone as a trackpad and needs no shared screen.
  bool _pad = false;
  bool _askedPad = false;
  bool get pad => _pad;
  bool get promptIsPad => _askedPad;
  int _session = 0;
  final _clock = Stopwatch()..start();
  int _lastMove = -1000;
  int _lastScroll = -1000;
  static const _chunk = 100;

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
    if (_pad) return;
    if ((current == RemoteControlState.controlled && !_sharing()) ||
        ((current == RemoteControlState.controlling || current == RemoteControlState.requesting) && !_viewing())) {
      _end(null);
    }
  }

  /// Ask to control the device whose screen is shown here.
  void request({bool pad = false}) {
    if (_disposed || state.value != RemoteControlState.off || !_connected() || (!pad && !_viewing())) return;
    final session = ++_session;
    notice.value = null;
    _pad = pad;
    _set(RemoteControlState.requesting);
    _send('control-request', {'m': pad ? 'pad' : 'view'});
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
    if (!_connected() || (!_askedPad && !_sharing()) || state.value != RemoteControlState.off) {
      _send('control-decline');
      return;
    }
    if (!allow) {
      _send('control-decline');
      return;
    }
    final session = ++_session;
    final input = _input;
    String? problem = 'Control could not be started.';
    if (input != null) { try { problem = await input.prepare(); } catch (_) {} }
    if (_disposed || session != _session) return;
    if (problem != null || !_connected() || (!_askedPad && !_sharing())) {
      if (problem != null) notice.value = problem;
      _send('control-decline');
      return;
    }
    _pad = _askedPad;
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

  /// Press a key from [controlKeys] on the controlled device.
  void sendKey(String name) {
    if (_disposed || !controlling || !_connected() || !controlKeys.contains(name)) return;
    _send('control-key', {'k': name});
  }

  /// Type text on the controlled device.
  void sendText(String text) {
    if (_disposed || !controlling || !_connected()) return;
    for (var i = 0; i < text.length; i += _chunk) {
      var end = i + _chunk < text.length ? i + _chunk : text.length;
      // Never split a surrogate pair.
      if (end < text.length && (text.codeUnitAt(end - 1) & 0xFC00) == 0xD800) end--;
      _send('control-text', {'t': text.substring(i, end)});
    }
  }

  /// Scroll at a position on the shown screen; positive scrolls down.
  void sendScroll(double x, double y, double notches) {
    if (_disposed || !controlling || !_connected() || !x.isFinite || !y.isFinite || !notches.isFinite) return;
    final now = _clock.elapsedMilliseconds;
    if (now - _lastScroll < 15) return;
    _lastScroll = now;
    _send('control-scroll', {
      'x': double.parse(x.clamp(0.0, 1.0).toStringAsFixed(4)),
      'y': double.parse(y.clamp(0.0, 1.0).toStringAsFixed(4)),
      'd': double.parse(notches.clamp(-10.0, 10.0).toStringAsFixed(2)),
    });
  }

  /// Move the pointer by an amount on the controlled device (trackpad only).
  void sendRelative(double dx, double dy) {
    if (_disposed || !controlling || !_pad || !_connected() || !dx.isFinite || !dy.isFinite) return;
    String r(double v) => v.clamp(-2000.0, 2000.0).toStringAsFixed(1);
    _send('control-rel', {'x': double.parse(r(dx)), 'y': double.parse(r(dy))});
  }

  /// [button] is 'l' or 'r'; [action] is 'd', 'u' or 'c'.
  void sendButton(String button, String action) {
    if (_disposed || !controlling || !_connected()) return;
    _send('control-btn', {'b': button, 'a': action});
  }

  /// Scroll at the pointer where it already is (trackpad only).
  void sendScrollHere(double notches) {
    if (_disposed || !controlling || !_pad || !_connected() || !notches.isFinite) return;
    _send('control-scroll', {'x': -1, 'y': -1, 'd': double.parse(notches.clamp(-10.0, 10.0).toStringAsFixed(2))});
  }

  void sendZoom(double notches) {
    if (_disposed || !controlling || !_connected() || !notches.isFinite) return;
    _send('control-zoom', {'d': double.parse(notches.clamp(-10.0, 10.0).toStringAsFixed(2))});
  }

  /// Ends control from either side.
  void stop() {
    if (_disposed || (state.value == RemoteControlState.off && prompt.value == null)) return;
    _send('control-stop');
    _end(null);
  }

  bool handleText(String message) {
    if (_disposed || message.length > 1024 || !message.startsWith('{"kind":"control-')) return false;
    Object? data;
    try { data = jsonDecode(message); } catch (_) { return false; }
    if (data is! Map) return false;
    switch (data['kind']) {
      case 'control-request':
        final asksPad = data['m'] == 'pad';
        if (!canBeControlled || !_connected() || (asksPad ? !_input!.supportsTrackpad : !_sharing()) ||
            state.value != RemoteControlState.off || prompt.value != null) {
          _send('control-decline');
          break;
        }
        _askedPad = asksPad;
        prompt.value = _peerName();
        final session = ++_session;
        _timer?.cancel();
        _timer = Timer(_answerWindow, () {
          if (session != _session || prompt.value == null) return;
          prompt.value = null;
          _send('control-decline');
        });
      case 'control-accept':
        if (state.value == RemoteControlState.requesting && (_pad || _viewing())) {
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
        _input?.pointer(a, x.toDouble().clamp(0.0, 1.0).toDouble(), y.toDouble().clamp(0.0, 1.0).toDouble());
      case 'control-key':
        final k = data['k'];
        if (state.value == RemoteControlState.controlled && k is String && controlKeys.contains(k)) _input?.key(k);
      case 'control-text':
        final t = data['t'];
        if (state.value == RemoteControlState.controlled && t is String && t.isNotEmpty && t.length <= _chunk) _input?.text(t);
      case 'control-scroll':
        final x = data['x'], y = data['y'], d = data['d'];
        if (state.value == RemoteControlState.controlled && x is num && y is num && d is num &&
            x.isFinite && y.isFinite && d.isFinite) {
          // A negative position means "where the pointer is"; only a trackpad session may ask.
          final here = x < 0 || y < 0;
          if (here && !_pad) break;
          _input?.scroll(here ? -1.0 : x.toDouble().clamp(0.0, 1.0).toDouble(),
              here ? -1.0 : y.toDouble().clamp(0.0, 1.0).toDouble(), d.toDouble().clamp(-10.0, 10.0).toDouble());
        }
      case 'control-rel':
        final x = data['x'], y = data['y'];
        if (state.value == RemoteControlState.controlled && _pad && x is num && y is num && x.isFinite && y.isFinite) {
          _input?.relative(x.toDouble().clamp(-2000.0, 2000.0).toDouble(), y.toDouble().clamp(-2000.0, 2000.0).toDouble());
        }
      case 'control-btn':
        final b = data['b'], a = data['a'];
        if (state.value == RemoteControlState.controlled && (b == 'l' || b == 'r') && (a == 'd' || a == 'u' || a == 'c')) {
          _input?.button(b as String, a as String);
        }
      case 'control-zoom':
        final d = data['d'];
        if (state.value == RemoteControlState.controlled && d is num && d.isFinite) {
          _input?.zoom(d.toDouble().clamp(-10.0, 10.0).toDouble());
        }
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
    _pad = false;
    _askedPad = false;
    if (wasControlled) { try { _input?.release(); } catch (_) {} }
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
    if (wasControlled) { try { _input?.release(); } catch (_) {} }
    state.dispose();
    prompt.dispose();
    notice.dispose();
  }
}
