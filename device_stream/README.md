# DeviceStream (version 0.1)

Share a folder on one device; browse, stream and download it from another on the
same Wi-Fi. Targets Android and Windows.

**Status:** this code has not been compiled or run yet. Expect to fix some
errors on the first build.

## Setup

Needs Flutter 3.44 or newer. For Windows builds also install Visual Studio with
"Desktop development with C++" and turn on Windows Developer Mode.

```bash
cd device_stream
flutter create --platforms=android,windows --project-name device_stream .
rm test/widget_test.dart      # default counter test, does not apply
flutter pub get
flutter analyze
flutter test
```

In `android/app/src/main/AndroidManifest.xml`, add above `<application>`:

```xml
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.MANAGE_EXTERNAL_STORAGE"/>
<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="29"/>
<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="29"/>
```

and add `android:requestLegacyExternalStorage="true"` to the `<application>` tag.

In `android/app/build.gradle.kts`, set `compileSdk = 37`.

Run with `flutter run -d windows` or `flutter run -d <android-device-id>`.
When Windows asks, allow the app on **private** networks.

## Use

1. Device A: **Share**, choose a folder.
2. Device B: **Connect**, then tap a nearby device (A presses **Allow**), scan
   A's QR code, paste the link, or show a QR for the phone to scan.
3. Tap a video, song or image to view it. **Devices** on A lists who is
   connected and removes access.

Player keys on Windows: space, arrows, F (full screen), M (mute), N/P, Esc.

No internet is needed on a shared Wi-Fi or hotspot. To stream over the
internet, install Tailscale on both devices and turn on
**Settings → Allow VPN connections**.

## Security

- The server is read-only: it cannot create, change or delete files.
- Only local (and, if enabled, VPN) addresses are answered.
- Each device has its own token that can be removed; removal replaces the code.
- Repeated wrong codes block an address for a minute.
- Traffic between devices is encrypted (TLS). The viewer accepts only the
  certificate named in the QR code or link.
- For **Nearby devices**, compare the six-digit code on both screens before
  pressing Allow.

## Stream over Bluetooth

No Wi-Fi: pair the phone and PC, turn on **Bluetooth tethering** on the phone,
and on Windows choose the paired phone → **Join a Personal Area Network →
Access point**. Then pair in the app with the link or QR code. Turn the phone's
Wi-Fi off. It is slow: fine for music and photos, not for HD video.

## Updates

Every push to `main` publishes a release. The app checks it at startup and in
**Settings**, and installs it on request. Android needs the repository secrets
`ANDROID_KEYSTORE` and `ANDROID_KEY_PASSWORD`; keep a copy of both. Changing
the key means uninstalling the app once. On Windows, keep the app in a folder
you can write to, not in Program Files.

## Limits

- On Android, sharing continues in the background with a notification. Swiping
  the app away from recent apps stops it. Some phones also need battery use set
  to **Unrestricted** for this app.
- The connected device list and downloads list are cleared when the app closes.
- `MANAGE_EXTERNAL_STORAGE` is restricted on the Play Store.
- No iOS support yet.
