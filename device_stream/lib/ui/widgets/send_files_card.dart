import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../controllers/host_controller.dart';
import '../scan_receiver.dart';
import 'action_buttons.dart';
import 'busy_button.dart';
import 'messages.dart';
import 'section_card.dart';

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
    ('Photos', Icons.image, FileType.image),
    ('Videos', Icons.movie, FileType.video),
    ('Music', Icons.music_note, FileType.audio),
    ('Any files', Icons.insert_drive_file, FileType.any),
  ];

  Future<void> _send(BuildContext context, FileType type) async {
    await host.startFiles(() async {
      final picked = await FilePicker.pickFiles(type: type);
      return [for (final file in picked) file.path]
          .whereType<String>()
          .toList();
    });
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
        final pairing = host.pairing;
        return SectionCard(
          icon: Icons.send,
          title: 'Send files',
          children: [
            Text(
              pairing == null
                  ? 'Choose what to send, then connect the other device.'
                  : 'Ready: ${host.folder}. On the other device open Watch and '
                      'choose "${pairing.name}".',
            ),
            ActionButtons(
              children: [
                for (final (label, icon, type) in _kinds)
                  BusyButton(
                    kind: ButtonKind.outlined,
                    label: label,
                    icon: icon,
                    onPressed:
                        host.busy ? null : () => _send(context, type),
                  ),
              ],
            ),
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
                      label: 'Scan laptop QR code',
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
