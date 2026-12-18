import 'package:device_stream/controllers/settings_controller.dart';
import 'package:device_stream/controllers/update_controller.dart';
import 'package:device_stream/services/update_service.dart';
import 'package:device_stream/ui/widgets/listen_select.dart';
import 'package:device_stream/ui/widgets/setting_switch.dart';
import 'package:device_stream/ui/widgets/app_text_field.dart';
import 'package:device_stream/ui/widgets/update_card.dart';
import 'package:device_stream/ui/widgets/progress_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('individual switch changes do not rebuild unrelated settings or theme', (tester) async {
    final settings = SettingsController();
    addTearDown(settings.dispose);
    var themeBuilds = 0;
    await tester.pumpWidget(ListenSelect<String>(
      listenable: settings, select: () => settings.value.theme,
      builder: (_, theme) {
        themeBuilds++;
        return MaterialApp(home: Scaffold(body: Column(children: [
          SettingSwitch.listen(title: 'Auto download updates', listenable: settings,
            select: () => settings.value.autoDownloadUpdates,
            onChanged: (value) {
              settings.value = settings.value.copyWith(autoDownloadUpdates: value);
              settings.notifyListeners();
            }),
          SettingSwitch.listen(title: 'Bluetooth mode', listenable: settings,
            select: () => settings.value.bluetooth, onChanged: (_) {}),
        ])));
      },
    ));
    final unaffected = tester.widget<Text>(find.text('Bluetooth mode'));
    final before = themeBuilds;
    await tester.tap(find.text('Auto download updates'));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isTrue);
    expect(tester.widget<Text>(find.text('Bluetooth mode')), same(unaffected));
    expect(themeBuilds, before);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('input focus preserves native field while border animates', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AppTextField(label: 'Device name'))));
    final input = tester.widget<TextField>(find.byType(TextField));
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)), same(input));
    await tester.enterText(find.byType(TextField), 'Phone');
    await tester.pump();
    expect(find.text('Phone'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('update card has compact green and yellow status and isolated progress', (tester) async {
    final settings = SettingsController();
    final updates = UpdateController(settings);
    addTearDown(updates.dispose);
    addTearDown(settings.dispose);
    updates.status = UpdateStatus.current;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: UpdateCard(updates: updates))));
    expect(find.text('App is latest version'), findsOneWidget);
    expect(tester.widget<CircleAvatar>(find.byType(CircleAvatar)).backgroundColor, const Color(0xFF2E9D62));
    updates.update = UpdateInfo(200, Uri.https('example.com', '/update'), 1000, null);
    updates.status = UpdateStatus.available;
    updates.notifyListeners();
    await tester.pump();
    expect(find.text('App update available'), findsOneWidget);
    expect(find.text('Build 200 available · ${appBuild > 0 ? "Build $appBuild installed" : "Local build"}'), findsOneWidget);
    expect(tester.widget<CircleAvatar>(find.byType(CircleAvatar)).backgroundColor, const Color(0xFFE8B54B));
    updates.status = UpdateStatus.downloading;
    updates.progress = .2;
    updates.notifyListeners();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final heading = tester.widget<Text>(find.text('Downloading update…'));
    updates.progress = .8;
    updates.downloadTick.value++;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.byType(AppLinearProgress), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, inExclusiveRange(.2, .8));
    expect(bar.borderRadius, BorderRadius.circular(3));
    expect(tester.widget<Text>(find.text('Downloading update…')), same(heading));
    await tester.pumpWidget(const SizedBox());
  });
}
