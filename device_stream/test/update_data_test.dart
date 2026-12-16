import 'dart:io';

import 'package:device_stream/controllers/settings_controller.dart';
import 'package:device_stream/controllers/update_controller.dart';
import 'package:device_stream/models/app_settings.dart';
import 'package:device_stream/services/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

class MemorySettings extends SettingsController {
  @override
  Future<void> update(AppSettings settings) async {
    value = settings;
    notifyListeners();
  }
}

void main() {
  const defaults = AppSettings(deviceName: 'Test');

  test('new preferences default to off and can be changed independently', () {
    expect(defaults.mobileData, isFalse);
    expect(defaults.mobileDataForUpdates, isFalse);
    final settings = defaults.copyWith(mobileDataForUpdates: true);
    expect(settings.mobileData, isFalse);
    final restored = AppSettings.fromJson(settings.toJson(), defaults);
    expect(restored.mobileDataForUpdates, isTrue);
    expect(restored.mobileData, isFalse);
    expect(restored.copyWith(mobileData: true).mobileDataForUpdates, isTrue);
  });

  test('legacy preference migrates; explicit update choice wins', () {
    final legacy = AppSettings.fromJson({'mobileData': true}, defaults);
    expect(legacy.mobileDataForUpdates, isTrue);
    expect(legacy.mobileData, isTrue);
    final explicit = AppSettings.fromJson(
      {'mobileData': true, 'mobileDataForUpdates': false}, defaults,
    );
    expect(explicit.mobileDataForUpdates, isFalse);
    expect(explicit.mobileData, isTrue);
  });

  late MemorySettings settings;
  late UpdateController controller;
  late List<bool> requests;
  late bool metered;

  setUp(() {
    settings = MemorySettings()..value = defaults;
    requests = [];
    metered = true;
    controller = UpdateController(
      settings,
      internetCheck: () async => true,
      isMetered: () async => metered,
      cacheLookup: (_) async => null,
      downloader: (info, progress, {required mobileData}) async {
        requests.add(mobileData);
        // Stop before the real installer; these tests verify download consent.
        throw const FileSystemException('Test download stopped');
      },
    )..update = UpdateInfo(20, Uri.https('github.com', '/test'), 1024, null);
  });

  tearDown(() {
    controller.dispose();
    settings.dispose();
  });

  test('cancel never starts a download', () async {
    await controller.install(
      confirmMobileData: (_) async => UpdateDataConsent.cancel,
    );
    expect(requests, isEmpty);
    expect(controller.status, UpdateStatus.available);
    expect(settings.value.mobileDataForUpdates, isFalse);
  });

  test('download once does not change either saved preference', () async {
    await controller.install(
      confirmMobileData: (_) async => UpdateDataConsent.once,
    );
    expect(requests, [true]);
    expect(settings.value.mobileDataForUpdates, isFalse);
    expect(settings.value.mobileData, isFalse);
  });

  test('always allow changes only the app update preference', () async {
    await controller.install(
      confirmMobileData: (_) async => UpdateDataConsent.always,
    );
    expect(requests, [true]);
    expect(settings.value.mobileDataForUpdates, isTrue);
    expect(settings.value.mobileData, isFalse);
  });

  test('existing update permission skips the dialog', () async {
    settings.value = defaults.copyWith(mobileDataForUpdates: true);
    await controller.install(
      confirmMobileData: (_) async => throw StateError('Unexpected prompt'),
    );
    expect(requests, [true]);
  });

  test('file transfer permission alone does not allow updates', () async {
    settings.value = defaults.copyWith(mobileData: true);
    var prompted = false;
    await controller.install(confirmMobileData: (_) async {
      prompted = true;
      return UpdateDataConsent.cancel;
    });
    expect(prompted, isTrue);
    expect(requests, isEmpty);
  });

  test('unmetered connection downloads without asking', () async {
    metered = false;
    await controller.install(
      confirmMobileData: (_) async => throw StateError('Unexpected prompt'),
    );
    expect(requests, [false]);
  });
}
