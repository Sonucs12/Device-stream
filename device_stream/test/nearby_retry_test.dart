import 'package:device_stream/controllers/connections_controller.dart';
import 'package:device_stream/controllers/ecosystem_controller.dart';
import 'package:device_stream/ui/widgets/nearby_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Ecosystem uses the same offline nearby dialog without file sessions', (tester) async {
    var lookups = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showNearbyDialog(context,
          port: EcosystemController.nearbyPort,
          emptyMessage: 'Enable Ecosystem on the other device.',
          addressLookup: () async { lookups++; return <String>[]; },
        ),
        child: const Text('Nearby'),
      ),
    ))));
    await tester.tap(find.text('Nearby'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Nearby devices'), findsOneWidget);
    expect(find.text('Connect to Wi-Fi, a hotspot or Bluetooth tethering.'), findsOneWidget);
    expect(tester.widget<NearbyList>(find.byType(NearbyList)).port, 45455);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    final before = lookups;
    await tester.pump(const Duration(seconds: 12));
    expect(lookups, before);
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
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
    await tester.pump(const Duration(seconds: 12));
    expect(find.text('Search again'), findsNothing);
    expect(find.text('Connect to Wi-Fi, a hotspot or Bluetooth tethering.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    connections.dispose();
    expect(tester.takeException(), isNull);
  });
}
