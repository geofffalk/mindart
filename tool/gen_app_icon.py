"""App icon: the rainbow brain logo raised like a line of paint, on warm cream
with a faint paper grain. Writes every iOS and Android icon, plus the Play
Store icon.

    python tool/gen_app_icon.py            # preview sheet only (scratch dir)
    python tool/gen_app_icon.py --write    # also write the icon files

Built from the original assets/images/logo.png (never redrawn). Needs numpy,
scipy and pillow.

Android: an adaptive icon (cream background layer + brain foreground layer,
kept inside the 66 dp safe circle so no launcher shape clips it), a
monochrome layer for themed icons (Android 13+), and full legacy icons for
older launchers.
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as ndi

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LOGO = os.path.join(ROOT, 'assets/images/logo.png')
PAPER = os.path.join(ROOT, 'assets/images/paper_texture.png')

# palette: the Paper style's warm cream, lighter at the top left
CREAM_TOP = (252, 248, 238)
CREAM_BOTTOM = (238, 230, 214)
SHADOW = (70, 55, 40)

W = 2048  # everything is rendered at 2x the largest icon, then scaled down


# ---------------------------------------------------------------- the logo
def logo_layer():
    """The logo, upscaled, with the small thought-bubble pieces made a little
    bolder (they vanish at small sizes otherwise). Returns float RGBA."""
    src = Image.open(LOGO).convert('RGBA')
    a = np.asarray(src).astype(float)
    m = a[..., 3] > 127
    lab, n = ndi.label(m)
    sizes = ndi.sum(m, lab, range(1, n + 1))
    small = np.isin(lab, [i + 1 for i, s in enumerate(sizes) if s < 0.05 * sizes.max()])
    if small.any():
        # grow the small pieces by ~2 px, colouring new pixels from the nearest
        # existing pixel of the same piece
        grown = ndi.binary_dilation(small, iterations=2)
        _, (iy, ix) = ndi.distance_transform_edt(~small, return_indices=True)
        add = grown & ~m
        a[add, :3] = a[iy[add], ix[add], :3]
        a[add, 3] = 255
    return a


def place(logo, size, width_frac, centre=(0.5, 0.5), max_radius=None):
    """Scale the logo so its marks are width_frac of the canvas wide (or so
    no mark is further than max_radius from the centre) and centre its
    visual mass. Returns float RGBA of size x size."""
    alpha = logo[..., 3] > 127
    ys, xs = np.nonzero(alpha)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    crop = logo[y0:y1, x0:x1]
    cw, ch = x1 - x0, y1 - y0
    scale = size * width_frac / cw
    if max_radius is not None:
        # furthest mark from the marks' centre, so a circular mask never cuts it
        cyx = np.array([(y0 + y1) / 2, (x0 + x1) / 2])
        r = np.sqrt(((np.stack([ys, xs], 1) - cyx) ** 2).sum(1)).max()
        scale = min(scale, size * max_radius / r)
    w, h = max(1, round(cw * scale)), max(1, round(ch * scale))
    img = Image.fromarray(crop.astype(np.uint8)).resize((w, h), Image.LANCZOS)
    # soften the upscaled edge a touch, so it bevels cleanly
    arr = np.asarray(img).astype(float)
    arr[..., 3] = ndi.gaussian_filter(arr[..., 3], 0.6 * scale)
    out = np.zeros((size, size, 4))
    ox = round(size * centre[0] - w / 2)
    oy = round(size * centre[1] - h / 2)
    out[oy:oy + h, ox:ox + w] = arr
    return out


# ------------------------------------------------------------- the lighting
def bevel(rgba, depth, shine=0.32):
    """Raise the stroke like a line of paint: its height grows from the edge
    inwards, lit softly from the top left."""
    al = rgba[..., 3] / 255
    d = ndi.distance_transform_edt(al > 0.5)
    hgt = ndi.gaussian_filter(np.sqrt(np.clip(d / depth, 0, 1)), depth * 0.25) * depth
    gy, gx = np.gradient(hgt)
    n = np.stack([-gx, -gy, np.ones_like(hgt)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    light = np.array([-0.55, -0.7, 0.75])
    light /= np.linalg.norm(light)
    diffuse = np.clip((n * light).sum(-1), 0, 1)
    half = light + np.array([0, 0, 1.0])
    half /= np.linalg.norm(half)
    spec = np.clip((n * half).sum(-1), 0, 1) ** 22 * shine  # soft, paint-like sheen
    rgb = rgba[..., :3] * (0.62 + 0.45 * diffuse[..., None]) + 255 * spec[..., None]
    out = rgba.copy()
    out[..., :3] = np.clip(rgb, 0, 255)
    return out


def drop_shadow(rgba, off, blur, opacity):
    """The shadow the raised stroke casts, as float RGBA."""
    a = Image.fromarray(rgba[..., 3].astype(np.uint8)).filter(ImageFilter.GaussianBlur(blur))
    s = np.roll(np.roll(np.asarray(a).astype(float), off[1], 0), off[0], 1) * opacity
    out = np.zeros_like(rgba)
    out[..., :3] = SHADOW
    out[..., 3] = s
    return out


def over(bottom, top):
    """Porter-Duff source-over of float RGBA layers."""
    ta, ba = top[..., 3:] / 255, bottom[..., 3:] / 255
    oa = ta + ba * (1 - ta)
    rgb = (top[..., :3] * ta + bottom[..., :3] * ba * (1 - ta)) / np.maximum(oa, 1e-6)
    return np.concatenate([rgb, oa * 255], -1)


# ------------------------------------------------------------ the background
def cream(size):
    """Warm cream, lighter top left, with a paper grain only just visible."""
    yy, xx = np.mgrid[0:size, 0:size] / size
    t = np.clip(yy * 0.8 + xx * 0.2, 0, 1)[..., None]
    base = np.array(CREAM_TOP, float) * (1 - t) + np.array(CREAM_BOTTOM, float) * t
    p = Image.open(PAPER).convert('L')
    s = min(p.size)
    p = p.crop(((p.width - s) // 2, (p.height - s) // 2, (p.width + s) // 2, (p.height + s) // 2))
    g = np.asarray(p.resize((size, size), Image.LANCZOS)).astype(float)
    g = (g - g.mean()) / (g.std() + 1e-6)
    rgb = np.clip(base + g[..., None] * 3.0, 0, 255)
    return np.concatenate([rgb, np.full((size, size, 1), 255.0)], -1)


def raised(logo_rgba, size):
    k = size / 1024
    shadow = drop_shadow(logo_rgba, off=(round(8 * k), round(16 * k)), blur=16 * k, opacity=0.28)
    return over(shadow, bevel(logo_rgba, depth=10 * k))


# ----------------------------------------------------------------- outputs
def to_img(rgba, mode='RGBA'):
    return Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8)).convert(mode)


def build():
    logo = logo_layer()
    # iOS / legacy / store: the full square (the system rounds the corners)
    full = over(cream(W), raised(place(logo, W, 0.78, centre=(0.5, 0.505)), W))
    # Android adaptive: 108 dp layers; the brain stays inside the 66 dp safe
    # circle (radius 33/108 of the layer)
    fg = raised(place(logo, W, 0.62, centre=(0.5, 0.505), max_radius=31 / 108), W)
    bg = cream(W)
    mono = np.zeros((W, W, 4))
    mono[..., :3] = 255
    mono[..., 3] = place(logo, W, 0.62, centre=(0.5, 0.505), max_radius=31 / 108)[..., 3]
    return full, fg, bg, mono


def rounded(img, radius_frac=0.225):
    mask = Image.new('L', img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, img.width - 1, img.height - 1),
                                           radius=int(img.width * radius_frac), fill=255)
    out = Image.new('RGBA', img.size, (0, 0, 0, 0))
    out.paste(img, (0, 0), mask)
    return out


def preview(full, fg, bg, path):
    """Sheet: iOS at 1024/180/120/60, Android circle and squircle crops."""
    sheet = Image.new('RGB', (1500, 720), (222, 226, 232))
    f = to_img(full, 'RGB')
    sheet.paste(rounded(f.resize((520, 520), Image.LANCZOS)), (30, 30), rounded(f.resize((520, 520), Image.LANCZOS)))
    x = 30
    for s in (180, 120, 60):
        r = rounded(f.resize((s, s), Image.LANCZOS))
        sheet.paste(r, (x, 580 + (120 - s) // 2 if s < 180 else 540), r)
        x += s + 30
    a = to_img(over(bg, fg), 'RGB')
    # what launchers show: the middle 72 dp of the 108 dp layers, masked
    vis = a.crop((W * 18 // 108, W * 18 // 108, W * 90 // 108, W * 90 // 108)).resize((300, 300), Image.LANCZOS)
    circ = Image.new('L', (300, 300), 0)
    ImageDraw.Draw(circ).ellipse((0, 0, 299, 299), fill=255)
    sheet.paste(vis, (620, 60), circ)
    sq = rounded(vis, 0.3)
    sheet.paste(sq, (980, 60), sq)
    safe = vis.copy()
    d = ImageDraw.Draw(safe)
    r = 300 * 33 / 72
    d.ellipse((150 - r, 150 - r, 150 + r, 150 + r), outline=(200, 40, 40), width=2)
    sheet.paste(safe.resize((200, 200), Image.LANCZOS), (1250, 420))
    sheet.save(path)


def write(full, fg, bg, mono):
    # iOS: every size in the asset catalogue, opaque (the App Store requires it)
    ios = os.path.join(ROOT, 'ios/Runner/Assets.xcassets/AppIcon.appiconset')
    f = to_img(full, 'RGB')
    for im in json.load(open(os.path.join(ios, 'Contents.json')))['images']:
        px = round(float(im['size'].split('x')[0]) * float(im['scale'].rstrip('x')))
        f.resize((px, px), Image.LANCZOS).save(os.path.join(ios, im['filename']))
    # Android
    res = os.path.join(ROOT, 'android/app/src/main/res')
    dens = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}
    fg_i, bg_i, mono_i = to_img(fg), to_img(bg, 'RGB'), to_img(mono)
    for name, k in dens.items():
        d = os.path.join(res, f'mipmap-{name}')
        os.makedirs(d, exist_ok=True)
        legacy = round(48 * k)
        f.resize((legacy, legacy), Image.LANCZOS).save(os.path.join(d, 'ic_launcher.png'))
        layer = round(108 * k)
        fg_i.resize((layer, layer), Image.LANCZOS).save(os.path.join(d, 'ic_launcher_foreground.png'))
        bg_i.resize((layer, layer), Image.LANCZOS).save(os.path.join(d, 'ic_launcher_background.png'))
        mono_i.resize((layer, layer), Image.LANCZOS).save(os.path.join(d, 'ic_launcher_monochrome.png'))
    any_dpi = os.path.join(res, 'mipmap-anydpi-v26')
    os.makedirs(any_dpi, exist_ok=True)
    with open(os.path.join(any_dpi, 'ic_launcher.xml'), 'w') as fh:
        fh.write('<?xml version="1.0" encoding="utf-8"?>\n'
                 '<!-- generated by tool/gen_app_icon.py -->\n'
                 '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
                 '    <background android:drawable="@mipmap/ic_launcher_background"/>\n'
                 '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
                 '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>\n'
                 '</adaptive-icon>\n')
    # Play Store listing icon
    f.resize((512, 512), Image.LANCZOS).save(os.path.join(ROOT, 'store/play/icon-512.png'))


if __name__ == '__main__':
    out_dir = os.environ.get('ICON_PREVIEW_DIR', '/tmp')
    full, fg, bg, mono = build()
    preview(full, fg, bg, os.path.join(out_dir, 'app_icon_preview.png'))
    to_img(full, 'RGB').resize((1024, 1024), Image.LANCZOS).save(os.path.join(out_dir, 'app_icon_1024.png'))
    if '--write' in sys.argv:
        write(full, fg, bg, mono)
        print('written')
    print('preview:', os.path.join(out_dir, 'app_icon_preview.png'))
