import 'package:device_stream/controllers/host_controller.dart';
import 'package:device_stream/services/network_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final start = DateTime.utc(2026);
  late OfflineShareExpiry expiry;
  setUp(() { expiry = OfflineShareExpiry(); });

  bool check(int seconds, {bool offline = true, bool connected = false, bool sharing = true}) =>
      expiry.check(offline: offline, connected: connected, sharing: sharing,
          now: start.add(Duration(seconds: seconds)));

  test('only five continuous minutes offline expire a share', () {
    expect(check(0), isFalse);
    expect(check(299), isFalse);
    expect(check(300), isTrue);
    expiry.reset();
    expect(check(301), isFalse);
  });

  test('network recovery, live viewers and send-only sessions reset expiry', () {
    expect(check(0), isFalse);
    expect(check(290, offline: false), isFalse);
    expect(check(300), isFalse);
    expect(check(600, connected: true), isFalse);
    expect(check(601), isFalse);
    expect(check(902, sharing: false), isFalse);
    expect(check(903), isFalse);
  });

  test('PAN takes precedence over unrelated Wi-Fi on Android and Windows', () {
    for (final name in ['bnep0', 'bt-pan', 'bt0', 'Bluetooth Network Connection 2']) {
      final routes = [
        (address: '192.168.1.5', pan: isBluetoothPan('wlan0')),
        (address: '192.168.44.1', pan: isBluetoothPan(name)),
      ];
      expect(pairingAddresses(routes, preferPan: true), ['192.168.44.1']);
      expect(pairingAddresses(routes, preferPan: false), ['192.168.1.5', '192.168.44.1']);
      expect(pairingAddresses([routes.first], preferPan: true), ['192.168.1.5']);
    }
  });
}
