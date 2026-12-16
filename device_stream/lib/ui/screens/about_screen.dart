import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/link_opener.dart';
import '../navigation.dart';
import '../widgets/messages.dart';
import '../widgets/guide_text.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import 'user_guide_screen.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  Future<void> _open(BuildContext context, ExternalLink link) async {
    if (await openExternal(link)) return;
    await Clipboard.setData(ClipboardData(text: link.url));
    if (context.mounted) {
      showMessage(context, 'Link copied. Open it in your browser.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('About')),
    body: PageBody(
      title: 'DeviceStream',
      children: [
        const _AppHeader(),
        SectionCard(
          icon: Icons.info_outline,
          title: 'About the app',
          children: [
            const GuideText('A personal **file-streaming, sharing and cross-device sync app** for Android and Windows.'),
            const GuideText('**Watch videos**, listen to music, view photos or transfer files from another device. A local **Wi-Fi or hotspot** connection works without internet or cloud uploads.'),
            const GuideText('**Streaming** transfers data as you watch, without first copying the whole file. **Ecosystem** lets paired devices exchange copied text, links and screenshots. Remote VPN file sharing and app updates use internet data.'),
          ],
        ),
        const SectionCard(
          icon: Icons.apps_outlined,
          title: 'Features',
          children: [
            GuideText('**Share** - Select files or folders, or connect first and assign files to each paired device. Manage download permissions and remove access.'),
            GuideText('**Watch** - Browse photos, play music and stream videos directly, with player controls, subtitles and playback speed.'),
            GuideText('**Transfers** - Select multiple files or drag and drop them into the Windows send list. Send to nearby or already connected devices, or pair using QR codes. Review incoming files before accepting.'),
            GuideText('**Transfer controls** - Track individual sending and receiving progress, pause, resume or cancel a file, stop active sending and open saved files from Received files.'),
            GuideText('**Ecosystem** - Sync copied text, links and screenshots with an approved device. View sent and received history, open links, preview or save images, and open screenshots in the system viewer or gallery.'),
            GuideText('**Clipboard sync** - Paste supported received content directly into other apps. Auto-sync copied text, screenshots, clipboard copying and reconnection default to on when Ecosystem is enabled. Pause or resume sync, or switch off individual settings.'),
            GuideText('**Local connections** - Nearby discovery, QR codes and pairing links over Wi-Fi or hotspot; Bluetooth tethering for lighter transfers. Optional VPN mode for file sharing. Ecosystem uses a separate local connection.'),
            GuideText('**App experience** - Light/dark themes, shared draggable sheets, Android updates and managed Windows updates.'),
          ],
        ),
        SectionCard(
          icon: Icons.person_outline,
          title: 'Why I created it',
          children: [
            const GuideText('I often had **HD videos** on my phone that I wanted to watch on my laptop. Connecting a cable, copying the file and waiting for the transfer was inconvenient, especially with large videos.'),
            const GuideText('I created DeviceStream to remove those extra steps. **Connect** both devices, **scan a QR code** or **pair nearby**, and watch directly from the phone. Download only when you need a copy.'),
            Text('Sonu Kumar', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const Text('Creator of DeviceStream'),
            OutlinedButton.icon(
              onPressed: () => _open(context, ExternalLink.profile),
              icon: const Icon(Icons.open_in_new),
              label: const Text('My GitHub'),
            ),
          ],
        ),
        SectionCard(
          icon: Icons.desktop_windows_outlined,
          title: 'Install on Windows',
          children: [
            const GuideText('**Download DeviceStream-Setup.exe** from Latest releases, run the installer and open the installed app. Use **Settings > App update** for future updates.'),
            const GuideText('For a portable copy, **extract all** files from DeviceStream-Windows.zip before opening device_stream.exe. Setup.exe is recommended.'),
            OutlinedButton.icon(
              onPressed: () => _open(context, ExternalLink.releases),
              icon: const Icon(Icons.download_outlined),
              label: const Text('Latest releases'),
            ),
            OutlinedButton.icon(
              onPressed: () => pushPage<void>(context, const WindowsInstallGuideScreen()),
              icon: const Icon(Icons.menu_book_outlined),
              label: const Text('Windows installation guide'),
            ),
          ],
        ),
        const SectionCard(
          icon: Icons.shield_outlined,
          title: 'Security & privacy',
          children: [
            GuideText('Device-to-device connections use **TLS encryption** and verified certificate fingerprints. Compare both **six-digit codes** before approving nearby requests.'),
            GuideText('Sharing is **read-only**. Manage shared files and **Allow downloads** for each connected device. Remote devices cannot change or delete your originals. **Remove** a device or **Stop sharing** to revoke access.'),
            GuideText('Ecosystem has separate pairing and does not grant access to folders. Automatic clipboard and screenshot sync can be switched off in Ecosystem settings. Pair only with a trusted peer; Android background clipboard access is restricted.'),
            GuideText('Optional installation statistics are **off by default**. If enabled, only a random installation ID, platform and build are reported; no shared files or clipboard contents. Local features work without analytics.'),
            GuideText('Keep **QR codes and pairing links private**. Share only trusted files and devices. Authorized receivers can keep downloaded copies.'),
          ],
        ),
        SectionCard(
          icon: Icons.code,
          title: 'Project & contributions',
          children: [
            const GuideText('Free for **personal and noncommercial use**. Study the source, submit improvements, report issues or star the project. Selling, monetizing or claiming the original app as your own is prohibited without permission.'),
            OutlinedButton.icon(
              onPressed: () => _open(context, ExternalLink.repository),
              icon: const Icon(Icons.star_border),
              label: const Text('View project / Star on GitHub'),
            ),
            OutlinedButton.icon(
              onPressed: () => _open(context, ExternalLink.issues),
              icon: const Icon(Icons.bug_report_outlined),
              label: const Text('Report an issue'),
            ),
            OutlinedButton.icon(
              onPressed: () => _open(context, ExternalLink.releases),
              icon: const Icon(Icons.download_outlined),
              label: const Text('Latest releases'),
            ),
          ],
        ),
        SectionCard(
          icon: Icons.description_outlined,
          title: 'License',
          children: [
            const Text('DeviceStream Personal and Noncommercial Source License. Copyright © 2026 Sonu Kumar. Third-party components retain their own licenses.'),
            OutlinedButton(
              onPressed: () => pushPage<void>(context, const _ProjectLicenseScreen()),
              child: const Text('Read project license'),
            ),
            OutlinedButton(
              onPressed: () => showLicensePage(context: context, applicationName: 'DeviceStream'),
              child: const Text('Third-party notices'),
            ),
          ],
        ),
        OutlinedButton.icon(
          onPressed: () => pushPage<void>(context, const UserGuideScreen()),
          icon: const Icon(Icons.menu_book_outlined),
          label: const Text('Open user guide'),
        ),
      ],
    ),
  );
}

class _ProjectLicenseScreen extends StatelessWidget {
  const _ProjectLicenseScreen();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Project license')),
    body: FutureBuilder<String>(
      future: rootBundle.loadString('assets/LICENSE.txt'),
      builder: (context, snapshot) => PageBody(
        title: 'License',
        children: [
          if (snapshot.hasData)
            SelectableText(snapshot.data!)
          else if (snapshot.hasError)
            const Text('Could not read the license. See LICENSE in the GitHub repository.')
          else
            const Center(child: CircularProgressIndicator()),
        ],
      ),
    ),
  );
}

/// The app icon at the top of the page.
class _AppHeader extends StatelessWidget {
  const _AppHeader();

  @override
  Widget build(BuildContext context) => Center(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Image.asset('assets/logo.png', width: 88, height: 88),
    ),
  );
}
