"""Inner Beasties' title for the menu: chunky letters (Lilita One, OFL, by
Juan Montoreano) given the beasties' fur, claws on their feet and a paw
print for the i's dot, each letter in one of the cast's colours, rounded and
lit from the top left as they are (gen_beasties.py shade).

    python3 tool/beasties/gen_kids_title.py LilitaOne-Regular.ttf
"""
import json, math, os, random, sys
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageFilter
OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'assets', 'kids', 'title')
S = 2                       # supersampling
PX = 230 * S                # letter size
COLOURS = ['#5B4B8A', '#3E7F86', '#A0525E', '#4F6FA8', '#8A6A45', '#3F8C7A', '#7A4E9E']
# claws: how many feet each letter stands on (as shares of its width)
FEET = {'I': [0.5], 'n': [0.2, 0.8], 'r': [0.24], 't': [0.55], 'ı': [0.5]}
rnd = random.Random(4)

def puff(m, colour):
    """The letter [m] in [colour], puffed up and lit from the top left."""
    small = m.resize((m.width//2, m.height//2), Image.BOX)
    h = sum(w * np.array(small.filter(ImageFilter.GaussianBlur(sg*S/2))).astype(np.float32)/255 for w, sg in ((0.3, 5), (0.4, 11), (0.3, 20)))
    gy, gx = np.gradient(h); gx *= 30*S; gy *= 30*S
    lam = (0.42*gx + 0.62*gy + 0.66) / np.sqrt(gx*gx + gy*gy + 1)
    g = np.clip(0.44 + 0.62*lam, 0.44, 1.0)
    # a soft shine where it faces the light
    shine = np.clip((lam - 0.9)/0.1, 0, 1)**2 * 0.28
    g, shine = (np.array(Image.fromarray(v.astype(np.float32)).resize(m.size, Image.BICUBIC))[..., None] for v in (g, shine))
    c = np.array([int(colour[i:i+2], 16) for i in (1, 3, 5)], np.float32) * 1.3
    rgb = np.clip(c*g, 0, 255); rgb = rgb*(1 - shine) + 255*shine
    img = Image.fromarray(rgb.astype(np.uint8)).convert('RGBA'); img.putalpha(m)
    return img

def letter(font, ch, colour, turn):
    pad = 70 * S
    l, t, r, b = font.getbbox(ch)
    w, h = int(font.getlength(ch)) + 2*pad, PX + 2*pad + 20*S
    m = Image.new('L', (w, h), 0)
    ImageDraw.Draw(m).text((pad, pad), ch, font=font, fill=255)
    a = np.array(m).astype(np.float32)
    soft = np.array(m.filter(ImageFilter.GaussianBlur(5*S))).astype(np.float32)
    gy, gx = np.gradient(soft)
    inside = a > 128
    edge = inside & ~(np.roll(inside, 1, 0) & np.roll(inside, -1, 0) & np.roll(inside, 1, 1) & np.roll(inside, -1, 1))
    pts = list(zip(*np.nonzero(edge))); rnd.shuffle(pts)
    d = ImageDraw.Draw(m); kept = []; gap = 8.5 * S
    grid = {}
    for y, x in pts:           # tufts, evenly spaced, leaning out and a little down
        c = (int(y//gap), int(x//gap))
        if any((y-q)**2 + (x-p)**2 < gap*gap for i in (-1, 0, 1) for j in (-1, 0, 1) for q, p in grid.get((c[0]+i, c[1]+j), [])): continue
        grid.setdefault(c, []).append((y, x))
        nx, ny = -gx[y, x], -gy[y, x]; n = math.hypot(nx, ny) or 1
        nx, ny = nx/n, ny/n + 0.35; n = math.hypot(nx, ny); nx, ny = nx/n, ny/n
        L = rnd.uniform(6, 11) * S; W = 5.5 * S
        # none into the holes and tight gaps: they'd fill up
        if any(inside[min(h-1, max(0, int(y + ny*q*S))), min(w-1, max(0, int(x + nx*q*S)))] for q in range(10, 44, 3)): continue
        d.polygon([(x - ny*W - nx*3*S, y + nx*W - ny*3*S), (x + ny*W - nx*3*S, y - nx*W - ny*3*S), (x + nx*L, y + ny*L)], fill=255)
    base = pad + b
    if ch == 'ı':              # the dot: a paw print
        cx, cy = pad + (l + r)/2, pad + t - 40*S
        def pad_(x, y, rx, ry): d.ellipse([x-rx, y-ry, x+rx, y+ry], fill=255)
        pad_(cx, cy + 5*S, 25*S, 19*S)
        for dx, dy in ((-30, -11), (-11.5, -28), (11.5, -28), (30, -11)): pad_(cx + dx*S, cy + dy*S, 9*S, 11.5*S)
    m = m.filter(ImageFilter.GaussianBlur(1.3*S)).point(lambda v: max(0, min(255, (v - 110)*8)))
    img = puff(m, colour)
    d = ImageDraw.Draw(img)
    for f in FEET.get(ch, []):   # three pale claws at the front of each foot
        x = pad + l + (r - l)*f
        for k in (-1, 0, 1):
            cx = x + k*14*S; y = base - 3*S
            d.polygon([(cx - 6*S, y - 9*S), (cx + 6*S, y - 9*S), (cx, y + 15*S)], fill='#FFF6E8')
            d.ellipse([cx - 6*S, y - 15*S, cx + 6*S, y - 3*S], fill='#FFF6E8')
    return img.rotate(turn, Image.BICUBIC, center=(w/2, pad + (t+b)/2)), pad

def main(path):
    font = ImageFont.truetype(path, PX)
    x = 100*S; i = 0; size = (2600*S, 520*S); done = []
    for ch in 'Inner Beastıes':
        if ch == ' ': x += 52*S; continue
        img, pad = letter(font, ch, COLOURS[i % len(COLOURS)], rnd.uniform(3, 5) * (1 if i % 2 else -1))
        one = Image.new('RGBA', size, (0, 0, 0, 0))
        one.alpha_composite(img, (int(x - pad), int(60*S + (9 if i % 2 else -5)*S)))
        # with its own soft shadow on the paper
        sh = Image.new('RGBA', size, (71, 58, 46, 0))
        sh.putalpha(ImageChops.offset(one.getchannel('A'), 3*S, 8*S).filter(ImageFilter.GaussianBlur(5*S)).point(lambda v: int(v*0.3)))
        sh.alpha_composite(one)
        done.append((sh, sh.getchannel('A').point(lambda v: 255 if v > 6 else 0).getbbox()))
        x += font.getlength(ch) + 9*S; i += 1
    # each letter its own picture (the app has them hop, one after another),
    # with where it goes in the whole title, 1200 wide
    l, t = min(b[0] for _, b in done), min(b[1] for _, b in done)
    r, b = max(b[2] for _, b in done), max(b[3] for _, b in done)
    k = 1200/(r - l)
    os.makedirs(OUT, exist_ok=True)
    places = []
    for i, (img, box) in enumerate(done):
        w, h = round((box[2] - box[0])*k), round((box[3] - box[1])*k)
        img.crop(box).resize((w, h), Image.LANCZOS).save(os.path.join(OUT, f'{i}.png'))
        places.append([round((box[0] - l)*k, 1), round((box[1] - t)*k, 1), w, h])
    with open(os.path.join(OUT, 'title.json'), 'w') as fh:
        json.dump({'width': 1200, 'height': round((b - t)*k), 'letters': places}, fh)
    print(OUT, len(places), 'letters')

main(sys.argv[1])
