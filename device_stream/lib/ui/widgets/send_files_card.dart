import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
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

  /// Opens the page with the QR code and pairing link.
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
                'Ready: ${host.folder}. Open Receive files on the other device.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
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
            if (pairing != null) ShareDownloadSwitch(host: host),
            if (pairing != null)
              ActionButtons(
                children: [
                  BusyButton(
                    label: 'Show QR code',
                    icon: Icons.qr_code,
                    onPressed: onShowCode,
                  ),
                  if (Platform.isAndroid)
                    BusyButton(
                      kind: ButtonKind.tonal,
                      label: 'Scan receiver QR code',
                      busyLabel: 'Connecting…',
                      icon: Icons.qr_code_scanner,
                      onPressed: () => scanAndSend(context, host),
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
        );
      },
    );
  }
}
