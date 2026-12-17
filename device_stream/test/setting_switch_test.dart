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
    expect(tester.widget<Text>(find.text('Turn on when there is no Wi-Fi.')).style?.height, 1.4);
    expect(toggle.top, closeTo(title.top, 3));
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
    expect(toggle.top, closeTo(tester.getTopLeft(find.text('Use mobile data for app updates')).dy, 3));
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
