"""Applies the Android settings the app needs to a fresh `flutter create`."""
import pathlib
import re

manifest = pathlib.Path('android/app/src/main/AndroidManifest.xml')
text = manifest.read_text(encoding='utf-8')
if 'MANAGE_EXTERNAL_STORAGE' not in text:
    permissions = ''.join(
        f'    <uses-permission android:name="android.permission.{name}"{extra}/>\n'
        for name, extra in [
            ('INTERNET', ''),
            ('MANAGE_EXTERNAL_STORAGE', ''),
            ('READ_EXTERNAL_STORAGE', ' android:maxSdkVersion="29"'),
            ('WRITE_EXTERNAL_STORAGE', ' android:maxSdkVersion="29"'),
        ]
    )
    text = text.replace('<application', permissions + '    <application android:requestLegacyExternalStorage="true"', 1)
    text = re.sub(r'android:label="[^"]*"', 'android:label="DeviceStream"', text, count=1)
    manifest.write_text(text, encoding='utf-8')

gradle = pathlib.Path('android/app/build.gradle.kts')
text = gradle.read_text(encoding='utf-8')
text, count = re.subn(r'compileSdk\s*=\s*[\w.]+', 'compileSdk = 37', text)
if count != 1:
    raise SystemExit('Could not set compileSdk in build.gradle.kts')
gradle.write_text(text, encoding='utf-8')
