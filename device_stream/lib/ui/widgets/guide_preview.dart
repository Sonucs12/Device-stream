import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'dialog_details.dart';

/// Static examples using the same icons, labels and theme as real controls.
/// These never start discovery, open a permission prompt or expose credentials.
class GuidePreview extends StatelessWidget {
  const GuidePreview({super.key, required this.section});
  final String section;

  Widget _action(BuildContext context, IconData icon, String label) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        border: Border.all(color: colors.outline),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 8,
        children: [
          Icon(icon, size: 18, color: colors.primary),
          Flexible(child: Text(label, textAlign: TextAlign.center,
            style: TextStyle(color: colors.primary))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: 'Illustration of the app screen, not interactive',
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Text('Example screen', style: theme.textTheme.bodySmall),
            if (section == 'Start sharing') ...[
              const DialogHeading(icon: Icons.wifi_tethering, title: 'Share'),
              _action(context, Icons.folder_open, 'Select folder'),
              _action(context, Icons.file_present, 'Select files'),
            ] else if (section == 'On the sender') ...[
              const DialogHeading(icon: LucideIcons.send, title: 'Send files'),
              _action(context, Icons.add, 'Add files'),
              _action(context, LucideIcons.qrCode, 'Show sender QR'),
              _action(context, LucideIcons.radar, 'Nearby'),
              _action(context, LucideIcons.scanLine, 'Scan to send (Android)'),
            ] else if (section == 'On the receiver') ...[
              const DialogHeading(icon: LucideIcons.download, title: 'Receive files'),
              const Text('Ready to receive', textAlign: TextAlign.center),
              _action(context, LucideIcons.qrCode, 'Show QR'),
              _action(context, LucideIcons.scanLine, 'Scan to receive (Android)'),
            ] else ...[
              const DialogHeading(icon: LucideIcons.shieldCheck, title: 'Allow this device?'),
              const Text('Verify that both devices display the same code.'),
              const VerificationCodePanel(code: '482916'),
              const Text('Example code only. Compare the actual code on both devices.'),
            ],
          ],
        ),
      ),
    );
  }
}
