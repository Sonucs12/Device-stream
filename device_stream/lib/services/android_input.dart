import 'dart:ui';

import 'package:flutter/services.dart';

import '../controllers/remote_control_controller.dart';

/// Replays touches through the Android accessibility service. A swipe is
/// recorded and played when the finger lifts, so it appears slightly late.
class AndroidInput {
  AndroidInput(this._channel);
  final MethodChannel _channel;
  final _points = <Offset>[];
  final _clock = Stopwatch();
  static const _maxPoints = 40;

  Future<bool> available() async =>
      await _channel.invokeMethod<bool>('controlAvailable') ?? false;

  /// Opens Android's accessibility settings so the user can turn control on.
  Future<void> openSetup() => _channel.invokeMethod<void>('controlSetup');

  void event(ControlAction action, double x, double y) {
    switch (action) {
      case ControlAction.down:
        _points..clear()..add(Offset(x, y));
        _clock..reset()..start();
      case ControlAction.move:
        if (_points.isEmpty || _points.length >= _maxPoints) return;
        _points.add(Offset(x, y));
      case ControlAction.up:
        if (_points.isEmpty) return;
        _points.add(Offset(x, y));
        final ms = _clock.elapsedMilliseconds.clamp(40, 4000);
        final xs = [for (final p in _points) p.dx], ys = [for (final p in _points) p.dy];
        _points.clear();
        _channel.invokeMethod<void>('controlGesture', {'xs': xs, 'ys': ys, 'duration': ms})
            .catchError((Object _) {});
      case ControlAction.cancel:
        _points.clear();
    }
  }

  void release() => _points.clear();
}
