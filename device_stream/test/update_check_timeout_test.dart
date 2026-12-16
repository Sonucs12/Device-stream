import 'dart:async';

import 'package:device_stream/controllers/settings_controller.dart';
import 'package:device_stream/controllers/update_controller.dart';
import 'package:device_stream/services/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('check times out at five minutes and late results do not change the UI', (tester) async {
    final settings = SettingsController();
    final pending = Completer<UpdateInfo?>();
    var calls = 0;
    final controller = UpdateController(settings, isAndroid: true,
      internetCheck: () async => true,
      updateLookup: () {
        calls++;
        return pending.future;
      });
    final first = controller.check();
    expect(controller.status, UpdateStatus.checking);
    await tester.pump();
    await tester.pump(const Duration(minutes: 4, seconds: 59));
    expect(controller.busy, isTrue);
    await tester.pump(const Duration(seconds: 1));
    await first;
    expect(controller.status, UpdateStatus.failed);
    expect(controller.busy, isFalse);
    expect(controller.message, contains('timed out'));
    final retry = controller.check();
    await tester.pump();
    expect(calls, 1);
    await tester.pump(const Duration(minutes: 5));
    await retry;
    pending.complete(null);
    await tester.pump();
    expect(controller.status, UpdateStatus.failed);
    controller.dispose();
    settings.dispose();
  });

  testWidgets('startup timeout silently restores idle', (tester) async {
    final settings = SettingsController();
    final pending = Completer<UpdateInfo?>();
    final controller = UpdateController(settings, isAndroid: true,
      internetCheck: () async => true,
      updateLookup: () => pending.future);
    final check = controller.check(quiet: true);
    await tester.pump();
    await tester.pump(const Duration(minutes: 5));
    await check;
    expect(controller.status, UpdateStatus.idle);
    expect(controller.busy, isFalse);
    expect(controller.message, isNull);
    pending.complete(null);
    await tester.pump();
    controller.dispose();
    settings.dispose();
  });
}
