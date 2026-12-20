import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/remote_control_controller.dart';

typedef PointerSend = void Function(ControlAction action, double x, double y);

/// Turns touches, clicks, the wheel and touchpad scrolling on a shown screen
/// into positions from 0 to 1 on that screen. Rebuilding it never loses a gesture.
class RemoteInputLayer extends StatefulWidget {
  const RemoteInputLayer({
    super.key,
    required this.imageSize,
    required this.child,
    this.onInput,
    this.onScroll,
    this.onRightClick,
    this.dragScrolls = false,
  });

  final Size imageSize;
  final Widget child;
  final PointerSend? onInput;

  /// Positive scrolls down.
  final void Function(double x, double y, double notches)? onScroll;

  /// Touch and hold without moving, then lift.
  final void Function(double x, double y)? onRightClick;

  /// A finger drag scrolls and a tap clicks, for a PC shown on a touch screen.
  final bool dragScrolls;

  @override
  State<RemoteInputLayer> createState() => _RemoteInputLayerState();
}

class _RemoteInputLayerState extends State<RemoteInputLayer> {
  static const _slop = 12.0, _holdMs = 450, _scrollGapMs = 40, _touchPerNotch = 40.0;

  Size _box = Size.zero;
  final _clock = Stopwatch()..start();

  int? _pointer;
  Offset _start = Offset.zero, _last = Offset.zero;
  bool _moved = false, _held = false, _dragging = false;
  double _carry = 0, _wheelCarry = 0;
  int _lastScroll = 0, _wheelAt = 0;
  Timer? _holdTimer;

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  /// A position inside the letterboxed picture, from 0 to 1 on each side.
  Offset _inside(Offset local) {
    final image = widget.imageSize;
    final scale = _box.width / image.width < _box.height / image.height
        ? _box.width / image.width : _box.height / image.height;
    final width = image.width * scale, height = image.height * scale;
    return Offset(((local.dx - (_box.width - width) / 2) / width).clamp(0.0, 1.0).toDouble(),
        ((local.dy - (_box.height - height) / 2) / height).clamp(0.0, 1.0).toDouble());
  }

  void _down(PointerDownEvent e) => _touch(ControlAction.down, e);
  void _move(PointerMoveEvent e) => _touch(ControlAction.move, e);
  void _up(PointerUpEvent e) => _touch(ControlAction.up, e);
  void _cancel(PointerCancelEvent e) => _touch(ControlAction.cancel, e);

  void _touch(ControlAction action, PointerEvent event) {
    final send = widget.onInput;
    if (send == null) return;
    if (widget.dragScrolls && event.kind == PointerDeviceKind.touch) {
      _dragScroll(action, event, send);
      return;
    }
    if (action == ControlAction.down) {
      if (_pointer != null || (event.kind == PointerDeviceKind.mouse && event.buttons != kPrimaryButton)) return;
      _pointer = event.pointer;
    } else if (event.pointer != _pointer) {
      return;
    }
    if (action == ControlAction.up || action == ControlAction.cancel) _pointer = null;
    final at = _inside(event.localPosition);
    send(action, at.dx, at.dy);
  }

  /// A tap clicks, a drag scrolls, touch-and-hold then drag moves a window or
  /// selects text, and holding still then lifting right-clicks.
  void _dragScroll(ControlAction action, PointerEvent event, PointerSend click) {
    final scroll = widget.onScroll;
    switch (action) {
      case ControlAction.down:
        if (_pointer != null) return;
        _pointer = event.pointer;
        _start = _last = event.localPosition;
        _moved = _held = _dragging = false;
        _carry = 0;
        _holdTimer?.cancel();
        _holdTimer = Timer(const Duration(milliseconds: _holdMs), () {
          if (_pointer == null || _moved) return;
          _held = true;
          HapticFeedback.mediumImpact();
        });
      case ControlAction.move:
        if (event.pointer != _pointer) return;
        if (!_moved && (event.localPosition - _start).distance < _slop) return;
        if (!_moved) {
          _moved = true;
          _holdTimer?.cancel();
          if (_held) {
            _dragging = true;
            final from = _inside(_start);
            click(ControlAction.move, from.dx, from.dy);
            click(ControlAction.down, from.dx, from.dy);
          }
        }
        if (_dragging) {
          final at = _inside(event.localPosition);
          click(ControlAction.move, at.dx, at.dy);
          return;
        }
        if (scroll == null) return;
        _carry += (_last.dy - event.localPosition.dy) / _touchPerNotch;
        _last = event.localPosition;
        final now = _clock.elapsedMilliseconds;
        if (now - _lastScroll < _scrollGapMs || _carry.abs() < 0.05) return;
        _lastScroll = now;
        final from = _inside(_start);
        scroll(from.dx, from.dy, _carry);
        _carry = 0;
      case ControlAction.up:
        if (event.pointer != _pointer) return;
        _endTouch();
        final from = _inside(_start);
        if (_dragging) {
          final end = _inside(event.localPosition);
          click(ControlAction.up, end.dx, end.dy);
        } else if (!_moved && _held) {
          widget.onRightClick?.call(from.dx, from.dy);
        } else if (!_moved) {
          click(ControlAction.down, from.dx, from.dy);
          click(ControlAction.up, from.dx, from.dy);
        } else if (_carry.abs() >= 0.05 && scroll != null) {
          scroll(from.dx, from.dy, _carry);
        }
        _carry = 0;
        _dragging = _held = false;
      case ControlAction.cancel:
        if (event.pointer != _pointer) return;
        _endTouch();
        if (_dragging) {
          final end = _inside(event.localPosition);
          click(ControlAction.up, end.dx, end.dy);
        }
        _carry = 0;
        _dragging = _held = false;
    }
  }

  void _endTouch() {
    _pointer = null;
    _holdTimer?.cancel();
  }

  /// Small wheel and touchpad steps are added up so none is lost.
  void _scrollBy(Offset local, double notches) {
    final send = widget.onScroll;
    if (send == null || !notches.isFinite) return;
    _wheelCarry += notches;
    final now = _clock.elapsedMilliseconds;
    if (now - _wheelAt < _scrollGapMs || _wheelCarry.abs() < 0.05) return;
    _wheelAt = now;
    final at = _inside(local);
    send(at.dx, at.dy, _wheelCarry);
    _wheelCarry = 0;
  }

  void _wheel(PointerSignalEvent e) {
    if (e is PointerScrollEvent) _scrollBy(e.localPosition, e.scrollDelta.dy / 100);
  }

  /// Two-finger scrolling on a laptop touchpad arrives as pan updates, not wheel events.
  void _pad(PointerPanZoomUpdateEvent e) => _scrollBy(e.localPosition, -e.localPanDelta.dy / 40);

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    _box = box.biggest;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _cancel,
      onPointerSignal: _wheel,
      onPointerPanZoomUpdate: _pad,
      child: widget.child,
    );
  });
}
