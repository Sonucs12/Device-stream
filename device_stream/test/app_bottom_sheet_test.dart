import 'package:device_stream/ui/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shared sheet scrolls and dismisses from the top', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(onPressed: () => showAppBottomSheet<void>(
        context: context, initialHeight: 300,
        builder: (_) => ListView(
          primary: true,
          children: List.generate(30, (i) => ListTile(title: Text('Item $i'))),
        ),
      ), child: const Text('Open')),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.byType(DraggableScrollableSheet), findsOneWidget);
    final list = find.byType(ListView);
    await tester.drag(list, const Offset(0, -550));
    await tester.pumpAndSettle();
    expect(find.byType(DraggableScrollableSheet), findsOneWidget);
    // Return to the top without a fling closing the route.
    final position = tester.state<ScrollableState>(find.descendant(
      of: list, matching: find.byType(Scrollable)).first).position;
    position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.byType(DraggableScrollableSheet), findsOneWidget);
    await tester.drag(list, const Offset(0, 1000));
    await tester.pumpAndSettle();
    expect(find.byType(DraggableScrollableSheet), findsNothing);
  });
}
