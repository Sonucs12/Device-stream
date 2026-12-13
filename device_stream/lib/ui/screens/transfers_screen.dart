import 'package:flutter/material.dart';

import '../../controllers/transfer_controller.dart';
import '../widgets/empty_state.dart';
import '../widgets/transfer_tile.dart';

class TransfersScreen extends StatelessWidget {
  const TransfersScreen({super.key, required this.transfers});

  final TransferController transfers;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: transfers,
      builder: (context, _) {
        final items = transfers.items;
        if (items.isEmpty) {
          return const EmptyState(Icons.download, 'No downloads yet.');
        }
        return ListView.builder(
          itemCount: items.length,
          itemBuilder: (_, i) =>
              TransferTile(key: ObjectKey(items[i]), transfer: items[i]),
        );
      },
    );
  }
}
