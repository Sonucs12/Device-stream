import 'package:flutter/material.dart';

import '../../controllers/transfer_controller.dart';
import '../../core/formatters.dart';

class TransferTile extends StatelessWidget {
  const TransferTile({super.key, required this.transfer});

  final Transfer transfer;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: transfer,
      builder: (context, _) {
        final status = transfer.status;
        final size = formatBytes(transfer.entry.size);
        return ListTile(
          title: Text(transfer.entry.name),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              if (status != TransferStatus.done)
                LinearProgressIndicator(value: transfer.progress),
              if (status == TransferStatus.running)
                Text('${(transfer.progress * 100).floor()}%'),
              Text(
                switch (status) {
                  TransferStatus.running =>
                    '${formatBytes(transfer.received)} of $size',
                  TransferStatus.done => 'Saved to ${transfer.message}',
                  _ => transfer.message ?? 'Paused',
                },
              ),
            ],
          ),
          trailing: switch (status) {
            TransferStatus.running => IconButton(
                onPressed: transfer.pause,
                icon: const Icon(Icons.pause),
                tooltip: 'Pause',
              ),
            TransferStatus.done => const Icon(Icons.check_circle),
            _ => IconButton(
                onPressed: transfer.start,
                icon: const Icon(Icons.play_arrow),
                tooltip: 'Resume',
              ),
          },
        );
      },
    );
  }
}
