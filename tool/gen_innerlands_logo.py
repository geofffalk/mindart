"""Inner Lands' logo and app icons: a glowing orb rising over misty nebula
ridges under a few stars (the horizon of the meditations; the orb echoes the
Transformation sphere).

Writes (Inner Lands only; Mind Art's own icons are untouched):
  assets/images/innerlands/logo.png                    home-screen emblem (circle, transparent outside)
  ios/Runner/Assets.xcassets/AppIcon-InnerLands.appiconset/   every iOS size (opaque)
  android/app/src/innerlands/res/mipmap-*/              legacy + adaptive (background = sky and
                                                        ridges, foreground = the orb) + monochrome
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
    """(sky, ridges, orb) as RGBA float arrays (0..1 alpha), square n x n."""
    yy, xx = np.mgrid[0:n, 0:n] / n
    # sky: deep night blue with a faint violet glow and a few stars
    sky = np.zeros((n, n, 3))
    sky[:] = np.array([10, 14, 28]) * (1 - yy[..., None]) + np.array([20, 16, 46]) * yy[..., None]
    rng = np.random.default_rng(5)
    pts = np.zeros((n, n))
    for _ in range(26):
        x, y = rng.uniform(0.12, 0.88), rng.uniform(0.08, 0.5)
        pts[int(y * n), int(x * n)] = rng.uniform(0.5, 1.0)
    st = gaussian_filter(pts, n / 900)
    st = st / st.max()
    halo = gaussian_filter(pts, n / 220)
    halo = halo / halo.max()
    sky = sky * (1 - np.clip(st + halo * 0.3, 0, 1)[..., None]) + 240 * np.clip(st + halo * 0.3, 0, 1)[..., None]
    sky_rgba = np.dstack([sky, np.ones((n, n))])

    # the orb: a warm light rising behind the ridges, with a soft corona
    cx, cy, r = 0.5, 0.54, 0.155
    d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
    orb_rgb, orb_a = np.zeros((n, n, 3)), np.zeros((n, n))
    corona = np.exp(-np.clip(d - r, 0, None) ** 2 / (2 * (r * 0.75) ** 2))
    orb_rgb, orb_a = over(orb_rgb, orb_a, (255, 170, 110), corona * 0.75)
    disc = np.clip((r - d) / (r * 0.04), 0, 1)
    inner = np.clip(1 - d / r, 0, 1) ** 0.6
    col = np.array([255, 214, 160]) * (1 - inner[..., None]) + np.array([255, 246, 225]) * inner[..., None]
    orb_rgb = orb_rgb * (1 - disc[..., None]) + col * disc[..., None]
    orb_a = np.maximum(orb_a, disc)
    orb_rgba = np.dstack([orb_rgb, orb_a])

    # the ridges: three banks of mist, far (violet) to near (blue-teal)
    x = np.arange(n) / n
    rid_rgb, rid_a = np.zeros((n, n, 3)), np.zeros((n, n))
    mist = 0.6 * noise(n, 2, 5) + 0.4 * noise(n, 3, 12)
    for k, (crest, amp, colr, strength) in enumerate([
        (0.58, 0.022, (175, 145, 255), 0.70),
        (0.70, 0.030, (120, 100, 240), 0.78),
        (0.82, 0.036, (60, 150, 205), 0.95),
    ]):
        top = crest + amp * (np.sin(2 * np.pi * (1.0 + 0.5 * k) * x + 1.7 * k)
                             + 0.45 * np.sin(2 * np.pi * (2.3 + k) * x + k))
        body = np.clip((yy - top[None, :]) / 0.09, 0, 1) ** 0.7
        rising = np.exp(-np.clip(top[None, :] - yy, 0, None) / 0.022) * (yy < top[None, :])
        rim = np.exp(-((yy - top[None, :]) ** 2) / (2 * 0.004 ** 2))
        a = gaussian_filter((body * 0.95 + rising * 0.5) * (0.65 + 0.35 * mist) * strength, n / 300) + rim * 0.06
        rid_rgb, rid_a = over(rid_rgb, rid_a, colr, a)
    rid_rgba = np.dstack([rid_rgb, rid_a])
    return sky_rgba, orb_rgba, rid_rgba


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
    sky, orb, ridges = layers()
    full = img(comp(sky, orb, ridges), 'RGB')

    # home-screen emblem: the scene in a circle with a soft glowing ring
    n = 600
    emblem = full.resize((n, n), Image.LANCZOS).convert('RGBA')
    yy, xx = np.mgrid[0:n, 0:n]
    d = np.sqrt((xx - n / 2) ** 2 + (yy - n / 2) ** 2)
    r = n * 0.46
    mask = np.clip((r - d) / 1.5, 0, 1)
    emblem.putalpha(Image.fromarray((mask * 255).astype(np.uint8)))
    ring = np.exp(-((d - r) ** 2) / (2 * 2.2 ** 2)) + 0.35 * np.exp(-((d - r) ** 2) / (2 * 9 ** 2))
    ring_img = Image.new('RGBA', (n, n), (255, 180, 130, 0))
    ring_img.putalpha(Image.fromarray((np.clip(ring, 0, 1) * 230).astype(np.uint8)))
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
    bg = img(comp(sky, ridges), 'RGB')                 # sky and ridges move as the background
    fg = scaled(orb, 0.66)                             # the orb inside the 66 dp safe zone
    mono_a = np.clip(orb[..., 3] * 1.0 + ridges[..., 3] * (np.mgrid[0:M, 0:M][0] / M > 0.6) * 0.6, 0, 1)
    mono = scaled(np.dstack([np.full((M, M, 3), 255.0), mono_a]), 0.66)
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
