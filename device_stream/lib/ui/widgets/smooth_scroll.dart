import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;

/// Scrolling that feels the same everywhere: it can be dragged with a mouse
/// and bounces softly at the ends.
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
        PointerDeviceKind.trackpad,
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(parent: RangeMaintainingScrollPhysics()),
      );

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) =>
      child;
}

/// Gives a scrolling view a controller that glides on mouse wheel steps
/// instead of jumping.
class SmoothScroll extends StatefulWidget {
  const SmoothScroll({super.key, required this.builder});

  final Widget Function(BuildContext context, ScrollController controller)
      builder;

  @override
  State<SmoothScroll> createState() => _SmoothScrollState();
}

class _SmoothScrollState extends State<SmoothScroll> {
  final _controller = _SmoothController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controller);
}

class _SmoothController extends ScrollController {
  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) =>
      _SmoothPosition(
        physics: physics,
        context: context,
        initialPixels: initialScrollOffset,
        keepScrollOffset: keepScrollOffset,
        oldPosition: oldPosition,
      );
}

class _SmoothPosition extends ScrollPositionWithSingleContext {
  _SmoothPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
  });

  @override
  void pointerScroll(double delta) {
    if (delta == 0) {
      super.pointerScroll(delta);
      return;
    }
    if (!hasContentDimensions) return;

    final active = activity;
    if (active is _WheelScrollActivity) {
      active.addDelta(delta);
    } else {
      final target = clampDouble(pixels + delta, minScrollExtent, maxScrollExtent);
      if (target == pixels) return;
      final wheel = _WheelScrollActivity(this, context.vsync, target);
      beginActivity(wheel);
      wheel.start();
    }
    updateUserScrollDirection(
      delta > 0 ? ScrollDirection.reverse : ScrollDirection.forward,
    );
  }
}

/// One frame-synchronised activity, with a target that follows wheel input.
class _WheelScrollActivity extends ScrollActivity {
  _WheelScrollActivity(
    ScrollPositionWithSingleContext position,
    TickerProvider vsync,
    this._target,
  ) : super(position) {
    _ticker = vsync.createTicker(_tick);
  }

  late final Ticker _ticker;
  double _target;
  double _velocity = 0;
  Duration? _previousFrame;

  ScrollPositionWithSingleContext get _position =>
      delegate as ScrollPositionWithSingleContext;

  @override
  bool get isScrolling => true;

  @override
  bool get shouldIgnorePointer => false;

  @override
  double get velocity => _velocity;

  void start() => _ticker.start();

  void addDelta(double delta) {
    final position = _position;
    final pending = _target - position.pixels;
    final origin = pending * delta < 0 ? position.pixels : _target;
    _target = clampDouble(
      origin + delta, position.minScrollExtent, position.maxScrollExtent,
    );
  }

  void _tick(Duration elapsed) {
    final position = _position;
    final previous = _previousFrame;
    _previousFrame = elapsed;
    final dt = previous == null
        ? 1 / 60
        : ((elapsed - previous).inMicroseconds / 1000000)
            .clamp(0.0, 0.05).toDouble();
    if (dt == 0) return;

    _target = clampDouble(
      _target, position.minScrollExtent, position.maxScrollExtent,
    );
    final current = position.pixels;
    final remaining = _target - current;
    if (remaining.abs() < 0.5) {
      if (remaining != 0) delegate.setPixels(_target);
      _velocity = 0;
      delegate.goBallistic(0);
      return;
    }

    final step = remaining * (1 - math.exp(-dt / 0.055));
    _velocity = step / dt;
    final overscroll = delegate.setPixels(current + step);
    if (overscroll != 0) delegate.goBallistic(0);
  }

  @override
  void resetActivity() => delegate.goBallistic(0);

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
