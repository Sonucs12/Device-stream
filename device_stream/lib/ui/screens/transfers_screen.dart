import 'package:flutter/material.dart';

import '../../controllers/host_controller.dart';
import '../../controllers/transfer_controller.dart';
import '../widgets/busy_button.dart';
import '../widgets/page_body.dart';
import '../widgets/saved_tile.dart';
import '../widgets/send_files_card.dart';
import '../widgets/transfer_tile.dart';

class TransfersScreen extends StatelessWidget {
  const TransfersScreen({
    super.key,
    required this.transfers,
    required this.host,
    required this.onShowCode,
  });

  final TransferController transfers;
  final HostController host;
  final VoidCallback onShowCode;

  @override
  Widget build(BuildContext context) {
    final heading = Theme.of(context).textTheme.titleMedium;
    return ListenableBuilder(
      listenable: transfers,
      builder: (context, _) => PageBody(
        title: 'Transfers',
        subtitle: 'Send files, and find what you have downloaded.',
        children: [
          SendFilesCard(host: host, onShowCode: onShowCode),
          for (final item in transfers.items)
            Card(child: TransferTile(key: ObjectKey(item), transfer: item)),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Downloaded (${transfers.saved.length})',
                  style: heading,
                ),
              ),
              BusyIconButton(
                onPressed: transfers.refresh,
                icon: Icons.refresh,
                tooltip: 'Refresh',
              ),
            ],
          ),
          if (transfers.saved.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No downloads yet.', textAlign: TextAlign.center),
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
