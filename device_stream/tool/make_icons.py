"""Draws every size of the DeviceStream icon from its design: two screens with
a play button, in violet on deep navy.

Run `python3 tool/make_icons.py` after changing the design; it needs playwright
and Pillow. The results are committed, so builds do not run this.
"""
import base64
import io
import pathlib

from PIL import Image
from playwright.sync_api import sync_playwright

ASSETS = pathlib.Path('tool/assets')
DARK = '#17132b'
PLAY = 'M101 84 Q96 81 96 87 V115 Q96 121 101 118 L127 104 Q132 101 127 98Z'
GRADIENT = (
    '<linearGradient id="g" x1="0" y1="0" x2="1" y2="1">'
    '<stop offset="0%" stop-color="#b39bff"/>'
    '<stop offset="100%" stop-color="#6954ee"/></linearGradient>'
)
SCREENS = (
    f'<defs>{GRADIENT}</defs>'
    '<rect x="29" y="46" width="80" height="71" rx="15" fill="none" '
    'stroke="url(#g)" stroke-width="7"/>'
    f'<rect x="71" y="65" width="80" height="71" rx="15" fill="{DARK}" '
    'stroke="url(#g)" stroke-width="7"/>'
    f'<path d="{PLAY}" fill="url(#g)"/>'
    '<path d="M44 64 H74 M44 76 H61" stroke="#b39bff" stroke-width="5" '
    'stroke-linecap="round"/>'
)


def svg(body, box='0 0 180 180'):
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" width="180" height="180" '
        f'viewBox="{box}">{body}</svg>'
    )


LOGO = svg(f'<rect x="5" y="5" width="170" height="170" rx="42" fill="{DARK}"/>{SCREENS}')
BACKGROUND = svg(f'<rect width="180" height="180" fill="{DARK}"/>')
# Android may cut the outer third of this layer into any shape.
FOREGROUND = svg(
    f'<g transform="translate(90 90) scale(0.68) translate(-90 -91)">{SCREENS}</g>'
)
# The status bar shows one colour at a tiny size: thicker lines, no text lines,
# and the back screen is cut away where the front one covers it.
STATUS = svg(
    '<mask id="m"><rect width="180" height="180" fill="#fff"/>'
    '<rect x="64" y="58" width="94" height="85" rx="20" fill="#000"/></mask>'
    '<rect x="29" y="46" width="80" height="71" rx="15" fill="none" '
    'stroke="#fff" stroke-width="10" mask="url(#m)"/>'
    '<rect x="71" y="65" width="80" height="71" rx="15" fill="none" '
    'stroke="#fff" stroke-width="10"/>'
    f'<path d="{PLAY}" fill="#fff"/>',
    box='17 18 146 146',
)

ADAPTIVE = '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
'''


def main():
    res = ASSETS / 'android' / 'res'
    pathlib.Path('assets').mkdir(exist_ok=True)
    (ASSETS / 'logo.svg').write_text(LOGO, encoding='utf-8')
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch()
        page = browser.new_page()

        def draw(source, size):
            data = base64.b64encode(source.encode()).decode()
            page.set_viewport_size({'width': size, 'height': size})
            page.set_content(
                '<body style="margin:0"><img style="display:block" '
                f'width="{size}" height="{size}" '
                f'src="data:image/svg+xml;base64,{data}">'
            )
            page.wait_for_function('document.images[0].complete')
            shot = page.screenshot(omit_background=True)
            return Image.open(io.BytesIO(shot)).convert('RGBA')

        def save(source, size, path):
            path.parent.mkdir(parents=True, exist_ok=True)
            draw(source, size).save(path)

        densities = (
            ('mdpi', 1), ('hdpi', 1.5), ('xhdpi', 2),
            ('xxhdpi', 3), ('xxxhdpi', 4),
        )
        for name, scale in densities:
            mipmap = res / f'mipmap-{name}'
            save(LOGO, int(48 * scale), mipmap / 'ic_launcher.png')
            save(BACKGROUND, int(108 * scale), mipmap / 'ic_launcher_background.png')
            save(FOREGROUND, int(108 * scale), mipmap / 'ic_launcher_foreground.png')
            save(STATUS, int(24 * scale), res / f'drawable-{name}' / 'ic_stat_devicestream.png')
        save(LOGO, 192, res / 'drawable-xxhdpi' / 'logo_large.png')
        save(LOGO, 256, pathlib.Path('assets/logo.png'))
        draw(LOGO, 256).save(
            ASSETS / 'app_icon.ico',
            sizes=[(s, s) for s in (16, 24, 32, 48, 64, 128, 256)],
        )
        browser.close()

    adaptive = res / 'mipmap-anydpi-v26' / 'ic_launcher.xml'
    adaptive.parent.mkdir(parents=True, exist_ok=True)
    adaptive.write_text(ADAPTIVE, encoding='utf-8')


if __name__ == '__main__':
    main()
