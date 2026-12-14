import 'dart:io';

import 'package:device_stream/services/velopack_update.dart';
import 'package:path/path.dart' as p;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Windows progress counts selected delta bytes, not reconstructed package', () async {
    final directory = await Directory.systemTemp.createTemp('update-meter-');
    addTearDown(() => directory.delete(recursive: true));
    const full = (name: 'app-full.nupkg', size: 1000);
    const delta = (name: 'app-delta.nupkg', size: 100);
    final meter = UpdatePackageMeter(directory, full, [delta]);
    final partial = File(p.join(directory.path, 'app-delta.partial'));
    await partial.writeAsBytes(List.filled(40, 0));
    expect(meter.sample(0), (received: 40, total: 100, preparing: false));
    await partial.writeAsBytes(List.filled(100, 0));
    await partial.rename(p.join(directory.path, delta.name));
    final fullPartial = await File(p.join(directory.path, 'app-full.partial')).writeAsBytes(List.filled(500, 0));
    expect(meter.sample(.7), (received: 100, total: 100, preparing: true));
    await fullPartial.writeAsBytes(List.filled(200, 0));
    expect(meter.sample(.2), (received: 200, total: 1000, preparing: false));
  });

  test('Windows full download counts actual partial file bytes', () async {
    final directory = await Directory.systemTemp.createTemp('update-meter-full-');
    addTearDown(() => directory.delete(recursive: true));
    final meter = UpdatePackageMeter(directory, (name: 'app-full.nupkg', size: 1000), []);
    await File(p.join(directory.path, 'app-full.partial')).writeAsBytes(List.filled(350, 0));
    expect(meter.sample(.35), (received: 350, total: 1000, preparing: false));
  });

  test('Velopack package version maps to the GitHub build number', () {
    expect(velopackBuildNumber('0.1.54'), 54);
    expect(velopackBuildNumber('0.1.100'), 100);
    expect(velopackBuildNumber('0.1.0'), isNull);
    expect(velopackBuildNumber('0.1.54-beta'), isNull);
    expect(velopackBuildNumber('1.1.54'), isNull);
    expect(velopackBuildNumber('invalid'), isNull);
  });
  test('ordinary test runner is not a managed Windows installation', () {
    expect(isVelopackInstallation, isFalse);
  });
}
