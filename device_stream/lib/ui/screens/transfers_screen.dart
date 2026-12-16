import 'package:flutter/material.dart';

import '../../controllers/connections_controller.dart';
import '../../controllers/host_controller.dart';
import '../../controllers/settings_controller.dart';
import '../../controllers/transfer_controller.dart';
import '../widgets/outgoing_transfers.dart';
import '../widgets/page_body.dart';
import '../widgets/receive_files_card.dart';
import '../widgets/received_files.dart';
import '../widgets/send_files_card.dart';
import '../widgets/incoming_transfers.dart';

class TransfersScreen extends StatelessWidget {
  const TransfersScreen({
    super.key,
    required this.transfers,
    required this.host,
    required this.settings,
    required this.connections,
    required this.onShowCode,
    this.onWatch,
    this.activeTab,
  });

  final TransferController transfers;
  final HostController host;
  final SettingsController settings;
  final ConnectionsController connections;
  final VoidCallback onShowCode;
  final VoidCallback? onWatch;
  final ValueNotifier<bool>? activeTab;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([host.devices, transfers]),
    builder: (context, _) => PageBody(
        title: 'Transfers',
        children: [
          if (host.devices.value.any((device) => !device.revoked &&
              (device.outgoing.any((t) => t.directTransfer) || device.recentOutgoing.any((t) => t.directTransfer))) ||
              transfers.itemsFor(direct: true).isNotEmpty)
            PageCardGroup(key: const ValueKey('transfer-activity'), children: [
              if (host.devices.value.any((device) => !device.revoked &&
                  (device.outgoing.any((t) => t.directTransfer) || device.recentOutgoing.any((t) => t.directTransfer))))
                OutgoingTransfers(host: host, activeTab: activeTab),
              if (transfers.itemsFor(direct: true).isNotEmpty) IncomingTransfers(transfers: transfers, direct: true),
            ]),
          PageCardGroup(key: const ValueKey('transfer-file-actions'), children: [
            SendFilesCard(host: host, onShowCode: onShowCode),
            ReceiveFilesCard(
              transfers: transfers,
              settings: settings,
              connections: connections,
              onWatch: onWatch,
              activeTab: activeTab,
            ),
          ]),
          ReceivedFiles(transfers: transfers),
        ],
      ),
  );
}
