"""Inner Lands' logo and app icons: simple and flat. A pale glowing planet in
a dark sky over soft wavy bands of land (violet and blue, as the meditations'
horizon); the home-screen emblem is a circle with a lilac ring.

Writes (Inner Lands only; Mind Art's own icons are untouched):
  assets/images/innerlands/logo.png                    home-screen emblem (circle, transparent outside)
  ios/Runner/Assets.xcassets/AppIcon-InnerLands.appiconset/   every iOS size (opaque)
  android/app/src/innerlands/res/mipmap-*/              legacy + adaptive (background = the
                                                        whole scene, foreground = empty) + monochrome
  store/innerlands/icon-1024.png, icon-512.png          for the store listings

Run:  python tool/gen_innerlands_logo.py
Needs: numpy, scipy, pillow.
"""
import json
import os
import shutil

import numpy as np
from PIL import Image, ImageFilter
from scipy.ndimage import gaussian_filter, zoom

ROOT = os.path.join(os.path.dirname(__file__), '..')
M = 2048  # master size


def noise(n, seed, cells):
    rng = np.random.default_rng(seed)
    g = rng.random((cells, cells))
    return zoom(g, n / cells, order=3, mode='grid-wrap', grid_mode=True)[:n, :n]


def over(rgb, alpha, col, a):
    a = np.clip(a, 0, 1)
    rgb = rgb * (1 - a[..., None]) + np.array(col, float) * a[..., None]
    return rgb, alpha + a * (1 - alpha)


def layers(n=M):
    """(sky, planet, lands) as RGBA float arrays (0..1 alpha), square n x n:
    simple and flat. A dark sky, a pale glowing planet, and soft wavy bands
    of land below (a misty lilac crest, violet, then blue), as on the
    meditations' horizon."""
    yy, xx = np.mgrid[0:n, 0:n] / n
    sky = np.zeros((n, n, 3))
    sky[:] = (10, 13, 26)
    sky_rgba = np.dstack([sky, np.ones((n, n))])

    # the planet: a big pale disc with a soft lavender glow, sitting a little
    # below the mist horizon (the bands of land cover its lower part)
    px, py, pr = 0.62, 0.5, 0.2
    d = np.sqrt((xx - px) ** 2 + (yy - py) ** 2)
    pl_rgb, pl_a = np.zeros((n, n, 3)), np.zeros((n, n))
    pl_rgb, pl_a = over(pl_rgb, pl_a, (200, 185, 255), np.exp(-np.clip(d - pr, 0, None) / (pr * 0.35)) * 0.45)
    t = np.clip(1 - d / pr, 0, 1)[..., None] ** 0.6
    disc = np.clip((pr - d) / (2.0 / n), 0, 1)
    col = np.array([214, 210, 245]) * (1 - t) + np.array([255, 255, 255]) * t
    pl_rgb, pl_a = over(pl_rgb, pl_a, col, disc)
    planet_rgba = np.dstack([pl_rgb, pl_a])

    # the lands: soft wavy bands, a misty lilac crest, violet, then blue
    x = np.arange(n) / n
    ld_rgb, ld_a = np.zeros((n, n, 3)), np.zeros((n, n))
    for k, (crest, amp, freq, phase, colr, alpha, soft) in enumerate([
        (0.555, 0.012, 1.6, 0.4, (110, 95, 175), 0.75, 0.010),
        (0.64, 0.02, 1.3, 2.1, (115, 90, 215), 0.95, 0.012),
        (0.73, 0.025, 1.1, 4.0, (64, 145, 200), 1.0, 0.014),
    ]):
        top = crest + amp * np.sin(2 * np.pi * freq * x + phase) + amp * 0.4 * np.sin(2 * np.pi * freq * 2.7 * x + phase * 1.7)
        band = np.clip((yy - top[None, :]) / soft, 0, 1)
        ld_rgb, ld_a = over(ld_rgb, ld_a, colr, band * alpha)
        # a brighter rim along each band's top edge
        rim = np.exp(-((yy - top[None, :] - soft * 0.6) ** 2) / (2 * (soft * 0.5) ** 2))
        ld_rgb, ld_a = over(ld_rgb, ld_a, tuple(min(255, c + 45) for c in colr), rim * 0.35)
    lands_rgba = np.dstack([ld_rgb, ld_a])
    return sky_rgba, planet_rgba, lands_rgba


def comp(*ls):
    rgb = np.zeros(ls[0].shape[:2] + (3,))
    a = np.zeros(ls[0].shape[:2])
    for l in ls:
        rgb, a = over(rgb, a, (0, 0, 0), np.zeros_like(a)) if False else (rgb * (1 - l[..., 3:4]) + l[..., :3] * l[..., 3:4], a + l[..., 3] * (1 - a))
    return np.dstack([rgb, a])


def img(rgba, mode='RGBA'):
    out = np.dstack([np.clip(rgba[..., :3], 0, 255), np.clip(rgba[..., 3] * 255, 0, 255)]).astype(np.uint8)
    return Image.fromarray(out).convert(mode) if mode != 'RGBA' else Image.fromarray(out)


def scaled(rgba, scale, n=M):
    """The layer shrunk about the centre (for the adaptive icon's safe zone)."""
    im = img(rgba)
    small = im.resize((int(n * scale), int(n * scale)), Image.LANCZOS)
    out = Image.new('RGBA', (n, n), (0, 0, 0, 0))
    out.alpha_composite(small, ((n - small.width) // 2, (n - small.height) // 2))
    return out


def main():
    sky, sun, planet = layers()
    full = img(comp(sky, sun, planet), 'RGB')

    # home-screen emblem: the scene in a circle with a lilac ring
    n = 600
    emblem = full.resize((n, n), Image.LANCZOS).convert('RGBA')
    yy, xx = np.mgrid[0:n, 0:n]
    d = np.sqrt((xx - n / 2) ** 2 + (yy - n / 2) ** 2)
    r = n * 0.46
    mask = np.clip((r - d) / 1.5, 0, 1)
    emblem.putalpha(Image.fromarray((mask * 255).astype(np.uint8)))
    ring = np.clip(1 - np.abs(d - r) / 3.0, 0, 1)
    ring_img = Image.new('RGBA', (n, n), (200, 170, 245, 0))
    ring_img.putalpha(Image.fromarray((ring * 255).astype(np.uint8)))
    emblem.alpha_composite(ring_img)
    os.makedirs(os.path.join(ROOT, 'assets/images/innerlands'), exist_ok=True)
    emblem.save(os.path.join(ROOT, 'assets/images/innerlands/logo.png'), optimize=True)

    # iOS: every size, opaque, in its own icon set
    src = os.path.join(ROOT, 'ios/Runner/Assets.xcassets/AppIcon.appiconset')
    dst = os.path.join(ROOT, 'ios/Runner/Assets.xcassets/AppIcon-InnerLands.appiconset')
    os.makedirs(dst, exist_ok=True)
    shutil.copy(os.path.join(src, 'Contents.json'), os.path.join(dst, 'Contents.json'))
    for im in json.load(open(os.path.join(dst, 'Contents.json')))['images']:
        px = round(float(im['size'].split('x')[0]) * float(im['scale'].rstrip('x')))
        full.resize((px, px), Image.LANCZOS).save(os.path.join(dst, im['filename']))

    # Android: legacy icon (round-cornered scene), adaptive layers, monochrome
    res = os.path.join(ROOT, 'android/app/src/innerlands/res')
    bg = full                                          # the whole scene (it fills the icon)
    fg = Image.new('RGBA', (M, M), (0, 0, 0, 0))
    # monochrome: the planet's disc and the lands
    sun_disc = (sun[..., 3] > 0.98).astype(float)
    rim = planet[..., 3] * 0.8
    mono = scaled(np.dstack([np.full((M, M, 3), 255.0), np.clip(sun_disc + rim, 0, 1)]), 0.66)
    legacy = full.convert('RGBA')
    lm = Image.new('L', (M, M), 0)
    from PIL import ImageDraw
    ImageDraw.Draw(lm).rounded_rectangle((0, 0, M - 1, M - 1), radius=int(M * 0.2), fill=255)
    legacy.putalpha(lm)
    for name, k in {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}.items():
        dd = os.path.join(res, f'mipmap-{name}')
        os.makedirs(dd, exist_ok=True)
        legacy.resize((round(48 * k),) * 2, Image.LANCZOS).save(os.path.join(dd, 'ic_launcher.png'))
        layer = round(108 * k)
        fg.resize((layer, layer), Image.LANCZOS).save(os.path.join(dd, 'ic_launcher_foreground.png'))
        bg.resize((layer, layer), Image.LANCZOS).save(os.path.join(dd, 'ic_launcher_background.png'))
        mono.resize((layer, layer), Image.LANCZOS).save(os.path.join(dd, 'ic_launcher_monochrome.png'))
    any_dpi = os.path.join(res, 'mipmap-anydpi-v26')
    os.makedirs(any_dpi, exist_ok=True)
    with open(os.path.join(any_dpi, 'ic_launcher.xml'), 'w') as fh:
        fh.write('<?xml version="1.0" encoding="utf-8"?>\n'
                 '<!-- generated by tool/gen_innerlands_logo.py -->\n'
                 '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
                 '    <background android:drawable="@mipmap/ic_launcher_background"/>\n'
                 '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
                 '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>\n'
                 '</adaptive-icon>\n')

    store = os.path.join(ROOT, 'store/innerlands')
    os.makedirs(store, exist_ok=True)
    full.resize((1024, 1024), Image.LANCZOS).save(os.path.join(store, 'icon-1024.png'))
    full.resize((512, 512), Image.LANCZOS).save(os.path.join(store, 'icon-512.png'))
    print('wrote the Inner Lands logo, iOS and Android icons, store icons')


if __name__ == '__main__':
    main()
