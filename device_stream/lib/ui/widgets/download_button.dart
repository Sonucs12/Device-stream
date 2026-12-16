import 'package:flutter/material.dart';

import '../../client/remote_client.dart';
import '../../controllers/transfer_controller.dart';
import '../../models/remote_entry.dart';
import 'busy_button.dart';
import 'messages.dart';

/// Local download progress; pause and cancellation belong to the sender.
class DownloadButton extends StatelessWidget {
  const DownloadButton({
    super.key,
    required this.transfers,
    required this.client,
    required this.entry,
    this.color,
    this.showProgress = false,
  });

  final TransferController transfers;
  final RemoteClient client;
  final RemoteEntry entry;
  final Color? color;
  final bool showProgress;

  Future<void> _download(BuildContext context) async {
    final message = await transfers.add(client, entry);
    if (context.mounted) showMessage(context, message);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([transfers, client.downloadsAllowed]),
      builder: (_, _) {
        final transfer = transfers.find(client, entry.path);
        if (!client.downloadsAllowed.value) return const SizedBox.shrink();
        if (transfer != null) {
          if (!showProgress) {
            return Tooltip(
              message: transfer.directTransfer ? 'View transfer in Transfers' : 'View download in Watch',
              child: Icon(Icons.download_outlined, color: color),
            );
          }
          return ListenableBuilder(
            listenable: transfer,
            builder: (context, _) => _progress(context, transfer),
          );
        }
        final saved = transfers.savedPath(entry);
        if (saved != null) {
          return BusyIconButton(
            icon: Icons.download_done,
            tooltip: 'Downloaded. Open',
            color: color,
            onPressed: () => transfers.open(saved),
          );
        }
        return BusyIconButton(
          icon: Icons.download,
          tooltip: 'Download',
          color: color,
          onPressed: () => _download(context),
        );
      },
    );
  }

  Widget _progress(BuildContext context, Transfer transfer) {
    if (transfer.cancelling) {
      return const IconButton(onPressed: null, icon: Icon(Icons.hourglass_top), tooltip: 'Cancelling…');
    }
    if (transfer.status == TransferStatus.done) {
      return const Icon(Icons.check_circle, color: Colors.green);
    }
    if (transfer.status != TransferStatus.running) {
      final failed = transfer.status == TransferStatus.failed;
      return IconButton(
        onPressed: failed ? transfer.start : null,
        color: color,
        icon: Icon(failed ? Icons.refresh : Icons.hourglass_top),
        tooltip: failed ? 'Retry' : transfer.message ?? 'Paused',
      );
    }
    final percent = (transfer.progress * 100).floor();
    return IconButton(
      onPressed: null,
      tooltip: 'Downloading $percent%',
      icon: SizedBox.square(
        dimension: 30,
        child: Stack(
          alignment: Alignment.center,
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: transfer.progress,
              strokeWidth: 3,
              color: color,
              backgroundColor: Theme.of(context).colorScheme.outlineVariant,
            ),
            Center(
              child: Text(
                '$percent',
                style: TextStyle(fontSize: 10, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
