import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/remote_control_controller.dart';
import '../../core/trackpad_gestures.dart';
import '../widgets/control_keys_sheet.dart';

/// Opens the trackpad page and asks the PC to allow control.
void openTrackpad(BuildContext context, RemoteControlController control, String peer) {
  control.request(pad: true);
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => TrackpadScreen(control: control, peer: peer),
  ));
}

/// The phone as a laptop trackpad. Watch the laptop; this page only sends touches.
class TrackpadScreen extends StatefulWidget {
  const TrackpadScreen({super.key, required this.control, required this.peer});
  final RemoteControlController control;
  final String peer;

  @override
  State<TrackpadScreen> createState() => _TrackpadScreenState();
}

class _TrackpadScreenState extends State<TrackpadScreen> {
  late final TrackpadGestures _gestures = TrackpadGestures(
    onMove: _queueMove,
    onButton: (button, action) {
      _flushMove();
      widget.control.sendButton(button, action);
      if (action == 'c') HapticFeedback.selectionClick();
    },
    onScroll: (n) => _queueScroll(n),
    onZoom: (n) => _queueZoom(n),
    onKey: (key) {
      HapticFeedback.mediumImpact();
      widget.control.sendKey(key);
    },
  );
  final _clock = Stopwatch()..start();
  double _dx = 0, _dy = 0, _scroll = 0, _zoom = 0;
  int _sentMove = 0, _sentScroll = 0, _sentZoom = 0;
  Timer? _flush;
  final _left = ValueNotifier(false), _right = ValueNotifier(false);

  RemoteControlController get _c => widget.control;

  @override
  void initState() {
    super.initState();
    _c.state.addListener(_changed);
  }

  void _changed() {
    if (_c.state.value == RemoteControlState.off && mounted) Navigator.of(context).maybePop();
  }

  void _queueMove(double dx, double dy) {
    _dx += dx;
    _dy += dy;
    if (_clock.elapsedMilliseconds - _sentMove >= 12) {
      _flushMove();
    } else {
      _flush ??= Timer(const Duration(milliseconds: 12), _flushAll);
    }
  }

  void _flushMove() {
    if (_dx == 0 && _dy == 0) return;
    _sentMove = _clock.elapsedMilliseconds;
    _c.sendRelative(_dx, _dy);
    _dx = _dy = 0;
  }

  void _queueScroll(double n) {
    _scroll += n;
    if (_clock.elapsedMilliseconds - _sentScroll >= 40 && _scroll.abs() >= 0.05) {
      _sentScroll = _clock.elapsedMilliseconds;
      _c.sendScrollHere(_scroll);
      _scroll = 0;
    }
  }

  void _queueZoom(double n) {
    _zoom += n;
    if (_clock.elapsedMilliseconds - _sentZoom >= 60 && _zoom.abs() >= 0.1) {
      _sentZoom = _clock.elapsedMilliseconds;
      _c.sendZoom(_zoom);
      _zoom = 0;
    }
  }

  void _flushAll() {
    _flush = null;
    _flushMove();
  }

  void _hold(String button, bool down) {
    final held = button == 'l' ? _left : _right;
    if (held.value == down) return;
    held.value = down;
    _c.sendButton(button, down ? 'd' : 'u');
    if (down) HapticFeedback.selectionClick();
  }

  @override
  void dispose() {
    _c.state.removeListener(_changed);
    _flush?.cancel();
    _flushMove();
    _gestures.release();
    if (_left.value) _c.sendButton('l', 'u');
    if (_right.value) _c.sendButton('r', 'u');
    _left.dispose();
    _right.dispose();
    // Leaving the page ends control; wait until the tree is no longer locked.
    scheduleMicrotask(_c.stop);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Trackpad · ${widget.peer}', maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          ValueListenableBuilder<RemoteControlState>(
            valueListenable: _c.state,
            builder: (context, state, _) => state == RemoteControlState.controlling
                ? IconButton(tooltip: 'Keyboard and buttons', icon: const Icon(Icons.keyboard_outlined),
                    onPressed: () => showControlKeys(context, _c))
                : const SizedBox.shrink(),
          ),
        ],
      ),
      body: ValueListenableBuilder<RemoteControlState>(
        valueListenable: _c.state,
        builder: (context, state, _) {
          if (state != RemoteControlState.controlling) {
            return Center(child: Column(mainAxisSize: MainAxisSize.min, spacing: 16, children: [
              const CircularProgressIndicator(),
              Text('Waiting for ${widget.peer} to allow control…'),
              OutlinedButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Cancel')),
            ]));
          }
          return SafeArea(child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(spacing: 12, children: [
              Expanded(child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (e) => _gestures.down(e.pointer, e.localPosition),
                onPointerMove: (e) => _gestures.move(e.pointer, e.localPosition),
                onPointerUp: (e) => _gestures.up(e.pointer),
                onPointerCancel: (e) => _gestures.cancel(e.pointer),
                child: const _PadSurface(),
              )),
              Row(spacing: 12, children: [
                Expanded(child: _PadButton(label: 'Left click', pressed: _left, onChanged: (v) => _hold('l', v))),
                Expanded(child: _PadButton(label: 'Right click', pressed: _right, onChanged: (v) => _hold('r', v))),
              ]),
            ]),
          ));
        },
      ),
    );
  }
}

/// The touch area; it never rebuilds while fingers move.
class _PadSurface extends StatelessWidget {
  const _PadSurface();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return RepaintBoundary(child: DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Slide to move the pointer\nTap to click, tap then drag to hold\n'
          'Two fingers: scroll, pinch, tap for right click\nThree fingers: swipe to switch windows',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
        ),
      )),
    ));
  }
}

/// A button that reports press and release, so it can hold a mouse button.
class _PadButton extends StatelessWidget {
  const _PadButton({required this.label, required this.pressed, required this.onChanged});
  final String label;
  final ValueListenable<bool> pressed;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.titleMedium;
    return Listener(
      onPointerDown: (_) => onChanged(true),
      onPointerUp: (_) => onChanged(false),
      onPointerCancel: (_) => onChanged(false),
      child: ValueListenableBuilder<bool>(
        valueListenable: pressed,
        builder: (_, down, _) => Container(
          height: 64,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: down ? colors.primary : colors.secondaryContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(label, style: style?.copyWith(
            color: down ? colors.onPrimary : colors.onSecondaryContainer)),
        ),
      ),
    );
  }
}
