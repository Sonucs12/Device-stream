import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../controllers/screen_share_controller.dart';
import 'remote_input_layer.dart';

/// Decode only the newest pending frame; isolate video updates.
class ScreenFrameView extends StatefulWidget {
  const ScreenFrameView({
    super.key,
    required this.controller,
    this.onInput,
    this.onScroll,
    this.onRightClick,
    this.dragScrolls = false,
  });
  final ScreenShareController controller;

  // All null when not controlling; see [RemoteInputLayer].
  final PointerSend? onInput;
  final void Function(double x, double y, double notches)? onScroll;
  final void Function(double x, double y)? onRightClick;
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
      child: RemoteInputLayer(
        imageSize: Size(image.width.toDouble(), image.height.toDouble()),
        onInput: widget.onInput,
        onScroll: widget.onScroll,
        onRightClick: widget.onRightClick,
        dragScrolls: widget.dragScrolls,
        child: SizedBox.expand(
          child: RawImage(image: image, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
        ),
      ),
    );
  }
}
