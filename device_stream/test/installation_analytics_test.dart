import 'dart:io';

import 'package:device_stream/models/app_settings.dart';
import 'package:device_stream/services/installation_analytics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('installation analytics requires explicit opt-in', () {
    const defaults = AppSettings(deviceName: 'Test');
    expect(defaults.installationAnalytics, isFalse);
    expect(AppSettings.fromJson({}, defaults).installationAnalytics, isFalse);
    final enabled = defaults.copyWith(installationAnalytics: true);
    expect(AppSettings.fromJson(enabled.toJson(), defaults).installationAnalytics, isTrue);
  });

  test('stable ID, daily report, consent, and minimal payload', () async {
    final dir = await Directory.systemTemp.createTemp('ds_analytics');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/analytics.json');
    var now = DateTime.utc(2026, 12, 16, 10);
    final reports = <Map<String, Object>>[];
    InstallationAnalytics service({int build = 1}) => InstallationAnalytics(
      endpoint: Uri.parse('https://example.com/v1/heartbeat'),
      stateFile: () async => file,
      clock: () => now,
      platform: 'android',
      build: build,
      sender: (_, payload) async { reports.add(payload); return true; },
    );
    await service().report(allowed: () => false);
    expect(await file.exists(), isFalse);
    await service().report(allowed: () => true);
    now = now.add(const Duration(hours: 3));
    await service(build: 2).report(allowed: () => true);
    expect(reports, hasLength(1));
    now = now.add(const Duration(days: 1));
    await service(build: 2).report(allowed: () => true);
    expect(reports, hasLength(2));
    expect(reports.last['id'], reports.first['id']);
    expect(reports.last, {'id': reports.first['id'], 'platform': 'android', 'build': 2});
    now = now.add(const Duration(days: 1));
    await service().report(allowed: () => false);
    expect(reports, hasLength(2));
  });

  test('failed reports do not repeatedly retry on resume', () async {
    final dir = await Directory.systemTemp.createTemp('ds_analytics_failure');
    addTearDown(() => dir.delete(recursive: true));
    var now = DateTime.utc(2026, 12, 16);
    var attempts = 0;
    InstallationAnalytics service() => InstallationAnalytics(
      endpoint: Uri.parse('https://example.com/v1/heartbeat'),
      stateFile: () async => File('${dir.path}/state.json'),
      clock: () => now, platform: 'windows', build: 1,
      sender: (_, _) async { attempts++; return false; },
    );
    await service().report(allowed: () => true);
    await service().report(allowed: () => true);
    expect(attempts, 1);
    now = now.add(const Duration(hours: 2));
    await service().report(allowed: () => true);
    expect(attempts, 2);
  });
}
