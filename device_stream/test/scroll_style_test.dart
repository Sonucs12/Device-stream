import 'package:device_stream/ui/theme.dart';
import 'package:device_stream/ui/widgets/heading_style.dart';
import 'package:device_stream/ui/widgets/page_body.dart';
import 'package:device_stream/ui/widgets/smooth_scroll.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dialog title matches shared section heading size', () {
    for (final brightness in Brightness.values) {
      final theme = appTheme(brightness);
      final shared = headingStyle(theme.textTheme, theme.colorScheme);
      final dialog = theme.dialogTheme.titleTextStyle;
      expect(dialog?.fontSize, shared.fontSize);
      expect(dialog?.fontWeight, shared.fontWeight);
      expect(dialog?.color, shared.color);
    }
  });

  testWidgets('shared pages use compact mobile insets and keep desktop spacing', (tester) async {
    for (final platform in [TargetPlatform.android, TargetPlatform.iOS, TargetPlatform.windows]) {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(platform: platform),
        themeAnimationDuration: Duration.zero,
        home: const Scaffold(body: PageBody(
          title: 'DeviceStream', children: [Text('Content')],
        )),
      ));
      await tester.pumpAndSettle();
      final scroll = tester.widget<SingleChildScrollView>(find.byType(SingleChildScrollView));
      expect(scroll.padding, EdgeInsets.symmetric(
        horizontal: platform == TargetPlatform.windows ? 16 : 12, vertical: 20,
      ));
      expect(find.text('DeviceStream'), findsOneWidget);
      expect(find.text(''), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('short shared pages fill a loose viewport and bounce from empty space', (tester) async {
    const bodyKey = ValueKey('body');
    const contentKey = ValueKey('short-card');
    await tester.pumpWidget(MaterialApp(
      scrollBehavior: const AppScrollBehavior(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            key: bodyKey,
            width: 360,
            height: 440,
            child: Align(
              alignment: Alignment.topLeft,
              child: PageBody(
                title: 'Watch',
                children: [SizedBox(key: contentKey, height: 60, child: Text('Nearby devices'))],
              ),
            ),
          ),
        ),
        bottomNavigationBar: const SizedBox(height: 56, child: Text('Navigation')),
      ),
    ));
    final viewport = find.byType(SingleChildScrollView);
    expect(tester.getRect(viewport), tester.getRect(find.byKey(bodyKey)));
    final original = tester.getTopLeft(find.byKey(contentKey));
    final nav = tester.getTopLeft(find.text('Navigation'));
    final bounds = tester.getRect(viewport);
    final gesture = await tester.startGesture(Offset(bounds.center.dx, bounds.bottom - 40));
    await gesture.moveBy(const Offset(0, 80));
    await tester.pump();
    await gesture.moveBy(const Offset(0, 70));
    await tester.pump();
    expect(tester.getTopLeft(find.byKey(contentKey)).dy, greaterThan(original.dy));
    expect(tester.getTopLeft(find.text('Navigation')), nav);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(contentKey)).dy, closeTo(original.dy, 0.1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('tall pages retain normal scrolling', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      scrollBehavior: AppScrollBehavior(),
      home: Scaffold(body: SizedBox(height: 400, child: PageBody(
        title: 'Settings', children: [SizedBox(height: 1000, child: Text('Settings content'))],
      ))),
    ));
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(scroll.position.pixels, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('short pages also move when swiped', (tester) async {
    await tester.pumpWidget(MaterialApp(
      scrollBehavior: const AppScrollBehavior(),
      home: const Scaffold(body: SingleChildScrollView(
        child: SizedBox(height: 100, child: Text('Short page')),
      )),
    ));
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scroll.position.physics.shouldAcceptUserOffset(scroll.position), isTrue);
    expect(tester.takeException(), isNull);
  });
}
