import 'package:device_stream/controllers/remote_control_controller.dart';
import 'package:device_stream/models/app_settings.dart';
import 'package:device_stream/ui/screens/trackpad_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('pointer speed survives unrelated updates and older settings', () {
    const base = AppSettings(deviceName: 'Phone');
    final saved = base.copyWith(pointerSpeed: 2.3).copyWith(theme: 'dark');
    expect(AppSettings.fromJson(saved.toJson(), base).pointerSpeed, 2.3);
    expect(AppSettings.fromJson({}, base).pointerSpeed, 1);
    expect(AppSettings.fromJson({'pointerSpeed': 8}, base).pointerSpeed, 3);
  });

  testWidgets('only an approved request opens the pad', (tester) async {
    final screen = ChangeNotifier();
    final sent = <String>[];
    final control = RemoteControlController(
      input: null, connected: () => true, viewing: () => false,
      sharing: () => false, screenState: screen, peerName: () => 'Laptop',
      sendText: sent.add,
    );
    addTearDown(screen.dispose);
    addTearDown(control.dispose);
    double saved = 2;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => openTrackpad(context, control, 'Laptop',
          speed: 2, onSpeedChanged: (speed) => saved = speed),
        child: const Text('Open'),
      ),
    ))));

    Future<void> request() async {
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Waiting for approval…'), findsOneWidget);
      expect(find.byType(TrackpadScreen), findsNothing);
    }

    await request();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(control.state.value, RemoteControlState.off);
    expect(sent.last, contains('control-stop'));

    await request();
    control.handleText('{"kind":"control-decline"}');
    await tester.pumpAndSettle();
    expect(find.byType(TrackpadScreen), findsNothing);

    await request();
    control.handleText('{"kind":"control-accept"}');
    await tester.pumpAndSettle();
    expect(find.text('Trackpad'), findsOneWidget);
    expect(find.text('Connected · Laptop'), findsOneWidget);
    expect(find.text('Waiting for approval…'), findsNothing);
    await tester.tap(find.text('Left click'));
    expect(sent.last, contains('control-btn'));
    await tester.tap(find.byTooltip('Trackpad settings'));
    await tester.pumpAndSettle();
    expect(find.text('2.0×'), findsOneWidget);
    await tester.tap(find.text('Reset to default'));
    await tester.pumpAndSettle();
    expect(find.text('1.0×'), findsOneWidget);
    Navigator.pop(tester.element(find.byType(Slider)));
    await tester.pumpAndSettle();
    expect(saved, 1);
    control.reset();
    await tester.pumpAndSettle();
    expect(find.byType(TrackpadScreen), findsNothing);
    expect(find.text('Open'), findsOneWidget);
  });
}
