import 'package:device_stream/ui/widgets/section_card.dart';
import 'package:device_stream/ui/widgets/transfer_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('transfer buttons form two columns on a normal phone', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 280,
              child: TransferActionGrid(
                children: [
                  for (final name in ['Photos', 'Videos', 'Music', 'Any files'])
                    TransferOutlineButton(label: name, icon: Icons.file_open, onPressed: () {}),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.getTopLeft(find.text('Photos')).dy,
        tester.getTopLeft(find.text('Videos')).dy);
    expect(tester.getTopLeft(find.text('Music')).dy,
        greaterThan(tester.getTopLeft(find.text('Photos')).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide receive actions share a row and narrow actions stack', (tester) async {
    for (final width in [420.0, 280.0]) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
        child: SizedBox(width: width, child: const TransferActionGrid(
          minColumnWidth: 176,
          children: [Text('Show QR code'), Text('Nearby')],
        )),
      ))));
      final first = tester.getTopLeft(find.text('Show QR code'));
      final second = tester.getTopLeft(find.text('Nearby'));
      if (width == 420) {
        expect(first.dy, second.dy);
        expect(second.dx, greaterThan(first.dx));
      } else {
        expect(second.dy, greaterThan(first.dy));
      }
    }
  });

  testWidgets('section headings use strong weight', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SectionCard(icon: Icons.send, title: 'Send files', children: []),
        ),
      ),
    );
    expect(tester.widget<Text>(find.text('Send files')).style?.fontWeight,
        FontWeight.w700);
  });
}
