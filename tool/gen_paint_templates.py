#!/usr/bin/env python3
"""Line templates a drawing can start from (Inner Lands; review #21, #27):
drawn under the person's colouring as the picture they paint over.

  mandala.png  Feelings Mandala: a structured mandala to colour in (rings,
               petals, a star at the centre). Curry & Kasser (2005) found a
               structured mandala, not free drawing, eased anxiety.
  mask.png     Mask: a plain mask shape (no face drawn in, only the eye
               holes), for the face you show; the second drawing is what's
               underneath.

Soft lilac-grey lines on transparency, so they read on the light and the
dark drawing sheets. Writes assets/innerlands/templates/.

    venv/bin/python tool/gen_paint_templates.py   (needs pillow)
"""
import math
import os

from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
OUT = os.path.join(ROOT, 'assets', 'innerlands', 'templates')
S = 1200
INK = (154, 147, 184, 235)
SS = 3  # drawn large, then scaled down (smooth lines)


def canvas():
    img = Image.new('RGBA', (S * SS, S * SS), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def save(img, name):
    os.makedirs(OUT, exist_ok=True)
    img = img.resize((S, S), Image.LANCZOS)
    img.save(os.path.join(OUT, name))
    print('->', os.path.relpath(os.path.join(OUT, name), ROOT))


def mandala():
    img, d = canvas()
    c = S * SS / 2
    w = 4 * SS

    def circle(r):
        d.ellipse([c - r, c - r, c + r, c + r], outline=INK, width=w)

    def petals(n, r0, r1, wide, turn=0.0):
        for i in range(n):
            a = 2 * math.pi * (i + turn) / n
            # (drawn as two arcs: simpler, crisp)
            left = []
            right = []
            for k in range(0, 31):
                t = k / 30
                r = r0 + (r1 - r0) * t
                off = wide * math.sin(math.pi * t)
                left.append((c + r * math.cos(a) - off * math.sin(a), c + r * math.sin(a) + off * math.cos(a)))
                right.append((c + r * math.cos(a) + off * math.sin(a), c + r * math.sin(a) - off * math.cos(a)))
            d.line(left, fill=INK, width=w, joint='curve')
            d.line(right, fill=INK, width=w, joint='curve')

    R = S * SS * 0.47
    circle(R)
    circle(R * 0.9)
    petals(16, R * 0.62, R * 0.9, R * 0.085)
    circle(R * 0.62)
    petals(12, R * 0.36, R * 0.62, R * 0.1, turn=0.5)
    circle(R * 0.36)
    petals(8, R * 0.14, R * 0.36, R * 0.09)
    circle(R * 0.14)
    # small dots between the outer petals
    for i in range(16):
        a = 2 * math.pi * (i + 0.5) / 16
        x, y = c + R * 0.95 * math.cos(a), c + R * 0.95 * math.sin(a)
        rr = R * 0.018
        d.ellipse([x - rr, y - rr, x + rr, y + rr], outline=INK, width=w)
    save(img, 'mandala.png')


def mask():
    img, d = canvas()
    c = S * SS / 2
    w = 5 * SS
    # the mask: a soft oval, a little narrower at the chin
    pts = []
    for k in range(0, 361):
        t = math.radians(k)
        rx = S * SS * 0.3 * (1 - 0.12 * max(0.0, math.sin(t)))  # narrower below
        ry = S * SS * 0.4
        pts.append((c + rx * math.cos(t), c * 0.98 + ry * math.sin(t)))
    d.line(pts, fill=INK, width=w, joint='curve')
    # the eye holes (nothing else: the face is the person's to make)
    for sx in (-1, 1):
        ex, ey = c + sx * S * SS * 0.12, c * 0.98 - S * SS * 0.07
        d.ellipse([ex - S * SS * 0.07, ey - S * SS * 0.035, ex + S * SS * 0.07, ey + S * SS * 0.035], outline=INK, width=w)
    # the ribbons at the sides
    for sx in (-1, 1):
        x0 = c + sx * S * SS * 0.3
        y0 = c * 0.98 - S * SS * 0.05
        d.line([(x0, y0), (x0 + sx * S * SS * 0.1, y0 + S * SS * 0.03), (x0 + sx * S * SS * 0.16, y0 + S * SS * 0.12)],
               fill=INK, width=w, joint='curve')
    save(img, 'mask.png')


if __name__ == '__main__':
    mandala()
    mask()
