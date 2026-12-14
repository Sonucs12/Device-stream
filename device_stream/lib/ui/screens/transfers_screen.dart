import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../controllers/connections_controller.dart';
import '../../controllers/host_controller.dart';
import '../../controllers/settings_controller.dart';
import '../../controllers/transfer_controller.dart';
import '../widgets/busy_button.dart';
import '../widgets/page_body.dart';
import '../widgets/saved_tile.dart';
import '../widgets/receive_files_card.dart';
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
  });

  final TransferController transfers;
  final HostController host;
  final SettingsController settings;
  final ConnectionsController connections;
  final VoidCallback onShowCode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = theme.textTheme.titleMedium?.copyWith(
      fontSize: 18,
      fontWeight: FontWeight.w700,
    );
    return ListenableBuilder(
      listenable: transfers,
      builder: (context, _) => PageBody(
        title: 'Transfers',
        subtitle: 'Send and receive files between devices.',
        children: [
          SendFilesCard(host: host, onShowCode: onShowCode),
          ReceiveFilesCard(
            transfers: transfers,
            settings: settings,
            connections: connections,
          ),
          if (transfers.items.isNotEmpty)
            Text('Transfers in progress', style: heading),
          for (final item in transfers.items)
            Card(child: TransferTile(key: ObjectKey(item), transfer: item)),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Received files (${transfers.saved.length})',
                  style: heading,
                ),
              ),
              BusyIconButton(
                onPressed: transfers.refresh,
                icon: LucideIcons.refreshCw,
                tooltip: 'Refresh',
              ),
            ],
          ),
          if (transfers.saved.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  spacing: 8,
                  children: [
                    Icon(LucideIcons.folderOpen,
                        color: theme.colorScheme.onSurfaceVariant, size: 28),
                    Text(
                      'No received files yet.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          for (final file in transfers.saved)
            Card(
              key: ValueKey(file.file.path),
              child: SavedTile(
                saved: file,
                onOpen: () => transfers.open(file.file.path),
              ),
            ),
        ],
      ),
    );
  }
}
