import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../controllers/remote_control_controller.dart';
import '../../controllers/screen_share_controller.dart';

/// Decode only the newest pending frame; isolate video updates.
class ScreenFrameView extends StatefulWidget {
  const ScreenFrameView({super.key, required this.controller, this.onInput, this.onScroll});
  final ScreenShareController controller;

  /// Touches on the picture as positions from 0 to 1; null when not controlling.
  final void Function(ControlAction action, double x, double y)? onInput;

  /// Mouse wheel at a position on the picture; positive scrolls down.
  final void Function(double x, double y, double notches)? onScroll;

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

  void _wheel(PointerSignalEvent event, Size box, ui.Image image) {
    final send = widget.onScroll;
    if (send == null || event is! PointerScrollEvent) return;
    final at = _inside(event.localPosition, box, image);
    send(at.dx, at.dy, event.scrollDelta.dy / 100);
  }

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
