import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/host_controller.dart';
import '../../core/formatters.dart';

/// Only actual outgoing file requests are included. Media previews are never
/// reported as transfers. Poll byte counters without rebuilding the host UI.
class OutgoingTransfers extends StatefulWidget {
  const OutgoingTransfers({super.key, required this.host, this.embedded = false});
  final HostController host;
  final bool embedded;

  @override
  State<OutgoingTransfers> createState() => _OutgoingTransfersState();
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
                title: Text(transfer.name),
                trailing: transfer.finished ? null : IconButton(
                  onPressed: transfer.cancelled ? null : () async {
                    final yes = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Cancel sending?'),
                        content: Text('Stop sending ${transfer.name} to ${device.name}? Other transfers will continue.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep')),
                          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Cancel transfer')),
                        ],
                      ),
                    );
                    if (yes == true && mounted) widget.host.cancelOutgoing(device, transfer);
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
