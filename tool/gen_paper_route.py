"""Route maps for the flat (dotted outline) figure: Inner Lands' Paper look.

The watercolour wash travels through the body as the glass figure's mist
does (tool/blender path maps): each body pixel's place on a route, grey 0 =
feet .. 1 = crown, alpha = inside the outline. Legs and torso by height up
to the shoulders (0..0.55); the arms (beyond the armpits, and the shoulder
caps) by distance from the shoulder joint (0.55..0.8, fingertips last);
neck and head by height (0.8..1).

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
    body = inside & ~arm & (yy >= neck)
    route[body] = 0.55 * np.clip((bottom - yy[body]) / (bottom - neck), 0, 1)
    # arms: by distance from each shoulder joint, 0.55 .. 0.8 at the fingertips
    for side in (-1, 1):
        joint = np.array([cx + side * torso_half * 0.8, shoulder_y])
        mask = arm & ((np.arange(w)[None, :] - cx) * side > 0)
        py, px = np.nonzero(mask)
        d = np.hypot(px - joint[0], py - joint[1])
        route[py, px] = 0.55 + 0.25 * d / d.max()
    # neck and head: by height, 0.8 .. 1 at the crown
    head = inside & (yy < neck) & ~arm
    route[head] = 0.8 + 0.2 * np.clip((neck - yy[head]) / (neck - top), 0, 1)

    # any stray pixel left out (fingertip slivers): its nearest neighbour's value
    assigned = body | arm | head
    _, (iy, ix) = ndimage.distance_transform_edt(~assigned, return_indices=True)
    stray = inside & ~assigned
    route[stray] = route[iy[stray], ix[stray]]
    write_parts(who, inside, arm, neck, armpit, cx, h, w)
    grey = (np.clip(route, 0, 1) * 255).round().astype(np.uint8)
    # a soft edge (the wash bleeds to the line, not as a hard cut)
    alpha = Image.fromarray((inside * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))
    out = Image.merge('LA', (Image.fromarray(grey), alpha))
    path = os.path.join(ROOT, 'assets', 'innerlands', 'paper', f'route_{who}.png')
    out.save(path, optimize=True)
    print(path, 'armpit', armpit * S, 'neck', neck * S, 'top', top * S, 'bottom', bottom * S)


def write_parts(who, inside, arm, neck, armpit, cx, h, w):
    """Soft masks of the body's parts, so a pool of wash stays in the part
    it was put in (never the other leg, or a hand beside the thigh): head,
    trunk, left leg / right leg, left arm / right arm (as seen). Two RGB
    images (no alpha: decoding would premultiply the data), A = head, trunk,
    leg on the left; B = leg on the right, arm on the left, arm on the right.
    Blurred wide where parts join (the shader's noise makes that edge wander),
    zero on parts they don't touch."""
    yy, xx = np.mgrid[0:h, 0:w]
    trunk = inside & ~arm & (yy >= neck)
    head = inside & ~arm & (yy < neck)
    # the crotch: the top of the gap between the legs (from the feet up, the
    # last row where the trunk crosses twice)
    crotch = None
    for y in range(h - 1, neck, -1):
        _, n = ndimage.label(trunk[y])
        if n >= 2:
            crotch = y
        elif crotch is not None:
            break
    # legs below a groin line rising from the crotch to the hips
    legs = trunk & (yy > crotch - 0.55 * np.abs(xx - cx))
    torso = trunk & ~legs
    left = xx < cx
    masks = [head, torso, legs & left, legs & ~left, arm & left, arm & ~left]
    # soft (wide) where a part joins its neighbours, but nothing at all on a
    # part it doesn't touch: a thigh's wash may creep up into the hip, never
    # onto the other leg or the hand beside it
    joins = {0: [1], 1: [0, 2, 3, 4, 5], 2: [1], 3: [1], 4: [1], 5: [1]}
    soft = []
    for k, m in enumerate(masks):
        allowed = m.copy()
        for j in joins[k]:
            other = masks[j]
            # arms and trunk join only at the shoulder (below the armpits
            # they're apart: no creeping across the gap)
            if {k, j} & {4, 5} and 1 in (k, j):
                other = other & (yy < armpit)
            allowed |= other
        soft.append(ndimage.gaussian_filter(m.astype(np.float32), 7.0) * 1.6 * allowed)
    for name, chans in (('a', soft[:3]), ('b', soft[3:])):
        rgb = np.stack([np.clip(c, 0, 1) * 255 for c in chans], -1).round().astype(np.uint8)
        Image.fromarray(rgb).save(os.path.join(ROOT, 'assets', 'innerlands', 'paper', f'parts_{who}_{name}.png'),
                                         optimize=True)
    print(who, 'crotch', crotch * S)


if __name__ == '__main__':
    for who in ('woman', 'man'):
        build(who)
