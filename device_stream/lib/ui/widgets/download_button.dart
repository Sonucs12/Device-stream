import 'package:flutter/material.dart';

import '../../client/remote_client.dart';
import '../../controllers/transfer_controller.dart';
import '../../models/remote_entry.dart';
import 'busy_button.dart';
import 'messages.dart';

/// The download button of one remote file. While downloading it shows the
/// progress and pauses on tap; afterwards it opens the file.
class DownloadButton extends StatelessWidget {
  const DownloadButton({
    super.key,
    required this.transfers,
    required this.client,
    required this.entry,
    this.color,
  });

  final TransferController transfers;
  final RemoteClient client;
  final RemoteEntry entry;
  final Color? color;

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
        if (!client.downloadsAllowed.value && transfers.savedPath(entry) == null) {
          return const Tooltip(
            message: 'Downloads disabled by the sharing device',
            child: Icon(Icons.download_for_offline_outlined, color: Colors.grey),
          );
        }
        if (transfer != null) {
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
    if (transfer.status != TransferStatus.running) {
      final waiting = transfer.message == 'Waiting';
      return IconButton(
        onPressed: transfer.start,
        color: color,
        icon: Icon(waiting ? Icons.hourglass_top : Icons.refresh),
        tooltip: waiting ? 'Waiting' : 'Resume',
      );
    }
    final percent = (transfer.progress * 100).floor();
    return IconButton(
      onPressed: transfer.pause,
      tooltip: 'Downloading $percent%. Tap to pause',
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
