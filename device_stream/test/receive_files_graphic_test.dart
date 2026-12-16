import 'package:device_stream/ui/widgets/receive_files_graphic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
