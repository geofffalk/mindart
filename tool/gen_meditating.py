"""Generate the seated meditation figure (assets/body_paths/{man,woman}_meditating.json).

A woman sitting cross-legged, hands resting in her lap - pose from a reference
photo - drawn as a few open, flowing brush strokes (the app renders them with
a tapered line). Nothing is filled or closed: the strokes suggest the form.

Coordinates are reference-photo pixels (540 x 690); they are scaled and centred
into the 580 x 756 frame.

Run:  python tool/gen_meditating.py [--preview out.png] [--write]
"""
import argparse
import json
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_body_paths import catmull, resample  # noqa: E402


# One continuous line, never lifting the pen: from the lap up the left arm,
# over the shoulder and up through the hair, over the crown, down the right
# side and arm, once around the hands, then round the crossed legs.
LINE = [
    (244, 576), (206, 562), (170, 545), (145, 522), (132, 490), (134, 456), (141, 418),
    (148, 380), (156, 348), (176, 324), (204, 310), (230, 302),            # left arm, shoulder
    (222, 290), (224, 266), (229, 236), (233, 200), (243, 164), (264, 140), (300, 130),  # hair, crown
    (336, 140), (357, 164), (367, 200), (371, 236), (376, 266), (378, 290),
    (370, 302), (396, 310), (424, 324), (444, 348), (452, 380), (459, 418),  # right shoulder, arm
    (466, 456), (468, 490), (453, 524), (424, 547), (384, 566), (342, 580),
    # hands: a shallow cup, palms up, one resting in the other
    (330, 590), (312, 600), (292, 602), (274, 596), (262, 586),
    # on into the crossed legs: left knee, along the front, right knee
    (214, 584), (150, 594), (90, 614), (52, 640), (58, 668), (112, 684), (200, 689),
    (300, 687), (400, 689), (488, 682), (528, 662), (530, 634), (498, 608), (448, 590),
    (398, 580),
]
STROKES = {'line': LINE}


def stroke(points):
    c = catmull(points, 12)
    ln = np.hypot(*np.diff(c, axis=0).T).sum()
    return resample(c, max(12, int(ln / 1.5)))


def fit(paths, margin=0.07):
    allp = np.vstack(list(paths.values()))
    x0, y0 = allp.min(0)
    x1, y1 = allp.max(0)
    s = min(580 * (1 - 2 * margin) / (x1 - x0), 756 * (1 - 2 * margin) / (y1 - y0))
    ox = (580 - (x1 - x0) * s) / 2 - x0 * s
    oy = (756 - (y1 - y0) * s) / 2 - y0 * s
    return {k: v * s + [ox, oy] for k, v in paths.items()}


def generate():
    return fit({k: stroke(v) for k, v in STROKES.items()})


def preview(paths, out):
    """Approximate the app's tapered brush line."""
    from PIL import Image, ImageDraw
    S = 2
    im = Image.new('RGB', (580 * S, 756 * S), (247, 245, 240))
    d = ImageDraw.Draw(im)
    for v in paths.values():
        n = len(v)
        for i in range(n - 1):
            t = i / max(1, n - 2)
            w = 3.4 * (0.3 + 0.7 * math.sin(math.pi * t))
            d.line([(v[i][0] * S, v[i][1] * S), (v[i + 1][0] * S, v[i + 1][1] * S)],
                   fill=(43, 51, 64), width=max(1, int(round(w * S))))
    im.save(out)


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--preview')
    ap.add_argument('--write', action='store_true')
    a = ap.parse_args()
    paths = generate()
    if a.preview:
        preview(paths, a.preview)
    if a.write:
        root = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'body_paths')
        data = {'paths': {k: [[round(x, 1), round(y, 1)] for x, y in v] for k, v in paths.items()}}
        for sex in ('woman', 'man'):
            with open(os.path.join(root, f'{sex}_meditating.json'), 'w') as f:
                json.dump(data, f)
        print('written')
