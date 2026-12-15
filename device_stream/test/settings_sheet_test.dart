import 'package:device_stream/ui/widgets/dialog_details.dart';
import 'package:device_stream/ui/widgets/setting_switch.dart';
import 'package:device_stream/ui/widgets/settings_sheet.dart';
import 'package:device_stream/ui/widgets/settings_row_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('settings sheet uses the shared heading and switch styles', (tester) async {
    final value = ValueNotifier(false);
    addTearDown(value.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showSettingsSheet(context,
          icon: Icons.settings_outlined, title: 'Ecosystem settings',
          listenable: value,
          children: (_) => [
            SettingSwitch(title: 'Auto-sync copied text', value: value.value,
                onChanged: (on) => value.value = on),
            const SettingSwitch(title: 'Disabled', value: false, onChanged: null),
          ]),
        child: const Text('Settings'),
      ),
    ))));
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(DialogHeading), findsOneWidget);
    final title = tester.widget<Text>(find.text('Ecosystem settings'));
    expect(title.textAlign, TextAlign.start);
    final label = find.text('Auto-sync copied text');
    expect(tester.widget<Text>(label).style, settingsRowTitleStyle(tester.element(label)));
    await tester.tap(label);
    await tester.pumpAndSettle();
    expect(value.value, isTrue);
    expect(tester.widget<Switch>(find.byType(Switch).last).onChanged, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
