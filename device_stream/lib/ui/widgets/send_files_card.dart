import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../controllers/host_controller.dart';
import '../../host/session_registry.dart';
import '../../services/storage_service.dart';
import '../scan_receiver.dart';
import 'busy_button.dart';
import 'connected_devices.dart';
import 'messages.dart';
import 'network_setup.dart';
import 'section_card.dart';
import 'transfer_actions.dart';

/// Chooses pictures, videos or other files and offers only those to another
/// device.
class SendFilesCard extends StatelessWidget {
  const SendFilesCard({
    super.key,
    required this.host,
    required this.onShowCode,
  });

  final HostController host;

  /// Opens Share to manage the connected devices and their permissions.
  final VoidCallback onShowCode;

  static const _kinds = [
    ('Photos', LucideIcons.image, FileType.image),
    ('Videos', LucideIcons.video, FileType.video),
    ('Music', LucideIcons.music, FileType.audio),
    ('Any files', LucideIcons.file, FileType.any),
  ];

  Future<void> _send(BuildContext context, FileType type) async {
    final connected = host.devices.value.where((device) => device.isActive && !device.revoked).toList();
    if (connected.isNotEmpty) {
      final device = await showDialog<ClientSession>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Choose connected device'),
          children: [
            for (final device in connected)
              ListTile(
                leading: const Icon(Icons.devices_other),
                title: Text(device.name),
                subtitle: Text(host.canDownload(device) ? 'Connected · No pairing needed' : 'Downloads disabled'),
                enabled: host.canDownload(device),
                onTap: host.canDownload(device) ? () => Navigator.pop(context, device) : null,
              ),
          ],
        ),
      );
      if (device == null || !context.mounted) return;
      final message = await host.offerToConnected(device, () => pickFilesToSend(type));
      if (context.mounted && message.isNotEmpty) showMessage(context, message);
      return;
    }
    if (!await ensurePairingNetwork(context, allowVpn: host.settings.value.allowVpn) || !context.mounted) return;
    if (host.isSharing) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Replace the current share?'),
          content: const Text('Choosing new files ends the current share and disconnects its viewers. Existing downloads from other devices are unaffected.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Continue')),
          ],
        ),
      );
      if (replace != true || !context.mounted) return;
    }
    await host.startFiles(() => pickFilesToSend(type), forTransfer: true);
    final error = host.error;
    if (context.mounted && error != null) {
      showMessage(context, error, error: true);
    }
  }

  Future<void> _showSendCode(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: host,
      builder: (context, _) {
        final pairing = host.hasPublicSend ? host.pairing : null;
        return AlertDialog(
          scrollable: true,
          title: const Text('Send files · Sender QR'),
          content: SizedBox(
            width: 280,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                if (pairing == null)
                  const Text('Sending has stopped.')
                else ...[
                  const Text('On the receiving phone, open Transfers → Receive files → Scan sender QR.', textAlign: TextAlign.center),
                  QrImageView(data: pairing.encode(), size: 220, backgroundColor: Colors.white),
                  const Text('On Windows, use Nearby on the receiving device instead.', textAlign: TextAlign.center),
                ],
              ],
            ),
          ),
          actions: [
            if (pairing != null)
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: pairing.encode()));
                  if (context.mounted) showMessage(context, 'Sender link copied.');
                },
                icon: const Icon(Icons.copy),
                label: const Text('Copy link'),
              ),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
          ],
        );
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: host,
      builder: (context, _) {
        final pairing = host.hasPublicSend ? host.pairing : null;
        return SectionCard(
          icon: LucideIcons.send,
          title: 'Send files',
          children: [
            TransferActionGrid(
              minColumnWidth: 116,
              children: [
                for (final (label, icon, type) in _kinds)
                  TransferOutlineButton(
                    label: label,
                    icon: icon,
                    onPressed: host.busy ? null : () => _send(context, type),
                  ),
              ],
            ),
            if (host.isSending) ...[
              Text('Ready to send: ${host.sendingLabel}',
                style: Theme.of(context).textTheme.bodySmall),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  BusyButton(
                    kind: ButtonKind.outlined,
                    label: 'Stop sending',
                    busyLabel: 'Stopping…',
                    icon: Icons.stop,
                    onPressed: host.busy ? null : host.stopSending,
                  ),
                  if (pairing != null)
                    BusyButton(
                      label: 'Show sender QR',
                      icon: Icons.qr_code,
                      onPressed: () => _showSendCode(context),
                    ),
                  if (pairing != null && Platform.isAndroid)
                    BusyButton(
                      kind: ButtonKind.tonal,
                      label: 'Scan QR',
                      busyLabel: 'Connecting…',
                      icon: Icons.qr_code_scanner,
                      onPressed: () => scanAndSend(context, host),
                    ),
                  IconButton.outlined(
                    tooltip: 'Manage connected devices',
                    onPressed: onShowCode,
                    icon: const Icon(Icons.devices_other),
                  ),
                  ShareDownloadSwitch(host: host, iconOnly: true),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}
