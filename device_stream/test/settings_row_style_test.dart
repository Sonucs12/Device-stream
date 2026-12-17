import 'package:device_stream/ui/theme.dart';
import 'package:device_stream/ui/widgets/setting_switch.dart';
import 'package:device_stream/ui/widgets/settings_row_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('title-only and described switches use the same shared title style', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [
      SettingSwitch(title: 'Allow downloads', description: 'Allow this device to save shared files.',
        value: false, onChanged: (_) {}),
      SettingSwitch(title: 'Auto-sync screenshots', value: true, onChanged: (_) {}),
    ]))));
    final a = find.text('Allow downloads');
    final b = find.text('Auto-sync screenshots');
    expect(tester.widget<Text>(a).style, settingsRowTitleStyle(tester.element(a)));
    expect(tester.widget<Text>(b).style, tester.widget<Text>(a).style);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings switches and edit rows share medium-weight typography',
      (tester) async {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      final theme = appTheme(brightness);
      var changed = false;
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        themeAnimationDuration: Duration.zero,
        home: Scaffold(body: Builder(builder: (context) => Column(
          children: [
            ListTile(
              title: Text('Device name', style: settingsRowTitleStyle(context)),
              subtitle: Text('Android phone',
                style: settingsRowSubtitleStyle(context)),
              trailing: const Icon(Icons.edit),
              onTap: () {},
            ),
            SettingSwitch(
              title: 'Bluetooth mode',
              description: 'Stream without Wi-Fi.',
              value: false,
              onChanged: (value) => changed = value,
            ),
          ],
        ))),
      ));
      await tester.pumpAndSettle();
      Text text(String value) => tester.widget<Text>(find.byWidgetPredicate(
        (widget) => widget is Text && widget.data == value,
      ));
      final title = text('Device name').style;
      expect(title?.fontWeight, FontWeight.w500);
      expect(title?.fontSize, 16);
      expect(title?.letterSpacing, 0);
      expect(title?.height, 1.3);
      expect(title?.color, theme.colorScheme.onSurface);
      expect(text('Bluetooth mode').style, title);
      final scale = tester.widget<Transform>(find.ancestor(
        of: find.byType(Switch),
        matching: find.byWidgetPredicate((widget) =>
          widget is Transform && widget.transform.entry(1, 1) == 0.92),
      ).first);
      expect(scale.transform.entry(0, 0), 1);
      expect(scale.transformHitTests, isFalse);
      expect(text('Stream without Wi-Fi.').style, text('Android phone').style);
      expect(text('Android phone').style?.color, theme.colorScheme.onSurfaceVariant);
      expect(text('Android phone').style?.fontSize, 14);
      expect(text('Android phone').style?.height, 1.25);
      expect(text('Android phone').style?.fontWeight, FontWeight.w400);
      await tester.tap(find.text('Bluetooth mode'));
      await tester.pumpAndSettle();
      expect(changed, isTrue);
      expect(tester.takeException(), isNull);
    }
  });
}
