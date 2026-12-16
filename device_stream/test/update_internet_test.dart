import 'package:device_stream/controllers/settings_controller.dart';
import 'package:device_stream/controllers/update_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('offline manual check fails without calling release lookup and permits retry', (tester) async {
    final settings = SettingsController();
    var online = false;
    var lookups = 0;
    final updates = UpdateController(settings, isAndroid: true,
      internetCheck: () async => online,
      updateLookup: () async { lookups++; return null; },
    );
    await updates.check();
    expect(updates.status, UpdateStatus.failed);
    expect(updates.message, contains('No internet connection'));
    expect(updates.busy, isFalse);
    expect(lookups, 0);
    online = true;
    final retry = updates.check();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    await retry;
    expect(updates.status, UpdateStatus.current);
    expect(lookups, 1);
    updates.dispose();
    settings.dispose();
  });

  test('offline startup stays silent and does not request releases', () async {
    final settings = SettingsController();
    final updates = UpdateController(settings, isAndroid: true,
      internetCheck: () async => false,
      updateLookup: () async => throw StateError('Unexpected release lookup'),
    );
    await updates.check(quiet: true);
    expect(updates.status, UpdateStatus.idle);
    expect(updates.message, isNull);
    expect(updates.busy, isFalse);
    updates.dispose();
    settings.dispose();
  });
}
