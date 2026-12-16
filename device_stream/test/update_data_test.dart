import 'dart:io';

import 'package:device_stream/controllers/settings_controller.dart';
import 'package:device_stream/controllers/update_controller.dart';
import 'package:device_stream/models/app_settings.dart';
import 'package:device_stream/services/update_service.dart';
import 'package:device_stream/host/session_registry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const defaults = AppSettings(deviceName: 'Test');

  test('auto download is independent and old mobile data settings never enable it', () {
    expect(defaults.autoDownloadUpdates, isFalse);
    final legacy = AppSettings.fromJson({'mobileDataForUpdates': true, 'mobileData': true, 'maxDevices': 20}, defaults);
    expect(legacy.autoDownloadUpdates, isFalse);
    expect(legacy.mobileData, isTrue);
    expect(legacy.maxDevices, 4);
    final restored = AppSettings.fromJson(defaults.copyWith(autoDownloadUpdates: true).toJson(), defaults);
    expect(restored.autoDownloadUpdates, isTrue);
    expect(restored.mobileData, isFalse);
    expect(defaults.copyWith(maxDevices: 20).maxDevices, 4);
  });

  test('connection admission never exceeds four even with an old limit', () {
    final registry = SessionRegistry(() {}, limit: () => 20);
    for (var i = 0; i < 4; i++) {
      expect(registry.add('Device $i', '192.168.1.${i + 2}'), isNotNull);
    }
    expect(registry.add('Fifth device', '192.168.1.10'), isNull);
  });

  for (final auto in [false, true]) {
    test('startup download enabled=$auto; installation remains manual', () async {
      final temp = await Directory.systemTemp.createTemp('auto_update');
      final apk = await File('${temp.path}/update.apk').writeAsString('test');
      final settings = SettingsController()..value = defaults.copyWith(autoDownloadUpdates: auto);
      final info = UpdateInfo(20, Uri.https('github.com', '/test'), 4, null);
      var downloads = 0;
      var installs = 0;
      final updates = UpdateController(settings, isAndroid: true,
        internetCheck: () async => true,
        updateLookup: () async => info,
        cacheLookup: (_) async => null,
        downloader: (_, progress) async { downloads++; return apk; },
        apkInstaller: (_) async { installs++; return true; },
      );
      addTearDown(() async { updates.dispose(); settings.dispose(); await temp.delete(recursive: true); });
      await updates.check(quiet: true);
      expect(downloads, auto ? 1 : 0);
      expect(installs, 0);
      expect(updates.status, auto ? UpdateStatus.readyToInstall : UpdateStatus.available);
      await updates.install();
      expect(downloads, 1);
      expect(installs, 1);
    });
  }
}
