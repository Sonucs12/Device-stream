import 'dart:io';

import 'package:device_stream/controllers/settings_controller.dart';
import 'package:device_stream/controllers/update_controller.dart';
import 'package:device_stream/services/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory temp;
  late File apk;
  late SettingsController settings;
  late UpdateController controller;
  late int downloads;
  late int installs;
  late bool allowed;
  late bool cached;
  late bool online;
  final info = UpdateInfo(25, Uri.https('github.com', '/test'), 4, null);

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('update_test');
    apk = await File('${temp.path}/test.apk').writeAsString('test');
    settings = SettingsController();
    downloads = 0;
    installs = 0;
    allowed = false;
    cached = false;
    online = true;
    controller = UpdateController(
      settings,
      isAndroid: true,
      internetCheck: () async => online,
      cacheLookup: (_) async => cached ? apk : null,
      downloader: (_, progress) async {
        downloads++;
        return apk;
      },
      apkInstaller: (_) async {
        installs++;
        return allowed;
      },
    )..update = info;
  });

  tearDown(() async {
    controller.dispose();
    settings.dispose();
    await temp.delete(recursive: true);
  });

  test('manual download works with automatic updates disabled and waits for install', () async {
    expect(settings.value.autoDownloadUpdates, isFalse);
    await controller.download();
    expect(downloads, 1);
    expect(installs, 0);
    expect(controller.status, UpdateStatus.readyToInstall);
    expect(controller.hasDownloadedUpdate, isTrue);
    allowed = true;
    await controller.install();
    expect(downloads, 1);
    expect(installs, 1);
  });

  test('permission retry does not download again', () async {
    await controller.install();
    expect(controller.status, UpdateStatus.permissionRequired);
    expect(controller.hasDownloadedUpdate, isTrue);
    allowed = true;
    final states = <UpdateStatus>[];
    controller.addListener(() => states.add(controller.status));
    await controller.install();
    expect(downloads, 1);
    expect(installs, 2);
    expect(states, isNot(contains(UpdateStatus.downloading)));
    expect(controller.status, UpdateStatus.readyToInstall);
  });

  test('system cancellation and blocking preserve the verified APK', () async {
    allowed = true;
    await controller.install();
    controller.onInstallerStatus('pending');
    expect(controller.message, contains('Play Protect'));
    controller.onInstallerStatus('cancelled');
    expect(controller.hasDownloadedUpdate, isTrue);
    expect(controller.message, contains('cancelled'));
    controller.onInstallerStatus('blocked');
    expect(controller.message, contains('blocked'));
    await controller.install();
    expect(downloads, 1);
    expect(installs, 2);
  });

  test('permission handoff can continue without another download or tap', () async {
    await controller.install();
    expect(controller.status, UpdateStatus.permissionRequired);
    controller.onInstallerStatus('pending');
    expect(controller.status, UpdateStatus.readyToInstall);
    expect(controller.message, contains('Play Protect'));
    expect(controller.hasDownloadedUpdate, isTrue);
    expect(downloads, 1);
    expect(installs, 1);
  });

  test('denied permission keeps the downloaded APK ready for retry', () async {
    await controller.install();
    controller.onInstallerStatus('permissionDenied');
    expect(controller.status, UpdateStatus.permissionRequired);
    expect(controller.hasDownloadedUpdate, isTrue);
    expect(controller.message, contains('permission'));
    expect(downloads, 1);
  });

  test('verified cache skips internet check and download', () async {
    online = false;
    cached = true;
    allowed = true;
    await controller.install();
    expect(downloads, 0);
    expect(installs, 1);
  });

  test('offline download does not start and can retry', () async {
    online = false;
    await controller.install();
    expect(controller.status, UpdateStatus.failed);
    expect(controller.message, contains('No internet connection'));
    expect(controller.busy, isFalse);
    expect(downloads, 0);
    expect(installs, 0);
    online = true;
    await controller.install();
    expect(downloads, 1);
  });

  test('a missing APK requires a fresh download', () async {
    await controller.install();
    await apk.delete();
    await apk.writeAsString('test');
    // A cached file with a mismatched length must be downloaded again.
    await apk.writeAsString('wrong size');
    await controller.install();
    expect(downloads, 2);
    expect(installs, 2);
  });
}
