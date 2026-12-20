import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/remote_control_controller.dart';
import '../../controllers/screen_share_controller.dart';

/// Decode only the newest pending frame; isolate video updates.
class ScreenFrameView extends StatefulWidget {
  const ScreenFrameView({super.key, required this.controller, this.onInput, this.onScroll, this.onRightClick, this.dragScrolls = false});
  final ScreenShareController controller;

  /// Touches on the picture as positions from 0 to 1; null when not controlling.
  final void Function(ControlAction action, double x, double y)? onInput;

  /// Mouse wheel at a position on the picture; positive scrolls down.
  final void Function(double x, double y, double notches)? onScroll;

  /// Touch and hold without moving, then lift: a right click.
  final void Function(double x, double y)? onRightClick;

  /// A finger drag scrolls like a mouse wheel and a tap clicks, for a PC shown on a touch screen.
  final bool dragScrolls;

  @override
  State<ScreenFrameView> createState() => _ScreenFrameViewState();
}

class _ScreenFrameViewState extends State<ScreenFrameView> {
  ui.Image? _image;
  Uint8List? _pending;
  bool _decoding = false;
  int _generation = 0;

  void _clearFrame() {
    _generation++;
    _pending = null;
    final old = _image;
    if (old != null) {
      setState(() => _image = null);
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
  }

  @override
  void initState() {
    super.initState();
    widget.controller.frame.addListener(_onFrame);
    _onFrame();
  }

  @override
  void didUpdateWidget(covariant ScreenFrameView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.frame.removeListener(_onFrame);
      widget.controller.frame.addListener(_onFrame);
      _clearFrame();
      _onFrame();
    }
  }

  void _onFrame() {
    final bytes = widget.controller.frame.value;
    if (bytes == null) {
      _clearFrame();
      return;
    }
    _pending = bytes;
    if (!_decoding) _decodeNext();
  }

  void _decodeNext() {
    final bytes = _pending;
    if (bytes == null) return;
    _pending = null;
    _decoding = true;
    final generation = _generation;
    ui.decodeImageFromList(bytes, (image) {
      _decoding = false;
      if (!mounted) {
        image.dispose();
        return;
      }
      if (generation != _generation) {
        image.dispose();
        if (_pending != null) _decodeNext();
        return;
      }
      final old = _image;
      setState(() => _image = image);
      // The old picture is released only after the new one is on screen.
      if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      if (_pending != null) _decodeNext();
    });
  }

  @override
  void dispose() {
    _hold?.cancel();
    widget.controller.frame.removeListener(_onFrame);
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) {
      return const Center(child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          CircularProgressIndicator(),
          Text('Waiting for the screen…', style: TextStyle(color: Colors.white70)),
        ],
      ));
    }
    return RepaintBoundary(
      child: LayoutBuilder(builder: (context, box) => Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => _touch(ControlAction.down, e, box.biggest, image),
        onPointerMove: (e) => _touch(ControlAction.move, e, box.biggest, image),
        onPointerUp: (e) => _touch(ControlAction.up, e, box.biggest, image),
        onPointerCancel: (e) => _touch(ControlAction.cancel, e, box.biggest, image),
        onPointerSignal: (e) => _wheel(e, box.biggest, image),
        onPointerPanZoomUpdate: (e) => _pad(e, box.biggest, image),
        child: SizedBox.expand(
          child: RawImage(image: image, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
        ),
      )),
    );
  }

  int? _pointer;

  /// Maps a touch to a position inside the letterboxed picture.
  void _touch(ControlAction action, PointerEvent event, Size box, ui.Image image) {
    final send = widget.onInput;
    if (send == null) return;
    if (widget.dragScrolls && event.kind == PointerDeviceKind.touch) {
      _dragScroll(action, event, box, image);
      return;
    }
    if (action == ControlAction.down) {
      if (_pointer != null || (event.kind == PointerDeviceKind.mouse && event.buttons != kPrimaryButton)) return;
      _pointer = event.pointer;
    } else if (event.pointer != _pointer) {
      return;
    }
    if (action == ControlAction.up || action == ControlAction.cancel) _pointer = null;
    final at = _inside(event.localPosition, box, image);
    final x = at.dx, y = at.dy;
    send(action, x, y);
  }

  Offset _start = Offset.zero, _last = Offset.zero;
  bool _moved = false, _held = false, _dragging = false;
  double _carry = 0;
  int? _finger;
  Timer? _hold;
  final _clock = Stopwatch()..start();
  int _lastScroll = 0;

  /// A tap clicks, a drag scrolls, and touch-and-hold then drag moves a window
  /// or selects text. Holding still then lifting right-clicks.
  void _dragScroll(ControlAction action, PointerEvent event, Size box, ui.Image image) {
    final click = widget.onInput, scroll = widget.onScroll;
    if (click == null) return;
    switch (action) {
      case ControlAction.down:
        if (_finger != null) return;
        _finger = event.pointer;
        _start = _last = event.localPosition;
        _moved = _held = _dragging = false;
        _carry = 0;
        _hold?.cancel();
        _hold = Timer(const Duration(milliseconds: 450), () {
          if (_finger == null || _moved) return;
          _held = true;
          HapticFeedback.mediumImpact();
        });
      case ControlAction.move:
        if (event.pointer != _finger) return;
        if (!_moved && (event.localPosition - _start).distance < 12) return;
        final at = _inside(event.localPosition, box, image);
        if (!_moved) {
          _moved = true;
          _hold?.cancel();
          if (_held) {
            _dragging = true;
            final from = _inside(_start, box, image);
            click(ControlAction.move, from.dx, from.dy);
            click(ControlAction.down, from.dx, from.dy);
          }
        }
        if (_dragging) {
          click(ControlAction.move, at.dx, at.dy);
          return;
        }
        if (scroll == null) return;
        // About 40 px of finger travel is one wheel notch.
        _carry += (_last.dy - event.localPosition.dy) / 40;
        _last = event.localPosition;
        final now = _clock.elapsedMilliseconds;
        if (now - _lastScroll < 40 || _carry.abs() < 0.05) return;
        _lastScroll = now;
        final from = _inside(_start, box, image);
        scroll(from.dx, from.dy, _carry);
        _carry = 0;
      case ControlAction.up:
        if (event.pointer != _finger) return;
        _finger = null;
        _hold?.cancel();
        final end = _inside(event.localPosition, box, image);
        final from = _inside(_start, box, image);
        if (_dragging) {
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
        if (event.pointer != _finger) return;
        _finger = null;
        _hold?.cancel();
        if (_dragging) {
          final end = _inside(event.localPosition, box, image);
          click(ControlAction.up, end.dx, end.dy);
        }
        _carry = 0;
        _dragging = _held = false;
    }
  }

  double _wheelCarry = 0;
  int _wheelAt = 0;

  /// Small wheel and touchpad steps are added up so none is lost.
  void _scrollBy(Offset local, Size box, ui.Image image, double notches) {
    final send = widget.onScroll;
    if (send == null || !notches.isFinite) return;
    _wheelCarry += notches;
    final now = _clock.elapsedMilliseconds;
    if (now - _wheelAt < 40 || _wheelCarry.abs() < 0.05) return;
    _wheelAt = now;
    final at = _inside(local, box, image);
    send(at.dx, at.dy, _wheelCarry);
    _wheelCarry = 0;
  }

  void _wheel(PointerSignalEvent event, Size box, ui.Image image) {
    if (event is PointerScrollEvent) _scrollBy(event.localPosition, box, image, event.scrollDelta.dy / 100);
  }

  /// Two-finger scrolling on a laptop touchpad arrives as pan updates, not wheel events.
  void _pad(PointerPanZoomUpdateEvent event, Size box, ui.Image image) =>
      _scrollBy(event.localPosition, box, image, -event.localPanDelta.dy / 40);

  /// A position inside the letterboxed picture, from 0 to 1 on each side.
  Offset _inside(Offset local, Size box, ui.Image image) {
    final scale = (box.width / image.width) < (box.height / image.height)
        ? box.width / image.width : box.height / image.height;
    final width = image.width * scale, height = image.height * scale;
    final left = (box.width - width) / 2, top = (box.height - height) / 2;
    return Offset(((local.dx - left) / width).clamp(0.0, 1.0).toDouble(),
        ((local.dy - top) / height).clamp(0.0, 1.0).toDouble());
  }
}
