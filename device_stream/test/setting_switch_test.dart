import 'package:device_stream/ui/widgets/setting_switch.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('description stays four pixels below title', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingSwitch(
            title: 'Bluetooth mode',
            description: 'Turn on when there is no Wi-Fi.',
            value: false,
            onChanged: (_) {},
          ),
        ),
      ),
    );

    final title = tester.getRect(find.text('Bluetooth mode'));
    final description =
        tester.getRect(find.text('Turn on when there is no Wi-Fi.'));
    final toggle = tester.getRect(find.byType(Switch));
    expect(description.top - title.bottom, 4);
    expect(description.left, title.left);
    expect(tester.widget<Text>(find.text('Bluetooth mode')).style?.height, 1.3);
    expect(tester.widget<Text>(find.text('Turn on when there is no Wi-Fi.')).style?.height, 1.25);
    expect(toggle.center.dy, closeTo(title.center.dy, 1));
  });

  testWidgets('long descriptions wrap without overlapping the switch',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 260,
              child: SettingSwitch(
                title: 'Use mobile data for app updates',
                description: 'Ask before downloading an update over mobile data '
                    'or a metered connection.',
                value: false,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final description = tester.getRect(find.text(
      'Ask before downloading an update over mobile data or a metered connection.',
    ));
    final toggle = tester.getRect(find.byType(Switch));
    expect(description.right, lessThan(toggle.left));
    final titleFinder = find.text('Use mobile data for app updates');
    final titleWidget = tester.widget<Text>(titleFinder);
    final context = tester.element(titleFinder);
    final painter = TextPainter(
      text: TextSpan(text: titleWidget.data, style: DefaultTextStyle.of(context).style.merge(titleWidget.style)),
      textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context), maxLines: 1,
    )..layout();
    final firstLineCenter = tester.getTopLeft(titleFinder).dy + painter.height / 2;
    painter.dispose();
    expect(toggle.center.dy, closeTo(firstLineCenter, 1));
  });

  testWidgets('title remains tappable without a description', (tester) async {
    bool? changed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingSwitch(
            title: 'Show in Nearby devices',
            value: false,
            onChanged: (value) => changed = value,
          ),
        ),
      ),
    );
    expect(tester.getCenter(find.text('Show in Nearby devices')).dy,
      closeTo(tester.getCenter(find.byType(Switch)).dy, .1));
    await tester.tap(find.text('Show in Nearby devices'));
    expect(changed, isTrue);
  });
}
