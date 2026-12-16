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
  const OutgoingTransfers({super.key, required this.host, this.embedded = false});
  final HostController host;
  final bool embedded;

  @override
  State<OutgoingTransfers> createState() => _OutgoingTransfersState();
}

String _progressText(OutgoingTransfer transfer) {
  final text = '${formatProgress(transfer.sent, transfer.total, finished: transfer.finished)}'
      ' · ${(transfer.progress * 100).floor()}%';
  if (!transfer.streaming) return text;
  final speed = transfer.speed.read(transfer.sent);
  return speed > 0 ? '$text · ${formatSpeed(speed)}' : text;
}

class _OutgoingTransfersState extends State<OutgoingTransfers> {
  late final Timer _refresh;

  @override
  void initState() {
    super.initState();
    _refresh = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (widget.host.devices.value.any((d) => d.outgoing.any((t) => t.streaming))) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _refresh.cancel();
    super.dispose();
  }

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
            for (final transfer in device.outgoing) (device, transfer),
      ];
      final recent = [
        for (final device in devices)
          if (!device.revoked)
            for (final transfer in device.recentOutgoing) (device, transfer),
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
                        _UploadIcon(active: transfer.streaming && !transfer.cancelled, sent: transfer.finished && transfer.sentFully),
                        Expanded(child: FileNameText(transfer.name, style: Theme.of(context).textTheme.bodyLarge)),
                      ],
                    ),
                    Text(_status(device, transfer), style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 6,
                          children: [
                            if (!transfer.finished) LinearProgressIndicator(value: transfer.progress),
                            Text(_progressText(transfer), style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
                          ],
                        )),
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
                          icon: const Icon(Icons.close),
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

/// A small local animation; never rebuild the entire transfer card per frame.
class _UploadIcon extends StatefulWidget {
  const _UploadIcon({required this.active, required this.sent});
  final bool active;
  final bool sent;

  @override
  State<_UploadIcon> createState() => _UploadIconState();
}

class _UploadIconState extends State<_UploadIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(covariant _UploadIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    _update();
  }

  void _update() {
    if (widget.active && !MediaQuery.disableAnimationsOf(context)) {
      if (!_animation.isAnimating) _animation.repeat(reverse: true);
    } else {
      _animation.stop();
      _animation.value = 0;
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _animation,
    child: Icon(widget.sent ? Icons.check_circle_outline : Icons.upload,
      color: widget.active ? Theme.of(context).colorScheme.primary : null),
    builder: (context, child) => Transform.translate(
      offset: Offset(0, -3 * _animation.value),
      child: child,
    ),
  );
}
