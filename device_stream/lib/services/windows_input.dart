import 'dart:ffi';

import '../controllers/remote_control_controller.dart';

/// Moves the mouse on the primary display, the same display that is captured.
/// Windows ignores this for elevated windows unless the app is elevated too.
class WindowsInput {
  late final _user = DynamicLibrary.open('user32.dll');
  late final _metric = _user.lookupFunction<Int32 Function(Int32), int Function(int)>('GetSystemMetrics');
  late final _move = _user.lookupFunction<Int32 Function(Int32, Int32), int Function(int, int)>('SetCursorPos');
  late final _mouse = _user.lookupFunction<
    Void Function(Uint32, Uint32, Uint32, Uint32, IntPtr),
    void Function(int, int, int, int, int)>('mouse_event');
  static const _leftDown = 0x0002, _leftUp = 0x0004;
  bool _down = false;

  void event(ControlAction action, double x, double y) {
    final width = _metric(0), height = _metric(1);
    if (width <= 0 || height <= 0) return;
    _move((x * (width - 1)).round(), (y * (height - 1)).round());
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

  /// Never leave a button pressed when control ends.
  void release() {
    if (!_down) return;
    _down = false;
    _mouse(_leftUp, 0, 0, 0, 0);
  }
}
