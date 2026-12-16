import 'dart:io';

import 'package:device_stream/client/file_download.dart';
import 'package:device_stream/controllers/host_controller.dart';
import 'package:device_stream/controllers/settings_controller.dart';
import 'package:device_stream/controllers/transfer_controller.dart';
import 'package:device_stream/host/session_registry.dart';
import 'package:device_stream/models/remote_entry.dart';
import 'package:device_stream/ui/widgets/outgoing_transfers.dart';
import 'package:device_stream/ui/widgets/transfer_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('receiver progress shows sizes without speed or sender controls', (tester) async {
    final transfer = Transfer(FileDownload(
      uri: Uri.https('example.com', '/transfer-download'), headers: const {},
      entry: const RemoteEntry(name: 'Notes.pdf', path: 'Notes.pdf', isDirectory: false, size: 1024),
      directory: Directory.systemTemp, newClient: HttpClient.new,
    ), 1, () async => null)
      ..status = TransferStatus.running
      ..received = 512;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: TransferTile(
      transfer: transfer, onCancel: () {},
    ))));
    expect(find.text('512 B of 1.0 KB · 50%'), findsOneWidget);
    expect(find.text('50%'), findsNothing);
    expect(find.byTooltip('Pause'), findsNothing);
    expect(find.byTooltip('Cancel transfer'), findsNothing);
    expect(find.byIcon(Icons.delete_outline), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    transfer.dispose();
  });

  testWidgets('Share and Transfers show only their own outgoing progress and history', (tester) async {
    final settings = SettingsController();
    final host = HostController(settings);
    final session = SessionRegistry(() {}).add('Phone', '192.168.1.2')!;
    session.outgoing.add(OutgoingTransfer(name: 'Direct.pdf', total: 100, sent: 50,
      sourceKey: 'offer|rev|direct|100'));
    session.outgoing.add(OutgoingTransfer(name: 'Shared.mp4', total: 100, sent: 50,
      sourceKey: 'share|rev|shared|100'));
    session.recentOutgoing.add(OutgoingTransfer(name: 'Direct done.pdf', total: 100, sent: 100,
      sourceKey: 'offer|rev|done|100')..finished = true..sentFully = true);
    session.recentOutgoing.add(OutgoingTransfer(name: 'Shared done.mp4', total: 100, sent: 100,
      sourceKey: 'share|rev|done|100')..finished = true..sentFully = true);
    host.devices.value = [session];
    for (final direct in [true, false]) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: OutgoingTransfers(host: host, direct: direct))));
      expect(find.text('Direct.pdf'), direct ? findsOneWidget : findsNothing);
      expect(find.text('Shared.mp4'), direct ? findsNothing : findsOneWidget);
      expect(find.text('Shared done.mp4'), direct ? findsNothing : findsOneWidget);
      expect(find.text('Direct done.pdf'), findsNothing);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    host.dispose();
    settings.dispose();
  });

  testWidgets('sender retains controls and progress refresh does not rebuild the title', (tester) async {
    final settings = SettingsController();
    final host = HostController(settings);
    final session = SessionRegistry(() {}).add('Phone', '192.168.1.2')!;
    final transfer = OutgoingTransfer(name: 'Notes.pdf', total: 1024, sent: 256, id: 'test', sourceKey: 'offer|test')
      ..streaming = true;
    session.outgoing.add(transfer);
    host.devices.value = [session];
    final visible = ValueNotifier(true);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OutgoingTransfers(host: host, activeTab: visible))));
    expect(find.byTooltip('Pause'), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);
    expect(find.textContaining('25%'), findsOneWidget);
    final heading = tester.widget(find.text('Sending files'));
    transfer.sent = 512;
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('50%'), findsOneWidget);
    expect(tester.widget(find.text('Sending files')), same(heading));
    visible.value = false;
    transfer.sent = 768;
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('50%'), findsOneWidget);
    visible.value = true;
    await tester.pump();
    expect(find.textContaining('75%'), findsOneWidget);
    transfer.streaming = false;
    transfer.finished = true;
    transfer.sentFully = true;
    session.outgoing.clear();
    session.recentOutgoing.add(transfer);
    host.devices.value = [session];
    await tester.pump();
    expect(find.byIcon(Icons.check_circle), findsNothing);
    expect(find.text('Notes.pdf'), findsNothing);
    expect(find.text('Recent sent files'), findsNothing);
    expect(find.byTooltip('Pause'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    visible.dispose();
    host.dispose();
    settings.dispose();
  });
}
