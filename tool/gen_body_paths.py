"""Generate the body-scan figure paths (assets/body_paths/{man,woman}_*.csv).

The figure is built from smooth primitives (swept circles for limbs, a
half-width profile for the torso, scalloped feet), unioned with shapely and
rounded. Each body-scan region is the silhouette clipped by curved bands, so
every region lines up exactly with the outline.

Coordinate frame: 580 x 756, figure centred on x = 290, no ground line.
Multi-part paths (feet, inner detail lines) separate sub-paths with a line
containing just "break".

Run:  python tool/gen_body_paths.py [--preview out.png] [--write]
Needs: shapely, numpy, pillow (preview only).
"""
import argparse
import math
import os

import numpy as np
from shapely.geometry import LineString, Point, Polygon, MultiPolygon, box
from shapely.ops import unary_union

CX = 290.0
FRAME_W, FRAME_H = 580, 756

# Old point counts: animation duration is points / (speed / 10), so keep them.
POINT_COUNTS = {
    'body_outer': 780, 'body_inner': 180, 'feet': 128, 'base': 350,
    'sacral': 85, 'solarplexus': 70, 'heart': 445, 'throat': 95,
    'head': 75, 'crown': 30,
}


# ---------------------------------------------------------------- primitives
def catmull(points, samples=24):
    """Centripetal-ish Catmull-Rom through points (open)."""
    p = [np.array(points[0])] + [np.array(q, float) for q in points] + [np.array(points[-1])]
    out = []
    for i in range(1, len(p) - 2):
        p0, p1, p2, p3 = p[i - 1], p[i], p[i + 1], p[i + 2]
        for t in np.linspace(0, 1, samples, endpoint=False):
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(p[-2])
    return np.array(out)


def sweep(knots, steps=60):
    """Union of circles swept along a spline; knots = [(x, y, r), ...]."""
    k = np.array(knots, float)
    xy = catmull(k[:, :2], samples=steps)
    r = catmull(np.c_[np.arange(len(k)), k[:, 2]], samples=steps)[:, 1]
    return unary_union([Point(x, y).buffer(rr, 32) for (x, y), rr in zip(xy, r)])


def profile_body(prof):
    """Symmetric shape from half-width profile [(y, hw), ...] about x = 0."""
    pts = catmull([(hw, y) for y, hw in prof], samples=16)
    right = [(x, y) for x, y in pts]
    left = [(-x, y) for x, y in reversed(pts)]
    return Polygon(right + left).buffer(0)


def mirror(geom):
    from shapely.affinity import scale
    return scale(geom, xfact=-1, yfact=1, origin=(0, 0))


def both(geom):
    return unary_union([geom, mirror(geom)])


def closing(g, r):
    return g.buffer(r, 32).buffer(-r, 32)


def opening(g, r):
    return g.buffer(-r, 32).buffer(r, 32)


# ---------------------------------------------------------------- figures
def closed_spline(pts, samples=10):
    pts = list(pts)
    ext = [pts[-1]] + pts + pts[:2]
    c = catmull(ext, samples)
    return Polygon(c[samples:-samples]).buffer(0)


def place(local, origin, angle_deg=0.0, scale_=1.0):
    a = math.radians(angle_deg)
    ca, sa = math.cos(a), math.sin(a)
    ox, oy = origin
    return [(ox + scale_ * (u * ca - v * sa), oy + scale_ * (u * sa + v * ca)) for u, v in local]


# Right hand, local: u across (+ = away from body), v along the arm (+ = down).
HAND = [(-8.5, -6), (-8.5, 0), (-11, 9), (-13, 19), (-13.2, 28), (-11, 34), (-8, 35),
        (-6.8, 31), (-7.5, 40), (-6.8, 50), (-4, 57), (0.5, 60), (5, 58.5), (9, 52),
        (11.5, 40), (11.8, 26), (10.5, 13), (8.5, 0), (8.5, -6)]

# Right foot, local: u across (+ = outward), v down from the ankle line (y = 676).
# Right foot seen from the front, toes pointing at the viewer. Proportions
# follow a real foot: inner ankle bone higher than the outer one, a gentle
# flare from ankle to toes (forefoot ~1.3x the ankle width), short toes
# pressed together with small clefts only at the tips, big toe about a third
# of the width, and the row of tips curving back towards the little toe.
# Local: u across (+ = outward), v down from the ankle line.
# Feet traced from a front-view reference photo of standing feet (the
# viewer's left foot, i.e. the figure's right foot, big toe on the inside).
# Reference pixels -> foot-local units: ankle centre x=330, ankle line y=200,
# 120 px of ankle width = 24 units. Toes are long, separated and fan
# outward; the foot widens to ~2x the ankle at the toes.
def _ref(x, y):
    return ((330 - x) * 0.2, (y - 200) * 0.2)


# Foot body (no toes) from the reference: inner edge, across the toe bases,
# outer edge back up.
_FOOT_BODY_REF = [
    (392, 150), (393, 190), (399, 210), (396, 240),                  # inner ankle bone (high)
    (397, 290), (401, 335), (405, 370), (404, 396),                  # inner edge to ball of big toe
    (330, 396), (270, 388), (225, 382), (190, 372),                  # toe bases
    (180, 366), (192, 343), (216, 309), (243, 272), (259, 238), (265, 214), (262, 196),  # outer edge
    (266, 172), (270, 150),
]
# Toes from the reference as rounded strokes: (base x, base y, tip x, tip y,
# base radius, tip radius) in reference pixels; the stroke ends at the tip.
_TOES_REF = [
    (365, 380, 364, 419, 38, 36.5),    # big toe
    (296, 388, 292, 439, 16.5, 15.5),
    (256, 384, 250, 430, 15, 14),
    (221, 377, 213, 416, 13.5, 12.5),
    (192, 366, 177, 396, 11.5, 10.5),  # little toe
]


def _foot_polygon():
    body = Polygon([_ref(x, y) for x, y in _FOOT_BODY_REF]).buffer(0)
    toes = []
    for bx, by, tx, ty, br, tr in _TOES_REF:
        (bu, bv), (tu, tv) = _ref(bx, by), _ref(tx, ty)
        toes.append(sweep([(bu, bv, br * 0.2), (tu, tv, tr * 0.2)], 24))
    foot = unary_union([body] + toes)
    # round the joins where toes meet the foot, keep the clefts between toes
    foot = foot.buffer(0.5, 32).buffer(-0.5, 32)
    return foot


FOOT = None  # built as a polygon by _foot_polygon()


def fore(v):
    """FOOT is traced in perspective already."""
    return v


FOOT_SOLE = _foot_polygon().bounds[3]

# Toenails (shown only when zoomed in), from the reference:
# (centre x, centre y, width, height, tilt degrees) in reference pixels.
_NAILS_REF = [(362, 431, 42, 18, -4), (293, 440, 20, 10, 4), (251, 431, 17, 9, 10),
              (215, 417, 15, 8, 16), (172, 395, 10, 6, 32)]



# Right hand in the original pose (palm forward, thumb out, fingers slightly
# spread), built from the same tapered strokes as the limbs.
# Local: u across (+ = away from body), v down the forearm; (u, v, r).
HAND_STROKES = [
    [(0, -4, 10.8), (0.5, 10, 12.2), (0.8, 21, 11.8)],          # palm
    [(-8.4, 22, 3.1), (-9.6, 33, 2.8), (-10.6, 41, 2.4)],      # little
    [(-2.9, 24, 3.3), (-3.5, 37, 3.0), (-4.0, 48, 2.6)],       # ring
    [(2.9, 24, 3.3), (3.3, 38, 3.0), (3.7, 50, 2.6)],          # middle
    [(8.4, 22, 3.2), (9.6, 35, 2.9), (10.6, 45, 2.5)],         # index
    [(7.0, 3, 4.9), (13.0, 12, 4.0), (17.0, 20, 3.2), (19.0, 26, 2.7)],  # thumb
]


def smooth_polygon(poly, sigma):
    c = np.array(poly.exterior.coords)
    c = resample(c, int(poly.exterior.length))[:-1]  # ~1 unit spacing
    r = int(3 * sigma)
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2); k /= k.sum()
    pad = np.vstack([c[-r:], c, c[:r]])
    sm = np.c_[np.convolve(pad[:, 0], k, 'valid'), np.convolve(pad[:, 1], k, 'valid')]
    return Polygon(sm).buffer(0)


def build_hand(wrist, forearm_deg, scale_):
    strokes = []
    for st in HAND_STROKES:
        xy = place([(u, v) for u, v, _ in st], wrist, forearm_deg, scale_)
        strokes.append(sweep([(x, y, r * scale_) for (x, y), (_, _, r) in zip(xy, st)], 16))
    hand = closing(unary_union(strokes), 0.6)
    return smooth_polygon(hand, 0.6)


def build(sex):
    m = sex == 'man'
    parts = {}

    # Head: cranium + jaw, small ears.
    if m:
        head = sweep([(0, 86, 37), (0, 102, 35), (0, 117, 28), (0, 125, 18)], 24)
        ear = sweep([(35, 91, 5.5), (34, 104, 4.5)], 10)
    else:
        head = sweep([(0, 85, 35), (0, 101, 32), (0, 116, 23), (0, 125, 12)], 24)
        ear = sweep([(32.5, 92, 5), (31.5, 104, 4)], 10)
    head = unary_union([head, both(ear)])

    # Neck, shoulders, arms and torso as one explicit right-half contour
    # (x >= 0), so the shoulder line and armpit sit where they do on a person.
    if m:
        top = [(0, 122), (19, 126), (19, 148), (23, 159), (36, 166), (56, 171), (74, 175),
               (88, 181), (96, 191), (99, 205), (99.5, 222)]
        arm_out = [(100, 245), (102, 270), (104, 293), (107, 312), (111, 336), (115, 358),
                   (118, 377), (121, 393)]
        arm_in = [(104, 396), (100, 376), (96, 352), (91, 326), (88, 304), (86, 282),
                  (84, 260), (82, 243), (78, 233)]
        side = [(74, 236), (73, 250), (72, 268), (70, 290), (68, 310), (68, 330), (71, 355),
                (76, 378), (79, 398), (78, 416), (0, 416)]
        hand_s = 1.28
    else:
        top = [(0, 122), (14.5, 126), (14.5, 148), (17, 159), (28, 166), (46, 171), (62, 175),
               (73, 180), (80, 189), (83, 202), (83.5, 218)]
        arm_out = [(84, 240), (87, 264), (90.5, 288), (94, 305), (99, 330), (104, 354),
                   (109, 375), (113, 391)]
        arm_in = [(95, 394), (91, 374), (86, 348), (81, 322), (77, 302), (73.5, 282),
                  (70.5, 260), (68, 243), (64, 233)]
        side = [(60, 236), (60, 248), (61, 260), (59, 274), (56, 292), (56, 308), (59, 326),
                (66, 348), (74, 372), (78, 394), (79, 416), (0, 416)]
        hand_s = 1.16
    half = top + arm_out + arm_in + side
    right = closed_spline(half, 10)
    upper_body = unary_union([right, mirror(right)]).buffer(0)

    # Arm (for region masks): deltoid to wrist and back up the inside.
    arm = closed_spline([top[6]] + top[7:] + arm_out + arm_in, 10)

    # Hand at the wrist, following the forearm.
    wrist_out, wrist_in = np.array(arm_out[-1]), np.array(arm_in[0])
    wrist = (wrist_out + wrist_in) / 2
    elbow = (np.array(arm_out[3]) + np.array(arm_in[4])) / 2
    d = wrist - elbow
    ang = math.degrees(math.atan2(-d[0], d[1]))
    hand = build_hand(tuple(wrist + d / np.hypot(*d) * 2), ang, hand_s)

    # Legs.
    if m:
        leg = sweep([(44, 408, 42), (46, 450, 38), (45, 500, 31), (42, 545, 24), (41, 562, 23),
                     (42, 600, 26), (41, 640, 20), (39, 668, 14), (38, 684, 12.5)], 40)
        foot_x, foot_s = 38, 1.1
    else:
        leg = sweep([(46, 408, 42), (45, 452, 36), (42, 500, 29), (39, 545, 22), (38, 562, 21),
                     (39, 600, 23), (38, 640, 17), (36, 668, 12), (35, 684, 10.5)], 40)
        foot_x, foot_s = 35, 1.0
    legs = both(leg)
    foot = closed_spline([(foot_x + u * foot_s, 676 + v * foot_s) for u, v in FOOT], 8)
    feet = both(foot)

    arms = both(arm)
    hands = both(hand)
    upper = closing(unary_union([head, upper_body, legs]), 4)
    if isinstance(upper, MultiPolygon):
        upper = max(upper.geoms, key=lambda g: g.area)
    upper = smooth_polygon(Polygon(upper.exterior), 2.0)
    # round the ankle joins but keep the toe notches crisp
    joined = closing(unary_union([upper, feet]), 2.5)
    split = 700.0
    sil = unary_union([joined.intersection(box(-400, -100, 400, split)),
                       unary_union([upper, feet]).intersection(box(-400, split, 400, 900))])
    sil = unary_union([sil, hands])
    if isinstance(sil, MultiPolygon):
        sil = max(sil.geoms, key=lambda g: g.area)
    sil = Polygon(sil.exterior)  # drop pin-holes

    parts.update(head=head, neck=None, torso=upper_body, arms=unary_union([arms, hands]),
                 legs=legs, feet=feet)
    return sil, parts


# ---------------------------------------------------------------- reference-based figure
REF = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'reference')

# Region heights taken from the original hand-made region paths.
REF_LEVELS = {
    'woman': dict(chin=92, collar=157, chest=246, waist=322, crotch=392, ankle=678, crown_y=28),
    'man': dict(chin=96, collar=160, chest=262, waist=342, crotch=418, ankle=678, crown_y=28),
}


def _ref_points(sex, name):
    pts = [tuple(float(v) for v in l.split(',')[:2])
           for l in open(os.path.join(REF, f'{sex}_{name}.csv')) if l.strip()]
    out = [pts[0]]
    for q in pts[1:]:
        if q != out[-1]:
            out.append(q)
    return np.array(out)


def build_from_reference(sex):
    """The user's original outline (correct proportions), cleaned up:
    centred, pixel steps smoothed, ground line removed, real feet."""
    outer = Polygon(_ref_points(sex, 'body_outer')).buffer(0)
    gap = Polygon(_ref_points(sex, 'body_inner')).buffer(0)
    body = outer.difference(gap)
    cut = 696.0
    body = body.intersection(box(-10, -10, 600, cut))
    # centre horizontally on the frame (using the body without the ground)
    minx, _, maxx, _ = body.bounds
    shift = CX - (minx + maxx) / 2
    from shapely.affinity import translate
    body = translate(body, xoff=shift - CX)  # centred coordinates (x = 0 is the middle)
    if isinstance(body, MultiPolygon):
        body = max(body.geoms, key=lambda g: g.area)
    body = Polygon(body.exterior)
    # smooth the pixel stair-steps: firmly on the body, lightly on the hands
    c = resample(np.array(body.exterior.coords), int(body.exterior.length))[:-1]
    def gauss(c, sigma):
        r = int(3 * sigma)
        k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2); k /= k.sum()
        pad = np.vstack([c[-r:], c, c[:r]])
        return np.c_[np.convolve(pad[:, 0], k, 'valid'), np.convolve(pad[:, 1], k, 'valid')]
    strong, light, ankle = gauss(c, 2.4), gauss(c, 0.7), gauss(c, 5.0)
    # ankles: the original trace is wavy there, so smooth harder
    wa = np.clip((c[:, 1] - 630) / 25, 0, 1)[:, None]
    strong = strong * (1 - wa) + ankle * wa
    # hands: below the hip line and well out from the centre
    w = np.clip((np.abs(c[:, 0]) - 85) / 12, 0, 1) * np.clip((c[:, 1] - 340) / 20, 0, 1)
    w = w[:, None]
    body = Polygon(light * w + strong * (1 - w)).buffer(0)

    # feet: one per leg, sized to the ankle at the cut line
    feet_list = []
    row = body.intersection(box(-300, cut - 6, 300, cut - 4))
    legs = sorted(list(row.geoms) if hasattr(row, 'geoms') else [row], key=lambda g: g.centroid.x)
    for leg in legs[:1] + legs[-1:]:
        x0, _, x1, _ = leg.bounds
        cx, w = (x0 + x1) / 2, x1 - x0
        sc = w / 24.0
        sign = 1 if cx > 0 else -1
        sole = 750.0
        y_ankle = sole - FOOT_SOLE * sc
        fp = np.array(_foot_polygon().exterior.coords)
        pts = [(cx + sign * u * sc, y_ankle + v * sc) for u, v in fp]
        feet_list.append(Polygon(pts).buffer(0))
    feet = unary_union(feet_list)
    raw = unary_union([body, feet])
    joined = closing(raw, 2.5)  # round the ankle joins only
    ankle_band = box(-400, cut - 30, 400, 730)
    sil = unary_union([raw.difference(ankle_band), joined.intersection(ankle_band)])
    if isinstance(sil, MultiPolygon):
        sil = max(sil.geoms, key=lambda g: g.area)
    sil = Polygon(sil.exterior)
    # final pass over the ankles (leg/foot seam), leaving the toes crisp
    c = resample(np.array(sil.exterior.coords), int(sil.exterior.length))[:-1]
    r = 12
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / 4.0) ** 2); k /= k.sum()
    pad = np.vstack([c[-r:], c, c[:r]])
    sm = np.c_[np.convolve(pad[:, 0], k, 'valid'), np.convolve(pad[:, 1], k, 'valid')]
    y_toes = 750.0 - 14
    wa = (np.clip((c[:, 1] - 640) / 20, 0, 1) * np.clip((y_toes - c[:, 1]) / 8, 0, 1))[:, None]
    sil = Polygon(sm * wa + c * (1 - wa)).buffer(0)

    # arms = parts of the silhouette that separate from the torso below the armpit
    lv = REF_LEVELS[sex]
    arms = []
    for y in np.arange(150, 320, 1.0):
        sl = sil.intersection(box(-300, y, 300, y + 0.5))
        n = len(sl.geoms) if hasattr(sl, 'geoms') else 1
        if n >= 3:
            armpit = y
            break
    lower = sil.intersection(box(-300, armpit, 300, lv['crotch'] + 120))
    for g in (lower.geoms if hasattr(lower, 'geoms') else [lower]):
        if not g.intersects(box(-2, armpit, 2, armpit + 300)):
            arms.append(g)
    arm_mask = unary_union(arms).buffer(3) if arms else Polygon()
    feet_info = [(l.bounds, ) for l in legs]
    return sil, {'arms': arm_mask, 'feet': feet, 'legs_at_cut': legs, 'shift': shift}


def band(y_top, y_bot, x0=-200, x1=200, n=200):
    """Region between two curves y_top(x) <= y < y_bot(x)."""
    xs = np.linspace(x0, x1, n)
    top = [(x, y_top(x)) for x in xs]
    bot = [(x, max(y_bot(x), y_top(x) + 0.5)) for x in reversed(xs)]
    return Polygon(top + bot).buffer(0)


def regions(sex, sil, parts):
    lv = REF_LEVELS[sex]
    arms = parts['arms']

    chin = lambda x: lv['chin'] - 4 + 0.006 * x * x
    collar = lambda x: lv['collar'] + 2 - 0.012 * x * x
    under_chest = lambda x: lv['chest'] + 0.0028 * x * x
    waist = lambda x: lv['waist'] + 4 - 0.0016 * x * x
    brief = lambda x: max(lv['crotch'] - 42.0, lv['crotch'] - 40 * (abs(x) / 70.0) ** 1.35)
    ankle = lambda x: lv['ankle'] + 0.0 * x
    top = lambda x: -50
    bottom = lambda x: 900

    from shapely.affinity import scale
    r = {}
    # the original-size oval, moved down round the top of the head: its lower
    # part overlaps the head's dome, so the head's topmost point sits inside it
    head_top = sil.bounds[1]
    cx = sil.intersection(band(lambda x: head_top - 1, lambda x: head_top + 8)).centroid.x
    r['crown'] = scale(Point(cx, lv['crown_y']).buffer(1, 64), 28, 13)
    r['head'] = sil.intersection(band(top, chin))
    r['throat'] = sil.intersection(band(chin, collar)).difference(arms)
    r['heart'] = sil.intersection(unary_union([band(collar, under_chest), arms]))
    r['solarplexus'] = sil.intersection(band(under_chest, waist)).difference(arms)
    r['sacral'] = sil.intersection(band(waist, brief)).difference(arms)
    r['base'] = sil.intersection(band(brief, ankle)).difference(arms)
    r['feet'] = sil.intersection(band(ankle, bottom))
    for k, g in list(r.items()):
        if isinstance(g, MultiPolygon) and k != 'feet':
            pieces = sorted(g.geoms, key=lambda q: -q.area)
            r[k] = pieces[0] if pieces[0].area > 0.9 * g.area else g
    return r


def inner_lines(sex, parts):
    """Toenails. The app only shows these when zoomed in on the feet."""
    lines = []
    for leg in parts['legs_at_cut'][:1] + parts['legs_at_cut'][-1:]:
        x0, _, x1, _ = leg.bounds
        cx, w = (x0 + x1) / 2, x1 - x0
        sc = w / 24.0
        sign = 1 if cx > 0 else -1
        y_ankle = 750.0 - FOOT_SOLE * sc
        for nx, ny, nw, nh, tilt in _NAILS_REF:
            cu, cv = _ref(nx, ny)
            hw, hh = nw * 0.1, nh * 0.1           # half sizes in units
            # rounded nail, wider than tall: gently arched base on top, free
            # edge curving down to follow the toe tip
            shape = [(-hw, -hh * 0.2), (-hw * 0.7, -hh * 0.85), (0, -hh), (hw * 0.7, -hh * 0.85),
                     (hw, -hh * 0.2), (hw * 0.8, hh * 0.6), (0, hh), (-hw * 0.8, hh * 0.6),
                     (-hw, -hh * 0.2)]
            t = math.radians(tilt)                # positive = turning outward
            pts = [(cu + a * math.cos(t) - b * math.sin(t), cv + a * math.sin(t) + b * math.cos(t))
                   for a, b in shape]
            lines.append(catmull([(cx + sign * a * sc, y_ankle + b * sc) for a, b in pts], 6))
    return lines


# ---------------------------------------------------------------- sampling
def ring_coords(poly):
    c = np.array(poly.exterior.coords)[:-1]
    # clockwise on screen (y down) == counter-clockwise in math coords
    area = 0.5 * np.sum(c[:, 0] * np.roll(c[:, 1], -1) - np.roll(c[:, 0], -1) * c[:, 1])
    if area < 0:
        c = c[::-1]
    # start at the top-most point, preferring the centre line
    i = int(np.argmin(c[:, 1] + 0.02 * np.abs(c[:, 0])))
    c = np.roll(c, -i, axis=0)
    return np.vstack([c, c[:1]])


def resample_adaptive(c, n, k=6.0):
    """Resample with more points where the outline bends (fingertips, toes)."""
    d = resample(c, max(n * 6, 200))
    t = np.diff(d, axis=0)
    ang = np.arctan2(t[:, 1], t[:, 0])
    turn = np.abs(np.angle(np.exp(1j * np.diff(ang))))
    turn = np.r_[turn[:1], turn, turn[-1:]]
    turn = np.convolve(turn, np.ones(5) / 5, 'same')
    seg = np.hypot(*np.diff(d, axis=0).T)
    w = seg * (1 + k * turn[:-1] / (turn.mean() + 1e-9) * 0.15)
    s = np.r_[0, np.cumsum(w)]
    tt = np.linspace(0, s[-1], n)
    return np.c_[np.interp(tt, s, d[:, 0]), np.interp(tt, s, d[:, 1])]


def resample(c, n):
    seg = np.hypot(*np.diff(c, axis=0).T)
    s = np.r_[0, np.cumsum(seg)]
    t = np.linspace(0, s[-1], n)
    return np.c_[np.interp(t, s, c[:, 0]), np.interp(t, s, c[:, 1])]


def loops_for(geom):
    gs = list(geom.geoms) if isinstance(geom, MultiPolygon) else [geom]
    gs.sort(key=lambda g: g.centroid.x)
    return [ring_coords(g) for g in gs]


def to_subpaths(name, geom_or_lines, closed=True, spacing=1.5):
    """Dense, even sampling (keeps fingers and toes). The app times the
    tracing by path length, so the point count doesn't affect speed."""
    loops = loops_for(geom_or_lines) if closed else [np.asarray(l) for l in geom_or_lines]
    out = []
    for l in loops:
        ln = np.hypot(*np.diff(l, axis=0).T).sum()
        out.append(resample(l, max(4, int(round(ln / spacing)) + 1)))
    return out


def write_csv(path, subpaths):
    with open(path, 'w') as f:
        for i, sp in enumerate(subpaths):
            if i:
                f.write('break\n')
            for x, y in sp:
                f.write(f'{x + CX:.1f},{y:.1f}\n')


def generate(sex):
    sil, parts = build_from_reference(sex)
    regs = regions(sex, sil, parts)
    out = {'body_outer': to_subpaths('body_outer', sil),
           'body_inner': to_subpaths('body_inner', inner_lines(sex, parts), closed=False)}
    for k, g in regs.items():
        out[k] = to_subpaths(k, g)
    return out


COLORS = {'body_outer': (40, 40, 40), 'body_inner': (130, 130, 130), 'feet': (200, 0, 0),
          'base': (140, 70, 20), 'sacral': (255, 69, 0), 'solarplexus': (230, 150, 0),
          'heart': (0, 150, 0), 'throat': (0, 180, 200), 'head': (65, 105, 225),
          'crown': (150, 50, 200)}


def preview(all_paths, out, only=None):
    from PIL import Image, ImageDraw
    S = 2
    im = Image.new('RGB', (FRAME_W * S * 2, FRAME_H * S), 'white')
    d = ImageDraw.Draw(im)
    for gi, (sex, paths) in enumerate(all_paths.items()):
        d.rectangle([gi * FRAME_W * S, 0, (gi + 1) * FRAME_W * S - 1, FRAME_H * S - 1], outline=(220, 220, 220))
        for k, sps in paths.items():
            if only and k not in only:
                continue
            for sp in sps:
                pts = [(gi * FRAME_W * S + (x + CX) * S, y * S) for x, y in sp]
                d.line(pts, fill=COLORS[k], width=3 if k == 'body_outer' else 2)
    im.save(out)


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--preview')
    ap.add_argument('--outline-only', action='store_true')
    ap.add_argument('--write', action='store_true')
    a = ap.parse_args()
    res = {sex: generate(sex) for sex in ('woman', 'man')}
    for sex, paths in res.items():
        allp = np.vstack(paths['body_outer'])
        print(sex, 'outline x', allp[:, 0].min() + CX, allp[:, 0].max() + CX,
              'y', allp[:, 1].min(), allp[:, 1].max(),
              {k: sum(len(s) for s in v) for k, v in paths.items()})
    if a.preview:
        preview(res, a.preview, only={'body_outer', 'body_inner'} if a.outline_only else None)
    if a.write:
        root = os.path.join(os.path.dirname(__file__), '..', 'assets', 'body_paths')
        for sex, paths in res.items():
            for k, sps in paths.items():
                write_csv(os.path.join(root, f'{sex}_{k}.csv'), sps)
        print('written')
