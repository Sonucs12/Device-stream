import 'package:flutter/material.dart';

import '../client/remote_client.dart';
import '../controllers/connections_controller.dart';
import '../controllers/host_controller.dart';
import '../controllers/transfer_controller.dart';
import '../models/receive_info.dart';
import 'screens/browser_screen.dart';
import 'screens/scan_screen.dart';
import 'widgets/messages.dart';

Future<T?> pushPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

/// Returns the first scanned code that [accepts] approves.
Future<String?> scanCode(
  BuildContext context,
  bool Function(String value) accepts,
) =>
    pushPage<String>(context, ScanScreen(accepts: accepts));

/// Opens the file list of a connected device.
Future<void> openBrowser(
  BuildContext context, {
  required RemoteClient client,
  required TransferController transfers,
  required ConnectionsController connections,
  bool downloadOnly = false,
}) =>
    pushPage<void>(
      context,
      BrowserScreen(
        client: client,
        transfers: transfers,
        connections: connections,
        downloadOnly: downloadOnly,
      ),
    );

/// Scans the code shown by a computer and sends it what is being shared.
Future<void> scanAndSend(BuildContext context, HostController host) async {
  final value =
      await scanCode(context, (v) => ReceiveInfo.tryParse(v) != null);
  if (value == null) return;
  final message = await host.sendTo(ReceiveInfo.tryParse(value)!);
  if (context.mounted) showMessage(context, message);
}
