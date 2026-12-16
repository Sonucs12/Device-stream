import 'package:flutter/material.dart';

/// Theme-aware artwork shared by the phone and desktop receive card.
/// It is decorative; the existing receive actions supply accessibility labels.
class ReceiveFilesGraphic extends StatelessWidget {
  const ReceiveFilesGraphic({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 112,
      width: double.infinity,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: RepaintBoundary(
            child: CustomPaint(
              size: const Size(252, 100),
              painter: _ReceiveFilesPainter(Theme.of(context).colorScheme),
            ),
          ),
        ),
      ),
    ),
  );
}

class _ReceiveFilesPainter extends CustomPainter {
  const _ReceiveFilesPainter(this.colors);
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = Paint()..color = colors.primary
      ..style = PaintingStyle.stroke..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    final shell = Paint()..color = colors.secondaryContainer;
    final screen = Paint()..color = colors.surfaceContainerHighest;
    final accent = Paint()..color = colors.primary;
    final ink = Paint()..color = colors.onPrimary
      ..style = PaintingStyle.stroke..strokeWidth = 2
      ..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;

    // Monitor with a file on screen.
    final monitor = RRect.fromRectAndRadius(
      const Rect.fromLTWH(8, 15, 107, 70), const Radius.circular(7));
    canvas.drawRRect(monitor, shell);
    canvas.drawRRect(monitor, edge);
    canvas.drawRRect(RRect.fromRectAndRadius(
      const Rect.fromLTWH(15, 22, 93, 56), const Radius.circular(4)), screen);
    canvas.drawLine(const Offset(61.5, 85), const Offset(61.5, 95), edge);
    canvas.drawLine(const Offset(41, 95), const Offset(82, 95), edge);
    canvas.drawRRect(RRect.fromRectAndRadius(
      const Rect.fromLTWH(48, 33, 27, 34), const Radius.circular(4)), accent);
    canvas.drawLine(const Offset(54, 42), const Offset(69, 42), ink);
    canvas.drawLine(const Offset(54, 49), const Offset(69, 49), ink);
    canvas.drawLine(const Offset(54, 56), const Offset(64, 56), ink);

    // Dashed transfer direction between the two devices.
    for (var x = 122.0; x < 180; x += 10) {
      canvas.drawLine(Offset(x, 50), Offset(x + 5, 50), edge);
    }
    canvas.drawPath(Path()..moveTo(179, 44)..lineTo(186, 50)..lineTo(179, 56), edge);

    // Receiver with a download symbol.
    final phone = RRect.fromRectAndRadius(
      const Rect.fromLTWH(198, 5, 46, 90), const Radius.circular(10));
    canvas.drawRRect(phone, shell);
    canvas.drawRRect(phone, edge);
    canvas.drawRRect(RRect.fromRectAndRadius(
      const Rect.fromLTWH(204, 16, 34, 68), const Radius.circular(4)), screen);
    canvas.drawLine(const Offset(216, 11), const Offset(226, 11), edge);
    canvas.drawLine(const Offset(216, 89), const Offset(226, 89), edge);
    canvas.drawCircle(const Offset(221, 50), 13, accent);
    canvas.drawLine(const Offset(221, 42), const Offset(221, 57), ink);
    canvas.drawPath(Path()..moveTo(215, 51)..lineTo(221, 57)..lineTo(227, 51), ink);
  }

  @override
  bool shouldRepaint(covariant _ReceiveFilesPainter oldDelegate) =>
      oldDelegate.colors != colors;
}
