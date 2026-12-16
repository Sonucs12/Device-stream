import 'package:flutter/material.dart';

import '../../controllers/transfer_controller.dart';
import 'transfer_tile.dart';

/// Present each download in the page matching its original protocol path.
class IncomingTransfers extends StatelessWidget {
  const IncomingTransfers({super.key, required this.transfers, required this.direct});
  final TransferController transfers;
  final bool direct;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: transfers,
    builder: (context, _) {
      final items = transfers.itemsFor(direct: direct);
      if (items.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Text(direct ? 'Receiving files' : 'Downloading files',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          for (final item in items)
            Card(key: ObjectKey(item), child: TransferTile(transfer: item)),
        ],
      );
    },
  );
}
