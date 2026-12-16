import 'package:device_stream/ui/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('sheet fits short content and does not expand on an upward pull', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(onPressed: () => showAppBottomSheet<void>(
        context: context,
        builder: (_) => const SingleChildScrollView(
          child: SizedBox(height: 100, child: Center(child: Text('Short content'))),
        ),
      ), child: const Text('Open')),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    final height = tester.getSize(sheet).height;
    expect(height, greaterThanOrEqualTo(100));
    expect(height, lessThan(200));
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(height, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('long content opens capped, scrolls, then dismisses in one pull', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(onPressed: () => showAppBottomSheet<void>(
        context: context,
        builder: (_) => ListView(
          shrinkWrap: true,
          children: List.generate(30, (i) => ListTile(title: Text('Item $i'))),
        ),
      ), child: const Text('Open')),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    final list = find.byType(ListView);
    final height = tester.getSize(sheet).height;
    expect(height, greaterThan(450));
    expect(height, lessThanOrEqualTo(540.1));
    await tester.drag(list, const Offset(0, -400));
    await tester.pumpAndSettle();
    final position = tester.state<ScrollableState>(find.descendant(
      of: list, matching: find.byType(Scrollable)).first).position;
    expect(position.pixels, greaterThan(0));
    expect(tester.getSize(sheet).height, closeTo(height, 1));
    position.jumpTo(0);
    await tester.pumpAndSettle();
    final top = tester.getTopLeft(sheet).dy;
    final short = await tester.startGesture(tester.getCenter(list));
    // The first move crosses Flutter's touch slop and wins the gesture
    // arena. A subsequent move delivers the actual scroll overshoot.
    await short.moveBy(const Offset(0, 30), timeStamp: const Duration(milliseconds: 50));
    await tester.pump();
    await short.moveBy(const Offset(0, 55), timeStamp: const Duration(milliseconds: 350));
    await tester.pump();
    // Once the gesture is recognized, the sheet travels the same distance
    // as the finger, not the eased fraction of its opening animation.
    expect(tester.getTopLeft(sheet).dy - top, closeTo(55, 2));
    await short.moveBy(const Offset(0, 35), timeStamp: const Duration(milliseconds: 500));
    await tester.pump();
    expect(tester.getTopLeft(sheet).dy - top, closeTo(90, 2));
    await short.up(timeStamp: const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(sheet).dy, closeTo(top, 1));
    final long = await tester.startGesture(tester.getCenter(list));
    await long.moveBy(const Offset(0, 40), timeStamp: const Duration(milliseconds: 100));
    await tester.pump();
    await long.moveBy(const Offset(0, 300), timeStamp: const Duration(milliseconds: 500));
    await tester.pump();
    expect(sheet, findsOneWidget);
    expect(tester.getTopLeft(sheet).dy, greaterThan(top));
    await long.up(timeStamp: const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
