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
    if expr == 'neutral':   # before any feeling is chosen: open eyes, no mouth
        eye(L, er, er*0.95, (0, 0.1)); eye(R, er, er*0.95, (0, 0.1))
    elif expr == 'happy':
        eye(L, er, er*0.92, (0.3, -0.3), lid=0.2, tilt=1); eye(R, er, er*0.92, (0.3, -0.3), lid=0.2, tilt=-1)
        mouth([(-34, -8), (34, -8)] + list(reversed(arc(0, -8, 34, 24, 0.0, math.pi)))[1:-1], teeth=[fang(-18, 4), fang(18, 4)])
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
        mouth(arc(0, 4, 13, 16, 0, 2*math.pi), teeth=[fang(-6, -10, False), fang(6, -11, False)])
    return out

def draw_face(feat):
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
    return img.resize((W*2, H*2), Image.LANCZOS)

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
        out.append((bid, bid.capitalize(), b.mask(), L, R, m, k, er, colour))
    return out

def mask_image(m):
    img = Image.new('RGBA', (W*S, H*S), (255, 255, 255, 0))
    img.putalpha(m)
    return img.resize((W*2, H*2), Image.LANCZOS)

# ---------------------------------------------------------------- the maker
# Body shapes children build their own beastie on. The app draws the body
# and its parts (top, arms, legs, tail) from these anchors and melts them
# together; the faces for each shape come from here.
MAKER = OUT.replace('beasties', 'maker')
SHAPES = {
    # blob (outline points), head ellipse or None, anchors (frame 400 x 520)
    'bean': dict(blob=[(150, 170), (205, 120), (265, 140), (290, 220), (285, 330), (240, 380), (170, 385), (125, 340), (118, 250)],
                 head=(230, 150, 50, 42, -0.3), top=(228, 112, 46), shoulders=[(138, 220), (282, 225)],
                 hips=[(178, 372), (236, 372)], tail=(272, 350), eyes=[(212, 142), (248, 138)], mouth=(232, 182), k=1.0),
    'pear': dict(blob=[(175, 150), (232, 150), (262, 230), (295, 340), (270, 400), (135, 400), (110, 340), (144, 230)],
                 head=None, top=(203, 152, 40), shoulders=[(146, 250), (262, 250)],
                 hips=[(172, 395), (234, 395)], tail=(282, 372), eyes=[(184, 200), (224, 200)], mouth=(204, 240), k=0.9),
    'ball': dict(blob=[(160, 190), (250, 190), (280, 270), (270, 350), (205, 375), (140, 350), (130, 270)],
                 head=(205, 150, 62, 50, 0), top=(205, 104, 56), shoulders=[(150, 225), (262, 225)],
                 hips=[(170, 352), (240, 352)], tail=(268, 330), eyes=[(184, 140), (228, 140)], mouth=(206, 186), k=0.95),
    'tall': dict(blob=[(200, 112), (252, 130), (274, 220), (277, 320), (256, 392), (205, 408), (154, 392), (133, 320), (136, 220), (150, 130)],
                 head=None, top=(201, 116, 46), shoulders=[(142, 240), (266, 240)],
                 hips=[(178, 398), (232, 398)], tail=(268, 372), eyes=[(182, 176), (222, 176)], mouth=(202, 222), k=0.95),
}

def maker():
    os.makedirs(MAKER, exist_ok=True)
    meta = {}
    for name, sh in SHAPES.items():
        L, R = sh['eyes']; m = sh['mouth']; k = sh['k']
        for e in EXPRESSIONS + ['neutral', 'open']:
            draw_face(face(e, L, R, m, k)).save(os.path.join(MAKER, f'{name}_{e}.png'))
        meta[name] = {key: sh[key] for key in ('blob', 'head', 'top', 'shoulders', 'hips', 'tail')}
        meta[name]['mouth'] = [m[0]*2, (m[1] + 10*k)*2]
    with open(os.path.join(MAKER, 'maker.json'), 'w') as f:
        json.dump({'frame': [W, H], 'scale': 2, 'shapes': meta}, f, indent=1)
    print('wrote', len(meta), 'maker shapes to', os.path.normpath(MAKER))

def main():
    os.makedirs(OUT, exist_ok=True)
    meta = []
    for f in os.listdir(OUT):
        if f.endswith('.png'): os.remove(os.path.join(OUT, f))   # the old cast goes
    for bid, name, mask, L, R, m, k, er, colour in bodies():
        mask_image(mask).save(os.path.join(OUT, f'{bid}_body.png'))
        for e in EXPRESSIONS + ['neutral', 'open']:
            draw_face(face(e, L, R, m, k, er=er / k)).save(os.path.join(OUT, f'{bid}_{e}.png'))
        meta.append({'id': bid, 'name': name, 'colour': colour, 'width': W*2, 'height': H*2,
                     # where its mouth opens (image pixels): drawings are posted in here
                     'mouth': [m[0]*2, (m[1] + 10*k)*2]})
    with open(os.path.join(OUT, 'beasties.json'), 'w') as f:
        json.dump({'expressions': EXPRESSIONS, 'beasties': meta}, f, indent=1)
    print('wrote', len(meta), 'beasties to', os.path.normpath(OUT))
    maker()

if __name__ == '__main__':
    main()
