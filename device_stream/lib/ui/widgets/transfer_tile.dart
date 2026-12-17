import 'package:flutter/material.dart';

import '../../controllers/transfer_controller.dart';
import '../../core/formatters.dart';
import 'file_name_text.dart';
import 'progress_line.dart';

class TransferTile extends StatelessWidget {
  const TransferTile({super.key, required this.transfer, this.onCancel});

  final Transfer transfer;
  final VoidCallback? onCancel;

  static String _progressText(Transfer transfer) {
    return '${formatProgress(transfer.received, transfer.entry.size)}'
        ' · ${(transfer.progress * 100).floor()}%';
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(child: ListenableBuilder(
      listenable: transfer,
      child: FileNameText(transfer.entry.name),
      builder: (context, title) {
        final status = transfer.status;
        return ListTile(
          title: title,
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: ProgressLine(
              showBar: status != TransferStatus.done,
              value: transfer.progress,
              text: transfer.cancelling ? 'Cancelling…' : switch (status) {
                TransferStatus.running => _progressText(transfer),
                TransferStatus.done => 'Saved to ${transfer.message}',
                _ => transfer.message ?? 'Paused',
              },
            ),
          ),
          trailing: status == TransferStatus.done
              ? const Icon(Icons.check_circle, color: Colors.green)
              : status == TransferStatus.failed && !transfer.cancelling
                  ? TextButton(onPressed: transfer.start, child: const Text('Retry'))
                  : null,
        );
      },
    ));
  }
}
