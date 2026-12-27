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

# Register the native minimized-window notification channel in Flutter's runner.
runner = pathlib.Path('windows/runner/flutter_window.cpp')
shutil.copy('tool/windows_alerts.h', runner.parent / 'windows_alerts.h')
text = runner.read_text(encoding='utf-8')
if 'mystream::Alerts::Install' not in text:
    hook = 'RegisterPlugins(flutter_controller_->engine());'
    if text.count(hook) != 1:
        raise SystemExit('Flutter plugin registration not found')
    text = '#include "windows_alerts.h"\n' + text.replace(
        hook, hook + '\n  mystream::Alerts::Install(GetHandle(), flutter_controller_->engine()->messenger());')
    runner.write_text(text, encoding='utf-8')

# Show the logo while the app loads; it closes when the first screen is drawn.
shutil.copy('tool/windows_splash.h', runner.parent / 'windows_splash.h')
text = runner.read_text(encoding='utf-8')
if 'mystream::Splash::Show' not in text:
    start = 'RECT frame = GetClientArea();'
    shown = 'this->Show();'
    if text.count(start) != 1 or text.count(shown) != 1:
        raise SystemExit('Flutter window start or first-frame hook not found')
    text = '#include "windows_splash.h"\n' + text.replace(
        start, 'mystream::Splash::Show();\n  ' + start).replace(
        shown, 'mystream::Splash::Close();\n    ' + shown)
    runner.write_text(text, encoding='utf-8')
