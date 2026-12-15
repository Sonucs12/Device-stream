# DeviceStream

**Watch files from your phone on your laptop — without copying the whole video first.**

DeviceStream is a personal file-streaming and file-sharing application for Android and Windows. It connects devices directly over a local network, so you can browse, watch or download files without uploading them to a cloud service.

[Download the latest release](https://github.com/Sonucs12/Device-stream/releases/latest) · [Report a problem](https://github.com/Sonucs12/Device-stream/issues) · [License](LICENSE)

## Why I created DeviceStream

I often had HD videos on my phone that I wanted to watch on my laptop. The usual process was to connect a USB cable, find the file, copy it and wait for the transfer to finish before watching. Large videos also occupied storage on both devices. I wanted to remove those extra steps.

With DeviceStream, I can connect my phone and laptop to the same Wi-Fi or hotspot, pair them with a QR code or nearby connection, and start watching the video directly from my phone. There is no need to copy or cut the entire file or use a USB cable. I can still download it if I want to keep a local copy.

I built this project for my own everyday use and am sharing it for others who have the same problem.

— **Sonu Kumar** ([Sonucs12 on GitHub](https://github.com/Sonucs12))

## What you can do

- **Share:** expose a selected folder or chosen files to your trusted devices. Android can also share accessible phone storage with explicit confirmation.
- **Watch:** browse shared folders, search, view photos and stream video or music without first saving the entire file.
- **Play media:** seek, change playback speed, use subtitles, resume playback, and use hardware-accelerated decoding where supported. HD and 4K playback depend on the source format, device decoder and network speed; no artificial quality upgrade is promised.
- **Transfer files:** select photos, videos, music or other files and receive them after reviewing the incoming list. Download files individually or in a batch, and pause or retry interrupted downloads.
- **Manage connections:** see connected devices, remove access and stop sharing. Saved downloads remain on the receiving device.
- **Connect locally:** use a shared Wi-Fi network or phone hotspot, or Bluetooth tethering for lighter files. An optional VPN mode supports remote networks.
- **Update:** check for new builds inside Settings. Android downloads the compatible APK and uses the system installer; Windows updates use the packaged release.

Local file traffic uses the local network, not the internet. Streaming still transfers bytes over Wi-Fi as you watch and buffers some data; it does not require a complete second copy. VPN connections, GitHub downloads and update checks can use internet or mobile data.

## Download and install

Open [Releases](https://github.com/Sonucs12/Device-stream/releases/latest).

| Platform | Download |
| --- | --- |
| Android 64-bit ARM | `DeviceStream.apk` |
| Android 32-bit ARM | `DeviceStream-armv7.apk` |
| Windows x64 (recommended, small updates) | `DeviceStream-Setup.exe` |
| Windows x64 (portable) | `DeviceStream-Windows.zip` |

On Android, open the APK and follow the system installation prompts. If asked, grant installation permission only to a trusted source and keep Play Protect enabled. On Windows, run `DeviceStream-Setup.exe`, or for the portable version extract the complete ZIP into a writable folder, then launch the DeviceStream executable. The app creates a desktop shortcut if one does not exist. Allow Windows Firewall access on private networks if prompted. Keep the extracted files together. In-app updates download only changed files when a compatible patch is available; otherwise the complete ZIP is used. Updates are staged and checked before the application closes, then installed into the same folder.

## Quick start: watch a video from your phone on your laptop

1. Install DeviceStream on both devices and connect them to the same Wi-Fi network, or connect the laptop to the phone's hotspot. A local-only connection does not need internet service.
2. On the phone, open **Share > Choose a folder** and select the folder containing the video. Grant requested storage access if needed.
3. On the laptop, open **Watch > Nearby devices**, choose the phone, compare the six-digit verification code and tap **Allow** on the phone.
4. Open the video from the shared file list. Playback starts as the data arrives. Use the download button only if you want to keep a copy.

Alternatively, on the laptop choose **Watch > Show QR for a phone to scan**. On the sharing phone, use **Share > Scan to send**. Or copy the sharing device's pairing link and paste it into **Watch > Connect with link**. Android also has a camera scanner for a sharing device's QR code.

## Send and receive files

1. On the sender, open **Transfers > Send files** and select Photos, Videos, Music or Any files.
2. On the receiver, open **Transfers > Receive files > Nearby**, select the sender and compare the verification code before accepting the connection. Android receivers can also scan the sender's QR code.
3. For a phone sending to a laptop, the laptop can choose **Receive files > Show QR code**, then the phone can choose **Scan to send** after selecting its files.
4. Review the incoming filenames and total size. Choose **Accept** to start downloading, or **Decline** to cancel. For shared folders, use **Browse files** to choose their contents.
5. Follow progress under Transfers. Finished files appear under **Received files**. On Android they are saved in `Download/DeviceStream`; on Windows, normally in `Downloads/DeviceStream` (or the application documents folder if Downloads is unavailable).

Stop sending or sharing once you are finished. Removing access prevents future requests; it cannot delete copies a receiver has already saved.

## Connection options

| Mode | Setup | Best for |
| --- | --- | --- |
| Wi-Fi | Both devices on the same local network | Video, music and large transfers |
| Hotspot | Connect the second device to the phone's hotspot | No router available; internet not required for local traffic |
| Bluetooth tethering | Pair in system settings, enable Bluetooth mode and join the phone's Bluetooth PAN on Windows | Music, photos and small files; not HD video |
| VPN (optional) | Install Tailscale on both devices, connect to the same tailnet, enable Allow VPN connections and restart sharing; use the pairing link | Devices on different networks; consumes internet data |

For Bluetooth on Windows, the system may offer **Join a Personal Area Network** or **Connect using > Access point**. Turn Wi-Fi off when testing Bluetooth-only connections. Mobile-data download restrictions and update preferences are separate settings.

## Security and privacy

- The sharing server uses TLS encryption for connections between devices. The app verifies the expected certificate fingerprint from the pairing information.
- Nearby pairing requests display a six-digit verification code. Compare both screens and allow only devices you trust.
- QR codes and pairing links are access credentials. Anyone who obtains a valid invitation may be able to access the shared files while sharing is active. Keep them private.
- Connected devices receive separate access tokens. You can remove a device or stop sharing; the invitation is replaced when a device is removed.
- The file server is read-only. Remote clients can browse or download shared files but cannot edit, upload or delete the original files through the app.
- Requested paths are checked against the shared folder or selected files. Local address restrictions and failed-authentication rate limits reduce unwanted access.
- There is no cloud upload step in normal local streaming. The app does contact GitHub for updates and can use a configured VPN for remote access.

Share only what you intend to expose. Prefer a selected folder rather than all accessible phone storage. Encryption does not prevent an authorized receiver from saving or redistributing a file. This project has not undergone an independent security audit.

## Troubleshooting

| Problem | What to try |
| --- | --- |
| No network / no QR code | Connect both devices to the same Wi-Fi or hotspot and reopen the QR dialog. |
| Nearby device not found | Start sharing, enable Show in Nearby devices, check the same network and allow private-network firewall access. Some guest networks isolate clients; try a hotspot or pairing link if discovery alone fails. |
| Pairing rejected / timed out | Compare the verification codes, allow the request on the host and try a fresh QR or link if access was removed. |
| Storage / camera permission denied | Grant the requested permission in Android settings; use the pairing link if you do not want to use the camera. |
| Video buffering or stuttering | Move closer to the router, use a faster Wi-Fi connection, avoid Bluetooth for HD, or download the original for local playback. Codec support and available RAM also matter. |
| Connection lost | Keep the host sharing and awake, reconnect to the same network and retry. Some phones require unrestricted battery use to keep sharing in the background. |
| Cannot download | Check available storage, sharing status and permission. For VPN downloads over mobile data, review Settings > Data use. |
| VPN cannot connect | Verify both devices are connected in Tailscale, enable VPN connections on the host, restart sharing and use a fresh link. |
| Update fails | Check the network, retry in Settings, grant installation permission if requested and follow Android's security prompts. On Windows use a writable installation folder. |

The same guidance is available offline in **Settings > About & guide > User guide**.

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

## Contributing

This is a personal project, but useful contributions are welcome. Star the repository if you find it helpful, report bugs with platform and build number, or fork it and submit a focused pull request. Do not include private file paths, pairing links or access credentials in bug reports.

## License

DeviceStream's original code and assets are available under the [DeviceStream Personal and Noncommercial Source License](LICENSE). Personal use, learning, noncommercial modification and contributions are allowed with attribution. Selling the app, monetizing copies or presenting it as your own original software is not allowed without written permission.

Third-party components retain their own licenses; those terms and distribution obligations remain applicable. This is a source-available project, not an OSI-approved open-source license.

**Platforms:** Android and Windows. Other platforms are not currently supported.
