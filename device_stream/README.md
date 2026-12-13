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

1. Device A: **Share** tab, choose a folder.
2. Device B: **Connect** tab, then any one of:
   - tap the device under **Nearby devices** and press **Allow** on device A;
   - scan A's QR code (Android), or paste the link;
   - press **Show QR for a phone to scan**, then on the phone use
     **Share → Scan laptop QR code**.

No internet is needed. A router without internet or a phone hotspot works.
3. Tap a video or audio file to stream it, or the download icon to save it.

## Structure

```
lib/
  core/         formatting and file types
  models/       RemoteEntry, PairingInfo
  host/         HTTP server, byte ranges, path safety
  client/       remote listing and resumable download
  services/     network addresses, storage permission
  controllers/  app state (ChangeNotifier)
  ui/           screens and widgets
```

`host`, `client` and `models` have no Flutter imports, and only the widget
listening to a changed object rebuilds.

## Limits

- Traffic is **not encrypted**. Use it only on a Wi-Fi network you trust.
- Keep the app open on the sharing device; Android may stop it in the background.
- `MANAGE_EXTERNAL_STORAGE` is restricted on the Play Store.
- If a build targets Android 17 (SDK 37), local network permission
  (`ACCESS_LOCAL_NETWORK`) must also be declared and requested. Not done yet.
- The download list is cleared when the app closes. Partial files stay on disk
  and continue if you download the same file again.
- No access from outside your local network, and no iOS support yet.
