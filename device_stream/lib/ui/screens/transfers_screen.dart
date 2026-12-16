import 'package:flutter/material.dart';

import '../../controllers/connections_controller.dart';
import '../../controllers/host_controller.dart';
import '../../controllers/settings_controller.dart';
import '../../controllers/transfer_controller.dart';
import '../widgets/dialogs.dart';
import '../widgets/outgoing_transfers.dart';
import '../widgets/page_body.dart';
import '../widgets/receive_files_card.dart';
import '../widgets/received_files.dart';
import '../widgets/send_files_card.dart';
import '../widgets/transfer_tile.dart';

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
              (device.outgoing.isNotEmpty || device.recentOutgoing.isNotEmpty)) ||
              transfers.items.isNotEmpty)
            PageCardGroup(key: const ValueKey('transfer-activity'), children: [
              if (host.devices.value.any((device) => !device.revoked &&
                  (device.outgoing.isNotEmpty || device.recentOutgoing.isNotEmpty)))
                OutgoingTransfers(host: host),
              if (transfers.items.isNotEmpty) _Downloading(transfers),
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

class _Downloading extends StatelessWidget {
  const _Downloading(this.transfers);

  final TransferController transfers;

  Future<void> _confirmCancel(BuildContext context, Transfer item) async {
    final yes = await confirmDialog(
      context,
      title: 'Cancel download?',
      detail: item.entry.name,
      message: 'Stop this transfer and remove its incomplete download?',
      action: 'Cancel transfer',
      cancel: 'Keep',
    );
    if (yes) await transfers.cancel(item);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: transfers,
        builder: (context, _) {
          if (transfers.items.isEmpty) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 4,
            children: [
              Text(
                'Receiving files',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              for (final item in transfers.items)
                Card(
                  child: TransferTile(
                    key: ObjectKey(item),
                    transfer: item,
                    onCancel: () => _confirmCancel(context, item),
                  ),
                ),
            ],
          );
        },
      );
}
