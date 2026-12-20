import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/remote_control_controller.dart';
import '../../core/trackpad_gestures.dart';
import '../widgets/control_keys_sheet.dart';
import '../widgets/dialog_details.dart';
import '../widgets/settings_sheet.dart';

Future<void> openTrackpad(BuildContext context, RemoteControlController control, String peer, {
  double speed = 1,
  ValueChanged<double>? onSpeedChanged,
}) async {
  if (control.state.value != RemoteControlState.off) return;
  final navigator = Navigator.of(context);
  control.request(pad: true);
  if (control.state.value == RemoteControlState.requesting) {
    final dialog = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DeviceApprovalDialog(
        title: 'Trackpad access',
        icon: Icons.touch_app_outlined,
        deviceName: peer,
        instructions: 'Allow remote control on the computer to use this phone as a trackpad.',
        onCancel: control.stop,
      ),
    );
    void checkAnswer() {
      if (control.state.value != RemoteControlState.requesting && dialog.isActive) {
        navigator.removeRoute(dialog);
      }
    }
    control.state.addListener(checkAnswer);
    try {
      await navigator.push(dialog);
    } finally {
      control.state.removeListener(checkAnswer);
    }
  }
  if (!control.pad) return;
  if (!context.mounted || !navigator.mounted || !control.controlling) {
    control.stop();
    return;
  }
  await navigator.push(MaterialPageRoute<void>(
    builder: (_) => TrackpadScreen(control: control, peer: peer,
      speed: speed, onSpeedChanged: onSpeedChanged),
  ));
}

/// The phone as a laptop trackpad. Watch the laptop; this page only sends touches.
class TrackpadScreen extends StatefulWidget {
  const TrackpadScreen({super.key, required this.control, required this.peer,
    this.speed = 1, this.onSpeedChanged});
  final double speed;
  final ValueChanged<double>? onSpeedChanged;
  final RemoteControlController control;
  final String peer;

  @override
  State<TrackpadScreen> createState() => _TrackpadScreenState();
}

class _TrackpadScreenState extends State<TrackpadScreen> with SingleTickerProviderStateMixin {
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
  late double _speed = widget.speed;
  late final _contacts = _Contacts(this);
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
    if (!mounted || _c.controlling) return;
    final page = ModalRoute.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && page != null && page.isActive) page.navigator?.removeRoute(page);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _queueMove(double dx, double dy) {
    _dx += dx * _speed;
    _dy += dy * _speed;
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
    _contacts.dispose();
    _left.dispose();
    _right.dispose();
    // Leaving the page ends control; wait until the tree is no longer locked.
    if (_c.pad && _c.controlling) scheduleMicrotask(_c.stop);
    super.dispose();
  }

  Future<void> _settings() async {
    await showSettingsSheet(
      context,
      icon: Icons.settings_outlined,
      title: 'Trackpad settings',
      dismissListenable: _c.state,
      shouldDismiss: () => !_c.controlling,
      children: (_) => [
        StatefulBuilder(builder: (context, update) {
          void change(double value) => update(() => _speed = value);
          final colors = Theme.of(context).colorScheme;
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(child: Text('Pointer speed')),
              Text('${_speed.toStringAsFixed(1)}×', style: TextStyle(
                color: colors.primary, fontWeight: FontWeight.w600)),
            ]),
            Slider(value: _speed, min: .5, max: 3, divisions: 25,
              label: '${_speed.toStringAsFixed(1)}×', onChanged: change,
              onChangeEnd: widget.onSpeedChanged),
            const Row(mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [Text('Slow'), Text('Fast')]),
            const SizedBox(height: 12),
            const Text('Adjust how far the pointer moves when you slide your finger.'),
            TextButton(onPressed: () {
              change(1);
              widget.onSpeedChanged?.call(1);
            }, child: const Text('Reset to default')),
          ]);
        }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Trackpad'),
        actions: [
          IconButton(tooltip: 'Keyboard and buttons', icon: const Icon(Icons.keyboard_outlined),
            onPressed: () => showControlKeys(context, _c)),
          IconButton(tooltip: 'Trackpad settings', icon: const Icon(Icons.settings_outlined),
            onPressed: _settings),
        ],
      ),
      body: SafeArea(child: Material(
        color: colors.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colors.outlineVariant)),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          Expanded(child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) {
              _contacts.point(e.pointer, e.localPosition);
              _gestures.down(e.pointer, e.localPosition);
            },
            onPointerMove: (e) {
              _contacts.point(e.pointer, e.localPosition);
              _gestures.move(e.pointer, e.localPosition);
            },
            onPointerUp: (e) {
              _contacts.lift(e.pointer);
              _gestures.up(e.pointer);
            },
            onPointerCancel: (e) {
              _contacts.lift(e.pointer);
              _gestures.cancel(e.pointer);
            },
            child: Stack(fit: StackFit.expand, children: [
              RepaintBoundary(child: _PadSurface(peer: widget.peer)),
              RepaintBoundary(child: CustomPaint(painter: _TouchPainter(_contacts, colors.primary))),
            ]),
          )),
          const Divider(height: 1),
          SizedBox(height: MediaQuery.sizeOf(context).height < 480 ? 56 : 84,
            child: Row(children: [
              Expanded(child: _PadButton(left: true, pressed: _left,
                onChanged: (v) => _hold('l', v))),
              const VerticalDivider(width: 1, indent: 14, endIndent: 14),
              Expanded(child: _PadButton(left: false, pressed: _right,
                onChanged: (v) => _hold('r', v))),
            ])),
        ]),
      )),
    );
  }
}

class _PadSurface extends StatelessWidget {
  const _PadSurface({required this.peer});
  final String peer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hint = theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant);
    Widget gesture(IconData icon, String label) => Expanded(child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [Icon(icon, size: 21), const SizedBox(height: 5),
        Text(label, style: hint, textAlign: TextAlign.center, maxLines: 1,
          overflow: TextOverflow.ellipsis)],
    ));
    return CustomPaint(
      painter: _Texture(colors.onSurface.withValues(alpha: .09)),
      child: LayoutBuilder(builder: (context, size) {
        final height = size.maxHeight / MediaQuery.textScalerOf(context).scale(1);
        return Stack(children: [
          Positioned(top: 14, left: 16, right: 16, child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.circle, size: 7, color: colors.primary),
              const SizedBox(width: 6),
              Flexible(child: Text('Connected · $peer', style: hint,
                maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
          )),
          if (height > 155) Center(child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.ads_click_rounded, size: height > 280 ? 64 : 36,
                color: colors.primary.withValues(alpha: .45)),
              const SizedBox(height: 12),
              Text('Slide to move · Tap to click', style: hint),
            ],
          )),
          if (height > 280) Positioned(left: 8, right: 8, bottom: 18,
            child: IconTheme(
              data: IconThemeData(color: colors.onSurfaceVariant),
              child: Row(children: [
                gesture(Icons.swap_vert_rounded, 'Scroll'),
                gesture(Icons.pinch_outlined, 'Pinch zoom'),
                gesture(Icons.swipe_rounded, 'Switch apps'),
              ]),
            )),
        ]);
      }),
    );
  }
}

class _Texture extends CustomPainter {
  const _Texture(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (double y = 5; y < size.height; y += 10) {
      for (double x = 5; x < size.width; x += 10) {
        canvas.drawCircle(Offset(x, y), .8, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Texture old) => color != old.color;
}

// Only the transparent contact layer repaints during movement and release.
class _Contacts extends ChangeNotifier {
  _Contacts(TickerProvider vsync)
      : fade = AnimationController(vsync: vsync, duration: const Duration(milliseconds: 180)) {
    fade.addListener(notifyListeners);
  }

  final AnimationController fade;
  final active = <int, Offset>{};
  final fading = <Offset>[];

  void point(int id, Offset point) {
    active[id] = point;
    notifyListeners();
  }

  void lift(int id) {
    final position = active.remove(id);
    if (position == null) return;
    if (!fade.isAnimating) fading.clear();
    fading.add(position);
    fade.forward(from: 0).whenComplete(fading.clear);
  }

  @override
  void dispose() {
    fade.dispose();
    super.dispose();
  }
}

class _TouchPainter extends CustomPainter {
  _TouchPainter(this.contacts, this.color) : super(repaint: contacts);
  final _Contacts contacts;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final paint = Paint();
    void draw(Offset point, double alpha) {
      paint.style = PaintingStyle.fill;
      canvas.drawCircle(point, 29, paint..color = color.withValues(alpha: .16 * alpha));
      canvas.drawCircle(point, 6, paint..color = color.withValues(alpha: alpha));
      paint.style = PaintingStyle.stroke;
      canvas.drawCircle(point, 29, paint..color = color.withValues(alpha: .56 * alpha));
    }
    for (final point in contacts.active.values) {
      draw(point, 1);
    }
    for (final point in contacts.fading) {
      draw(point, 1 - contacts.fade.value);
    }
  }

  @override
  bool shouldRepaint(_TouchPainter old) => old.contacts != contacts || old.color != color;
}

class _PadButton extends StatelessWidget {
  const _PadButton({required this.left, required this.pressed, required this.onChanged});
  final bool left;
  final ValueListenable<bool> pressed;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      onTap: () { onChanged(true); onChanged(false); },
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => onChanged(true),
        onPointerUp: (_) => onChanged(false),
        onPointerCancel: (_) => onChanged(false),
        child: ValueListenableBuilder<bool>(
          valueListenable: pressed,
          builder: (context, down, child) => AnimatedContainer(
            duration: Duration(milliseconds: down ? 45 : 140),
            alignment: Alignment.center,
            color: down ? colors.primaryContainer : colors.surfaceContainerHighest,
            child: child,
          ),
          child: FittedBox(fit: BoxFit.scaleDown, child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CustomPaint(size: const Size(18, 24), painter: _MouseIcon(left, colors.primary)),
              const SizedBox(height: 5),
              Text(left ? 'Left click' : 'Right click', style: Theme.of(context).textTheme.labelMedium),
            ],
          )),
        ),
      ),
    );
  }
}

class _MouseIcon extends CustomPainter {
  const _MouseIcon(this.left, this.color);
  final bool left;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8));
    final paint = Paint()..color = color..strokeWidth = 1.5;
    canvas.drawRRect(shape, paint..style = PaintingStyle.stroke);
    canvas.drawLine(const Offset(0, 10), const Offset(18, 10), paint);
    canvas.clipRRect(shape);
    canvas.drawRect(Rect.fromLTWH(left ? 0 : 9, 0, 9, 10), paint..style = PaintingStyle.fill);
  }

  @override
  bool shouldRepaint(_MouseIcon old) => old.left != left || old.color != color;
}
