import 'package:device_stream/controllers/host_controller.dart';
import 'package:device_stream/controllers/settings_controller.dart';
import 'package:device_stream/models/pairing_info.dart';
import 'package:device_stream/models/shared_item.dart';
import 'package:device_stream/ui/screens/share_screen.dart';
import 'package:device_stream/ui/widgets/shared_items_card.dart';
import 'package:device_stream/ui/widgets/qr_code.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestHost extends HostController {
  _TestHost(super.settings);
  List<SharedItem> selection = const [SharedItem('Movies', isDirectory: true)];
  @override
  bool get hasBrowsableShare => true;
  @override
  List<String> get sharedItems => const ['Movies'];
  @override
  List<SharedItem> get shareDisplayItems => selection;
  @override
  PairingInfo get pairing => PairingInfo(hosts: const ['192.168.1.2'],
    port: 1234, code: 'test', name: 'PC', fingerprint: List.filled(64, 'a').join());
  void publish() => notifyListeners();
}

void main() {
  testWidgets('unrelated host notifications preserve QR and selection widgets', (tester) async {
    final settings = SettingsController();
    final host = _TestHost(settings);
    final active = ValueNotifier(false);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ShareScreen(host: host, activeTab: active))));
    final qr = tester.widget(find.byType(QrCode));
    final selection = tester.widget(find.byType(SharedItemsCard));
    host.publish();
    await tester.pump();
    expect(tester.widget(find.byType(QrCode)), same(qr));
    expect(tester.widget(find.byType(SharedItemsCard)), same(selection));
    host.selection = const [SharedItem('Documents', isDirectory: true)];
    host.publish();
    await tester.pump();
    expect(find.text('Documents'), findsOneWidget);
    expect(tester.widget(find.byType(QrCode)), same(qr));
    await tester.pumpWidget(const SizedBox.shrink());
    active.dispose();
    host.dispose();
    settings.dispose();
  });
}
