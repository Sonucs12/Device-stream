import 'dart:ui';

import 'package:flutter/services.dart';

import '../controllers/remote_control_controller.dart';

/// Replays touches, buttons and typing through the Android accessibility
/// service. A swipe is recorded and played when the finger lifts, so it
/// appears slightly late.
class AndroidInput implements RemoteInput {
  AndroidInput(this._channel);
  final MethodChannel _channel;
  final _points = <Offset>[];
  final _clock = Stopwatch();
  static const _maxPoints = 40;

  @override
  Future<String?> prepare() async {
    if (await _channel.invokeMethod<bool>('controlAvailable') ?? false) return null;
    // Opens Android's accessibility settings so the user can turn control on.
    await _channel.invokeMethod<void>('controlSetup');
    return 'Turn on MyStream under Accessibility, then ask for control again.';
  }

  void _gesture(List<double> xs, List<double> ys, int ms) =>
      _channel.invokeMethod<void>('controlGesture', {'xs': xs, 'ys': ys, 'duration': ms})
          .catchError((Object _) {});

  @override
  void pointer(ControlAction action, double x, double y) {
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
        final xs = [for (final p in _points) p.dx], ys = [for (final p in _points) p.dy];
        _points.clear();
        _gesture(xs, ys, _clock.elapsedMilliseconds.clamp(40, 4000));
      case ControlAction.cancel:
        _points.clear();
    }
  }

  @override
  void scroll(double x, double y, double notches) {
    // A finger moving up shows content further down.
    var distance = notches * 0.12;
    if (distance.abs() < 0.05) distance = distance.isNegative ? -0.05 : 0.05;
    final end = (y - distance).clamp(0.05, 0.95).toDouble();
    _gesture([x, x], [y, end], 150);
  }

  @override
  void key(String name) =>
      _channel.invokeMethod<void>('controlKey', name).catchError((Object _) {});

  @override
  void text(String text) =>
      _channel.invokeMethod<void>('controlText', text).catchError((Object _) {});

  @override
  void release() => _points.clear();
}
