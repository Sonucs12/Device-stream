import 'package:device_stream/ui/widgets/receive_files_graphic.dart';
import 'package:flutter/material.dart';
import 'package:device_stream/models/device_kind.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('device types change the receive painter without changing its layout', (tester) async {
    CustomPainter? previous;
    for (final (sender, receiver) in [
      (DeviceKind.phone, DeviceKind.phone),
      (DeviceKind.computer, DeviceKind.phone),
      (DeviceKind.computer, DeviceKind.computer),
      (DeviceKind.unknown, DeviceKind.computer),
    ]) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ReceiveFilesGraphic(
        sender: sender, receiver: receiver,
      ))));
      final art = find.descendant(of: find.byType(ReceiveFilesGraphic), matching: find.byType(CustomPaint));
      final painter = tester.widget<CustomPaint>(art).painter!;
      if (previous != null) expect(painter.shouldRepaint(previous), isTrue);
      previous = painter;
      expect(tester.getSize(find.byType(ReceiveFilesGraphic)).height, 112);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('receive illustration fits narrow and wide cards without overflow', (tester) async {
    for (final width in [160.0, 760.0]) {
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: width, child: const ReceiveFilesGraphic()),
          )),
        ));
        final graphic = find.byType(ReceiveFilesGraphic);
        expect(graphic, findsOneWidget);
        final art = find.descendant(of: graphic, matching: find.byType(CustomPaint));
        expect(art, findsOneWidget);
        expect(tester.getSize(graphic), Size(width, 112));
        expect(tester.takeException(), isNull);
      }
    }
  });
}
