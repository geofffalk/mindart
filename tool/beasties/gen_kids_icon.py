"""Inner Beasties' app icon (user, Dec 2026): a close-up of a furry beastie
taken by surprise, drawn for the icon: a crown of tall hair spikes, big eyes
set high, raised eyebrows, a gasping mouth with fangs and a tongue, on a
sunny ground.

Writes ios/Runner/Assets.xcassets/AppIcon-InnerBeasties.appiconset and
android/app/src/kids/res/mipmap-*/ (legacy, adaptive background =
the whole picture, monochrome = the face) and store/kids/icon-*.png.

Run:  python3 tool/beasties/gen_kids_icon.py
"""
import json, math, os, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(__file__), '..', '..')
M = 1024                      # the part a launcher shows (72 of 108 dp)
FULL = 1536                   # the whole adaptive layer
S = 2                         # supersampling
OFF = (FULL - M) / 2
INK, WHITE = (38, 28, 62), (255, 255, 255)

def spline(pts, n=24):
    """A smooth closed curve through pts."""
    out = []
    for i in range(len(pts)):
        p0, p1, p2, p3 = (np.array(pts[(i + k) % len(pts)], float) for k in (-1, 0, 1, 2))
        for t in np.linspace(0, 1, n, endpoint=False):
            out.append(tuple(0.5*((2*p1) + (p2-p0)*t + (2*p0-5*p1+4*p2-p3)*t*t + (3*p1-p0-3*p2+p3)*t**3)))
    return out

def layer(): return Image.new('L', (FULL*S, FULL*S), 0)
def P(pts): return [((x + OFF)*S, (y + OFF)*S) for x, y in pts]
def ell(d, x, y, rx, ry, fill=255): d.ellipse(P([(x-rx, y-ry), (x+rx, y+ry)]), fill=fill)

def body():
    m = layer(); d = ImageDraw.Draw(m)
    # the hair: tall uneven spikes, fanning out a little
    base, tips = 300, [(178, 196), (318, 72), (506, 18), (698, 66), (846, 190)]
    xs = [168, 276, 428, 588, 742, 858]
    crown = [(xs[0], 470)]
    for i, (tx, ty) in enumerate(tips):
        crown += [(xs[i], base - 92*math.sin(math.pi*i/5)), (tx, ty)]
    crown += [(xs[-1], base), (850, 470)]
    d.polygon(P(crown), fill=255)
    # the head, wider below, furry down its sides
    rnd = random.Random(5); pts = []
    for side in (1, -1):
        row = []
        for i in range(17):
            y = 300 + i*70; w = 338 + 105*(1 - math.exp(-i/5.0))
            row += [(512 + side*w, y), (512 + side*(w + rnd.uniform(30, 46)), y + 56)]
        pts += row if side == 1 else row[::-1]
    d.polygon(P(pts), fill=255)
    m = m.filter(ImageFilter.GaussianBlur(5*S))
    return m.point(lambda v: max(0, min(255, (v - 112)*10)))

MOUTH = [(x, y + 18) for x, y in [(512, 640), (590, 652), (636, 716), (650, 806), (610, 880), (512, 902), (414, 882), (374, 806), (390, 714), (436, 652)]]

def brow(d, side, fill=255):
    # high, even arches: surprise (dipping at either end looks worried)
    cx = 512 + side*132
    for i in range(121):
        a = math.pi*(1.17 + 0.66*i/120)
        r = 15 + 8*math.sin(math.pi*i/120)
        ell(d, cx + 118*math.cos(a), 372 + 116*math.sin(a), r, r, fill)

def picture():
    n = FULL*S
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) / n
    def grad(a, b, t): return Image.fromarray((np.array(a)*(1-t[..., None]) + np.array(b)*t[..., None]).clip(0, 255).astype(np.uint8))
    glow = np.clip(np.hypot(xx - 0.5, yy - 0.36) / 0.55, 0, 1)
    img = grad((255, 226, 122), (255, 158, 84), glow)
    b = body()
    # a soft shadow round it, then the body, lit from above
    img.paste(Image.new('RGB', (n, n), (196, 92, 48)), (0, 0), b.filter(ImageFilter.GaussianBlur(20*S)).point(lambda v: v*0.4))
    img.paste(grad((126, 100, 190), (70, 54, 122), np.clip((yy - 0.18)/0.62, 0, 1)), (0, 0), b)
    d = ImageDraw.Draw(img)
    for x, look in ((388, 10), (636, -10)):          # eyes: high, big, startled
        ell(d, x, 482, 122, 132, WHITE)
        ell(d, x + look, 486, 42, 46, INK)
        ell(d, x + look - 14, 468, 13, 14, WHITE)
    brow(d, 1, INK); brow(d, -1, INK)
    # the gasp: narrow at the top, dropping open; fangs, tongue
    mm = layer(); ImageDraw.Draw(mm).polygon(P(spline(MOUTH)), fill=255)
    inner = Image.new('RGB', (n, n), (74, 18, 44)); di = ImageDraw.Draw(inner)
    ell(di, 512, 918, 104, 84, (240, 98, 118)); di.line(P([(512, 860), (512, 908)]), fill=(206, 68, 94), width=8*S)
    for x in (452, 572):
        di.polygon(P([(x-34, 654), (x+34, 654), (x+3, 756), (x-3, 756)]), fill=WHITE)
    img.paste(inner, (0, 0), mm)
    # its face alone, for the one-colour icon
    face = layer(); df = ImageDraw.Draw(face)
    for x, look in ((388, 10), (636, -10)):
        ell(df, x, 482, 122, 132); ell(df, x + look, 486, 42, 46, 0)
    brow(df, 1); brow(df, -1); df.polygon(P(spline(MOUTH)), fill=255)
    for x in (452, 572): df.polygon(P([(x-34, 648), (x+34, 648), (x+3, 756), (x-3, 756)]), fill=0)
    size = (FULL, FULL)
    return img.resize(size, Image.LANCZOS).convert('RGBA'), face.resize(size, Image.LANCZOS)

def main():
    full, face = picture()
    res = os.path.join(ROOT, 'android/app/src/kids/res')
    mono = Image.new('RGBA', (FULL, FULL), (255, 255, 255, 255))
    mono.putalpha(face)
    layers = full                                   # 108 dp
    full = full.crop((int(OFF), int(OFF), int(OFF) + M, int(OFF) + M))   # what's seen
    legacy = full.copy()
    lm = Image.new('L', (M, M), 0)
    ImageDraw.Draw(lm).rounded_rectangle((0, 0, M - 1, M - 1), radius=int(M * 0.2), fill=255)
    legacy.putalpha(lm)
    clear = Image.new('RGBA', (M, M), (0, 0, 0, 0))
    for name, k in {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}.items():
        dd = os.path.join(res, f'mipmap-{name}')
        os.makedirs(dd, exist_ok=True)
        legacy.resize((round(48 * k),) * 2, Image.LANCZOS).save(os.path.join(dd, 'ic_launcher.png'))
        layer = round(108 * k)
        layers.resize((layer, layer), Image.LANCZOS).save(os.path.join(dd, 'ic_launcher_background.png'))
        clear.resize((layer, layer)).save(os.path.join(dd, 'ic_launcher_foreground.png'))
        mono.resize((layer, layer), Image.LANCZOS).save(os.path.join(dd, 'ic_launcher_monochrome.png'))
    any_dpi = os.path.join(res, 'mipmap-anydpi-v26')
    os.makedirs(any_dpi, exist_ok=True)
    with open(os.path.join(any_dpi, 'ic_launcher.xml'), 'w') as fh:
        fh.write('<?xml version="1.0" encoding="utf-8"?>\n'
                 '<!-- generated by tool/beasties/gen_kids_icon.py -->\n'
                 '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
                 '    <background android:drawable="@mipmap/ic_launcher_background"/>\n'
                 '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
                 '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>\n'
                 '</adaptive-icon>\n')
    store = os.path.join(ROOT, 'store/kids')
    os.makedirs(store, exist_ok=True)
    full.convert('RGB').save(os.path.join(store, 'icon-1024.png'))
    full.convert('RGB').resize((512, 512), Image.LANCZOS).save(os.path.join(store, 'icon-512.png'))
    # iOS: every size, opaque (the system rounds the corners)
    base = os.path.join(ROOT, 'ios/Runner/Assets.xcassets')
    with open(os.path.join(base, 'AppIcon-InnerLands.appiconset/Contents.json')) as fh:
        sizes = json.load(fh)
    ios = os.path.join(base, 'AppIcon-InnerBeasties.appiconset')
    os.makedirs(ios, exist_ok=True)
    for i in sizes['images']:
        px = round(float(i['size'].split('x')[0]) * int(i['scale'][0]))
        full.convert('RGB').resize((px, px), Image.LANCZOS).save(os.path.join(ios, i['filename']))
    with open(os.path.join(ios, 'Contents.json'), 'w') as fh:
        json.dump(sizes, fh, indent=2)
    print('wrote the Inner Beasties icon (Android, iOS) and store/kids icons')

if __name__ == '__main__':
    main()
