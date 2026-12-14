import 'package:flutter_test/flutter_test.dart';
import 'package:device_stream/services/discovery_service.dart';
import 'package:device_stream/services/network_service.dart';

void main() {
  test('no local interface means no broadcast', () async {
    var probes = 0;
    final state = await runDiscoveryRounds(
      addresses: () async => [], active: () => true,
      probe: (_) async { probes++; }, interval: Duration.zero,
    );
    expect(state, DiscoveryState.noNetwork);
    expect(probes, 0);
  });
  test('a visible scan is capped at three rounds', () async {
    var probes = 0;
    final state = await runDiscoveryRounds(
      addresses: () async => ['192.168.1.2'], active: () => true,
      probe: (_) async { probes++; }, interval: Duration.zero,
    );
    expect(state, DiscoveryState.complete);
    expect(probes, 3);
  });
  test('closing the view or losing the interface stops probes', () async {
    var probes = 0;
    await runDiscoveryRounds(
      addresses: () async => ['192.168.1.2'], active: () => probes == 0,
      probe: (_) async { probes++; }, interval: Duration.zero,
    );
    expect(probes, 1);
    probes = 0;
    final state = await runDiscoveryRounds(
      addresses: () async => probes == 0 ? ['192.168.1.2'] : [],
      active: () => true, probe: (_) async { probes++; }, interval: Duration.zero,
    );
    expect(state, DiscoveryState.noNetwork);
    expect(probes, 1);
  });
  test('Android discovery excludes cellular and VPN interface names', () {
    for (final name in ['wlan0', 'ap0', 'bt-pan', 'bnep0', 'vendor_hotspot0']) {
      expect(isAndroidLocalInterface(name), isTrue);
    }
    for (final name in ['rmnet_data0', 'ccmni0', 'tun0', 'v4-rmnet0', 'wwan0', 'wg0']) {
      expect(isAndroidLocalInterface(name), isFalse);
    }
  });
}
