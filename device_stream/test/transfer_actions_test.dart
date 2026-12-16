import 'package:device_stream/ui/widgets/section_card.dart';
import 'package:device_stream/ui/widgets/busy_button.dart';
import 'package:device_stream/ui/widgets/transfer_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('phone send actions center the filled scan button on its own row', (tester) async {
    for (final width in [280.0, 420.0]) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
        child: SizedBox(width: width, child: TransferActionGrid(
          centerIncompleteRow: true,
          children: [
            TransferOutlineButton(label: 'Show QR', icon: Icons.qr_code, onPressed: () {}),
            TransferOutlineButton(label: 'Nearby', icon: Icons.radar, onPressed: () {}),
            BusyButton(label: 'Scan to send', icon: Icons.qr_code_scanner, onPressed: () {}),
          ],
        )),
      ))));
      final outlined = find.byType(OutlinedButton);
      final scan = find.byType(FilledButton);
      expect(outlined, findsNWidgets(2));
      expect(scan, findsOneWidget);
      expect(tester.getCenter(outlined.first).dy, tester.getCenter(outlined.last).dy);
      expect(tester.getCenter(scan).dy, greaterThan(tester.getCenter(outlined.first).dy));
      expect(tester.getCenter(scan).dx,
        closeTo(tester.getCenter(find.byType(TransferActionGrid)).dx, .01));
      expect(tester.getSize(scan).width, closeTo(tester.getSize(outlined.first).width, .01));
      expect(tester.takeException(), isNull);
    }
  });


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
