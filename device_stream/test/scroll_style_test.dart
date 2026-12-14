import 'package:device_stream/ui/theme.dart';
import 'package:device_stream/ui/widgets/smooth_scroll.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dialog title matches shared section heading size', () {
    for (final brightness in Brightness.values) {
      final theme = appTheme(brightness);
      expect(theme.dialogTheme.titleTextStyle?.fontSize,
          theme.textTheme.titleMedium?.fontSize);
    }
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
