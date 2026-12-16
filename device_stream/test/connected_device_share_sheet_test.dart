import 'package:device_stream/controllers/host_controller.dart';
import 'package:device_stream/controllers/settings_controller.dart';
import 'package:device_stream/host/session_registry.dart';
import 'package:device_stream/models/shared_item.dart';
import 'package:device_stream/ui/widgets/connected_devices.dart';
import 'package:device_stream/ui/widgets/shared_items_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Host extends HostController {
  _Host(super.settings);
  @override
  List<SharedItem> get shareDisplayItems => const [
    SharedItem('Notes.pdf', isDirectory: false),
  ];
  void publish() => notifyListeners();
}

void main() {
  testWidgets('device sheet reuses the share card and updates custom selections', (tester) async {
    final settings = SettingsController();
    final host = _Host(settings);
    final device = SessionRegistry(() {}).add('Android phone', '192.168.1.2')!;
    host.devices.value = [device];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ConnectedDevices(host: host))));
    await tester.tap(find.text('Android phone'));
    await tester.pumpAndSettle();
    final card = find.byType(SharedItemsCard);
    expect(card, findsOneWidget);
    expect(tester.widget<SharedItemsCard>(card).label, 'Shared files');
    expect(find.text('Notes.pdf'), findsOneWidget);
    expect(find.byIcon(Icons.picture_as_pdf), findsOneWidget);
    expect(find.text('Allow downloads'), findsOneWidget);
    expect(find.text('Choose another folder'), findsOneWidget);
    expect(find.text('Choose other files'), findsOneWidget);
    device.shareDisplayItems = const [SharedItem('Movies', isDirectory: true)];
    host.publish();
    await tester.pump();
    expect(find.text('Notes.pdf'), findsNothing);
    expect(find.text('Movies'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    host.dispose();
    settings.dispose();
    expect(tester.takeException(), isNull);
  });
}
