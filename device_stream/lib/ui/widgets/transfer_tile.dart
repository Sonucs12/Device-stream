import 'package:flutter/material.dart';

import '../../controllers/transfer_controller.dart';
import '../../core/formatters.dart';

class TransferTile extends StatelessWidget {
  const TransferTile({super.key, required this.transfer, this.onCancel});

  final Transfer transfer;
  final VoidCallback? onCancel;

  static String _progressText(Transfer transfer, String size) {
    final speed = transfer.speed.read(transfer.received);
    final text = '${formatBytes(transfer.received)} of $size';
    return speed > 0 ? '$text · ${formatSpeed(speed)}' : text;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: transfer,
      builder: (context, _) {
        final status = transfer.status;
        final size = formatBytes(transfer.entry.size);
        return ListTile(
          title: Text(transfer.entry.name),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              if (status != TransferStatus.done)
                LinearProgressIndicator(value: transfer.progress),
              if (status == TransferStatus.running)
                Text('${(transfer.progress * 100).floor()}%'),
              Text(
                transfer.cancelling ? 'Cancelling…' : switch (status) {
                  TransferStatus.running => _progressText(transfer, size),
                  TransferStatus.done => 'Saved to ${transfer.message}',
                  _ => transfer.message ?? 'Paused',
                },
              ),
            ],
            ),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!transfer.cancelling) switch (status) {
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
              if (status != TransferStatus.done && onCancel != null)
                IconButton(
                  onPressed: transfer.cancelling ? null : onCancel,
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Cancel transfer',
                  color: Theme.of(context).colorScheme.error,
                ),
            ],
          ),
        );
      },
    );
  }
}
