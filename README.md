<p align="center">
  <img src="device_stream/assets/logo.png" alt="MyStream logo" width="96" height="96">
</p>

<h1 align="center">MyStream</h1>

Formerly DeviceStream. Existing installations keep their original application identity and saved-file locations.

<p align="center"><b>Stream, transfer and sync between your own devices. Local-first, no account.</b></p>

<p align="center">
  Android · Windows · Encrypted connections · Clipboard & screenshot sync · Works without internet
</p>

---

**Watch files from your phone on your laptop — without copying the whole video first.**

MyStream is a personal file-streaming and file-sharing application for Android and Windows. It connects devices directly over a local network, so you can browse, watch or download files without uploading them to a cloud service. Ecosystem also lets paired devices exchange copied text, links and images.

[Download the latest release](https://github.com/Sonucs12/Device-stream/releases/latest) · [Report a problem](https://github.com/Sonucs12/Device-stream/issues) · [License](LICENSE)

## Why I created MyStream

I often had HD videos on my phone that I wanted to watch on my laptop. The usual process was to connect a USB cable, find the file, copy it and wait for the transfer to finish before watching. Large videos also occupied storage on both devices. I wanted to remove those extra steps.

With MyStream, I can connect my phone and laptop to the same Wi-Fi or hotspot, pair them with a QR code or nearby connection, and start watching the video directly from my phone. There is no need to copy or cut the entire file or use a USB cable. I can still download it if I want to keep a local copy.

I built this project for my own everyday use and am sharing it for others who have the same problem.

— **Sonu Kumar** ([Sonucs12 on GitHub](https://github.com/Sonucs12))

## What you can do

- **Share:** expose a selected folder or chosen files to your trusted devices. Android can also share accessible phone storage with explicit confirmation.
- **Watch:** browse shared folders, search, view photos and stream video or music without first saving the entire file.
- **Play media:** seek, change playback speed, use subtitles, resume playback, and use hardware-accelerated decoding where supported. HD and 4K playback depend on the source format, device decoder and network speed; no artificial quality upgrade is promised.
- **Transfer files:** select photos, videos, music or other files. Send to an already connected device without pairing again, or connect a new device. Review and select incoming files before accepting them; pause, resume or cancel downloads.
- **Connect first:** pair a device before choosing the files or folders it should see. Assign a share from its connected-device settings when ready.
- **Ecosystem:** exchange copied text, HTTP(S) links and screenshots/images with one approved peer, view sent and received history, copy text, open links, preview or save images. Automatic text/image sync and reconnection default to on when Ecosystem is enabled; each can be switched off.
- **Manage connections:** see connected devices and their activity, change the shared files or folders and download permission for an individual device, remove access or stop sharing. Saved downloads remain on the receiving device.
- **Received files:** open a saved file or use its three-dot menu to locate it, share it on Android or delete the local copy. Open supported remote files in the system's default app; on Windows, received images can be copied to the clipboard.
- **Nearby discovery:** shared discovery logic checks local network interfaces and searches in short rounds while the screen or dialog is visible. The list refreshes when the network changes; closing the dialog stops its scan.
- **Interface:** light, dark and system themes, shared settings and draggable bottom sheets. Scroll to the top and pull down to dismiss a sheet.
- **Connect locally:** use a shared Wi-Fi network or phone hotspot, or Bluetooth tethering for lighter files. An optional VPN mode supports remote networks.
- **Update:** check for new builds in Settings. Android uses the compatible APK and system installer. Windows Setup installations use Velopack with differential updates when available.

Local file traffic uses the local network, not the internet. Streaming still transfers bytes over Wi-Fi as you watch and buffers some data; it does not require a complete second copy. VPN connections, GitHub downloads and update checks can use internet or mobile data.

## Download and install

Open [Releases](https://github.com/Sonucs12/Device-stream/releases/latest). Choose the MyStream-named downloads. Legacy DeviceStream filenames remain available for older in-app updaters.

| Platform | Download |
| --- | --- |
| Android 64-bit ARM | `MyStream.apk` |
| Android 32-bit ARM | `MyStream-armv7.apk` |
| Windows x64 (recommended, small updates) | `MyStream-Setup.exe` |
| Windows x64 (portable) | `MyStream-Windows.zip` |

### Android

**Download** the APK for your phone's architecture, **open** it and follow the Android installation prompts. If asked, allow installation from your trusted download source. Keep Play Protect enabled.

### Windows (recommended)

1. **Download** `MyStream-Setup.exe` from the official [latest release](https://github.com/Sonucs12/Device-stream/releases/latest).
2. **Run** the installer and follow its prompts. It installs the app and includes the required Visual C++ runtime setup. If Windows shows a security warning, verify the download and publisher information before proceeding; do not disable security protections.
3. **Open** MyStream from Start or its shortcut. If prompted, allow Windows Firewall access on **private networks**.
4. For future updates, open **Settings > App update > Check for updates**, choose **Update now**, and then **Install and restart** when ready. Velopack uses a compatible delta package when available and a full package otherwise. You do not need to download Setup.exe for every release.

If you previously used the ZIP version, close it before installing Setup.exe. Launch the installed version afterwards rather than the old extracted executable. Keep any personal files you stored inside the old application folder.

### Windows (portable ZIP)

**Extract all** files in `MyStream-Windows.zip` to a writable folder, then **open** `device_stream.exe`. Do not run the executable inside the ZIP or separate it from its DLLs and data folder. Portable builds use the legacy ZIP/patch updater rather than Velopack. Use Setup.exe if you want the recommended managed installation and update experience.

The `.nupkg` packages, release feed and manifests are update assets, not installers for manual use.

## Quick start: watch a video from your phone on your laptop

1. Install MyStream on both devices and connect them to the same Wi-Fi network, or connect the laptop to the phone's hotspot. A local-only connection does not need internet service.
2. On the phone, open **Share**, tap the box, choose **Select folder** and pick the folder containing the video. Grant requested storage access if needed.
3. On the laptop, open **Watch > Nearby devices**, choose the phone, compare the six-digit verification code and tap **Allow** on the phone.
4. Open the video from the shared file list. Playback starts as the data arrives. Use the download button only if you want to keep a copy.

Alternatively, on the laptop choose **Watch > Show QR for a phone to scan**. On the sharing phone, use **Share > Scan to send**. Or copy the sharing device's pairing link and paste it into **Watch > Connect with link**. Android also has a camera scanner for a sharing device's QR code.

## Send and receive files

1. On the sender, open **Transfers > Send files** and select Photos, Videos, Music or Any files.
2. On the receiver, open **Transfers > Receive files > Nearby**, select the sender and compare the verification code before accepting the connection. Android receivers can also scan the sender's QR code.
3. For a phone sending to a laptop, the laptop can choose **Receive files > Show QR code**, then the phone can choose **Scan to send** after selecting its files.
4. Review the incoming filenames and selected size. Select individual files or **Select all**, then choose **Accept** to download or **Decline** to cancel. For folders, choose **Select from folders**. If downloads are disabled, choose **Open in Watch** when offered.
5. Follow progress under Transfers. Finished files appear under **Received files**. On Android they are saved in `Download/DeviceStream`; on Windows, normally in `Downloads/DeviceStream` (or the application documents folder if Downloads is unavailable). These original folder names are intentionally retained so existing downloads remain accessible.

If devices are already connected, select a file type under **Send files**, then choose the connected device or **Send to a new device**. On the receiver, tap the corresponding device under **Receive files > Connected devices** to review its incoming files.

Use the pause/resume or cancel controls on active transfers. In **Received files**, tap a file to open it or use its **three-dot menu > Locate file** to find the saved copy. Android also offers **Share**; **Delete** removes the local copy after confirmation.

In **Share > Connected devices**, tap a device or its settings icon to see its current shared items. Use **Choose another folder** or **Choose other files** to change its share, and **Allow downloads** to control whether it can save files. The default share stays available to other devices; disabling downloads globally overrides individual permissions.

Stop sending or sharing once you are finished. Removing access prevents future requests; it cannot delete copies a receiver has already saved.

## Pair first, choose files later

1. On the device that will share files, open **Share > Connect first**.
2. On the other device, open **Watch > Nearby devices**, select the first device, compare the six-digit code and approve the request.
3. On the sharing device, open **Connected devices**, select the paired device and choose **Choose another folder** or **Choose other files**. Adjust **Allow downloads** if needed.
4. Browse the assigned files on the receiving device. Pairing first does not grant access to all phone storage.

## Ecosystem: clipboard, links and screenshots

Ecosystem is a separate one-to-one connection for small pieces of content, not another file-sharing session.

1. Open **Ecosystem** on both devices and select **Enable Ecosystem**.
2. On one device, tap **Nearby**, choose the other device, compare the six-digit verification codes and approve on the other screen.
3. Once connected, use the following controls:

| Feature | How to use |
| --- | --- |
| Copied text | Copy text in another app and tap **Send clipboard** in Copied text, or enable automatic text sync. |
| Shared links | Send a copied HTTP(S) link. Find it under Shared links; copy it or open it in your browser. |
| Screenshots and images | Tap **Send image** in Screenshots to select an image (up to 8 MB). Preview or save received images; Windows also supports copying the image itself. |
| Screen sharing | With a connected Ecosystem device, tap **Share my screen** on an Android phone, or **View phone screen** on the other device. The device whose screen is shown must allow it, Android shows its own capture prompt, and a notification stays visible until you stop. View only: nothing on the phone can be controlled. Pausing sync or disconnecting stops it. |
| History | Switch between Sent and Received in each section. Use Clear history in Ecosystem settings to remove local history and cached screenshots; saved files are kept. |
| Automatic sync | Open the settings icon beside Your devices. Auto-sync copied text and Auto-sync screenshots default to on; turn either off as desired. Grant Android photo permission when requested. |
| Paste received items | Text, links and supported images are copied to the receiving device's system clipboard by default. Disable Copy received items to clipboard in Ecosystem settings to keep history only. | 
| Reconnection | Automatically reconnect is on by default to retry an approved connection if the network drops. Disconnect or Pause sync when finished. |

**Platform limitations:** Android 10 and later restrict reading the clipboard when an app is not focused. Clipboard writes for received items are attempted without opening MyStream; system restrictions and image-paste support vary by device/app. Return to MyStream to let it check the clipboard, or use Send clipboard / Android's Share menu. Automatic screenshot detection depends on photo permissions, device behavior and the app remaining active. On Windows, screenshot sync observes images placed on the clipboard, rather than recording the screen. Auto-sync sends supported content to the approved peer; enable it only with a trusted device. Common OTP/password patterns are filtered on automatic text sync, but the filter cannot identify every secret. Avoid copying sensitive information while it is enabled.

Ecosystem uses an encrypted local connection and a separate nearby discovery service. It does not grant access to folders. Both devices must enable Ecosystem and be on a reachable local network. Internet/VPN file-sharing settings do not enable remote Ecosystem pairing.

## Connection options

| Mode | Setup | Best for |
| --- | --- | --- |
| Wi-Fi | Both devices on the same local network | Video, music and large transfers |
| Hotspot | Connect the second device to the phone's hotspot | No router available; internet not required for local traffic |
| Bluetooth tethering | Pair in system settings, enable Bluetooth mode and join the phone's Bluetooth PAN on Windows | Music, photos and small files; not HD video |
| VPN (optional) | Install Tailscale on both devices, connect to the same tailnet, enable Allow VPN connections and restart sharing; use the pairing link | Devices on different networks; consumes internet data |

For Bluetooth on Windows, the system may offer **Join a Personal Area Network** or **Connect using > Access point**. Enable Bluetooth mode on both devices and join the PAN before scanning a fresh QR code. Wi-Fi can stay connected to different networks. Mobile-data download restrictions and update preferences are separate settings.

## Security and privacy

- The sharing server uses TLS encryption for connections between devices. The app verifies the expected certificate fingerprint from the pairing information.
- Nearby pairing requests display a six-digit verification code. Compare both screens and allow only devices you trust.
- QR codes and pairing links are access credentials. Anyone who obtains a valid invitation may be able to access the shared files while sharing is active. Keep them private.
- Connected devices receive separate access tokens. You can remove a device or stop sharing; the invitation is replaced when a device is removed.
- Ecosystem uses separate approval and a separate connection from file sharing. Auto-sync can transmit copied content, so enable it only for a trusted peer and turn it off when not needed.
- The file server is read-only. Remote clients can browse or download shared files but cannot edit, upload or delete the original files through the app.
- Requested paths are checked against the shared folder or selected files. Local address restrictions and failed-authentication rate limits reduce unwanted access.
- There is no cloud upload step in normal local streaming. The app does contact GitHub for updates and can use a configured VPN for remote access.

Share only what you intend to expose. Prefer a selected folder rather than all accessible phone storage. Encryption does not prevent an authorized receiver from saving or redistributing a file. This project has not undergone an independent security audit.

## Troubleshooting

| Problem | What to try |
| --- | --- |
| No network / no QR code | Connect both devices to the same Wi-Fi or hotspot and reopen the QR dialog. |
| Nearby device not found | Start sharing, enable Show in Nearby devices, check the same network and allow private-network firewall access. Some guest networks isolate clients; try a hotspot or pairing link if discovery alone fails. |
| Ecosystem device not found | Enable Ecosystem on both devices, open Nearby, check the local connection and firewall. Ecosystem searches separately from file sharing. |
| Copied text or screenshots not syncing | Confirm the Ecosystem connection and auto-sync switches. On Android return to the app, allow photo access for screenshots, or use manual Send clipboard / Send image. On Windows copy an image to the clipboard. |
| Pairing rejected / timed out | Compare the verification codes, allow the request on the host and try a fresh QR or link if access was removed. |
| Storage / camera permission denied | Grant the requested permission in Android settings; use the pairing link if you do not want to use the camera. |
| Video buffering or stuttering | Move closer to the router, use a faster Wi-Fi connection, avoid Bluetooth for HD, or download the original for local playback. Codec support and available RAM also matter. |
| Connection lost | Keep the host sharing and awake, reconnect to the same network and retry. Some phones require unrestricted battery use to keep sharing in the background. |
| Cannot download | Check available storage, sharing status and permission. For VPN downloads over mobile data, review Settings > Data use. |
| VPN cannot connect | Verify both devices are connected in Tailscale, enable VPN connections on the host, restart sharing and use a fresh link. |
| Update fails | Retry in Settings and follow Android's installation prompts. On Windows use Install and restart after download; if needed, close the app and use the latest official Setup.exe. Portable copies must be in a writable folder. |

The same guidance is available offline in **Settings > About & guide > User guide**.

## Optional installation statistics

MyStream can send a small, opt-in installation report to help the creator understand how many Android and Windows installations use the app. It is off by default; when configured, enable it in **Settings > Privacy**. No login, hardware identifier, shared file or clipboard content is collected. The app works offline and does not require analytics. Cloudflare handles the report over HTTPS. Turning it off stops future reports, not past counts. See the [analytics setup and privacy details](analytics/README.md).

## Build from source

Requires Flutter 3.44 or newer, the Android SDK and Java for Android, and Visual Studio with Desktop development with C++ for Windows. Platform scaffolding is generated by the workflow rather than committed.

From the repository root:

```bash
cd device_stream
flutter create --platforms=android,windows --project-name device_stream .
```

Remove the generated `test/widget_test.dart` if present. Configure the platform you are building (Python 3 required):

```bash
python tool/configure_android.py
# On Windows, when building the Windows app:
python tool/configure_windows.py
flutter pub get
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
```

Use `flutter run -d <device-id>` for Android or `flutter run -d windows` on Windows. The [GitHub Actions workflow](.github/workflows/build.yml) is the reference for release builds, ABI-specific APKs, signing and publication. Use your own signing key for unofficial builds; official updates require the original signing certificate. Never commit signing credentials.

## License

MyStream's original code and assets are available under the [MyStream Personal and Noncommercial Source License](LICENSE). Personal use, learning, noncommercial modification and contributions are allowed with attribution. Selling the app, monetizing copies or presenting it as your own original software is not allowed without written permission.

Third-party components retain their own licenses; those terms and distribution obligations remain applicable. This is a source-available project, not an OSI-approved open-source license.

**Platforms:** Android and Windows. Other platforms are not currently supported.

## Support & contributing

MyStream is a personal, source-available project. If you find it useful, consider starring the repository, sharing the official [download page](https://github.com/Sonucs12/Device-stream/releases/latest), or helping improve the app. Contributions to Android and Windows are welcome.

### Report a bug

Found a connection issue, a playback problem, a failed transfer or a UI bug? Open a [GitHub issue](https://github.com/Sonucs12/Device-stream/issues/new). Search [existing issues](https://github.com/Sonucs12/Device-stream/issues) first to avoid duplicates.

Include the app version or build number, device and operating system, connection type (Wi-Fi, hotspot or Bluetooth), steps to reproduce, expected behavior and actual behavior. Screenshots or relevant error messages are helpful. Remove private file paths, pairing codes, links, IP addresses and access credentials before posting.

### Suggest a feature

Have an idea for better streaming, file sharing, synchronization, accessibility or the user interface? [Open an issue](https://github.com/Sonucs12/Device-stream/issues/new) describing the problem, your proposed improvement and how it would help users. Discuss substantial changes before implementing them.

### Contribute to the source code

You can fix bugs, add features, improve performance, write tests or update the documentation.

1. [Fork the repository](https://github.com/Sonucs12/Device-stream/fork) to your GitHub account.
2. Clone your fork and create a separate branch for your change:

   ```bash
   git clone https://github.com/YOUR-USERNAME/Device-stream.git
   cd Device-stream
   git switch -c fix/short-description
   ```

3. Follow [Build from source](#build-from-source) to set up Flutter and the required platform tools. Make focused changes, reuse the shared UI components and preserve local-network security and existing update compatibility.
4. Run the checks from the `device_stream` directory:

   ```bash
   flutter analyze --no-fatal-infos --no-fatal-warnings
   flutter test
   ```

   Test on Android or Windows when possible. For connection, transfer or streaming changes, test with two devices, including network loss and reconnection.
5. From the repository root, review and commit only the relevant changes, then push your branch:

   ```bash
   git add <changed-files>
   git commit -m "Fix: describe the change"
   git push -u origin fix/short-description
   ```

6. Open a [pull request](https://github.com/Sonucs12/Device-stream/compare) from your fork's branch into the original repository's `main` branch. Describe the change, link related issues, include UI screenshots if applicable and explain what you tested.

A pull request proposes changes for review; it does not modify the original repository automatically. The maintainer may request changes before accepting and merging it. Please follow the [project license](LICENSE), retain attribution and never commit credentials or signing keys.

**Thank you for supporting MyStream.**
