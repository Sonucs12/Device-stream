import 'package:flutter/material.dart';

import '../widgets/page_body.dart';
import '../widgets/guide_preview.dart';
import '../widgets/section_card.dart';

class _GuideTopic {
  const _GuideTopic(this.icon, this.title, this.summary, this.sections);
  final IconData icon;
  final String title;
  final String summary;
  final List<(String, List<String>)> sections;
}

const _topics = <_GuideTopic>[
  _GuideTopic(Icons.play_circle_outline, 'Watch without copying', 'Stream a phone video on your laptop.', [
    ('Connect and watch', [
      'Install DeviceStream on both devices. Connect both to the same Wi-Fi or connect the laptop to the phone hotspot.',
      'On the phone, open Share > Choose a folder and select your video folder. Grant storage access if asked.',
      'On the laptop, open Watch > Nearby devices, select the phone, compare the six-digit codes and allow access on the phone.',
      'Open a video from the shared file list. It plays as data arrives; download only if you want a saved copy.',
    ]),
    ('Other ways to pair', [
      'On the laptop, open Watch > Show QR for a phone to scan. On the sharing phone, tap Scan laptop QR code.',
      'You can also copy the pairing link from Share and paste it into Watch > Connect with link, or scan a host QR code using Android.',
    ]),
    ('Playback', [
      'Use the player controls to seek, change speed and select available subtitles or audio tracks. Playback can resume and reconnect when the host remains available.',
      'HD and 4K depend on the original file, decoder, RAM and network speed. No quality conversion is required.',
    ]),
  ]),
  _GuideTopic(Icons.folder_shared_outlined, 'Share a folder', 'Choose what another device can access.', [
    ('Start sharing', [
      'Open Share > Choose a folder. Select only the folder you want to make available.',
      'Share all phone files on Android exposes accessible phone storage. Use it only if you trust the receiving device.',
      'Show the QR code or copy the pairing link, or let the other device find you in Nearby devices.',
    ]),
    ('Manage access', [
      'Compare both six-digit codes before allowing a nearby request. Keep pairing links and QR codes private.',
      'Use Connected devices to remove a device, or Stop sharing when finished.',
      'Remote devices can read and download shared files, not edit or delete originals. Removing access does not delete existing copies.',
    ]),
  ]),
  _GuideTopic(Icons.swap_vert, 'Send & receive files', 'Transfer selected files and review incoming files.', [
    ('On the sender', [
      'Open Transfers > Send files. Choose Photos, Videos, Music or Any files and select what to send.',
      'Keep sharing active until the transfer finishes. Show the sharing QR code if needed.',
    ]),
    ('On the receiver', [
      'Open Transfers > Receive files > Nearby and select the sender. Compare verification codes and approve the connection.',
      'An Android receiver can scan the sender QR. A laptop can show its receive QR for the sending phone to scan using Scan receiver QR code.',
      'Review the incoming files and size. Tap Accept to download or Decline to cancel. For folders, choose Browse files.',
    ]),
    ('Saved files', [
      'Check transfer progress in Transfers. Pause or retry interrupted downloads as available.',
      'Received files appear in the same tab. Android saves in Download/DeviceStream; Windows normally saves in Downloads/DeviceStream.',
      'Stop sending when you are finished. Use your Files app to open files that the app will not launch for safety.',
    ]),
  ]),
  _GuideTopic(Icons.wifi, 'Connection methods', 'Wi-Fi, hotspot, Bluetooth and VPN.', [
    ('Wi-Fi or hotspot', [
      'Use the same local network on both devices. A router with no internet or a phone hotspot can still carry local file traffic.',
      'Start sharing, then pair using Nearby, QR or a link. Internet data is not required for local streaming.',
    ]),
    ('Bluetooth tethering', [
      'Pair the phone and laptop in system Bluetooth settings. Enable Bluetooth mode in DeviceStream.',
      'Turn on Bluetooth tethering on the phone and join its Personal Area Network on Windows (Access point). Turn Wi-Fi off for Bluetooth-only use.',
      'Pair in DeviceStream using a QR or link. Bluetooth is best for small files, music and photos, not HD video.',
    ]),
    ('VPN / different networks', [
      'Install Tailscale on both devices and connect them to the same tailnet. Enable Allow VPN connections in Settings and start or restart sharing.',
      'Copy a fresh pairing link and connect in Watch on the other device. VPN connections use internet data, including mobile data.',
    ]),
  ]),
  _GuideTopic(Icons.settings_outlined, 'Settings & permissions', 'Network settings, storage, data use and updates.', [
    ('Network and permissions', [
      'Change the device name, nearby visibility, simultaneous connection limit and port in Settings. Use automatic port unless you need a specific one.',
      'Grant Android storage access when sharing or receiving files, camera access for QR scanning, and notification access for background activity.',
      'On Windows, allow the app through the firewall on private networks when prompted. Restart sharing after changing the port or VPN setting.',
    ]),
    ('Data use and updates', [
      'Mobile data for downloads controls file downloads over VPN. The separate mobile data for updates setting controls app-update consent.',
      'Open Settings > App update to check for or install the latest available build. Android may request installation permission and a Play Protect scan.',
      'On Windows, keep the extracted app in a writable folder, not Program Files.',
    ]),
  ]),
  _GuideTopic(Icons.shield_outlined, 'Security & privacy', 'Understand pairing and protect your shared files.', [
    ('Secure connections', [
      'Connections between devices are encrypted with TLS. Pairing information identifies the expected certificate; nearby requests show a six-digit verification code.',
      'Allow only known devices after comparing both screens. Do not post an active QR code or pairing link publicly.',
    ]),
    ('What another device can access', [
      'The server is read-only and checks requested paths against what you shared. Device tokens allow access to be revoked; repeated failed authentication is limited.',
      'Share selected files or folders when possible. A receiver can keep a copy of downloaded data, even after access is removed.',
      'Local streaming does not upload files to a cloud. GitHub update checks and optional VPN connections do use internet services.',
    ]),
  ]),
  _GuideTopic(Icons.help_outline, 'Fix common problems', 'Connection errors, buffering and update issues.', [
    ('No network or nearby devices', [
      'Connect both devices to the same Wi-Fi or hotspot. Start sharing first, enable Show in Nearby devices and retry.',
      'Nearby search stops after three attempts. Tap Search again after connecting or starting sharing.',
      'Check Windows private-network firewall access. Guest networks may isolate devices; try a hotspot. If only discovery fails, try a QR or pairing link.',
    ]),
    ('Pairing failed or access removed', [
      'Compare the six-digit codes and approve on the host. Use a new QR or link if sharing was restarted or access removed.',
      'If pairing times out, keep both devices awake and try again.',
    ]),
    ('Slow playback or lost connection', [
      'Use faster Wi-Fi, move closer to the router and avoid Bluetooth for HD. The source codec and device memory also affect playback.',
      'Keep the sender sharing. Reconnect to the same network if it drops. Some Android phones need unrestricted battery use for background sharing.',
      'If necessary, download the original file and play it locally.',
    ]),
    ('Permissions, downloads and updates', [
      'If storage or camera access is denied, grant it in Android settings or use a pairing link instead of scanning.',
      'Check free storage, the network and whether the sender is still sharing. Review mobile data settings for VPN downloads.',
      'For updates, check the connection, retry in Settings and follow Android installation and security prompts. Keep Play Protect enabled.',
      'If VPN pairing fails, check both Tailscale connections, enable VPN mode, restart sharing and use a new link.',
    ]),
  ]),
];

class UserGuideScreen extends StatelessWidget {
  const UserGuideScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('User guide')),
    body: PageBody(
      title: 'How to use DeviceStream',
      subtitle: 'Choose a topic. This guide is available offline.',
      children: [
        for (final topic in _topics)
          Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              leading: Icon(topic.icon, color: Theme.of(context).colorScheme.primary),
              title: Text(topic.title),
              subtitle: Text(topic.summary),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => _GuideTopicScreen(topic: topic)),
              ),
            ),
          ),
      ],
    ),
  );
}

class _GuideTopicScreen extends StatelessWidget {
  const _GuideTopicScreen({required this.topic});
  final _GuideTopic topic;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('User guide')),
    body: PageBody(
      title: topic.title,
      subtitle: topic.summary,
      children: [
        for (final (title, paragraphs) in topic.sections)
          SectionCard(
            icon: topic.icon,
            title: title,
            children: [
              if (title == 'Start sharing' || title == 'On the receiver' || title == 'Secure connections')
                GuidePreview(section: title),
              for (var i = 0; i < paragraphs.length; i++)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Text('${i + 1}.', style: TextStyle(color: Theme.of(context).colorScheme.primary)),
                    Expanded(child: Text(paragraphs[i])),
                  ],
                ),
            ],
          ),
      ],
    ),
  );
}
