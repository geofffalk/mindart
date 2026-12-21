"""Inner Beasties: the beasties' art for the app.

Each beastie is one seamless silhouette (soft parts melted together, see
sil.py) plus a face layer per expression (eyes, lids and mouth cut out of
the body, drawn on transparent). The app draws the body in its own colour,
lays the face over it, and fades the face out to leave an empty canvas.

    python3 tool/beasties/gen_beasties.py      # writes assets/kids/beasties/

Writes, for each beastie, <id>_body.png (white silhouette on transparent),
<id>_<expression>.png and <id>_neutral.png (no feeling yet) (the face: white eyes and mouth, dark pupils, lids and
teeth drawn in 'ink' black), and beasties.json (names, sizes, anchors).
"""
import json, math, os, sys
sys.path.insert(0, os.path.dirname(__file__))
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
import sil
import cast

S, W, H = sil.S, sil.W, sil.H
OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'assets', 'kids', 'beasties')
EXPRESSIONS = ['happy', 'calm', 'sad', 'worried', 'cross', 'scared']
INK = (0, 0, 0, 0)          # lids, pupils, teeth: holes the body shows through
WHITE = (255, 255, 255, 255)

def arc(cx, cy, rx, ry, a0, a1, n=24):
    return [(cx + rx*math.cos(a0 + (a1-a0)*i/n), cy + ry*math.sin(a0 + (a1-a0)*i/n)) for i in range(n+1)]

def face(expr, L, R, m, k=1.0, er=13):
    """The face for expr: eyes at L and R, mouth centred at m, scaled k."""
    out = []   # (kind, args)
    def eye(c, rx, ry, look=(0, 0), pupil=0.42, lid=None, tilt=0):
        if c is None: return          # a one-eyed beastie
        out.append(('eye', (c[0], c[1], rx*k, ry*k, look, pupil, lid, tilt*k)))
    def mouth(pts, teeth=()):
        out.append(('mouth', ([(m[0] + x*k, m[1] + y*k) for x, y in pts], [[(m[0] + x*k, m[1] + y*k) for x, y in t] for t in teeth])))
    fang = lambda x, y, up=True: [(x-5, y), (x, y + (-12 if up else 12)), (x+5, y)]
    if expr == 'neutral':   # no feeling chosen (yet): open eyes, a short flat line of a mouth
        eye(L, er, er*0.95, (0, 0.1)); eye(R, er, er*0.95, (0, 0.1))
        mouth([(-15, -2), (15, -2), (15, 2), (-15, 2)])
    elif expr == 'happy':
        eye(L, er, er*0.92, (0.3, -0.3), lid=0.2, tilt=1); eye(R, er, er*0.92, (0.3, -0.3), lid=0.2, tilt=-1)
# a big open smile: white rim, dark inside, two fangs hanging from the top
        out.append(('grin', (m[0], m[1] - 8*k, 34*k, 27*k)))
    elif expr == 'calm':
        eye(L, er, er*0.85, (0, 0.6), lid=0.86); eye(R, er, er*0.85, (0, 0.6), lid=0.86)
        mouth([(-20, -2), (20, -4), (20, 1), (-20, 3)])
    elif expr == 'sad':
        eye(L, er, er*0.85, (0, 0.7), lid=0.5, tilt=4); eye(R, er, er*0.85, (0, 0.7), lid=0.5, tilt=-4)
        mouth(arc(0, 14, 26, 16, math.pi + 0.3, 2*math.pi - 0.3) + list(reversed(arc(0, 18, 22, 10, math.pi + 0.35, 2*math.pi - 0.35))))
        T = R or L
        out.append(('tear', (T[0] + er*0.9*k, T[1] + er*1.2*k)))
    elif expr == 'worried':
        eye(L, er, er*0.92, (-0.7, 0.1), pupil=0.3, lid=0.3, tilt=5); eye(R, er, er*0.92, (-0.7, 0.1), pupil=0.3, lid=0.3, tilt=-5)
        pts = [(-28 + 7*i, (4 if i % 2 else -2)) for i in range(9)]
        mouth(pts + [(x, y + 5) for x, y in reversed(pts)])
    elif expr == 'cross':
        eye(L, er, er*0.85, (0.2, 0.3), lid=0.5, tilt=-6); eye(R, er, er*0.85, (0.2, 0.3), lid=0.5, tilt=6)
        mouth([(-30, -9), (30, -12), (30, 9), (-30, 12)],
              teeth=[[(-30 + 10*i, 2), (-28 + 10*i, 2), (-28 + 10*i, -10), (-30 + 10*i, -10)] for i in range(1, 6)] + [[(-30, 1), (30, -2), (30, 0), (-30, 3)]])
    elif expr == 'open':    # being fed (keeping a drawing safe): eyes up at it, mouth wide
        eye(L, er, er*1.05, (0, -0.6)); eye(R, er, er*1.05, (0, -0.6))
        out.append(('gape', (m[0], m[1] + 10*k, 30*k, 30*k)))
    elif expr == 'scared':
        eye(L, er*1.08, er*1.15, pupil=0.22); eye(R, er*1.08, er*1.15, pupil=0.22)
        # a small open "o": white rim, dark inside, two fangs hanging from the top
        out.append(('omouth', (m[0], m[1] + 4*k, 13*k, 16*k)))
    return out

def draw_face(feat, full=False):
    """The face layer (full: at the supersampled size, not resized)."""
    img = Image.new('RGBA', (W*S, H*S), (0, 0, 0, 0)); d = ImageDraw.Draw(img)
    for kind, args in feat:
        if kind == 'eye':
            cx, cy, rx, ry, look, pupil, lid, tilt = args
            d.ellipse([(cx-rx)*S, (cy-ry)*S, (cx+rx)*S, (cy+ry)*S], fill=WHITE)
            pr = min(rx, ry) * pupil; px, py = cx + look[0]*rx*0.55, cy + look[1]*ry*0.55
            d.ellipse([(px-pr)*S, (py-pr)*S, (px+pr)*S, (py+pr)*S], fill=INK)
            if lid is not None:
                y0 = cy - ry - 2; yl = cy - ry + 2*ry*lid
                d.polygon([((cx-rx-2)*S, y0*S), ((cx+rx+2)*S, y0*S), ((cx+rx+2)*S, (yl - tilt)*S), ((cx-rx-2)*S, (yl + tilt)*S)], fill=INK)
        elif kind == 'mouth':
            pts, teeth = args
            d.polygon([(x*S, y*S) for x, y in pts], fill=WHITE)
            for t in teeth: d.polygon([(x*S, y*S) for x, y in t], fill=INK)
        elif kind == 'grin':
            cx, cy, rx, ry = args
            def smile(rx, ry, down):   # the lip dips in the middle; below it a deep curve
                top = [(cx + rx*(i/20 - 1), cy + down + ry*0.2*(1 - (i/20 - 1)**2)) for i in range(41)]
                low = [(cx + rx*math.cos(math.pi*i/40), cy + down + ry*math.sin(math.pi*i/40)) for i in range(41)]
                return [(x*S, y*S) for x, y in top + low]
            d.polygon(smile(rx, ry, 0), fill=WHITE)
            d.ellipse([(cx-rx-1)*S, (cy-2.6)*S, (cx-rx+5)*S, (cy+3.4)*S], fill=WHITE)   # rounded corners
            d.ellipse([(cx+rx-5)*S, (cy-2.6)*S, (cx+rx+1)*S, (cy+3.4)*S], fill=WHITE)
            irx, iry, down = rx - 6.5, ry - 8.5, 4.2
            d.polygon(smile(irx, iry, down), fill=INK)
            for fx in (-0.45, 0.45):
                x = cx + fx*irx
                top = cy + down + iry*0.2*(1 - fx**2) - 1
                d.polygon([((x-4.6)*S, top*S), ((x+4.6)*S, top*S), (x*S, (top+iry*0.52)*S)], fill=WHITE)
        elif kind == 'omouth':
            cx, cy, rx, ry = args
            d.ellipse([(cx-rx)*S, (cy-ry)*S, (cx+rx)*S, (cy+ry)*S], fill=WHITE)
            d.ellipse([(cx-rx+4.5)*S, (cy-ry+4.5)*S, (cx+rx-4.5)*S, (cy+ry-4.5)*S], fill=INK)
            top = cy - ry + 4.5
            for fx in (-0.4, 0.4):
                x = cx + fx*rx
                d.polygon([((x-3.2)*S, (top-1)*S), ((x+3.2)*S, (top-1)*S), (x*S, (top+7)*S)], fill=WHITE)
        elif kind == 'gape':
            # a wide-open mouth: dark inside, white fangs at the top and bottom
            cx, cy, rx, ry = args
            d.ellipse([(cx-rx)*S, (cy-ry)*S, (cx+rx)*S, (cy+ry)*S], fill=(255, 255, 255, 255))
            d.ellipse([(cx-rx+3)*S, (cy-ry+3)*S, (cx+rx-3)*S, (cy+ry-3)*S], fill=(110, 26, 40, 255))
            d.ellipse([(cx-rx*0.5)*S, (cy+ry*0.25)*S, (cx+rx*0.5)*S, (cy+ry-4)*S], fill=(200, 70, 90, 255))   # tongue
            for fx in (-0.45, 0.45):
                x = cx + fx*rx
                d.polygon([((x-6)*S, (cy-ry+5)*S), ((x+6)*S, (cy-ry+5)*S), (x*S, (cy-ry+18)*S)], fill=(255, 255, 255, 255))
                d.polygon([((x-5)*S, (cy+ry-5)*S), ((x+5)*S, (cy+ry-5)*S), (x*S, (cy+ry-15)*S)], fill=(255, 255, 255, 255))
        elif kind == 'tear':
            x, y = args
            d.polygon([(x*S, (y-6)*S), ((x+5)*S, (y+4)*S), ((x-5)*S, (y+4)*S)], fill=(150, 215, 255, 255))
            d.ellipse([(x-5)*S, y*S, (x+5)*S, (y+9)*S], fill=(150, 215, 255, 255))
    return img if full else img.resize((W*2, H*2), Image.LANCZOS)

def eyes_only(feat):
    """The face without its mouth: the eyes keep the feeling while the app
    animates the mouth open (feeding)."""
    return draw_face([f for f in feat if f[0] in ('eye', 'tear')])

def mouth_size(k):
    """How wide and how tall the mouth opens (app image pixels)."""
    return [round(64*k*2), round(52*k*2)]

def body_mask(b):
    m = b.mask.filter(ImageFilter.GaussianBlur(3*S))
    a = np.clip((np.array(m).astype(np.float32) - 100) * 24, 0, 255).astype(np.uint8)
    img = Image.new('RGBA', (W*S, H*S), (255, 255, 255, 0))
    img.putalpha(Image.fromarray(a))
    return img.resize((W*2, H*2), Image.LANCZOS)

def bodies():
    """(id, name, mask, eyes L, R (None: one eye), mouth centre, scale, eye radius, colour).
    The cast from cast.py (Dec 2026 redesign); the eyes it marks place the faces."""
    out = []
    for bid, design, colour in cast.CAST:
        b = design()
        eyes = b.eyes
        L = eyes[0][:2]; R = eyes[1][:2] if len(eyes) > 1 else None
        er = eyes[0][2]
        k = max(0.9, min(1.5, er / 15))
        m = (sum(e[0] for e in eyes) / len(eyes), eyes[0][1] + er*(1.55 if R is None else 2.15))
        out.append((bid, bid.capitalize(), b.mask(), L, R, m, k, er, colour, b.arms))
    return out

def mask_image(m):
    img = Image.new('RGBA', (W*S, H*S), (255, 255, 255, 0))
    img.putalpha(m)
    return img.resize((W*2, H*2), Image.LANCZOS)

# ---------------------------------------------------------------- the maker
# Body shapes children build their own beastie on, in the cast's style
# (cast.py): the app draws the body and its parts from these numbers (frame
# 400 x 520) and melts them; the faces for each shape, with one or two eyes,
# come from here.
MAKER = OUT.replace('beasties', 'maker')
BODIES = {
    # centre, radii, bell (wider below), top (narrower above), lump and its phases
    'round': dict(c=(200, 285), r=(108, 108), bell=0.0, top=0.0, lump=0.04),
    'egg':   dict(c=(200, 265), r=(92, 130), bell=0.05, top=0.12, lump=0.04),
    'pear':  dict(c=(200, 292), r=(100, 104), bell=0.25, top=0.2, lump=0.04),
    'wide':  dict(c=(200, 312), r=(124, 84), bell=0.05, top=0.0, lump=0.05),
    'lumpy': dict(c=(200, 282), r=(100, 114), bell=0.1, top=0.05, lump=0.09),
}
PHASES = (1.3, 4.1, 2.2)

def body_eyes(sh, n):
    (cx, cy), (rx, ry) = sh['c'], sh['r']
    if n == 1:
        return [(cx, cy - ry*0.22, rx*0.3)]
    er = rx*0.18
    return [(cx - rx*0.26, cy - ry*0.22, er), (cx + rx*0.26, cy - ry*0.22, er)]

def maker():
    os.makedirs(MAKER, exist_ok=True)
    for f in os.listdir(MAKER):
        if f.endswith('.png'): os.remove(os.path.join(MAKER, f))
    meta = {}
    for name, sh in BODIES.items():
        entry = dict(sh)
        for n in (1, 2):
            eyes = body_eyes(sh, n)
            L = eyes[0][:2]; R = eyes[1][:2] if n == 2 else None
            er = eyes[0][2]; k = max(0.9, min(1.5, er / 15))
            m = (sum(e[0] for e in eyes) / n, eyes[0][1] + er*(1.55 if n == 1 else 2.15))
            for e in EXPRESSIONS + ['neutral', 'open']:
                feat = face(e, L, R, m, k, er=er / k)
                draw_face(feat).save(os.path.join(MAKER, f'{name}_{n}_{e}.png'))
                eyes_only(feat).save(os.path.join(MAKER, f'{name}_{n}_{e}_eyes.png'))
            entry[f'mouth{n}'] = [m[0]*2, (m[1] + 10*k)*2]
            entry[f'mouthSize{n}'] = mouth_size(k)
        meta[name] = entry
    with open(os.path.join(MAKER, 'maker.json'), 'w') as f:
        json.dump({'frame': [W, H], 'scale': 2, 'phases': PHASES, 'bodies': meta}, f, indent=1)
    print('wrote', len(meta), 'maker bodies to', os.path.normpath(MAKER))

def main():
    os.makedirs(OUT, exist_ok=True)
    meta = []
    for f in os.listdir(OUT):
        if f.endswith('.png'): os.remove(os.path.join(OUT, f))   # the old cast goes
    for bid, name, mask, L, R, m, k, er, colour, arms in bodies():
        mask_image(mask).save(os.path.join(OUT, f'{bid}_body.png'))
        for e in EXPRESSIONS + ['neutral', 'open']:
            feat = face(e, L, R, m, k, er=er / k)
            draw_face(feat).save(os.path.join(OUT, f'{bid}_{e}.png'))
            eyes_only(feat).save(os.path.join(OUT, f'{bid}_{e}_eyes.png'))
        meta.append({'id': bid, 'name': name, 'colour': colour, 'width': W*2, 'height': H*2,
                     # where its mouth opens (image pixels): drawings are posted in here,
                     # and how big it opens (the app draws the open mouth itself)
                     'mouth': [m[0]*2, (m[1] + 10*k)*2], 'mouthSize': mouth_size(k),
                     # its arms, in the frame: the app draws them
                     'arms': arms})
    with open(os.path.join(OUT, 'beasties.json'), 'w') as f:
        json.dump({'expressions': EXPRESSIONS, 'beasties': meta}, f, indent=1)
    print('wrote', len(meta), 'beasties to', os.path.normpath(OUT))
    maker()

if __name__ == '__main__':
    main()
