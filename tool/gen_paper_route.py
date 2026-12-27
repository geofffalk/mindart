"""Route maps for the flat (dotted outline) figure: Inner Lands' Paper look.

The watercolour wash travels through the body as the glass figure's mist
does (tool/blender path maps): each body pixel's place on a route, grey 0 =
feet .. 1 = crown, alpha = inside the outline. Legs and torso by height up
to the shoulders (0..0.55); the arms (beyond the armpits, and the shoulder
caps) by distance from the shoulder joint (0.55..0.8, fingertips last);
neck (from its base, a little over half-way down to the shoulders) and
head by height (0.8..1).

    venv/bin/python tool/gen_paper_route.py   (needs numpy, pillow, scipy)
Writes assets/innerlands/paper/route_{woman,man}.png at half the 580x756 frame.
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

ROOT = os.path.join(os.path.dirname(__file__), '..')
W, H = 580, 756
S = 2  # half size


def outline(who):
    pts = []
    for line in open(os.path.join(ROOT, 'assets', 'body_paths', f'{who}_body_outer.csv')):
        line = line.strip()
        if line and not line.startswith('break'):
            x, y = map(float, line.split(',')[:2])
            pts.append((x / S, y / S))
    return pts


def build(who):
    w, h = W // S, H // S
    img = Image.new('L', (w, h), 0)
    ImageDraw.Draw(img).polygon(outline(who), fill=255)
    inside = np.array(img) > 127
    ys, xs = np.nonzero(inside)
    cx = (xs.min() + xs.max()) / 2
    top, bottom = ys.min(), ys.max()

    # the armpits: the first row (from the top) where a scanline crosses the
    # body three or more times (arm, torso, arm)
    armpit = None
    for y in range(int(top + (bottom - top) * 0.2), int(top + (bottom - top) * 0.6)):
        runs, n = ndimage.label(inside[y])
        if n >= 3:
            armpit = y
            break
    assert armpit, who
    # the neck: the narrowest row between the head and the armpits
    widths = [(inside[y].sum(), y) for y in range(int(top + (armpit - top) * 0.35), armpit)]
    neck = min(widths)[1]
    neck_half = inside[neck].sum() / 2
    # shoulders: half-way from the neck down to the armpits
    shoulder_y = (neck + armpit) / 2
    # the narrowest row is just under the chin: the base of the neck, where
    # the torso's part of the route ends (as on the glass body, whose 0.55
    # is the base of the neck), a little over half-way to the shoulders
    neck_base = neck + 0.55 * (shoulder_y - neck)

    route = np.zeros((h, w), np.float32)
    arm = np.zeros((h, w), bool)
    # below the armpits the arms are apart from the body: the biggest
    # connected part is the torso and legs, every other part is arm or hand
    below = inside.copy()
    below[:armpit] = False
    parts, n = ndimage.label(below)
    sizes = ndimage.sum(below, parts, range(1, n + 1))
    trunk = 1 + int(np.argmax(sizes))
    arm |= (parts > 0) & (parts != trunk)
    # the shoulder caps: outside the torso's width just above the armpits
    torso_half = None
    for y in range(armpit, armpit + 6):
        runs, n = ndimage.label(inside[y])
        c = runs[int(cx)]
        xs_c = np.nonzero(runs == c)[0]
        torso_half = max(torso_half or 0, (xs_c.max() - xs_c.min()) / 2)
    for y in range(int(shoulder_y), armpit):
        for x in np.nonzero(inside[y])[0]:
            if abs(x - cx) > torso_half:
                arm[y, x] = True
    # legs and torso: by height, feet 0 .. shoulders 0.55
    yy = np.arange(h)[:, None].repeat(w, 1).astype(np.float32)
    body = inside & ~arm & (yy >= neck_base)
    route[body] = 0.55 * np.clip((bottom - yy[body]) / (bottom - neck_base), 0, 1)
    # arms: by distance from each shoulder joint, 0.55 .. 0.8 at the fingertips
    for side in (-1, 1):
        joint = np.array([cx + side * torso_half * 0.8, shoulder_y])
        mask = arm & ((np.arange(w)[None, :] - cx) * side > 0)
        py, px = np.nonzero(mask)
        d = np.hypot(px - joint[0], py - joint[1])
        route[py, px] = 0.55 + 0.25 * d / d.max()
    # neck and head: by height, 0.8 .. 1 at the crown
    head = inside & (yy < neck_base) & ~arm
    route[head] = 0.8 + 0.2 * np.clip((neck_base - yy[head]) / (neck_base - top), 0, 1)

    # any stray pixel left out (fingertip slivers): its nearest neighbour's value
    assigned = body | arm | head
    _, (iy, ix) = ndimage.distance_transform_edt(~assigned, return_indices=True)
    stray = inside & ~assigned
    route[stray] = route[iy[stray], ix[stray]]
    write_areas(who, inside, arm, neck, armpit, shoulder_y, h, w, route)
    grey = (np.clip(route, 0, 1) * 255).round().astype(np.uint8)
    # a soft edge (the wash bleeds to the line, not as a hard cut)
    alpha = Image.fromarray((inside * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))
    out = Image.merge('LA', (Image.fromarray(grey), alpha))
    path = os.path.join(ROOT, 'assets', 'innerlands', 'paper', f'route_{who}.png')
    out.save(path, optimize=True)
    print(path, 'armpit', armpit * S, 'neck', neck * S, 'top', top * S, 'bottom', bottom * S)


BODY_SCAN = ['feet', 'base', 'sacral', 'solarplexus', 'heart', 'throat', 'head', 'crown']
# Full Body Scan's six plain areas: cut from the route itself by their
# windows in areas.json (as the glass figure's mist is), neck and head
# shifted on by the mist's band length as the shader does.
ROUTE_AREAS = ['feetlegs', 'hips', 'tummy', 'chestarms', 'neckjaw', 'facehead']


def write_areas(who, inside, arm, neck, armpit, shoulder_y, h, w, route):
    """Soft masks of the named areas (assets/meditations/areas.json) on the
    flat figure: Body Scan's eight from Mind Art's own outlines
    (assets/body_paths/<who>_<area>.csv, kept to the body except the crown,
    which reaches above the head); arms, shoulders, trunk and core from the
    figure. Grey PNGs, half the frame's size."""
    from scipy import ndimage as nd
    out_dir = os.path.join(ROOT, 'assets', 'innerlands', 'paper', 'areas')
    os.makedirs(out_dir, exist_ok=True)
    yy = np.mgrid[0:h, 0:w][0]
    masks = {}
    for name in BODY_SCAN:
        parts = [[]]
        for line in open(os.path.join(ROOT, 'assets', 'body_paths', f'{who}_{name}.csv')):
            line = line.strip()
            if not line:
                continue
            if line.startswith('break'):
                parts.append([])
                continue
            x, y = map(float, line.split(',')[:2])
            parts[-1].append((x / S, y / S))
        img = Image.new('L', (w, h), 0)
        d = ImageDraw.Draw(img)
        for p in parts:
            if len(p) > 2:
                d.polygon(p, fill=255)
        m = np.array(img) > 127
        masks[name] = m if name == 'crown' else m & inside
    torso = inside & ~arm & (yy >= neck)
    masks['arms'] = arm.copy()
    masks['shoulders'] = inside & (yy >= neck) & (yy < shoulder_y + (armpit - shoulder_y) * 0.6)
    masks['trunk'] = torso
    # the crotch: the top of the gap between the legs
    crotch = h
    for y in range(h - 1, neck, -1):
        _, n = nd.label(torso[y])
        if n >= 2:
            crotch = y
        elif crotch < h:
            break
    masks['core'] = torso & (yy >= armpit) & (yy < crotch)
    import json
    windows = json.load(open(os.path.join(ROOT, 'assets', 'meditations', 'areas.json')))['areas']
    on_route = np.where(route > 0.802, route + 0.16, route)
    for name in ROUTE_AREAS:
        lo, hi = windows[name]['route']
        masks[name] = inside & (on_route >= lo) & (on_route < hi)
    # (neck and head by the outline's landmarks, as on the glass body: the
    # jaw about a quarter of the head up from the chin, the base of the neck
    # a little over half-way to the shoulders, as the route has it)
    top = int(np.nonzero(inside.any(axis=1))[0].min())
    jaw = neck - 0.25 * (neck - top)
    neck_base = neck + 0.55 * (shoulder_y - neck)
    masks['facehead'] = inside & (yy < jaw)
    masks['neckjaw'] = inside & ~arm & (yy >= jaw) & (yy < neck_base)
    masks['chestarms'] = masks['chestarms'] & (yy >= neck_base)
    for name, m in masks.items():
        soft = nd.gaussian_filter(m.astype(np.float32), 1.5)
        Image.fromarray((np.clip(soft, 0, 1) * 255).round().astype(np.uint8)).save(
            os.path.join(out_dir, f'{who}_{name}.png'), optimize=True)


if __name__ == '__main__':
    for who in ('woman', 'man'):
        build(who)
