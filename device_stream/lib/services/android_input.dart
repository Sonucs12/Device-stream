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

  // A phone has no pointer; the trackpad page only controls a PC.
  @override
  bool get supportsTrackpad => false;
  @override
  void relative(double dx, double dy) {}
  @override
  void button(String button, String action) {}
  @override
  void zoom(double notches) {}

  @override
  Future<String?> prepare() async {
    if (await _channel.invokeMethod<bool>('controlAvailable') ?? false) return null;
    // Opens Android's accessibility settings so the user can turn control on.
    await _channel.invokeMethod<void>('controlSetup');
    return 'Turn on MyStream under Accessibility, then ask for control again.';
  }

  /// Completes when Android has played the gesture, or gave up on it.
  Future<void> _gesture(List<double> xs, List<double> ys, int ms) =>
      _channel.invokeMethod<void>('controlGesture', {'xs': xs, 'ys': ys, 'duration': ms})
          .timeout(const Duration(seconds: 6)).catchError((Object _) {});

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

  double _pending = 0;
  Offset _scrollAt = Offset.zero;
  bool _scrolling = false;

  @override
  void scroll(double x, double y, double notches) {
    if (x < 0 || y < 0) return;
    _pending += notches;
    _scrollAt = Offset(x, y);
    if (!_scrolling) _drain();
  }

  /// One swipe at a time: a new gesture would cancel the one still moving.
  Future<void> _drain() async {
    _scrolling = true;
    try {
      while (_pending.abs() >= 0.02) {
        final notches = _pending.clamp(-6.0, 6.0).toDouble();
        _pending -= notches;
        var distance = notches * 0.12;
        if (distance.abs() < 0.05) distance = distance.isNegative ? -0.05 : 0.05;
        // A finger moving up shows content further down.
        final end = (_scrollAt.dy - distance).clamp(0.05, 0.95).toDouble();
        await _gesture([_scrollAt.dx, _scrollAt.dx], [_scrollAt.dy, end], 150);
      }
    } finally {
      _pending = 0;
      _scrolling = false;
    }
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
