import 'package:device_stream/controllers/connections_controller.dart';
import 'package:device_stream/services/discovery_service.dart';
import 'package:device_stream/ui/widgets/nearby_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('retry requires a finished scan and a usable network', () {
    for (final state in DiscoveryState.values) {
      expect(nearbyCanRetry(state, false), isFalse);
      expect(nearbyCanRetry(state, true),
          state == DiscoveryState.complete || state == DiscoveryState.failed);
    }
  });

  testWidgets('offline nearby dialog has Cancel but no search button', (tester) async {
    final connections = ConnectionsController();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => NearbyList(
            connections: connections, inDialog: true,
            addressLookup: () async => <String>[],
            onSelected: (_) {},
          ),
        ),
        child: const Text('Open'),
      ),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Search again'), findsNothing);
    expect(find.text('Connect to Wi-Fi, a hotspot or Bluetooth tethering.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    connections.dispose();
    expect(tester.takeException(), isNull);
  });
}
