"""Gives the Windows runner made by `flutter create` the right app name."""
import pathlib
import re
import shutil

main = pathlib.Path('windows/runner/main.cpp')
text = main.read_text(encoding='utf-8')
if 'L"MyStream"' not in text:
    text, count = re.subn(r'L"(?:device_stream|DeviceStream)"', 'L"MyStream"', text)
    if count != 1:
        raise SystemExit('Window title not found in main.cpp')
    main.write_text(text, encoding='utf-8')

shutil.copy('tool/assets/app_icon.ico', 'windows/runner/resources/app_icon.ico')

resources = pathlib.Path('windows/runner/Runner.rc')
text = resources.read_text(encoding='utf-8')
for key in ('FileDescription', 'ProductName'):
    text = re.sub(rf'(VALUE "{key}", )"(?:device_stream|DeviceStream)"', r'\1"MyStream"', text)
resources.write_text(text, encoding='utf-8')
