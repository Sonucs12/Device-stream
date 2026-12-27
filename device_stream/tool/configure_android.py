"""Applies the Android settings the app needs to a fresh `flutter create`."""
import pathlib
import re
import shutil

PERMISSIONS = [
    ('INTERNET', ''),
    ('ACCESS_NETWORK_STATE', ''),
    ('ACCESS_WIFI_STATE', ''),
    ('CHANGE_WIFI_MULTICAST_STATE', ''),
    ('WAKE_LOCK', ''),
    ('FOREGROUND_SERVICE', ''),
    ('FOREGROUND_SERVICE_CONNECTED_DEVICE', ''),
    ('FOREGROUND_SERVICE_MEDIA_PROJECTION', ''),
    ('POST_NOTIFICATIONS', ''),
    ('REQUEST_INSTALL_PACKAGES', ''),
    ('MANAGE_EXTERNAL_STORAGE', ''),
    ('READ_EXTERNAL_STORAGE', ' android:maxSdkVersion="32"'),
    ('READ_MEDIA_IMAGES', ''),
    ('READ_MEDIA_VIDEO', ''),
    ('WRITE_EXTERNAL_STORAGE', ' android:maxSdkVersion="29"'),
]
SERVICE = (
    '        <service android:name=".SharingService" android:exported="false" '
    'android:foregroundServiceType="connectedDevice"/>\n'
    # Screen sharing: only after Android's own capture prompt is accepted.
    '        <service android:name=".ScreenCaptureService" android:exported="false" '
    'android:foregroundServiceType="mediaProjection"/>\n'
    # Lets another app read one downloaded file that the user opens.
    '        <provider android:name=".DownloadsProvider" '
    'android:authorities="${applicationId}.files" android:exported="false" '
    'android:grantUriPermissions="true"/>\n'
)

manifest = pathlib.Path('android/app/src/main/AndroidManifest.xml')
text = manifest.read_text(encoding='utf-8')
if 'MANAGE_EXTERNAL_STORAGE' not in text:
    permissions = ''.join(
        f'    <uses-permission android:name="android.permission.{name}"{extra}/>\n'
        for name, extra in PERMISSIONS
    )
    text = text.replace('<application', permissions + '    <application android:requestLegacyExternalStorage="true"', 1)
    text = text.replace('</application>', SERVICE + '    </application>', 1)
    manifest.write_text(text, encoding='utf-8')

# Touch control from the paired device; works only after the user turns it on
# in Android's accessibility settings and allows each session in the app.
text = manifest.read_text(encoding='utf-8')
if 'ControlAccessibilityService' not in text:
    text = text.replace(
        '</application>',
        '    <service android:name=".ControlAccessibilityService" android:exported="true" '
        'android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE">\n'
        '        <intent-filter>\n'
        '            <action android:name="android.accessibilityservice.AccessibilityService"/>\n'
        '        </intent-filter>\n'
        '        <meta-data android:name="android.accessibilityservice" '
        'android:resource="@xml/mystream_control_service"/>\n'
        '    </service>\n    </application>',
        1,
    )
    manifest.write_text(text, encoding='utf-8')

# Also rename an already generated local Android project, not just fresh CI.
text = manifest.read_text(encoding='utf-8')
text = re.sub(r'android:label="[^"]*"', 'android:label="MyStream"', text, count=1)
manifest.write_text(text, encoding='utf-8')

# Explicit text, link and picture shares from the Android system share sheet.
text = manifest.read_text(encoding='utf-8')
if 'android.intent.action.SEND"' not in text:
    text = text.replace(
        '</activity>',
        '    <intent-filter>\n'
        '        <action android:name="android.intent.action.SEND"/>\n'
        '        <category android:name="android.intent.category.DEFAULT"/>\n'
        '        <data android:mimeType="text/plain"/>\n'
        '    </intent-filter>\n'
        '    <intent-filter>\n'
        '        <action android:name="android.intent.action.SEND"/>\n'
        '        <category android:name="android.intent.category.DEFAULT"/>\n'
        '        <data android:mimeType="image/*"/>\n'
        '    </intent-filter>\n'
        '</activity>', 1,
    )
    manifest.write_text(text, encoding='utf-8')

# Private APK provider; grant access only to the validated update URI.
text = manifest.read_text(encoding='utf-8')
if 'DeviceStreamUpdateProvider' not in text:
    text = text.replace(
        '</application>',
        '    <provider android:name=".DeviceStreamUpdateProvider" '
        'android:authorities="${applicationId}.updates" android:exported="false" '
        'android:grantUriPermissions="true">\n'
        '        <meta-data android:name="android.support.FILE_PROVIDER_PATHS" '
        'android:resource="@xml/update_paths"/>\n'
        '    </provider>\n    </application>',
        1,
    )
    manifest.write_text(text, encoding='utf-8')
# Tells the user when an update finishes downloading while the app is closed.
text = manifest.read_text(encoding='utf-8')
if 'UpdateDownloadReceiver' not in text:
    text = text.replace(
        '</application>',
        '    <receiver android:name=".UpdateDownloadReceiver" android:exported="true">\n'
        '        <intent-filter>\n'
        '            <action android:name="android.intent.action.DOWNLOAD_COMPLETE"/>\n'
        '        </intent-filter>\n'
        '    </receiver>\n    </application>',
        1,
    )
    manifest.write_text(text, encoding='utf-8')
# Pairing decisions are delivered only by explicit immutable PendingIntents.
text = manifest.read_text(encoding='utf-8')
if 'PairingActionReceiver' not in text:
    text = text.replace('</application>',
        '    <receiver android:name=".PairingActionReceiver" android:exported="false"/>\n'
        '    </application>', 1)
    manifest.write_text(text, encoding='utf-8')
update_xml = pathlib.Path('android/app/src/main/res/xml')
update_xml.mkdir(parents=True, exist_ok=True)
(update_xml / 'update_paths.xml').write_text(
    '<paths xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '    <external-files-path name="updates" path="."/>\n'
    '    <cache-path name="ecosystem" path="."/>\n'
    '</paths>\n',
    encoding='utf-8',
)

# The native code: background service, notification and Wi-Fi routing.
kotlin = pathlib.Path('android/app/src/main/kotlin/com/example/device_stream')
if not (kotlin / 'MainActivity.kt').exists():
    raise SystemExit('MainActivity.kt is not where expected')
for source in pathlib.Path('tool/android').glob('*.kt'):
    shutil.copy(source, kotlin / source.name)

# The app icon and the notification icon.
shutil.copytree(
    'tool/assets/android/res',
    'android/app/src/main/res',
    dirs_exist_ok=True,
)

PACKAGING = '''
// Compresses the native libraries, for a much smaller download.
android {
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }
}
'''

gradle = pathlib.Path('android/app/build.gradle.kts')
text = gradle.read_text(encoding='utf-8')
text, count = re.subn(r'compileSdk\s*=\s*[\w.]+', 'compileSdk = 37', text)
if count != 1:
    raise SystemExit('Could not set compileSdk in build.gradle.kts')
gradle.write_text(text, encoding='utf-8')
if 'useLegacyPackaging' not in gradle.read_text():
    gradle.write_text(gradle.read_text() + PACKAGING)

# Files shared from other apps: the app then asks whether to stream or transfer them.
text = manifest.read_text(encoding='utf-8')
if 'android:mimeType="video/*"' not in text:
    filters = ''.join(
        '    <intent-filter>\n'
        f'        <action android:name="android.intent.action.{action}"/>\n'
        '        <category android:name="android.intent.category.DEFAULT"/>\n'
        f'        <data android:mimeType="{mime}"/>\n'
        '    </intent-filter>\n'
        for action in ('SEND', 'SEND_MULTIPLE') for mime in ('video/*', 'audio/*', 'application/*')
    )
    text = text.replace('</activity>', filters + '</activity>', 1)
# One app instance: a share brings the running app forward instead of starting a second copy.
text = text.replace('android:launchMode="singleTop"', 'android:launchMode="singleTask"')
manifest.write_text(text, encoding='utf-8')
