import 'package:flutter/material.dart';

import '../client/remote_client.dart';
import '../controllers/connections_controller.dart';
import '../controllers/host_controller.dart';
import '../controllers/transfer_controller.dart';
import '../models/receive_info.dart';
import 'screens/browser_screen.dart';
import 'screens/scan_screen.dart';
export 'screens/scan_screen.dart' show ScanPurpose;
import 'widgets/messages.dart';
import 'widgets/incoming_files_dialog.dart';

Future<T?> pushPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

/// Returns the first scanned code that [accepts] approves.
Future<String?> scanCode(
  BuildContext context,
  bool Function(String value) accepts, {
  ScanPurpose purpose = ScanPurpose.general,
}) =>
    pushPage<String>(context, ScanScreen(accepts: accepts, purpose: purpose));

/// Opens the file list of a connected device.
Future<void> openBrowser(
  BuildContext context, {
  required RemoteClient client,
  required TransferController transfers,
  required ConnectionsController connections,
  bool downloadOnly = false,
}) async {
  // Pairing authenticates a device; it does not accept a file selection.
  try {
    await client.ping();
    connections.refreshOfferState(client);
    if (!context.mounted) return;
    final revision = client.shareRequest;
    if (revision.isNotEmpty) {
      final files = await client.list('');
      connections.refreshOfferState(client);
      if (!context.mounted || client.shareRequest != revision) return;
      final choice = await showDialog<IncomingFilesDecision>(
        context: context,
        builder: (_) => IncomingFilesDialog(sender: client.deviceName,
          files: files, hasFolders: files.any((file) => file.isDirectory),
          downloadsAllowed: client.downloadsAllowed, sharing: true),
      );
      await client.decideShare(revision, accept: choice != null);
      connections.refreshOfferState(client);
      if (choice == null || !context.mounted) return;
    }
    if (!client.shareAccepted) {
      showMessage(context, 'No incoming share request. Ask the sender to share again.');
      return;
    }
    await pushPage<void>(context, BrowserScreen(
      client: client, transfers: transfers, connections: connections,
      downloadOnly: downloadOnly,
    ));
  } on RemoteException catch (e) {
    if (context.mounted) showMessage(context, e.message, error: true);
  } catch (_) {
    if (context.mounted) showMessage(context, 'Could not open shared files. Check the connection.', error: true);
  }
}

/// Scans the code shown by a computer and sends it what is being shared.
Future<void> scanAndSend(BuildContext context, HostController host) async {
  final value =
      await scanCode(context, (v) => ReceiveInfo.tryParse(v) != null,
        purpose: ScanPurpose.sendFiles);
  if (value == null || !context.mounted) return;
  final message = await host.sendTo(ReceiveInfo.tryParse(value)!);
  if (context.mounted) showMessage(context, message);
}
