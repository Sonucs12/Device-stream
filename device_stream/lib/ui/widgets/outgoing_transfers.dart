import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/host_controller.dart';
import '../../core/formatters.dart';
import '../../host/session_registry.dart';
import 'dialogs.dart';

/// Only actual outgoing file requests are included. Media previews are never
/// reported as transfers. Poll byte counters without rebuilding the host UI.
class OutgoingTransfers extends StatefulWidget {
  const OutgoingTransfers({super.key, required this.host, this.embedded = false});
  final HostController host;
  final bool embedded;

  @override
  State<OutgoingTransfers> createState() => _OutgoingTransfersState();
}

String _progressText(OutgoingTransfer transfer) {
  final text = '${formatProgress(transfer.sent, transfer.total, finished: transfer.finished)}'
      ' · ${(transfer.progress * 100).floor()}%';
  if (transfer.finished) return text;
  final speed = transfer.speed.read(transfer.sent);
  return speed > 0 ? '$text · ${formatSpeed(speed)}' : text;
}

class _OutgoingTransfersState extends State<OutgoingTransfers> {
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
      final recent = [
        for (final device in devices)
          if (!device.revoked)
            for (final transfer in device.recentOutgoing) (device, transfer),
      ].take(20).toList();
      if (active.isEmpty && recent.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(active.isEmpty ? 'Recent sent files' : 'Sending files', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          for (final (device, transfer) in [...active, ...recent])
            Card(
              color: widget.embedded ? Theme.of(context).colorScheme.surfaceContainerHighest : null,
              child: ListTile(
                leading: Icon(transfer.finished && transfer.sentFully ? Icons.check_circle_outline : Icons.upload),
                title: Text(
                  transfer.name,
                  maxLines: transfer.finished &&
                          Theme.of(context).platform == TargetPlatform.android
                      ? 1
                      : null,
                  overflow: transfer.finished &&
                          Theme.of(context).platform == TargetPlatform.android
                      ? TextOverflow.ellipsis
                      : null,
                ),
                trailing: transfer.finished ? null : IconButton(
                  onPressed: transfer.cancelled ? null : () async {
                    final yes = await confirmDialog(
                      context,
                      title: 'Cancel sending?',
                      message: 'Stop sending ${transfer.name} to '
                          '${device.name}? Other transfers will continue.',
                      action: 'Cancel transfer',
                      cancel: 'Keep',
                    );
                    if (yes && mounted) widget.host.cancelOutgoing(device, transfer);
                  },
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Cancel transfer',
                  color: Theme.of(context).colorScheme.error,
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Text(transfer.finished
                        ? '${transfer.cancelled ? 'Cancelled' : transfer.sentFully ? 'Sent' : 'Interrupted'} · ${device.name}'
                        : transfer.cancelled ? 'Cancelling…' : 'To ${device.name}'),
                    if (!transfer.finished)
                      LinearProgressIndicator(value: transfer.progress),
                    Text(_progressText(transfer)),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}
