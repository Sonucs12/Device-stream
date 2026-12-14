import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../controllers/connections_controller.dart';
import '../../controllers/host_controller.dart';
import '../../controllers/settings_controller.dart';
import '../../controllers/transfer_controller.dart';
import '../../core/formatters.dart';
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
    this.onWatch,
  });

  final TransferController transfers;
  final HostController host;
  final SettingsController settings;
  final ConnectionsController connections;
  final VoidCallback onShowCode;
  final VoidCallback? onWatch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
    );
    return ListenableBuilder(
      listenable: transfers,
      builder: (context, _) => PageBody(
        title: 'Transfers',
        subtitle: 'Send and receive files between devices.',
        children: [
          _OutgoingTransfers(host: host),
          if (transfers.items.isNotEmpty)
            Text('Receiving files', style: heading),
          for (final item in transfers.items)
            Card(child: TransferTile(key: ObjectKey(item), transfer: item)),
          SendFilesCard(host: host, onShowCode: onShowCode),
          ReceiveFilesCard(
            transfers: transfers,
            settings: settings,
            connections: connections,
            onWatch: onWatch,
          ),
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

/// Only actual outgoing file requests are included. Media previews are never
/// reported as transfers. Poll byte counters without rebuilding the host UI.
class _OutgoingTransfers extends StatefulWidget {
  const _OutgoingTransfers({required this.host});
  final HostController host;

  @override
  State<_OutgoingTransfers> createState() => _OutgoingTransfersState();
}

class _OutgoingTransfersState extends State<_OutgoingTransfers> {
  late final Timer _refresh;

  @override
  void initState() {
    super.initState();
    _refresh = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (widget.host.devices.value.any((d) => d.outgoing.isNotEmpty)) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _refresh.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.host.devices,
    builder: (context, devices, _) {
      final active = [
        for (final device in devices)
          if (!device.revoked)
            for (final transfer in device.outgoing) (device, transfer),
      ];
      if (active.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text('Sending files', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          for (final (device, transfer) in active)
            Card(
              child: ListTile(
                leading: const Icon(Icons.upload),
                title: Text(transfer.name),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Text('To ${device.name}'),
                    LinearProgressIndicator(value: transfer.progress),
                    Text('${formatBytes(transfer.sent)} of ${formatBytes(transfer.total)} · ${(transfer.progress * 100).floor()}%'),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}
