import 'package:flutter/material.dart';

import '../navigation.dart';
import '../widgets/page_body.dart';
import '../widgets/guide_preview.dart';
import '../widgets/guide_text.dart';
import '../widgets/section_card.dart';

class _GuideTopic {
  const _GuideTopic(this.icon, this.title, this.summary, this.sections);
  final IconData icon;
  final String title;
  final String summary;
  final List<(String, List<String>)> sections;
}

const _windowsInstall = _GuideTopic(
  Icons.desktop_windows_outlined, 'Install on Windows',
  'Recommended Setup.exe, portable ZIP and updates.', [
    ('Recommended installation', [
      '**Download MyStream-Setup.exe** from the official GitHub Releases page.',
      '**Run the installer** and follow its prompts. Verify the source if Windows displays a security warning; keep security protections enabled.',
      '**Open MyStream** from Start or its shortcut. Allow firewall access on **private networks** if prompted.',
      'Moving from the ZIP version? **Close the old copy** before installing Setup.exe. Launch the installed app afterwards.',
    ]),
    ('Portable ZIP', [
      '**Download MyStream-Windows.zip** and **extract all** files into a writable folder.',
      '**Open device_stream.exe** in the extracted folder. Keep its DLLs and data folder together. Do not run it inside the ZIP.',
      'Setup.exe is recommended for managed updates. The .nupkg files and release manifests are updater assets, not manual installers.',
    ]),
    ('Update Windows', [
      'Open **Settings > App update** and select **Check for updates** or **Update now** when a build is available.',
      'After downloading, select **Install and restart** on a Setup installation. Compatible delta packages reduce download size; otherwise Velopack uses a full package.',
      'Portable ZIP installations use the legacy ZIP/patch updater. If an update fails, retry or close the app and download the latest official Setup.exe.',
    ]),
  ],
);

const _topics = <_GuideTopic>[
  _windowsInstall,
  _GuideTopic(Icons.play_circle_outline, 'Watch without copying', 'Stream a phone video on your laptop.', [
    ('Connect and watch', [
      '**Install MyStream** on both devices. **Connect** to the same Wi-Fi or phone hotspot.',
      'On the phone, **open Share**, tap the box, choose **Select folder** and pick your video folder. Grant storage access if asked.',
      'On the laptop, **open Watch > Nearby devices**, **select** the phone, compare both **six-digit codes** and tap **Allow** on the phone.',
      '**Open a video** from the shared file list. Playback starts as data arrives; download only to keep a copy.',
    ]),
    ('Other ways to pair', [
      'On the laptop, **open Watch > Show QR for a phone to scan**. On the sharing phone, tap **Scan to send**.',
      '**Copy link** from Share and paste it into **Watch > Connect with link**, or use **Scan QR code** on Android.',
    ]),
    ('Playback', [
      'Use the player controls to **seek**, change **playback speed** and select available **subtitles or audio tracks**. Playback can resume and reconnect when the host remains available.',
      'HD and 4K depend on the original file, decoder, RAM and network speed. No quality conversion is required.',
    ]),
  ]),
  _GuideTopic(Icons.folder_shared_outlined, 'Share a folder', 'Choose what another device can access.', [
    ('Start sharing', [
      '**Open Share**, tap the box and choose **Select folder** or **Select files**. Select only what you want to make available.',
      '**Share all phone files** on Android exposes accessible phone storage. Use it only if you trust the receiving device.',
      '**Show the QR code** or **Copy link**, or let the other device find you in **Nearby devices**. After pairing, the receiver accepts the incoming share before opening its files. If declined, tap the connected device and choose **Send share request** to try again.',
    ]),
    ('Connect first', [
      '**Open Share > Connect first** to make your device available before choosing files.',
      'On the other device, select it in **Watch > Nearby devices** and approve the matching verification codes.',
      'Back on Share, choose the device in **Connected devices** and assign files or a folder. No full-storage access is granted just by connecting.',
    ]),
    ('Manage access', [
      '**Compare both six-digit codes** before tapping **Allow**. Keep pairing links and QR codes private.',
      'Open **Connected devices** and tap a device or its settings icon. Review **Shared files**, use **Choose another folder** or **Choose other files**, and change **Allow downloads**. The global download setting overrides individual permissions.',
      'Use **Remove** to revoke a device or **Stop sharing** when finished.',
      'Remote devices can read and download shared files, not edit or delete originals. Removing access does not delete existing copies.',
    ]),
  ]),
  _GuideTopic(Icons.swap_vert, 'Send & receive files', 'Select, send and receive files with transfer controls.', [
    ('On the sender', [
      '**Open Transfers > Send files** and tap the selection area to choose files. On Windows, drag files onto the card or the existing selected-files list.',
      'Use **Add files** to include more files, or remove individual selections before sending. Multiple drops add to the same list; folders are skipped in Transfers.',
      'Choose an already **connected device** without pairing again, or tap **Nearby** to find the receiving device. Keep both devices on a reachable network.',
      'Use **Show QR** for an Android receiver to scan, or on Android use **Scan to send** to scan the receiving device’s QR code.',
    ]),
    ('On the receiver', [
      'On the receiver, open **Transfers > Receive files**. **Ready to receive** means the device can be discovered. If it says Not discoverable, check the local network.',
      'Use **Show QR** on Android or Windows for a sending phone to scan. On Android, **Scan to receive** scans the sender’s QR code.',
      'For Nearby pairing, search from **Send files** on the sender. Compare both verification codes before approving. New file requests open automatically in Transfers. If declined, select the connected receiver again to send a new request.',
      'Review the incoming files and size. **Select all** or choose individual files. Tap **Accept** to download or **Decline** to clear the request on both devices. Pairing stays connected.'
    ]),
    ('Transfer progress', [
      'Follow **Sending files** and **Receiving files** in Transfers. Each file shows its own progress; completed outgoing files appear in Recent sent files.',
      'Use **Pause** or **Resume** when available on either side. If a connection is lost, restore it and use Resume to continue an interrupted transfer.',
      '**Cancel transfer** stops an individual file without stopping other transfers. Cancelling a download removes its incomplete copy.',
      '**Stop sending** stops active sending. The button disappears when there are no active sends.',
    ]),
    ('Saved files', [
      'Completed downloads appear in **Received files**. Android saves in Download/DeviceStream; Windows normally saves in Downloads/DeviceStream. The original download folder names are retained so earlier files stay accessible.',
      '**Tap a saved file** to open it. Use the **three-dot menu** for **Locate file**, **Share** (Android) or **Delete**. Delete removes the local copy after confirmation.',
    ]),
  ]),
  _GuideTopic(Icons.devices_other, 'Ecosystem', 'Sync clipboard, links and screenshots between devices.', [
    ('Pair your devices', [
      '**Enable Ecosystem** on both devices on the same Wi-Fi or hotspot.',
      'Tap **Nearby**, select the other device and compare the **six-digit codes** before approving.',
      'Ecosystem is separate from file sharing. Connecting here does not grant folder access.',
    ]),
    ('Send text, links and images', [
      'Copy text or a link and tap **Send clipboard** in Copied text. HTTP(S) links appear in Shared links, where you can copy or open them.',
      'Tap **Send image** in Screenshots to pick an image up to 8 MB. Switch between **Sent** and **Received** to see each type of activity.',
      'On Windows, click a screenshot to preview it or right-click to open its action menu. Use **Open in default app**, **Copy image** or **Save** when available.',
      'On Android, tap or long-press a screenshot to open its action sheet. Choose **View**, **Open in gallery** or **Save** when available.',
    ]),
    ('Automatic sync and reconnect', [
      'Tap the settings icon next to Your devices. Enable **Auto-sync copied text**, **Auto-sync screenshots** or **Automatically reconnect** as needed.',
      'Received text, links and images are automatically copied to the system clipboard by default. Paste in another app without opening MyStream. Disable Copy received items to clipboard to keep them in history only.',
      'Android 10 and later restrict reading the clipboard while MyStream is in the background. Return to the app or use the Android Share menu to send text. Receiving into the clipboard is subject to device restrictions; image paste needs a compatible app.',
      'Android screenshot sync requires photo access and depends on the device keeping the app active. Windows sync detects images copied to the clipboard; it does not record your screen.',
      'Automatic copied text, screenshot sync and reconnection default to on when you enable Ecosystem. Android still requires photo access. Turn individual options off in settings whenever you prefer. Pair only with a trusted peer and avoid copying sensitive text.',
      'Use **Pause sync** to temporarily stop sending and syncing without disconnecting; choose **Resume sync** when ready. Use **Disconnect** to end the connection.',
      'Use **Clear history** in Ecosystem settings to remove local activity and cached screenshots without deleting saved files.',
    ]),
  ]),
  _GuideTopic(Icons.wifi, 'Connection methods', 'Wi-Fi, hotspot, Bluetooth and VPN.', [
    ('Wi-Fi or hotspot', [
      '**Connect both devices** to the same local network. A router with no internet or a phone hotspot can still carry local file traffic.',
      '**Start sharing**, then pair using **Nearby**, **QR** or a **link**. Internet data is not required for local streaming.',
    ]),
    ('Bluetooth tethering', [
      '**Pair** the phone and laptop in system Bluetooth settings. Enable **Bluetooth mode** in MyStream.',
      '**Turn on Bluetooth tethering** on the phone and join its **Personal Area Network** on Windows (Access point). Wi-Fi can stay on, even on different networks. Enable Bluetooth mode on both devices before pairing in the app.',
      '**Pair in MyStream** using a QR or link. Bluetooth is best for small files, music and photos, not HD video.',
    ]),
    ('VPN / different networks', [
      '**Install Tailscale** on both devices and connect them to the same tailnet. Enable **Allow VPN connections** in Settings and restart sharing.',
      '**Copy a fresh pairing link** and connect in **Watch** on the other device. VPN connections use internet data, including mobile data.',
    ]),
  ]),
  _GuideTopic(Icons.settings_outlined, 'Settings & permissions', 'Network settings, storage, data use and updates.', [
    ('Network and permissions', [
      'Change the device name, nearby visibility, simultaneous connection limit and port in Settings. Use automatic port unless you need a specific one.',
      'Grant Android storage access when sharing or receiving files, camera access for QR scanning, and notification access for background activity.',
      'If available, **Settings > Privacy** lets you opt in to installation statistics. Reports contain only a random installation ID, platform and build; disable it to stop future reports.',
      'Switch between system, light and dark themes under Appearance. In bottom sheets, scroll to the top and pull down to dismiss.',
      'On Windows, allow the app through the firewall on private networks when prompted. Restart sharing after changing the port or VPN setting.',
    ]),
    ('Data use and updates', [
      'Mobile data for downloads controls file downloads over VPN. Auto download updates checks and downloads new builds on launch, using available internet including mobile data. Install the downloaded update when ready.',
      '**Open Settings > App update** to check for or install the latest build. Android may request installation permission and a **Play Protect** scan.',
      'On Windows, use **MyStream-Setup.exe** for managed updates. See **Install on Windows** for Setup and portable instructions.',
    ]),
  ]),
  _GuideTopic(Icons.shield_outlined, 'Security & privacy', 'Understand pairing and protect your shared files.', [
    ('Secure connections', [
      'Connections between devices use **TLS encryption**. Pairing information identifies the expected certificate; nearby requests show a six-digit verification code.',
      '**Allow only known devices** after comparing both screens. Do not post an active QR code or pairing link publicly.',
    ]),
    ('What another device can access', [
      'The server is **read-only** and checks requested paths against what you shared. Device tokens allow access to be revoked; repeated failed authentication is limited.',
      'Share selected files or folders when possible. A receiver can keep a copy of downloaded data, even after access is removed.',
      'Local streaming does not upload files to a cloud. GitHub update checks and optional VPN connections do use internet services.',
    ]),
  ]),
  _GuideTopic(Icons.help_outline, 'Fix common problems', 'Connection errors, buffering and update issues.', [
    ('No network or nearby devices', [
      '**Connect** both devices to the same Wi-Fi or hotspot. Start sharing first, enable **Show in Nearby devices** and retry.',
      'Nearby checks local interfaces and searches in rounds while visible. Connect to a local network or start sharing on the other device; the list refreshes automatically. Closing the dialog stops its scan.',
      'Check Windows private-network firewall access. Guest networks may isolate devices; try a hotspot. If only discovery fails, try a QR or pairing link.',
    ]),
    ('Does sharing consume mobile internet data?', [
      '**No.** Keeping mobile data ON does not mean MyStream consumes your internet quota during local sharing.',
      'Your network speed indicator can increase because it measures **local Wi-Fi or hotspot traffic**, not just internet traffic.',
      'For example, if you transfer a **1 GB file through your hotspot**, the network speed indicator increases and 1 GB travels directly between your devices. Your mobile internet quota is not consumed by that local transfer.',
      '**To confirm practically:** Turn off mobile data, keep your Wi-Fi or hotspot connected, and start sharing. If your phone supports a hotspot without mobile data, sharing should work normally at a similar speed under similar network conditions.',
      '**Internet-based VPN sharing, app update checks and downloads, and optional analytics** can use internet data. Ordinary local file and screen sharing do not require it.',
    ]),
    ('Ecosystem not syncing', [
      'Enable Ecosystem on both devices and open **Nearby**. File-sharing discovery and Ecosystem discovery are separate.',
      'Check the connection and automatic sync switches. For Android, return to the app for clipboard access and grant photo permission for screenshot sync.',
      'Use **Send clipboard** or **Send image** to send manually if automatic sync is unavailable.',
    ]),
    ('Pairing failed or access removed', [
      '**Compare the six-digit codes** and approve on the host. Use a **new QR or link** if sharing was restarted or access removed.',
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
      'For updates, check the connection, **retry in Settings** and follow Android installation prompts. On Windows, use **Install and restart** when ready. Keep security protections enabled.',
      'If VPN pairing fails, check both Tailscale connections, enable VPN mode, restart sharing and use a new link.',
    ]),
  ]),
];

class WindowsInstallGuideScreen extends StatelessWidget {
  const WindowsInstallGuideScreen({super.key});

  @override
  Widget build(BuildContext context) => const _GuideTopicScreen(topic: _windowsInstall);
}

class UserGuideScreen extends StatelessWidget {
  const UserGuideScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('User guide')),
    body: PageBody(
      title: 'How to use MyStream',
      spacing: PageBody.cardGap,
      children: [
        for (final topic in _topics)
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              leading: Icon(topic.icon, color: Theme.of(context).colorScheme.primary),
              title: Text(topic.title),
              subtitle: Text(topic.summary),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => pushPage<void>(context, _GuideTopicScreen(topic: topic)),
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
      children: [
        for (final (title, paragraphs) in topic.sections)
          SectionCard(
            icon: topic.icon,
            title: title,
            children: [
              if (title == 'Start sharing' || title == 'On the sender' || title == 'On the receiver' || title == 'Secure connections')
                GuidePreview(section: title),
              for (var i = 0; i < paragraphs.length; i++)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Text('${i + 1}.', style: TextStyle(color: Theme.of(context).colorScheme.primary)),
                    Expanded(child: GuideText(paragraphs[i])),
                  ],
                ),
            ],
          ),
      ],
    ),
  );
}
