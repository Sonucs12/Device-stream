import 'package:flutter/material.dart';

import '../../models/device_kind.dart';
import 'device_art.dart';

/// The arrow always points toward this device, which receives the files.
class ReceiveFilesGraphic extends StatelessWidget {
  const ReceiveFilesGraphic({super.key, this.sender = DeviceKind.unknown, this.receiver});

  final DeviceKind sender;
  final DeviceKind? receiver;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 112, width: double.infinity,
      child: Center(child: FittedBox(fit: BoxFit.scaleDown,
        child: RepaintBoundary(child: CustomPaint(
          size: const Size(252, 100),
          painter: _ReceiveFilesPainter(Theme.of(context).colorScheme,
            sender, receiver ?? DeviceKind.local),
        )),
      )),
    ),
  );
}

class _ReceiveFilesPainter extends CustomPainter {
  const _ReceiveFilesPainter(this.colors, this.sender, this.receiver);
  final ColorScheme colors;
  final DeviceKind sender, receiver;

  @override
  void paint(Canvas canvas, Size size) {
    const left = Offset(56, 48), right = Offset(196, 48);
    for (final (center, kind) in [(left, sender), (right, receiver)]) {
      paintDevice(canvas, center, kind, edge: colors.primary,
        shell: colors.secondaryContainer, screen: colors.surfaceContainerHighest);
    }
    final accent = Paint()..color = colors.primary;
    final ink = Paint()..color = colors.onPrimary..style = PaintingStyle.stroke
      ..strokeWidth = 2..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    final arrow = Paint()..color = colors.primary..style = PaintingStyle.stroke
      ..strokeWidth = 1.8..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(RRect.fromRectAndRadius(
      Rect.fromCenter(center: left, width: 24, height: 30), const Radius.circular(4)), accent);
    for (final y in [-7.0, 0.0, 7.0]) {
      canvas.drawLine(left.translate(-6,y), left.translate(y == 7 ? 2 : 6,y), ink);
    }
    for (var x = 105.0; x < 142; x += 8) {
      canvas.drawLine(Offset(x,48), Offset(x+4,48), arrow);
    }
    canvas.drawPath(Path()..moveTo(142,42)..lineTo(149,48)..lineTo(142,54), arrow);
    canvas.drawCircle(right, 13, accent);
    canvas.drawLine(right.translate(0,-8), right.translate(0,7), ink);
    canvas.drawPath(Path()..moveTo(right.dx-6,right.dy+1)
      ..lineTo(right.dx,right.dy+7)..lineTo(right.dx+6,right.dy+1), ink);
  }

  @override
  bool shouldRepaint(covariant _ReceiveFilesPainter oldDelegate) =>
      oldDelegate.colors != colors || oldDelegate.sender != sender || oldDelegate.receiver != receiver;
}
