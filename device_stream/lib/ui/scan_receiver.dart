import 'package:flutter/material.dart';

import '../controllers/host_controller.dart';
import '../models/receive_info.dart';
import 'screens/scan_screen.dart';
import 'widgets/messages.dart';

/// Scans the code shown by a computer and sends it what is being shared.
Future<void> scanAndSend(BuildContext context, HostController host) async {
  final value = await Navigator.of(context).push<String>(
    MaterialPageRoute(
      builder: (_) => ScanScreen(
        accepts: (v) => ReceiveInfo.tryParse(v) != null,
      ),
    ),
  );
  if (value == null) return;
  final message = await host.sendTo(ReceiveInfo.tryParse(value)!);
  if (context.mounted) showMessage(context, message);
}
