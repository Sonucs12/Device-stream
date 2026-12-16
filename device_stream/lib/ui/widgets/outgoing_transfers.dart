import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/host_controller.dart';
import '../../core/formatters.dart';
import '../../host/session_registry.dart';
import 'dialogs.dart';
import 'file_name_text.dart';

/// Only actual outgoing file requests are included. Media previews are never
/// reported as transfers. Poll byte counters without rebuilding the host UI.
class OutgoingTransfers extends StatefulWidget {
  const OutgoingTransfers({super.key, required this.host, this.embedded = false, this.activeTab, this.direct = true});
  final bool direct;
  final ValueNotifier<bool>? activeTab;
  final HostController host;
  final bool embedded;

  @override
  State<OutgoingTransfers> createState() => _OutgoingTransfersState();
}

String _progressText(OutgoingTransfer transfer) {
  return '${formatProgress(transfer.sent, transfer.total, finished: transfer.finished)}'
      ' · ${(transfer.progress * 100).floor()}%';
}

class _OutgoingTransfersState extends State<OutgoingTransfers> {

  String _status(ClientSession device, OutgoingTransfer transfer) {
    if (transfer.finished) {
      return '${transfer.cancelled ? 'Cancelled' : transfer.sentFully ? 'Sent' : 'Interrupted'} · ${device.name}';
    }
    final status = transfer.cancelled ? 'Cancelling…' : transfer.paused ? 'Paused'
        : transfer.streaming ? 'Sending' : transfer.awaitingReceipt ? 'Finishing'
        : transfer.ready ? 'Resuming' : 'Interrupted';
    return '$status · ${device.name}';
  }

  Future<void> _cancel(ClientSession device, OutgoingTransfer transfer) async {
    final yes = await confirmDialog(
      context,
      title: 'Cancel sending?',
      detail: transfer.name,
      message: 'Stop sending this file to ${device.name}? Other transfers will continue.',
      action: 'Cancel transfer',
      cancel: 'Keep',
    );
    if (yes && mounted) widget.host.cancelOutgoing(device, transfer);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.host.devices,
    builder: (context, devices, _) {
      final active = [
        for (final device in devices)
          if (!device.revoked)
            for (final transfer in device.outgoing)
              if (transfer.directTransfer == widget.direct) (device, transfer),
      ];
      // Direct sends are acknowledged by the success card; keep history
      // only for normal Share downloads. The protocol retains bounded receipts.
      final recent = widget.direct ? <(ClientSession, OutgoingTransfer)>[] : [
        for (final device in devices)
          if (!device.revoked)
            for (final transfer in device.recentOutgoing)
              if (transfer.directTransfer == widget.direct) (device, transfer),
      ].take(20).toList();
      if (active.isEmpty && recent.isEmpty) return const SizedBox.shrink();
      final colors = Theme.of(context).colorScheme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(active.isEmpty ? 'Recent sent files' : 'Sending files', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          for (final (device, transfer) in [...active, ...recent])
            Card(
              key: ObjectKey(transfer),
              color: widget.embedded ? colors.surfaceContainerHighest : null,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 6,
                  children: [
                    Row(
                      spacing: 12,
                      children: [
                        Icon(transfer.finished && transfer.sentFully ? Icons.check_circle : Icons.upload,
                          color: transfer.finished && transfer.sentFully ? Colors.green : transfer.streaming ? colors.primary : null),
                        Expanded(child: FileNameText(transfer.name, style: Theme.of(context).textTheme.bodyLarge)),
                      ],
                    ),
                    Text(_status(device, transfer), style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(child: _OutgoingProgress(transfer: transfer, activeTab: widget.activeTab)),
                        if (!transfer.finished && transfer.id != null && !transfer.cancelled)
                          IconButton(
                            tooltip: transfer.streaming ? 'Pause' : 'Resume',
                            onPressed: transfer.awaitingReceipt || transfer.ready ? null : () {
                              if (transfer.streaming) {
                                widget.host.pauseOutgoing(device, transfer);
                              } else {
                                widget.host.resumeOutgoing(device, transfer);
                              }
                            },
                            icon: Icon(transfer.streaming ? Icons.pause : Icons.play_arrow),
                          ),
                      ],
                    ),
                    if (!transfer.finished)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: transfer.cancelled ? null : () => _cancel(device, transfer),
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Cancel transfer'),
                          style: TextButton.styleFrom(foregroundColor: colors.error),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// Only this progress subtree refreshes as bytes change. The rest of the
/// card, completed history and other pages do not rebuild on each tick.
class _OutgoingProgress extends StatefulWidget {
  const _OutgoingProgress({required this.transfer, this.activeTab});
  final ValueNotifier<bool>? activeTab;
  final OutgoingTransfer transfer;

  @override
  State<_OutgoingProgress> createState() => _OutgoingProgressState();
}

class _OutgoingProgressState extends State<_OutgoingProgress> {
  Timer? _timer;
  int _last = -1;

  @override
  void initState() {
    super.initState();
    widget.activeTab?.addListener(_visibilityChanged);
    _sync();
  }

  @override
  void didUpdateWidget(covariant _OutgoingProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeTab != widget.activeTab) {
      oldWidget.activeTab?.removeListener(_visibilityChanged);
      widget.activeTab?.addListener(_visibilityChanged);
    }
    _sync();
  }

  void _visibilityChanged() {
    _sync();
    if (mounted && (widget.activeTab?.value ?? true)) setState(() {});
  }

  void _sync() {
    final transfer = widget.transfer;
    if (!(widget.activeTab?.value ?? true) || !transfer.streaming || transfer.finished || transfer.cancelled) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(const Duration(milliseconds: 500), (_) {
      final current = widget.transfer;
      if (!current.streaming || current.finished || current.cancelled) {
        _timer?.cancel();
        _timer = null;
        return;
      }
      if (_last == current.sent) return;
      _last = current.sent;
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    widget.activeTab?.removeListener(_visibilityChanged);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final transfer = widget.transfer;
    _last = transfer.sent;
    return RepaintBoundary(child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        if (!transfer.finished) LinearProgressIndicator(value: transfer.progress),
        Text(_progressText(transfer), style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ],
    ));
  }
}
