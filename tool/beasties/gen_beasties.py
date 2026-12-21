"""Inner Beasties: the beasties' art for the app (faces in the app icon's
style, bodies shaded: user, Dec 2026).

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
from concurrent.futures import ProcessPoolExecutor
sys.path.insert(0, os.path.dirname(__file__))
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
import sil
import cast

S, W, H = sil.S, sil.W, sil.H
OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'assets', 'kids', 'beasties')
EXPRESSIONS = ['happy', 'excited', 'calm', 'sad', 'lonely', 'worried', 'cross', 'scared']
INK = (0, 0, 0, 0)          # lids, pupils, teeth: holes the body shows through
WHITE = (255, 255, 255, 255)

DARK = (38, 28, 62, 255)    # pupils, brows, closed lids, lines
GULLET, TONGUE = (74, 18, 44, 255), (240, 98, 118, 255)

def face(expr, L, R, m, k=1.0, er=13):
    """The face for expr, in the app icon's style (user): big white eyes with
    dark shining pupils, thick brows, mouths with depth (dark inside, fangs,
    a tongue). Eyes at L and R (None: one eye), mouth centred at m; e is the
    eye's radius, the measure for everything."""
    e = er * k; out = []
    eyes = [(L, -1 if R else 0)] + ([(R, 1)] if R else [])
    def eye(rx=1.0, ry=1.06, look=(0, 0), pupil=0.36, lid=0.0, tilt=0.0):
        for (x, y), side in eyes:
            # they look a little towards each other, as eyes do
            out.append(('eye', (x, y, e*rx, e*ry, (look[0] - side*0.1, look[1]), pupil, lid, tilt*side)))
    def brow(lift=0.0, slope=0.0, arch=0.3, w=0.15):
        """slope > 0: inner ends down (cross); < 0: inner ends up (sad)."""
        for (x, y), side in eyes:
            one = side == 0 and abs(slope) < 0.1           # one eye: a single arch, or two halves meeting
            for sd in ((-1, 1) if side == 0 and not one else (side or 1,)):
                a, b = (-0.72, 0.72) if side or one else (0.06, 0.95)
                out.append(('brow', (x, y - e*(1.32 + lift), e, sd, a, b, slope, arch, w)))
    M = lambda kind, *a: out.append((kind, (m[0], m[1], e) + a))
    if expr == 'neutral':   # no feeling chosen (yet): open eyes, a short flat line of a mouth
        eye(look=(0, 0.05)); M('line', [(-0.5, 0), (0.5, 0)])
    elif expr == 'happy':
        eye(look=(0, -0.12), pupil=0.42); brow(0.12, 0, 0.42); M('grin')
    elif expr == 'calm':    # peacefully closed, a soft smile (half-shut looked dead: user)
        out.extend(('closed', (x, y, e)) for (x, y), _ in eyes)
        brow(-0.2, -0.05, 0.3, 0.11); M('line', [(-0.85, -0.16), (-0.42, 0.18), (0.42, 0.18), (0.85, -0.16)])
    elif expr == 'sad':
        eye(look=(0, 0.42), pupil=0.4, lid=0.3, tilt=-0.24); brow(0.0, -0.36, 0.1)
        M('line', [(-0.86, 0.4), (-0.44, -0.08), (0.44, -0.08), (0.86, 0.4)])
        T = R or L
        out.append(('tear', (T[0] + e*0.62, T[1] + e*1.12, e)))
    elif expr == 'worried':
        eye(look=(-0.42, 0.05), pupil=0.3); brow(0.14, -0.34, 0.16)
        M('line', [(-1.05, 0.12), (-0.7, -0.17), (-0.35, 0.17), (0, -0.17), (0.35, 0.17), (0.7, -0.17), (1.05, 0.12)])
    elif expr == 'cross':
        eye(look=(0, 0.16), pupil=0.36, lid=0.3, tilt=0.3); brow(-0.32, 0.42, 0.04, 0.19); M('grit')
    elif expr == 'open':    # being fed (keeping a drawing safe): eyes up at it, mouth wide
        eye(look=(0, -0.5)); brow(0.2, 0, 0.45); M('gasp', 1.1)
    elif expr == 'excited':  # eyes alight, the widest open smile
        eye(1.04, 1.12, look=(0, -0.1), pupil=0.56); brow(0.36, 0, 0.5); M('yay')
        for (x, y), side in eyes: out.append(('spark', (x, y, e)))
    elif expr == 'lonely':   # looking off to one side for someone; a small closed mouth, no tear
        eye(look=(0.95, -0.12), pupil=0.4, lid=0.16, tilt=-0.12); brow(-0.02, -0.3, 0.08, 0.12)
        M('line', [(-0.3, 0.1), (0.02, -0.04), (0.36, 0.12)])
    elif expr == 'scared':
        # fear, not surprise (round brows and a dropped jaw are surprise): brows
        # up AND pinched together, the mouth stretched wide and down
        eye(1.04, 1.14, pupil=0.22); brow(0.3, -0.42, 0.1); M('fright')
    return out

def smooth(pts, n=16, closed=False):
    """A smooth curve through pts."""
    N = len(pts); out = []
    at = (lambda i: pts[i % N]) if closed else (lambda i: pts[max(0, min(N-1, i))])
    for i in range(N if closed else N-1):
        p0, p1, p2, p3 = (np.array(at(i+j), float) for j in (-1, 0, 1, 2))
        for t in np.linspace(0, 1, n, endpoint=False):
            out.append(tuple(0.5*(2*p1 + (p2-p0)*t + (2*p0-5*p1+4*p2-p3)*t*t + (3*p1-p0-3*p2+p3)*t**3)))
    return out if closed else out + [tuple(pts[-1])]

GASP = [(0, -0.98), (0.58, -0.9), (0.92, -0.42), (1.02, 0.24), (0.72, 0.8), (0, 0.98), (-0.72, 0.8), (-1.02, 0.24), (-0.92, -0.42), (-0.58, -0.9)]
FRIGHT = [(0, -0.5), (0.55, -0.42), (1.02, -0.06), (1.26, 0.42), (1.06, 0.62), (0.52, 0.5), (0, 0.46), (-0.52, 0.5), (-1.06, 0.62), (-1.26, 0.42), (-1.02, -0.06), (-0.55, -0.42)]
YAY = [(-1.2, -0.62), (-0.6, -0.5), (0, -0.46), (0.6, -0.5), (1.2, -0.62), (1.12, 0.2), (0.7, 0.86), (0, 1.08), (-0.7, 0.86), (-1.12, 0.2)]
GRIN = [(-1.16, -0.5), (-0.6, -0.36), (0, -0.31), (0.6, -0.36), (1.16, -0.5), (1.02, 0.12), (0.6, 0.62), (0, 0.8), (-0.6, 0.62), (-1.02, 0.12)]

def draw_face(feat, full=False):
    """The face layer (full: at the supersampled size, not resized). Lids
    are holes: the body, with its shading, shows through."""
    size = (W*S, H*S)
    img = Image.new('RGBA', size, (0, 0, 0, 0)); d = ImageDraw.Draw(img)
    def ell(d, x, y, rx, ry, c): d.ellipse([(x-rx)*S, (y-ry)*S, (x+rx)*S, (y+ry)*S], fill=c)
    def stroke(pts, w):         # round ended; w: a width, or one per share of the way
        n = len(pts) - 1
        for i in range(n):
            (x0, y0), (x1, y1) = pts[i], pts[i+1]
            for q in range(6):
                r = w((i + q/6)/n) if callable(w) else w
                ell(d, x0 + (x1-x0)*q/6, y0 + (y1-y0)*q/6, r, r, DARK)
        r = w(1) if callable(w) else w
        ell(d, *pts[-1], r, r, DARK)
    def cave(x, y, e, shape, s, inside):
        """A mouth with depth: dark, with [inside] drawn in it and cut to it."""
        pts = [((x + px*e*s)*S, (y + py*e*s)*S) for px, py in smooth(shape, closed=True)]
        mask = Image.new('L', size, 0); ImageDraw.Draw(mask).polygon(pts, fill=255)
        inner = Image.new('RGBA', size, GULLET); inside(ImageDraw.Draw(inner), e*s)
        img.paste(inner, (0, 0), mask)
    for kind, args in feat:
        if kind == 'eye':
            x, y, rx, ry, look, pupil, lid, tilt = args
            ell(d, x, y, rx, ry, WHITE)
            pr = rx*pupil; px, py = x + look[0]*rx*0.6, y + look[1]*ry*0.6
            ell(d, px, py, pr, pr*1.08, DARK)
            ell(d, px - pr*0.34, py - pr*0.4, pr*0.32, pr*0.34, WHITE)     # the shine
            if lid > 0:
                yl = y - ry + 2*ry*lid; b = rx*1.1
                d.polygon([((x-b)*S, (y-ry-2)*S), ((x+b)*S, (y-ry-2)*S), ((x+b)*S, (yl - tilt*b)*S), ((x-b)*S, (yl + tilt*b)*S)], fill=INK)
        elif kind == 'closed':
            x, y, e = args
            ell(d, x, y, e, e*0.98, (255, 255, 255, 44))                   # the lid, smooth and rounded
            stroke([(x + e*0.98*math.cos(a), y + e*0.1 + e*0.62*math.sin(a)) for a in np.linspace(0.08, math.pi - 0.08, 20)], lambda t: e*(0.07 + 0.07*math.sin(math.pi*t)))
        elif kind == 'brow':
            x, y, e, sd, a, b, slope, arch, w = args
            pts = []
            for t in np.linspace(a, b, 16):
                u = (t - a)/(b - a)
                pts.append((x + sd*e*t, y - e*arch*math.sin(math.pi*u) + e*slope*(0.5 - u)*2 * 0.8))
            stroke(pts, lambda t: e*w*(0.72 + 0.28*math.sin(math.pi*t)))
        elif kind == 'line':
            x, y, e, pts = args
            stroke([(x + px*e, y + py*e) for px, py in smooth(pts)], e*0.115)
        elif kind == 'gasp':
            x, y, e, s = args
            def inside(q, u, y=y + e*0.12):
                ell(q, x, y + u*0.98, u*0.78, u*0.58, TONGUE)
                q.line([(x*S, (y + u*0.6)*S), (x*S, (y + u*0.9)*S)], fill=(206, 68, 94, 255), width=round(u*0.06*S))
                for sx in (-0.46, 0.46):
                    fx = x + sx*u
                    q.polygon([((fx - u*0.26)*S, (y - u*1.05)*S), ((fx + u*0.26)*S, (y - u*1.05)*S), ((fx + u*0.03)*S, (y - u*0.22)*S), ((fx - u*0.03)*S, (y - u*0.22)*S)], fill=WHITE)
            cave(x, y + e*0.12, e, GASP, s, inside)
        elif kind == 'fright':
            x, y, e = args
            def inside(q, u, y=y + e*0.12):
                ell(q, x, y + u*0.66, u*0.62, u*0.34, TONGUE)
                for sx in (-0.5, 0.5):
                    fx = x + sx*u
                    q.polygon([((fx - u*0.2)*S, (y - u*0.6)*S), ((fx + u*0.2)*S, (y - u*0.6)*S), ((fx + u*0.03)*S, (y + u*0.1)*S), ((fx - u*0.03)*S, (y + u*0.1)*S)], fill=WHITE)
            cave(x, y + e*0.12, e, FRIGHT, 1.0, inside)
        elif kind == 'spark':
            x, y, e = args
            for sx, sy, r in ((-0.2, -0.32, 0.26), (0.2, 0.14, 0.14)):
                cx, cy = x + sx*e, y + sy*e
                pts = []
                for i in range(8):
                    a = math.pi/4*i; q = r*e*(1 if i % 2 == 0 else 0.34)
                    pts.append(((cx + q*math.sin(a))*S, (cy - q*math.cos(a))*S))
                d.polygon(pts, fill=WHITE)
        elif kind == 'yay':
            x, y, e = args
            def inside(q, u, y=y + e*0.1):
                ell(q, x, y + u*1.0, u*0.72, u*0.6, TONGUE)
                for sx in (-0.56, 0.56):
                    fx = x + sx*u
                    q.polygon([((fx - u*0.23)*S, (y - u*0.75)*S), ((fx + u*0.23)*S, (y - u*0.75)*S), ((fx + u*0.03)*S, (y + u*0.1)*S), ((fx - u*0.03)*S, (y + u*0.1)*S)], fill=WHITE)
            cave(x, y + e*0.1, e, YAY, 1.12, inside)
        elif kind == 'grin':
            x, y, e = args
            def inside(q, u, y=y + e*0.08):
                ell(q, x, y + u*0.92, u*0.72, u*0.54, TONGUE)
                q.line([(x*S, (y + u*0.56)*S), (x*S, (y + u*0.8)*S)], fill=(206, 68, 94, 255), width=round(u*0.06*S))
                for sx in (-0.56, 0.56):
                    fx = x + sx*u
                    q.polygon([((fx - u*0.23)*S, (y - u*0.6)*S), ((fx + u*0.23)*S, (y - u*0.6)*S), ((fx + u*0.03)*S, (y + u*0.2)*S), ((fx - u*0.03)*S, (y + u*0.2)*S)], fill=WHITE)
            cave(x, y + e*0.08, e, GRIN, 1.15, inside)
        elif kind == 'grit':     # teeth clenched, top and bottom, a gap between
            x, y, e = args
            box = [(-1.02, -0.36), (0, -0.46), (1.02, -0.36), (1.1, 0.04), (1.02, 0.4), (0, 0.5), (-1.02, 0.4), (-1.1, 0.04)]
            def inside(q, u):
                for i in range(6):
                    tx = x + u*(-1.08 + i*0.36)
                    for y0, y1 in ((-0.6, -0.03), (0.06, 0.62)):
                        q.rounded_rectangle([(tx + u*0.025)*S, (y + u*y0)*S, (tx + u*0.335)*S, (y + u*y1)*S], radius=u*0.09*S, fill=WHITE)
            cave(x, y, e, box, 1.0, inside)
        elif kind == 'tear':
            x, y, e = args; r = e*0.2; blue = (140, 212, 255, 255)
            d.polygon([(x*S, (y - r*2.1)*S), ((x + r*0.92)*S, (y - r*0.3)*S), ((x - r*0.92)*S, (y - r*0.3)*S)], fill=blue)
            ell(d, x, y, r, r, blue); ell(d, x - r*0.32, y + r*0.1, r*0.24, r*0.34, (255, 255, 255, 230))
    return img if full else img.resize((W*2, H*2), Image.LANCZOS)

def eyes_only(feat):
    """The face without its mouth: the eyes keep the feeling while the app
    animates the mouth open (feeding)."""
    return draw_face([f for f in feat if f[0] in ('eye', 'closed', 'brow', 'tear')])

def mouth_size(e):
    """How wide and how tall the mouth opens (app image pixels)."""
    return [round(2.1*e*2), round(2.0*e*2)]

def shade(alpha):
    """Depth: the silhouette puffed up and lit from the top left, as grey
    levels its colour is multiplied by. (The app does the same for the
    child's own beasties: BeastieParts.shade.)"""
    a = Image.fromarray(alpha).resize((W//2, H//2), Image.BOX)
    h = sum(w * np.array(a.filter(ImageFilter.GaussianBlur(sg/2))).astype(np.float32)/255 for w, sg in ((0.2, 5), (0.35, 14), (0.45, 34)))
    gy, gx = np.gradient(h); gx *= 46; gy *= 46          # (per 2 frame units)
    lam = (0.42*gx + 0.62*gy + 0.66) / np.sqrt(gx*gx + gy*gy + 1)
    v = np.linspace(0, 1, h.shape[0])[:, None]
    g = np.clip(0.42 + 0.62*lam, 0.42, 1) * (1.04 - 0.16*v)
    return np.array(Image.fromarray((np.clip(g, 0, 1)*255).astype(np.uint8)).resize((alpha.shape[1], alpha.shape[0]), Image.BICUBIC))

def body_mask(b):
    m = b.mask.filter(ImageFilter.GaussianBlur(3*S))
    a = np.clip((np.array(m).astype(np.float32) - 100) * 24, 0, 255).astype(np.uint8)
    img = Image.new('RGBA', (W*S, H*S), (255, 255, 255, 0))
    img.putalpha(Image.fromarray(a))
    return img.resize((W*2, H*2), Image.LANCZOS)

EYES = {'yeti': 1.45, 'bat': 1.25, 'dragon': 1.25, 'bunny': 1.3}

def bodies():
    """(id, name, mask, eyes L, R (None: one eye), mouth centre, scale, eye radius, colour).
    The cast from cast.py (Dec 2026 redesign); the eyes it marks place the faces."""
    out = []
    for bid, design, colour in cast.CAST:
        b = design()
        eyes = b.eyes
        L = eyes[0][:2]; R = eyes[1][:2] if len(eyes) > 1 else None
        # big eyes, side by side, as on the app icon (user)
        if R is None:
            er = eyes[0][2]; L = (L[0], L[1] - er*0.2)
        else:
            mid = (L[0] + R[0])/2; er = (R[0] - L[0])/2 * EYES.get(bid, 1.18)
            L, R = (mid - er*1.02, L[1]), (mid + er*1.02, R[1])
        k = 1.0
        m = (sum(e[0] for e in eyes) / len(eyes), L[1] + er*(2.25 if R is None else 2.0))
        out.append((bid, bid.capitalize(), b.mask(), L, R, m, k, er, colour, b.arms, b.bobbles))
    return out

def mask_image(m):
    a = np.array(m.resize((W*2, H*2), Image.LANCZOS)); g = shade(a)
    return Image.fromarray(np.dstack([g, g, g, a]))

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
        # (a clear gap between the one eye and the widest mouth: user)
        return [(cx, cy - ry*0.32, min(rx*0.3, ry*0.34))]
    er = rx*0.28
    return [(cx - er*1.02, cy - ry*0.3, er), (cx + er*1.02, cy - ry*0.3, er)]

def save_face(job):
    """One face, and it without its mouth."""
    path, e, L, R, m, k, er = job
    feat = face(e, L, R, m, k, er=er / k)
    draw_face(feat).save(f'{path}_{e}.png')
    eyes_only(feat).save(f'{path}_{e}_eyes.png')

def save_faces(jobs):
    # (several at a time: there are a few hundred)
    with ProcessPoolExecutor(max_workers=max(1, (os.cpu_count() or 2) // 2)) as pool:
        list(pool.map(save_face, jobs, chunksize=4))

def maker():
    jobs = []
    os.makedirs(MAKER, exist_ok=True)
    for f in os.listdir(MAKER):
        if f.endswith('.png'): os.remove(os.path.join(MAKER, f))
    meta = {}
    for name, sh in BODIES.items():
        entry = dict(sh)
        for n in (1, 2):
            eyes = body_eyes(sh, n)
            L = eyes[0][:2]; R = eyes[1][:2] if n == 2 else None
            er = eyes[0][2]; k = 1.0
            m = (sum(e[0] for e in eyes) / n, eyes[0][1] + er*(2.25 if n == 1 else 2.0))
            jobs += [(os.path.join(MAKER, f'{name}_{n}'), e, L, R, m, k, er) for e in EXPRESSIONS + ['neutral', 'open']]
            entry[f'mouth{n}'] = [m[0]*2, (m[1] + 0.12*er)*2]
            entry[f'mouthSize{n}'] = mouth_size(er)
        meta[name] = entry
    save_faces(jobs)
    with open(os.path.join(MAKER, 'maker.json'), 'w') as f:
        json.dump({'frame': [W, H], 'scale': 2, 'phases': PHASES, 'bodies': meta}, f, indent=1)
    print('wrote', len(meta), 'maker bodies to', os.path.normpath(MAKER))

def main():
    os.makedirs(OUT, exist_ok=True)
    meta, jobs = [], []
    for f in os.listdir(OUT):
        if f.endswith('.png'): os.remove(os.path.join(OUT, f))   # the old cast goes
    for bid, name, mask, L, R, m, k, er, colour, arms, bobbles in bodies():
        mask_image(mask).save(os.path.join(OUT, f'{bid}_body.png'))
        jobs += [(os.path.join(OUT, bid), e, L, R, m, k, er) for e in EXPRESSIONS + ['neutral', 'open']]
        meta.append({'id': bid, 'name': name, 'colour': colour, 'width': W*2, 'height': H*2,
                     # where its mouth opens (image pixels): drawings are posted in here,
                     # and how big it opens (the app draws the open mouth itself)
                     'mouth': [m[0]*2, (m[1] + 0.12*er)*2], 'mouthSize': mouth_size(er),
                     # its arms, in the frame: the app draws them
                     'arms': arms, **({'bobbles': bobbles} if bobbles else {})})
    save_faces(jobs)
    with open(os.path.join(OUT, 'beasties.json'), 'w') as f:
        json.dump({'expressions': EXPRESSIONS, 'beasties': meta}, f, indent=1)
    print('wrote', len(meta), 'beasties to', os.path.normpath(OUT))
    maker()

if __name__ == '__main__':
    main()
