import 'package:flutter/material.dart';

import '../../models/device_kind.dart';

/// Shared device silhouettes for Ecosystem and Receive files.
/// [center] is the center of the screen, not the stand.
void paintDevice(Canvas canvas, Offset center, DeviceKind kind, {
  required Color edge, required Color shell, required Color screen,
}) {
  final outline = Paint()..color = edge;
  final body = Paint()..color = shell;
  final display = Paint()..color = screen;
  RRect frame(double width, double height, double radius) =>
      RRect.fromRectAndRadius(Rect.fromCenter(center: center, width: width, height: height), Radius.circular(radius));
  if (kind == DeviceKind.phone) {
    canvas.drawRRect(frame(44, 84, 8), outline);
    canvas.drawRRect(frame(39, 79, 6), body);
    canvas.drawRRect(frame(32, 64, 3), display);
    canvas.drawCircle(center.translate(0, -36), 1.5, outline);
  } else if (kind == DeviceKind.computer) {
    canvas.drawRRect(frame(88, 60, 5), outline);
    canvas.drawRRect(frame(82, 54, 3), display);
    final x = center.dx, y = center.dy + 30;
    canvas.drawPath(Path()..moveTo(x-44,y)..lineTo(x-55,y+9)
      ..lineTo(x+55,y+9)..lineTo(x+44,y)..close(), outline);
  } else {
    // An older peer has not reported a type. Avoid guessing by its name.
    canvas.drawRRect(frame(54, 68, 8), outline);
    canvas.drawRRect(frame(48, 62, 6), body);
    canvas.drawRRect(frame(40, 52, 4), display);
  }
}
