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
          content: SizedBox(width: 320, child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(padding: EdgeInsets.all(24), child: Text('Sender')),
              Flexible(child: MediaQuery(
                data: const MediaQueryData(padding: EdgeInsets.only(right: 16, top: 12)),
                child: EdgeScrollArea(
            builder: (context, controller) => ListView.builder(
              controller: controller, primary: false, shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: 30, itemBuilder: (_, index) => ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24), title: Text('File $index')),
            ),
          ))),
            ],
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
    final bar = tester.widget<RawScrollbar>(scroll);
    expect(bar.crossAxisMargin, 0);
    expect(bar.mainAxisMargin, 0);
    expect(MediaQuery.paddingOf(tester.element(scroll)), EdgeInsets.zero);
    expect(tester.widget<ListView>(find.byType(ListView)).padding, EdgeInsets.zero);
    expect(find.byType(Divider), findsNothing);
    expect(tester.getRect(scroll).right, tester.getRect(find.descendant(
      of: dialog, matching: find.byType(Material)).first).right);
    final action = tester.getCenter(find.text('Accept'));
    await tester.drag(find.byType(ListView), const Offset(0, -250));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('Accept')), action);
    expect(tester.takeException(), isNull);
  });
}
