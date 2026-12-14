import 'package:device_stream/services/velopack_update.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
