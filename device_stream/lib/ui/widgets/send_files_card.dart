import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'dialog_details.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../controllers/host_controller.dart';
import '../../host/session_registry.dart';
import '../../services/storage_service.dart';
import '../navigation.dart';
import 'busy_button.dart';
import 'connected_devices.dart';
import 'dialogs.dart';
import 'messages.dart';
import 'network_setup.dart';
import 'qr_code.dart';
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
      // A connected device, or "new" for one that has not paired yet.
      final choice = await showDialog<Object>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const DialogHeading(title: 'Choose connected device'),
          children: [
            for (final device in connected)
              ListTile(
                leading: const Icon(Icons.devices_other),
                title: Text(device.name),
                subtitle: Text(host.canDownload(device) ? 'Connected · No pairing needed' : 'Downloads disabled'),
                enabled: host.canDownload(device),
                onTap: host.canDownload(device) ? () => Navigator.pop(context, device) : null,
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('Send to a new device'),
              onTap: () => Navigator.pop(context, 'new'),
            ),
          ],
        ),
      );
      if (choice == null || !context.mounted) return;
      if (choice is ClientSession) {
        final message = await host.offerToConnected(choice, () => pickFilesToSend(type));
        if (context.mounted && message.isNotEmpty) showMessage(context, message);
        return;
      }
    }
    if (!await ensurePairingNetwork(context, allowVpn: host.settings.value.allowVpn) || !context.mounted) return;
    if (host.isSharing) {
      final replace = await confirmDialog(
        context,
        title: 'Replace the current share?',
        message: 'Choosing new files ends the current share and disconnects '
            'its viewers. Existing downloads from other devices are unaffected.',
        action: 'Continue',
      );
      if (!replace || !context.mounted) return;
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
          title: const DialogHeading(title: 'Send files · Sender QR'),
          content: SizedBox(
            width: 280,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                if (pairing == null)
                  const Text('Sending has stopped.')
                else ...[
                  const Text('On the receiving phone, open Transfers → Receive files → Scan to receive.', textAlign: TextAlign.center),
                  QrCode(pairing.encode()),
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
                      label: 'Scan to send',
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
