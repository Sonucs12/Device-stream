import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Content-sized modal, capped at the available screen height. Dragging at
/// the top of the content moves the whole route, not a second sheet extent.
/// No half-height, expansion or intermediate snap points.
Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double maxWidth = 640,
  Color? backgroundColor,
  Listenable? dismissListenable,
  bool Function()? shouldDismiss,
}) async {
  final maxHeight = MediaQuery.sizeOf(context).height * 0.90;
  // Use the route's animation for both native header drags and scroll pulls.
  final controller = BottomSheet.createAnimationController(Navigator.of(context));
  ModalRoute<dynamic>? route;
  bool finished = false;
  void checkDismiss() {
    if (finished || shouldDismiss?.call() != true) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final current = route;
      if (!finished && shouldDismiss?.call() == true && current != null && current.isActive) {
        current.navigator?.removeRoute(current);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }
  dismissListenable?.addListener(checkDismiss);
  try {
    return await showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      enableDrag: true,
      isDismissible: true,
      transitionAnimationController: controller,
      constraints: BoxConstraints(maxHeight: maxHeight, maxWidth: maxWidth),
      backgroundColor: backgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      clipBehavior: Clip.antiAlias,
      builder: (ctx) {
        route = ModalRoute.of(ctx);
        checkDismiss();
        return _SheetScrollDrag(controller: controller, child: builder(ctx));
      },
    );
  } finally {
    finished = true;
    dismissListenable?.removeListener(checkDismiss);
    // The result future completes when popped, before the exit animation.
    // Keep the externally-owned controller alive until the route is removed.
    final completed = route?.completed;
    if (completed != null) await completed;
    controller.dispose();
  }
}

/// A deliberate downward touch drag can move the route once the scrollable
/// reaches its top. Ballistic scrolling and mouse-wheel events never dismiss it.
class _SheetScrollDrag extends StatefulWidget {
  const _SheetScrollDrag({required this.controller, required this.child});
  final AnimationController controller;
  final Widget child;

  @override
  State<_SheetScrollDrag> createState() => _SheetScrollDragState();
}

class _SheetScrollDragState extends State<_SheetScrollDrag> {
  int? _pointer;
  VelocityTracker? _velocity;
  bool _scrollDrag = false;
  bool _dragging = false;
  bool _closing = false;
  double _height = 1;
  double _distance = 0;
  BottomSheet? _nativeSheet;

  void _down(PointerDownEvent event) {
    if (_pointer != null || _closing ||
        (event.kind != PointerDeviceKind.touch &&
         event.kind != PointerDeviceKind.stylus)) return;
    _pointer = event.pointer;
    _velocity = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.position);
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer == _pointer) {
      _velocity?.addPosition(event.timeStamp, event.position);
    }
  }

  void _finish({required bool cancelled, double velocity = 0}) {
    final dragged = _dragging;
    final sheet = _nativeSheet;
    _nativeSheet = null;
    _pointer = null;
    _velocity = null;
    _scrollDrag = false;
    _dragging = false;
    _distance = 0;
    if (!dragged || _closing || !mounted) return;
    final route = ModalRoute.of(context);
    if (route?.isCurrent != true) return;
    final controller = widget.controller;
    // Preserve the existing dismissal rules: a downward fling or a pull
    // past half the sheet. An upward fling or a cancelled touch restores it.
    final shouldClose = !cancelled && (velocity > 700 ||
        (velocity >= -700 && controller.value < 0.5));
    final details = DragEndDetails(
      velocity: Velocity(pixelsPerSecond: Offset(0, cancelled ? 0 : velocity)),
      primaryVelocity: cancelled ? 0 : velocity,
    );
    // Let the actual modal's native callback suspend its easing curve at the
    // current position. This avoids a jump when switching from drag to settle.
    sheet?.onDragEnd?.call(details, isClosing: shouldClose);
    if (shouldClose) {
      _closing = true;
      if (velocity <= 700) {
        // Retain a smooth exit after a deliberate, slow pull. Flutter scales
        // the reverse duration by the remaining fraction; avoid a tiny tail.
        final nativeExit = controller.reverseDuration ??
            controller.duration ?? const Duration(milliseconds: 200);
        final remaining = controller.value.clamp(.25, 1.0).toDouble();
        controller.reverseDuration = Duration(
          microseconds: (nativeExit.inMicroseconds / remaining).round(),
        );
      }
      // The real modal handles closing, just as for a title/handle drag.
      if (sheet != null) {
        sheet.onClosing();
      } else {
        Navigator.of(context).pop();
      }
    } else {
      controller.forward();
    }
  }

  void _up(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    _velocity?.addPosition(event.timeStamp, event.position);
    final velocity = _velocity?.getVelocity().pixelsPerSecond.dy ?? 0;
    _finish(cancelled: false, velocity: velocity);
  }

  bool _onScroll(ScrollNotification notification) {
    if (_closing || notification.depth != 0 ||
        notification.metrics.axis != Axis.vertical) return false;
    if (notification is ScrollStartNotification) {
      _scrollDrag = _pointer != null && notification.dragDetails != null &&
          widget.controller.isCompleted;
    } else if (notification is OverscrollNotification &&
        _scrollDrag && _pointer != null &&
        notification.dragDetails != null && notification.overscroll < 0 &&
        notification.metrics.pixels <= notification.metrics.minScrollExtent + 0.5) {
      if (!_dragging) {
        final nativeState = context.findAncestorStateOfType<State<BottomSheet>>();
        _nativeSheet = nativeState?.widget ??
            context.findAncestorWidgetOfExactType<BottomSheet>();
        // Use the actual whole-sheet height, including its native handle.
        _height = (nativeState?.context.size?.height ??
            ((context.size?.height ?? 1) + kMinInteractiveDimension))
            .clamp(1.0, double.infinity).toDouble();
        _distance = 0;
        _dragging = true;
        // Flutter's modal normally applies an easing curve to its controller.
        // Its public drag-start callback switches to linear finger tracking.
        final details = notification.dragDetails!;
        _nativeSheet?.onDragStart?.call(DragStartDetails(
          globalPosition: details.globalPosition,
          localPosition: details.localPosition,
          sourceTimeStamp: details.sourceTimeStamp,
        ));
      }
      _distance = (_distance - notification.overscroll).clamp(0.0, _height).toDouble();
      widget.controller.value = (1 - _distance / _height).clamp(0.001, 1.0).toDouble();
    } else if (notification is ScrollUpdateNotification &&
        _dragging && _pointer != null && notification.dragDetails != null &&
        (notification.scrollDelta ?? 0) > 0) {
      // Reversing direction restores the sheet instead of committing a close.
      _distance = (_distance - notification.scrollDelta!).clamp(0.0, _height).toDouble();
      widget.controller.value = (1 - _distance / _height).clamp(0.001, 1.0).toDouble();
    } else if (notification is ScrollEndNotification && !_dragging) {
      _scrollDrag = false;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: (event) {
        if (event.pointer == _pointer) _finish(cancelled: true);
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: ScrollConfiguration(
          // Clamp only inside sheets so even short lists can hand a downward
          // touch pull to the route rather than bounce and auto-dismiss.
          behavior: ScrollConfiguration.of(context).copyWith(
            physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
            overscroll: false,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

