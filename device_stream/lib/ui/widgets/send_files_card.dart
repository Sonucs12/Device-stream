import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../controllers/host_controller.dart';
import '../../services/storage_service.dart';
import '../scan_receiver.dart';
import 'action_buttons.dart';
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
        final pairing = host.isSending ? host.pairing : null;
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
        final pairing = host.isSending ? host.pairing : null;
        return SectionCard(
          icon: LucideIcons.send,
          title: 'Send files',
          children: [
            if (pairing != null)
              Text(
                'Ready to send: ${host.folder}.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              )
            else
              const Text('Choose the files you want to send.'),
            TransferActionGrid(
              children: [
                for (final (label, icon, type) in _kinds)
                  TransferOutlineButton(
                    label: label,
                    icon: icon,
                    onPressed: host.busy ? null : () => _send(context, type),
                  ),
              ],
            ),
            if (pairing != null) ...[
              const Divider(),
              const Text('Connect the receiver', style: TextStyle(fontWeight: FontWeight.w600)),
              const Text('Let the receiving device find you in Nearby or scan your sender QR.'),
              TransferActionGrid(
                minColumnWidth: 172,
                children: [
                  BusyButton(
                    label: 'Show sender QR',
                    icon: Icons.qr_code,
                    onPressed: () => _showSendCode(context),
                  ),
                  if (Platform.isAndroid)
                    BusyButton(
                      kind: ButtonKind.tonal,
                      label: 'Scan receiver QR',
                      busyLabel: 'Connecting…',
                      icon: Icons.qr_code_scanner,
                      onPressed: () => scanAndSend(context, host),
                    ),
                ],
              ),
              ShareDownloadSwitch(host: host),
              ActionButtons(children: [
                  BusyButton(
                    kind: ButtonKind.outlined,
                    label: 'Manage devices',
                    icon: Icons.devices_other,
                    onPressed: onShowCode,
                  ),
                  BusyButton(
                    kind: ButtonKind.outlined,
                    label: 'Stop sending',
                    busyLabel: 'Stopping…',
                    icon: Icons.stop,
                    onPressed: host.stop,
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}
