import 'package:flutter/material.dart';

import '../../models/device_kind.dart';
import 'device_art.dart';

/// Shows the two devices in stable positions. [reverse] changes the flow
/// direction, [bidirectional] advertises both directions while idle.
class ScreenShareGraphic extends StatelessWidget {
  const ScreenShareGraphic({
    super.key,
    this.source = DeviceKind.phone,
    this.viewer = DeviceKind.computer,
    this.active = false,
    this.reverse = false,
    this.bidirectional = false,
    this.height = 104,
  });

  final DeviceKind source, viewer;
  final bool active, reverse, bidirectional;
  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: height, width: double.infinity,
      child: Center(child: FittedBox(fit: BoxFit.scaleDown,
        child: RepaintBoundary(child: CustomPaint(
          size: const Size(252, 100),
          painter: _ScreenSharePainter(Theme.of(context).colorScheme, source, viewer, active, reverse, bidirectional),
        )),
      )),
    ),
  );
}

class _ScreenSharePainter extends CustomPainter {
  const _ScreenSharePainter(this.colors, this.source, this.viewer, this.active, this.reverse, this.bidirectional);
  final ColorScheme colors;
  final DeviceKind source, viewer;
  final bool active, reverse, bidirectional;

  @override
  void paint(Canvas canvas, Size size) {
    const left = Offset(46, 48), right = Offset(206, 48);
    final edge = active ? colors.primary : colors.outline;
    for (final (center, kind) in [(left, source), (right, viewer)]) {
      paintDevice(canvas, center, kind, edge: edge,
        shell: colors.surfaceContainerHighest, screen: colors.primaryContainer);
    }
    final line = Paint()..color = edge..style = PaintingStyle.stroke
      ..strokeWidth = 2..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    // The screen itself: a small monitor between the devices.
    final badge = Rect.fromCenter(center: const Offset(126, 48), width: 34, height: 26);
    canvas.drawRRect(RRect.fromRectAndRadius(badge, const Radius.circular(5)),
      Paint()..color = active ? colors.primary : colors.surfaceContainerHighest);
    final ink = Paint()..color = active ? colors.onPrimary : edge..style = PaintingStyle.stroke
      ..strokeWidth = 2..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(RRect.fromRectAndRadius(
      Rect.fromCenter(center: const Offset(126, 46), width: 18, height: 12), const Radius.circular(2)), ink);
    canvas.drawLine(const Offset(121, 56), const Offset(131, 56), ink);
    final leftEdge = source == DeviceKind.computer ? 92.0 : 76.0;
    final rightEdge = viewer == DeviceKind.computer ? 160.0 : 176.0;
    for (var x = leftEdge; x < 107; x += 7) {
      canvas.drawLine(Offset(x, 48), Offset((x + 4).clamp(leftEdge, 107).toDouble(), 48), line);
    }
    for (var x = 145.0; x < rightEdge; x += 7) {
      canvas.drawLine(Offset(x, 48), Offset((x + 4).clamp(145, rightEdge).toDouble(), 48), line);
    }
    if (!reverse || bidirectional) canvas.drawPath(Path()
      ..moveTo(rightEdge - 6, 43)..lineTo(rightEdge, 48)..lineTo(rightEdge - 6, 53), line);
    if (reverse || bidirectional) canvas.drawPath(Path()
      ..moveTo(leftEdge + 6, 43)..lineTo(leftEdge, 48)..lineTo(leftEdge + 6, 53), line);
  }

  @override
  bool shouldRepaint(covariant _ScreenSharePainter old) =>
      old.colors != colors || old.source != source || old.viewer != viewer || old.active != active || old.reverse != reverse || old.bidirectional != bidirectional;
}
