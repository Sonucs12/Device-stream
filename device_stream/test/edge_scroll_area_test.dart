import 'package:device_stream/ui/widgets/edge_scroll_area.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('dialog scrollbar is at edge and only content scrolls', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(onPressed: () => showDialog<void>(
        context: context, builder: (_) => AlertDialog(
          title: const Text('Incoming files'),
          contentPadding: EdgeInsets.zero,
          content: SizedBox(width: 320, child: EdgeScrollArea(
            builder: (context, controller) => ListView.builder(
              controller: controller, primary: false, shrinkWrap: true,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              itemCount: 30, itemBuilder: (_, index) => ListTile(title: Text('File $index')),
            ),
          )),
          actions: [TextButton(onPressed: () {}, child: const Text('Accept'))],
        ),
      ), child: const Text('Open')),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final scroll = find.byType(RawScrollbar);
    final dialog = find.byType(Dialog);
    expect(scroll, findsOneWidget);
    expect(tester.getRect(scroll).right, tester.getRect(find.descendant(
      of: dialog, matching: find.byType(Material)).first).right);
    final action = tester.getCenter(find.text('Accept'));
    await tester.drag(find.byType(ListView), const Offset(0, -250));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('Accept')), action);
    expect(tester.takeException(), isNull);
  });
}
