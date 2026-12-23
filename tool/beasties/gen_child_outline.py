#!/usr/bin/env python3
"""The child's body for Inner Beasties' body exercises (Glow scan, Squeeze
and flop, Tree feet, Balloon belly, and the "where do you feel it?" steps).

User, 23 Dec 2026: ONE UNIVERSAL FIGURE, simplified, child-proportioned
and gender-neutral: standing front view, arms a little away from the body,
legs slightly apart with a small gap, slim, head about a sixth of the height,
bare feet with toes. A smooth round head with no hair, no clothes, no chest or groin
lines, no skin tone: one smooth outer contour, drawn by the app paper-white
with the soft line of the "Who's in my head?" head. Two stock silhouettes the
user gave were used for the pose and proportions only (the second is the
main one; arms a little further out, as in the first); nothing is traced
or sampled from them: every point is ours, below.

How it's made: named CONTROL POINTS down the right side of the body (crown
to crotch), mirrored for the left, joined by a smooth centripetal
Catmull-Rom curve and sampled to a fixed number of points. Each POSE
(shoulders up, fists, tummy tight, toes curled, tummy out, arms up like
branches) moves the same control points, so every pose has the same points
in the same order: the app blends poses point by point (relaxed + sum of
weight x (pose - relaxed)), and the parts, cut between named points, morph
with them.

Parts (polygons of outline point indices; where two indices in a row aren't
neighbours the edge is a straight cut): head, face (an oval in the head),
shoulders (neck and shoulders), chest, tummy (down to the waist only: the
pelvis is never lit on its own), arms, hands, legs, feet; body = all of it.

Writes lib/kids/child_body_data.dart (generated: edit this tool, not it);
--check DIR also writes child_outline_check.png there to look at.

    venv/bin/python tool/beasties/gen_child_outline.py [--check DIR]
(venv with numpy, pillow)
"""
import argparse
import math
import os

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT = os.path.join(ROOT, 'lib', 'kids', 'child_body_data.dart')

W, H = 600, 1000
CX = W / 2
SAMPLES = 7  # outline points per span between control points

# The head: an oval, about a sixth of the body's height (no hair: smooth).
HEAD_C = (0, 109)
HEAD_RX, HEAD_RY = 64, 80


def head_points():
    """The right half of the head, crown to where the neck leaves it."""
    out = []
    for i, a in enumerate([90, 66, 42, 18, -6, -28, -48]):
        r = math.radians(a)
        out.append((f'head{i}', HEAD_C[0] + HEAD_RX * math.cos(r), HEAD_C[1] - HEAD_RY * math.sin(r)))
    return out


# The right side, crown to crotch: (name, x from the middle, y). Down the
# outer arm, round the hand, up the inner arm, down the side, down the outer
# leg, round the foot, up the inner leg.
RIGHT = head_points() + [
    ('jaw', 38, 179),
    ('neckTop', 29, 195),        # head / neck cut
    ('neckLow', 31, 228),
    ('trap', 64, 241),
    ('shoulderTop', 96, 250),
    ('shoulder', 116, 274),
    ('capLow', 124, 310),        # shoulder / arm cut, outside
    ('armOut', 136, 370),
    ('elbowOut', 150, 420),
    ('foreOut', 160, 470),
    ('wristOut', 170, 516),      # arm / hand cut
    # the hand: an open mitten, fingers together, the thumb on the inside
    ('handOut', 180, 548),
    ('fingerOut', 182, 584),
    ('fingerTip', 170, 610),
    ('fingerIn', 154, 606),
    ('knuckleIn', 148, 576),     # the notch between fingers and thumb
    ('thumbTip', 129, 592),
    ('thumbOut', 122, 570),
    ('thumbBase', 131, 544),
    ('wristIn', 140, 516),
    ('foreIn', 130, 470),
    ('elbowIn', 116, 420),
    ('armIn', 100, 366),
    ('armpit', 84, 322),         # arm / shoulder / chest cut, inside
    ('ribs', 86, 352),
    ('chestLow', 83, 386),       # chest / tummy cut
    ('belly', 81, 426),
    ('waist', 83, 472),          # tummy / pelvis cut (the tummy ends here)
    ('hip', 87, 516),
    ('thigh', 92, 566),          # pelvis / leg cut, outside (crotch height)
    ('thighOut', 92, 640),
    ('knee', 84, 730),
    ('calf', 86, 800),
    ('ankleOut', 72, 884),       # leg / foot cut
    # a bare foot from the front: the toes along its lower edge
    ('footOut', 90, 920),
    ('toe5', 98, 948),
    ('dip4', 91, 954),
    ('toe4', 87, 961),
    ('dip3', 80, 961),
    ('toe3', 76, 967),
    ('dip2', 68, 966),
    ('toe2', 63, 970),
    ('dip1', 56, 968),
    ('toe1', 46, 972),           # the big toe
    ('footIn', 36, 958),
    ('ankleIn', 36, 890),
    ('kneeIn', 26, 732),
    ('thighIn', 14, 620),
    ('crotch', 0, 578),
]
NAMES = [n for n, _, _ in RIGHT]
assert len(NAMES) == len(set(NAMES))
# the whole arm with its hand: down the outside, round the hand, up the inside
ARM = NAMES[NAMES.index('capLow'):NAMES.index('armpit')]
HAND = NAMES[NAMES.index('handOut'):NAMES.index('wristIn')]


def base():
    return {n: np.array([x, y], float) for n, x, y in RIGHT}


def move(p, names, dy, dx=0.0):
    for n in names:
        p[n] = p[n] + np.array([dx, dy])


def shoulders_up():
    """Shoulders right up towards the ears; the arms ride up with them."""
    p = base()
    move(p, ['neckLow'], -12, -2)
    move(p, ['trap'], -30, -4)
    move(p, ['shoulderTop'], -40, -4)
    move(p, ['shoulder'], -38, -2)
    move(p, ARM, -34)  # (the whole arm and hand, outside and in)
    move(p, ['armpit'], -26)
    move(p, ['ribs'], -8)
    return p


def fists():
    """Hands squeezed into fists: the fingers curl into a ball, the thumb
    folds over them."""
    p = base()
    fist = {
        'handOut': (178, 540), 'fingerOut': (181, 566), 'fingerTip': (171, 586),
        'fingerIn': (156, 590), 'knuckleIn': (150, 580), 'thumbTip': (144, 578),
        'thumbOut': (137, 562), 'thumbBase': (138, 542),
    }
    for n, xy in fist.items():
        p[n] = np.array(xy, float)
    return p


def tummy_tight():
    """Tummy pulled in tight, like a drum."""
    p = base()
    move(p, ['chestLow'], 0, -4)
    move(p, ['belly'], 0, -9)
    move(p, ['waist'], 0, -6)
    return p


def tummy_out():
    """A balloon tummy (breathing in): the middle swells out at the sides."""
    p = base()
    move(p, ['ribs'], 0, 4)
    move(p, ['chestLow'], 0, 12)
    move(p, ['belly'], 0, 22)
    move(p, ['waist'], 0, 18)
    move(p, ['hip'], 0, 5)
    return p


def toes_curled():
    """Toes squished down into the mud: the front of the foot pulls back."""
    p = base()
    # the toes tuck under: the toe edge rises and pulls in, the bumps flatten
    for n, (x, y) in {'toe5': (94, 944), 'dip4': (89, 950), 'toe4': (85, 954), 'dip3': (79, 955),
                      'toe3': (74, 959), 'dip2': (67, 959), 'toe2': (62, 962), 'dip1': (55, 961),
                      'toe1': (46, 964), 'footOut': (88, 918)}.items():
        p[n] = np.array((x, y), float)
    return p


def branches():
    """Standing tall like a tree: arms lifting out from the sides like
    branches (out, not overhead: the frame stays the same)."""
    p = base()
    pivot = np.array([104, 290])
    a = math.radians(-20)
    rot = np.array([[math.cos(a), -math.sin(a)], [math.sin(a), math.cos(a)]])
    for n in ARM:
        p[n] = pivot + rot @ (p[n] - pivot)
    move(p, ['armpit'], -10, 6)
    # a little taller, stretching up from the feet
    for n in NAMES:
        p[n] = p[n] + np.array([0, -(1000 - p[n][1]) * 0.02])
    return p


POSES = {
    'relaxed': base,
    'shouldersUp': shoulders_up,
    'fists': fists,
    'tummyTight': tummy_tight,
    'toesCurled': toes_curled,
    'tummyOut': tummy_out,
    'branches': branches,
}


def catmull(points, n=SAMPLES, alpha=0.5):
    """A closed centripetal Catmull-Rom through [points], [n] samples a span."""
    m = len(points)
    out = []
    for i in range(m):
        p0, p1, p2, p3 = (points[(i + k) % m] for k in (-1, 0, 1, 2))

        def tj(ti, a, b):
            return ti + max(1e-6, float(np.linalg.norm(b - a))) ** alpha
        t0 = 0.0
        t1 = tj(t0, p0, p1)
        t2 = tj(t1, p1, p2)
        t3 = tj(t2, p2, p3)
        for s in range(n):
            t = t1 + (t2 - t1) * s / n
            a1 = (t1 - t) / (t1 - t0) * p0 + (t - t0) / (t1 - t0) * p1
            a2 = (t2 - t) / (t2 - t1) * p1 + (t - t1) / (t2 - t1) * p2
            a3 = (t3 - t) / (t3 - t2) * p2 + (t - t2) / (t3 - t2) * p3
            b1 = (t2 - t) / (t2 - t0) * a1 + (t - t0) / (t2 - t0) * a2
            b2 = (t3 - t) / (t3 - t1) * a2 + (t - t1) / (t3 - t1) * a3
            out.append((t2 - t) / (t2 - t1) * b1 + (t - t1) / (t2 - t1) * b2)
    return out


def control_ring(p):
    """All the control points: down the right side, then up the left
    (mirrored), the crown and the crotch once each."""
    right = [np.array([CX + p[n][0], p[n][1]]) for n in NAMES]
    left = [np.array([CX - p[n][0], p[n][1]]) for n in reversed(NAMES[1:-1])]
    return right + left


M = len(NAMES) - 1      # the crotch's control index
N = 2 * M * SAMPLES     # outline points


def at(name):
    """The outline index of a right-side control point."""
    return NAMES.index(name) * SAMPLES


def mirror(i):
    return (N - i) % N


def span(a, b):
    out = [a]
    while out[-1] != b:
        out.append((out[-1] + 1) % N)
    return out


def centre_part(a, b, extra=()):
    """Across the middle: down the right side from [a] to [b] (then any
    [extra] cut points), and the same up the left."""
    right = span(at(a), at(b)) + [at(e) for e in extra]
    ring = right + [mirror(i) for i in reversed(right)]
    return [i for k, i in enumerate(ring) if k == 0 or i != ring[k - 1]]


def side_parts(ring):
    return [ring, [mirror(i) for i in reversed(ring)]]


def parts():
    return {
        'head': [centre_part('head0', 'neckTop')[:-1]],
        'shoulders': [centre_part('neckTop', 'capLow', extra=['armpit'])],
        'chest': [centre_part('armpit', 'chestLow')],
        'tummy': [centre_part('chestLow', 'waist')],
        'arms': side_parts(span(at('capLow'), at('wristOut')) + span(at('wristIn'), at('armpit'))),
        'hands': side_parts(span(at('wristOut'), at('wristIn'))),
        'legs': side_parts(span(at('thigh'), at('ankleOut')) + span(at('ankleIn'), at('crotch'))),
        'feet': side_parts(span(at('ankleOut'), at('ankleIn'))),
    }


def outline(pose):
    pts = catmull(control_ring(POSES[pose]()))
    assert len(pts) == N, (len(pts), N)
    return pts


# The face, drawn only when it scrunches: eyes and mouth in the head.
FACE = dict(centre=(CX, HEAD_C[1] + 12), rx=HEAD_RX * 0.74, ry=HEAD_RY * 0.62,
            eyes=[(CX - 24, HEAD_C[1] + 4), (CX + 24, HEAD_C[1] + 4)], mouth=(CX, HEAD_C[1] + 40), eyeW=17, mouthW=20)


def write_dart(path):
    L = [
        '// GENERATED by tool/beasties/gen_child_outline.py: edit that, not this.',
        '// The child body: each pose\'s outline (the same points in the same order),',
        '// the parts as outline indices, and the face.',
        '',
        'const childBodySize = (width: %d.0, height: %d.0);' % (W, H),
        'const childBodyPoints = %d;' % N,
        '',
        '/// Each pose\'s outline: x0, y0, x1, y1, ...',
        'const childBodyPoses = <String, List<double>>{',
    ]
    for name in POSES:
        L.append(f"  '{name}': [" + ','.join(f'{v:.1f}' for p in outline(name) for v in p) + '],')
    L += ['};', '', '/// Each part: its polygons, as indices into the outline.',
          'const childBodyParts = <String, List<List<int>>>{']
    for name, polys in parts().items():
        L.append(f"  '{name}': [" + ', '.join('[' + ','.join(map(str, p)) + ']' for p in polys) + '],')
    L += ['};', '', '/// Named points (right side) as outline indices; the left side\'s is',
          '/// (childBodyPoints - i) % childBodyPoints.',
          'const childBodyAnchors = <String, int>{']
    L.append('  ' + ', '.join(f"'{k}': {at(k)}" for k in NAMES) + ',')
    f = FACE
    L += ['};', '', '/// The face (only drawn when it scrunches), in body pixels.',
          f'const childBodyFace = (centre: ({f["centre"][0]:.1f}, {f["centre"][1]:.1f}), rx: {f["rx"]:.1f}, ry: {f["ry"]:.1f}, '
          f'eyes: [({f["eyes"][0][0]:.1f}, {f["eyes"][0][1]:.1f}), ({f["eyes"][1][0]:.1f}, {f["eyes"][1][1]:.1f})], '
          f'mouth: ({f["mouth"][0]:.1f}, {f["mouth"][1]:.1f}), eyeWidth: {f["eyeW"]:.1f}, mouthWidth: {f["mouthW"]:.1f});']
    with open(path, 'w') as fh:
        fh.write('\n'.join(L) + '\n')


def check(folder):
    """Side by side: relaxed, shoulders up, fists, feet lit, and the rest."""
    from PIL import Image, ImageChops, ImageDraw, ImageFilter
    S = 3
    tiles = [('relaxed', 'relaxed', None), ('shoulders up', 'shouldersUp', 'shoulders'),
             ('fists', 'fists', 'hands'), ('feet lit', 'relaxed', 'feet'),
             ('toes curled', 'toesCurled', 'feet'), ('tummy tight', 'tummyTight', 'tummy'),
             ('tummy out', 'tummyOut', 'tummy'), ('arms up (tree)', 'branches', 'arms'),
             ('chest', 'relaxed', 'chest'), ('head', 'relaxed', 'head'), ('legs', 'relaxed', 'legs'),
             ('face scrunch', 'relaxed', 'face')]
    tw, th = 300, 520
    cols = 6
    sheet = Image.new('RGB', (tw * cols, th * math.ceil(len(tiles) / cols)), (226, 236, 248))
    pr = parts()
    for k, (label, pose, part) in enumerate(tiles):
        pts = outline(pose)
        sc = tw / W * S
        tile = Image.new('RGB', (tw * S, th * S), (226, 236, 248))
        poly = [(x * sc, y * sc) for x, y in pts]
        ImageDraw.Draw(tile).polygon(poly, fill=(255, 255, 255))
        if part:
            mask = Image.new('L', tile.size, 0)
            md = ImageDraw.Draw(mask)
            if part == 'face':
                c = FACE['centre']
                md.ellipse([(c[0] - FACE['rx']) * sc, (c[1] - FACE['ry']) * sc,
                            (c[0] + FACE['rx']) * sc, (c[1] + FACE['ry']) * sc], fill=255)
            else:
                for ring in pr[part]:
                    md.polygon([(pts[i][0] * sc, pts[i][1] * sc) for i in ring], fill=255)
            mask = mask.filter(ImageFilter.GaussianBlur(5 * S))
            body = Image.new('L', tile.size, 0)
            ImageDraw.Draw(body).polygon(poly, fill=255)
            mask = ImageChops.multiply(mask, body).point(lambda v: int(v * 0.8))
            tile.paste(Image.new('RGB', tile.size, (240, 168, 64)), (0, 0), mask)
        d = ImageDraw.Draw(tile)
        d.line(poly + [poly[0]], fill=(120, 106, 160), width=2 * S, joint='curve')
        if part == 'face':
            ink = (90, 76, 120)
            for ex, ey in FACE['eyes']:
                w = FACE['eyeW']
                sgn = -1 if ex < CX else 1
                d.line([((ex - sgn * w / 2) * sc, (ey - 7) * sc), ((ex + sgn * w / 2) * sc, ey * sc),
                        ((ex - sgn * w / 2) * sc, (ey + 7) * sc)], fill=ink, width=2 * S, joint='curve')
            mx, my = FACE['mouth']
            d.line([((mx - FACE['mouthW'] / 2) * sc, my * sc), ((mx + FACE['mouthW'] / 2) * sc, my * sc)],
                   fill=ink, width=2 * S)
        tile = tile.resize((tw, th), Image.LANCZOS)
        ImageDraw.Draw(tile).text((8, th - 18), label, fill=(40, 30, 60))
        sheet.paste(tile, ((k % cols) * tw, (k // cols) * th))
    os.makedirs(folder, exist_ok=True)
    path = os.path.join(folder, 'child_outline_check.png')
    sheet.save(path)
    print('check ->', path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--check', help='write child_outline_check.png into this folder')
    ap.add_argument('--no-dart', action='store_true', help='only the check picture')
    a = ap.parse_args()
    ys = [y for _, y in outline('relaxed')]
    tall = max(ys) - min(ys)
    print(f'{N} outline points; body {min(ys):.0f}..{max(ys):.0f}; head {2 * HEAD_RY / tall:.0%} of the height')
    if not a.no_dart:
        write_dart(OUT)
        print('->', os.path.relpath(OUT, ROOT))
    if a.check:
        check(a.check)


if __name__ == '__main__':
    main()
