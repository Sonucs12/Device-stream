import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_stream/ui/widgets/section_card.dart';
import 'package:device_stream/ui/widgets/busy_button.dart';

void main() {
  testWidgets('compact header action preserves card spacing and touch target', (tester) async {
    var refreshed = false;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [
      const SectionCard(icon: Icons.send, title: 'Send files', children: [Text('Send body')]),
      SectionCard(icon: Icons.folder_open, title: 'Received files (0)',
        compactTrailing: true,
        trailing: BusyIconButton(icon: Icons.refresh, size: 23, tooltip: 'Refresh',
          onPressed: () { refreshed = true; }),
        children: const [Text('Receive body')],
      ),
    ]))));
    final cards = find.byType(SectionCard);
    final sendIcon = tester.getRect(find.byIcon(Icons.send));
    final receiveIcon = tester.getRect(find.byIcon(Icons.folder_open));
    final refresh = tester.getRect(find.byIcon(Icons.refresh));
    final send = tester.getRect(cards.first);
    final receive = tester.getRect(cards.last);
    expect(receiveIcon.top - receive.top, closeTo(sendIcon.top - send.top, 0.1));
    expect(tester.getTopLeft(find.text('Receive body')).dy - receive.top,
      closeTo(tester.getTopLeft(find.text('Send body')).dy - send.top, 0.1));
    expect(refresh.center.dy, closeTo(receiveIcon.center.dy, 1));
    expect(receive.right - refresh.right, closeTo(receiveIcon.left - receive.left, 1));
    expect(tester.getSize(find.byType(IconButton)), const Size(48, 48));
    await tester.tap(find.byTooltip('Refresh'));
    expect(refreshed, isTrue);
    expect(tester.takeException(), isNull);
  });
}
