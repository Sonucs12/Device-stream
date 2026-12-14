import 'package:device_stream/services/network_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('waits for a delayed Wi-Fi address, then stops', () async {
    var checks = 0;
    final result = await waitForPairingAddresses(
      () async => ++checks == 3 ? ['192.168.1.2'] : [],
      interval: Duration.zero,
    );
    expect(checks, 3);
    expect(result, ['192.168.1.2']);
  });

  test('no network has a bounded retry count', () async {
    var checks = 0;
    final result = await waitForPairingAddresses(
      () async { checks++; return []; }, interval: Duration.zero,
    );
    expect(result, isEmpty);
    expect(checks, 5);
  });

  test('closed dialog cancels local checks', () async {
    var checks = 0;
    await waitForPairingAddresses(
      () async { checks++; return []; },
      active: () => checks == 0, interval: Duration.zero,
    );
    expect(checks, 1);
  });
}
