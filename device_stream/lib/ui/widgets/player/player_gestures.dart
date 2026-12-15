import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../controllers/player_controller.dart';
import '../../../services/android_bridge.dart';

enum _Kind { brightness, volume }

typedef _Level = ({_Kind kind, double value});

/// Touch and mouse control over the picture: click to pause, double click for
/// full screen, and drag up or down for brightness (left) or volume (right).
///
/// Phones change the real screen brightness and media volume. Computers dim
/// the picture and change the player's volume.
class PlayerGestures extends StatefulWidget {
  const PlayerGestures({
    super.key,
    required this.controller,
    required this.onTap,
    required this.onDoubleTap,
  });

  final PlayerController controller;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;

  @override
  State<PlayerGestures> createState() => _PlayerGesturesState();
}

class _PlayerGesturesState extends State<PlayerGestures> {
  final _indicator = ValueNotifier<_Level?>(null);
  final _dim = ValueNotifier(1.0);
  _Kind _kind = _Kind.volume;
  double? _value;
  int _drag = 0;
  Timer? _hide;

  @override
  void dispose() {
    _hide?.cancel();
    _indicator.dispose();
    _dim.dispose();
    // Brightness was only changed for watching.
    AndroidBridge.setBrightness(-1);
    super.dispose();
  }

  Future<void> _start(DragStartDetails details) async {
    final width = context.size?.width ?? 0;
    _kind = details.localPosition.dx < width / 2
        ? _Kind.brightness
        : _Kind.volume;
    _value = null;
    final drag = ++_drag;
    _hide?.cancel();
    // Read again each time: the volume keys may have changed it.
    final current = switch (_kind) {
      _Kind.brightness =>
        Platform.isAndroid ? await AndroidBridge.brightness() : _dim.value,
      _Kind.volume => Platform.isAndroid
          ? await AndroidBridge.volume()
          : widget.controller.player.state.volume / 100,
    };
    if (!mounted || drag != _drag) return;
    _value = current ?? 0.5;
    _indicator.value = (kind: _kind, value: _value!);
  }

  void _update(DragUpdateDetails details) {
    final old = _value;
    final height = context.size?.height ?? 0;
    if (old == null || height == 0) return;
    // Dragging across 70% of the height goes from nothing to full.
    var next = (old - details.delta.dy / (height * 0.7)).clamp(0.0, 1.0);
    // The picture on a computer never goes completely dark.
    if (_kind == _Kind.brightness && !Platform.isAndroid && next < 0.2) {
      next = 0.2;
    }
    _value = next;
    _indicator.value = (kind: _kind, value: next);
    switch (_kind) {
      case _Kind.brightness:
        if (Platform.isAndroid) {
          AndroidBridge.setBrightness(next);
        } else {
          _dim.value = next;
        }
      case _Kind.volume:
        if (Platform.isAndroid) {
          AndroidBridge.setVolume(next);
        } else {
          widget.controller.player.setVolume(next * 100);
        }
    }
  }

  /// Mouse wheel on a computer: up is more, like dragging up.
  void _wheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || Platform.isAndroid) return;
    final width = context.size?.width ?? 0;
    final brightness = event.localPosition.dx < width / 2;
    final step = event.scrollDelta.dy > 0 ? -0.05 : 0.05;
    final double next;
    if (brightness) {
      next = (_dim.value + step).clamp(0.2, 1.0);
      _dim.value = next;
    } else {
      final volume = widget.controller.player.state.volume / 100;
      next = (volume + step).clamp(0.0, 1.0);
      widget.controller.player.setVolume(next * 100);
    }
    _indicator.value =
        (kind: brightness ? _Kind.brightness : _Kind.volume, value: next);
    _end(DragEndDetails());
  }

  void _end(DragEndDetails _) {
    _hide?.cancel();
    _hide = Timer(const Duration(milliseconds: 800), () {
      _indicator.value = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: _wheel,
      child: Stack(
      fit: StackFit.expand,
      children: [
        ValueListenableBuilder(
          valueListenable: _dim,
          builder: (_, value, _) => IgnorePointer(
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 1 - value),
            ),
          ),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onDoubleTap: widget.onDoubleTap,
          onVerticalDragStart: _start,
          onVerticalDragUpdate: _update,
          onVerticalDragEnd: _end,
        ),
        ValueListenableBuilder(
          valueListenable: _indicator,
          builder: (_, level, _) => level == null
              ? const SizedBox.shrink()
              : IgnorePointer(child: _LevelBar(level)),
        ),
      ],
    ),
    );
  }
}

/// An upright bar at the side of the screen that is being dragged.
class _LevelBar extends StatelessWidget {
  const _LevelBar(this.level);

  final _Level level;

  @override
  Widget build(BuildContext context) {
    final brightness = level.kind == _Kind.brightness;
    return Align(
      alignment:
          brightness ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 24),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.black54,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            RotatedBox(
              quarterTurns: 3,
              child: SizedBox(
                width: 140,
                child: LinearProgressIndicator(
                  value: level.value,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                  color: Colors.white,
                  backgroundColor: Colors.white24,
                ),
              ),
            ),
            Icon(
              brightness
                  ? Icons.brightness_6
                  : level.value == 0
                      ? Icons.volume_off
                      : Icons.volume_up,
              color: Colors.white,
            ),
          ],
        ),
      ),
    );
  }
}
