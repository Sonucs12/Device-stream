"""Draws the DeviceStream logo and every icon size from it.

Three sets of arcs turn around a play button: files travelling between
devices. Run `python3 tool/make_icons.py` after changing the design; it needs
playwright and Pillow. The results are committed, so builds do not run this.
"""
import base64
import io
import math
import pathlib

from PIL import Image
from playwright.sync_api import sync_playwright

ASSETS = pathlib.Path('tool/assets')
CENTRE = 512
COLOURS = ('#2ee6c5', '#3fb8ff', '#8b7bff')
# Radius of each ring, the length of its arcs in degrees, and their opacity.
RINGS = ((150, 108, 1), (245, 86, 1), (340, 65, 0.85))


def point(radius, angle):
    angle = math.radians(angle)
    x = CENTRE + radius * math.cos(angle)
    y = CENTRE + radius * math.sin(angle)
    return f'{x:.1f},{y:.1f}'


def pattern(rings=RINGS, width=58, colours=COLOURS, play='#ffffff'):
    shapes = []
    for arm, colour in enumerate(colours):
        for radius, span, opacity in rings:
            # Each ring starts a little later, which makes the pattern swirl.
            start = arm * 120 - 90 + (radius - 150) * 0.42
            shapes.append(
                f'<path d="M{point(radius, start)} A{radius},{radius} 0 0 1 '
                f'{point(radius, start + span)}" fill="none" '
                f'stroke="{colour}" stroke-width="{width}" '
                f'stroke-linecap="round" opacity="{opacity}"/>'
            )
    shapes.append(
        f'<path d="M470,450 L580,512 L470,574 Z" fill="{play}" '
        f'stroke="{play}" stroke-width="30" stroke-linejoin="round"/>'
    )
    return ''.join(shapes)


def background(radius):
    return (
        '<defs><linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">'
        '<stop offset="0" stop-color="#10233f"/>'
        '<stop offset="1" stop-color="#071a1f"/></linearGradient></defs>'
        f'<rect width="1024" height="1024" rx="{radius}" fill="url(#bg)"/>'
    )


def svg(body, box='0 0 1024 1024'):
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" '
        f'viewBox="{box}">{body}</svg>'
    )


def scaled(body, factor):
    shift = CENTRE * (1 - factor)
    return f'<g transform="translate({shift},{shift}) scale({factor})">{body}</g>'


LOGO = svg(background(224) + pattern())
BACKGROUND = svg(background(0))
# Android may cut the outer third of this layer into any shape.
FOREGROUND = svg(scaled(pattern(), 0.82))
# The status bar shows one colour at a tiny size, so it has fewer rings.
STATUS = svg(
    pattern(RINGS[:2], width=66, colours=('#fff',) * 3, play='#fff'),
    box='222 222 580 580',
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
