import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/android_bridge.dart';
import '../../services/link_opener.dart';
import 'action_buttons.dart';
import 'messages.dart';
import 'muted_text.dart';
import 'qr_code.dart';
import 'section_card.dart';
import 'settings_row_style.dart';
import 'settings_sheet.dart';

enum AppDownload {
  android('Android', Icons.android, 'MyStream.apk', 'APK · ARM64'),
  windows('Windows', Icons.desktop_windows_outlined, 'MyStream-Setup.exe', 'Windows installer');

  const AppDownload(this.label, this.icon, this.asset, this.description);
  final String label, asset, description;
  final IconData icon;
  String get url => '${ExternalLink.releases.url}/download/$asset';
  String get message => 'Download MyStream for $label: $url';
}

class ShareAppCard extends StatelessWidget {
  const ShareAppCard({super.key});

  Future<void> _copy(BuildContext context, AppDownload download) async {
    try {
      await Clipboard.setData(ClipboardData(text: download.url));
      if (context.mounted) showMessage(context, 'Download link copied.');
    } catch (_) {
      if (context.mounted) showMessage(context, 'Could not copy the link.', error: true);
    }
  }

  Future<void> _share(BuildContext context, AppDownload download) async {
    try {
      if (await AndroidBridge.shareText(download.message)) return;
    } catch (_) {}
    if (context.mounted) await _copy(context, download);
  }

  Future<void> _show(BuildContext context, AppDownload download) =>
      showSettingsSheet(context, icon: download.icon, title: 'Share for ${download.label}',
        children: (context) => [
          QrCode(download.url, size: 180),
          const Center(child: MutedText('Scan to download the latest release.')),
          ActionButtons(windowsRow: true, children: [
            OutlinedButton.icon(onPressed: () => _copy(context, download),
              icon: const Icon(Icons.copy), label: const Text('Copy link')),
            if (Platform.isAndroid)
              FilledButton.icon(onPressed: () => _share(context, download),
                icon: const Icon(Icons.share_outlined), label: const Text('Share link'))
            else
              FilledButton.icon(onPressed: () async {
                if (!await openExternal(ExternalLink.releases) && context.mounted) {
                  await _copy(context, download);
                }
              }, icon: const Icon(Icons.open_in_new), label: const Text('Releases')),
          ]),
          if (download == AppDownload.android)
            TextButton(onPressed: () async {
              if (!await openExternal(ExternalLink.releases) && context.mounted) {
                showMessage(context, 'Could not open releases.', error: true);
              }
            }, child: const Text('Other Android versions')),
        ],
      );

  @override
  Widget build(BuildContext context) => SectionCard(
    icon: Icons.share_outlined,
    title: 'Share app',
    spacing: 4,
    children: [
      for (final download in AppDownload.values)
        ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          leading: Icon(download.icon, color: Theme.of(context).colorScheme.primary),
          title: Text(download.label, style: settingsRowTitleStyle(context)),
          subtitle: Text(download.description, style: settingsRowSubtitleStyle(context)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _show(context, download),
        ),
    ],
  );
}
