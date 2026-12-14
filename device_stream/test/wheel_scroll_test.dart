import 'package:device_stream/ui/widgets/page_body.dart';
import 'package:device_stream/ui/widgets/smooth_scroll.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<ScrollPosition> mountPage(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
      scrollBehavior: AppScrollBehavior(),
      home: Scaffold(
        body: PageBody(title: 'Settings', children: [SizedBox(height: 3000)]),
      ),
    ));
    return tester.state<ScrollableState>(find.byType(Scrollable)).position;
  }

  Future<void> wheel(WidgetTester tester, double delta) {
    return tester.sendEventToBinding(PointerScrollEvent(
      kind: PointerDeviceKind.mouse,
      position: tester.getCenter(find.byType(SingleChildScrollView)),
      scrollDelta: Offset(0, delta),
    ));
  }

  testWidgets('rapid wheel input accumulates without jumping', (tester) async {
    final position = await mountPage(tester);
    await wheel(tester, 120);
    await wheel(tester, 120);
    expect(position.pixels, 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(position.pixels, greaterThan(0));
    expect(position.pixels, lessThan(240));
    await wheel(tester, 60);
    await tester.pumpAndSettle();
    expect(position.pixels, closeTo(300, 0.5));
  });

  testWidgets('reversing wheel direction drops the previous queued movement',
      (tester) async {
    final position = await mountPage(tester);
    position.jumpTo(300);
    await wheel(tester, 240);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final before = position.pixels;
    await wheel(tester, -60);
    await tester.pump(const Duration(milliseconds: 16));
    expect(position.pixels, lessThan(before));
    await tester.pumpAndSettle();
    expect(position.pixels, closeTo(before - 60, 0.5));
  });

  testWidgets('wheel settles at the scroll boundary and releases its ticker',
      (tester) async {
    final position = await mountPage(tester);
    position.jumpTo(position.maxScrollExtent - 20);
    await wheel(tester, 180);
    await tester.pumpAndSettle();
    expect(position.pixels, closeTo(position.maxScrollExtent, 0.5));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
