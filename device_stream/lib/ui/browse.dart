import 'package:flutter/material.dart';

import '../client/remote_client.dart';
import '../controllers/connections_controller.dart';
import '../controllers/transfer_controller.dart';
import 'screens/browser_screen.dart';

/// Opens the file list of a connected device.
Future<void> openBrowser(
  BuildContext context, {
  required RemoteClient client,
  required TransferController transfers,
  required ConnectionsController connections,
  bool downloadOnly = false,
}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BrowserScreen(
          client: client,
          transfers: transfers,
          connections: connections,
          downloadOnly: downloadOnly,
        ),
      ),
    );
