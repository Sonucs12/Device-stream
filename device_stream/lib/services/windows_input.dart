import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../controllers/remote_control_controller.dart';

/// Mouse and keyboard on the primary display, the same display that is
/// captured. Windows ignores this for elevated windows unless the app is
/// elevated too.
class WindowsInput implements RemoteInput {
  late final _user = DynamicLibrary.open('user32.dll');
  late final _metric = _user.lookupFunction<Int32 Function(Int32), int Function(int)>('GetSystemMetrics');
  late final _move = _user.lookupFunction<Int32 Function(Int32, Int32), int Function(int, int)>('SetCursorPos');
  late final _mouse = _user.lookupFunction<
    Void Function(Uint32, Uint32, Uint32, Uint32, IntPtr),
    void Function(int, int, int, int, int)>('mouse_event');
  late final _sendInput = _user.lookupFunction<
    Uint32 Function(Uint32, Pointer<Uint8>, Int32),
    int Function(int, Pointer<Uint8>, int)>('SendInput');
  static const _leftDown = 0x0002, _leftUp = 0x0004, _rightDown = 0x0008, _rightUp = 0x0010, _wheel = 0x0800;
  static const _keyExtended = 0x1, _keyUp = 0x2, _keyUnicode = 0x4;
  static const _ctrl = 0x11, _shift = 0x10, _alt = 0x12, _win = 0x5B, _tab = 0x09, _enter = 0x0D, _left = 0x25;
  // (virtual key, extended) for each key the other device may press.
  static const _keys = <String, (int, bool)>{
    'backspace': (0x08, false), 'delete': (0x2E, true), 'enter': (_enter, false),
    'tab': (_tab, false), 'escape': (0x1B, false), 'left': (_left, true), 'up': (0x26, true),
    'right': (0x27, true), 'down': (0x28, true), 'pageup': (0x21, true), 'pagedown': (0x22, true),
    'line-start': (0x24, true), 'line-end': (0x23, true),
  };
  late final _cursor = _user.lookupFunction<Int32 Function(Pointer<Int32>), int Function(Pointer<Int32>)>('GetCursorPos');
  bool _down = false, _rightHeld = false;

  @override
  bool get supportsTrackpad => true;

  @override
  Future<String?> prepare() async => null;

  void _place(double x, double y) {
    final width = _metric(0), height = _metric(1);
    if (width <= 0 || height <= 0) return;
    _move((x * (width - 1)).round(), (y * (height - 1)).round());
  }

  @override
  void pointer(ControlAction action, double x, double y) {
    _place(x, y);
    switch (action) {
      case ControlAction.down:
        if (!_down) { _down = true; _mouse(_leftDown, 0, 0, 0, 0); }
      case ControlAction.up:
      case ControlAction.cancel:
        release();
      case ControlAction.move:
        break;
    }
  }

  @override
  void relative(double dx, double dy) {
    final width = _metric(0), height = _metric(1);
    if (width <= 0 || height <= 0) return;
    final point = calloc<Int32>(2);
    try {
      if (_cursor(point) == 0) return;
      final x = (point[0] + dx).round().clamp(0, width - 1);
      final y = (point[1] + dy).round().clamp(0, height - 1);
      _move(x, y);
    } finally {
      calloc.free(point);
    }
  }

  @override
  void button(String button, String action) {
    final left = button == 'l';
    final down = left ? _leftDown : _rightDown, up = left ? _leftUp : _rightUp;
    if (action == 'd') {
      if (left ? _down : _rightHeld) return;
      if (left) { _down = true; } else { _rightHeld = true; }
      _mouse(down, 0, 0, 0, 0);
    } else if (action == 'u') {
      if (!(left ? _down : _rightHeld)) return;
      if (left) { _down = false; } else { _rightHeld = false; }
      _mouse(up, 0, 0, 0, 0);
    } else {
      _mouse(down, 0, 0, 0, 0);
      _mouse(up, 0, 0, 0, 0);
    }
  }

  @override
  void zoom(double notches) {
    _send(_ctrl, 0, 0);
    _mouse(_wheel, 0, 0, ((notches * 120).round()) & 0xFFFFFFFF, 0);
    _send(_ctrl, 0, _keyUp);
  }

  /// Holds [modifiers], taps [vk], then releases them in reverse order.
  void _chord(List<int> modifiers, int vk) {
    for (final m in modifiers) { _send(m, 0, 0); }
    _press(vk);
    for (final m in modifiers.reversed) { _send(m, 0, _keyUp); }
  }

  @override
  void scroll(double x, double y, double notches) {
    if (x >= 0 && y >= 0) _place(x, y);
    _mouse(_wheel, 0, 0, (-(notches * 120).round()) & 0xFFFFFFFF, 0);
  }

  /// One INPUT record; the layout below is the 64-bit Windows structure.
  void _send(int vk, int scan, int flags) {
    final buffer = calloc<Uint8>(40);
    try {
      final bytes = buffer.asTypedList(40);
      final data = ByteData.sublistView(bytes);
      data.setUint32(0, 1, Endian.host); // INPUT_KEYBOARD
      data.setUint16(8, vk, Endian.host);
      data.setUint16(10, scan, Endian.host);
      data.setUint32(12, flags, Endian.host);
      _sendInput(1, buffer, 40);
    } finally {
      calloc.free(buffer);
    }
  }

  void _press(int vk, {bool extended = false}) {
    final flag = extended ? _keyExtended : 0;
    _send(vk, 0, flag);
    _send(vk, 0, flag | _keyUp);
  }

  @override
  void key(String name) {
    switch (name) {
      case 'nav-back':
        _send(_alt, 0, 0);
        _press(_left, extended: true);
        _send(_alt, 0, _keyUp);
      case 'nav-home':
        _press(_win);
      case 'nav-recents':
        _send(_win, 0, 0);
        _press(_tab);
        _send(_win, 0, _keyUp);
      case 'task-view':
        _chord([_win], _tab);
      case 'show-desktop':
        _chord([_win], 0x44);
      case 'alt-tab':
        _chord([_alt], _tab);
      case 'alt-shift-tab':
        _chord([_alt, _shift], _tab);
      default:
        final key = _keys[name];
        if (key != null) _press(key.$1, extended: key.$2);
    }
  }

  @override
  void text(String text) {
    for (final unit in text.codeUnits) {
      if (unit == 0x0A || unit == 0x0D) {
        _press(_enter);
      } else if (unit >= 0x20) {
        _send(0, unit, _keyUnicode);
        _send(0, unit, _keyUnicode | _keyUp);
      }
    }
  }

  /// Never leave a button pressed when control ends.
  @override
  void release() {
    if (_down) { _down = false; _mouse(_leftUp, 0, 0, 0, 0); }
    if (_rightHeld) { _rightHeld = false; _mouse(_rightUp, 0, 0, 0, 0); }
  }
}
