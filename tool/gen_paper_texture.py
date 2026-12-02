"""Generate a gentle handmade-paper texture (assets/images/paper_texture.png,
and paper_texture_landscape.png: the same paper laid out wide, so landscape
screens get the same grain instead of an enlarged portrait sheet).

A transparent overlay laid over the warm paper gradient, modelled on
handmade paper: a fine bumpy relief lit softly from the top left, gentle
uneven lumps where the pulp settled, and a sparse scattering of tiny flecks
(bits of petal and fibre). No creases.

Run:  python tool/gen_paper_texture.py [--seed N]
Needs: numpy, scipy, pillow.
"""
import argparse
import os

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter

W, H = 720, 1560  # portrait; landscape swaps them


def noise(rng, sigma):
    a = gaussian_filter(rng.standard_normal((H, W)), sigma)
    return a / (a.std() + 1e-9)


def main(seed):
    global W, H
    for (w, h, suffix, s) in [(720, 1560, '', seed), (1560, 720, '_landscape', seed + 1)]:
        W, H = w, h
        render(s, suffix)


def render(seed, suffix):
    rng = np.random.default_rng(seed)

    # height map: fine tooth, small bumps, soft lumps
    height = (0.55 * noise(rng, 1.1) + 0.85 * noise(rng, 2.6) + 0.9 * noise(rng, 7)
              + 0.6 * noise(rng, 22))
    # light from the top left: shading is the slope towards the light
    gy, gx = np.gradient(height)
    shade = -(gx + gy) / np.sqrt(2)
    shade = shade / (np.abs(shade).std() * 3 + 1e-9)
    # very soft large-scale unevenness of tone
    shade += 0.25 * noise(rng, 90) / 3

    shade = np.clip(shade, -1, 1)
    dark = np.clip(-shade, 0, None)
    light = np.clip(shade, 0, None)
    alpha = np.clip(dark * 0.17 + light * 0.2, 0, 0.24)
    w_dark = dark / (dark + light + 1e-6)
    rgb = (np.array([120, 104, 84])[None, None, :] * w_dark[..., None]
           + np.array([255, 253, 248])[None, None, :] * (1 - w_dark[..., None]))
    img = Image.fromarray(np.dstack([rgb, alpha * 255]).astype(np.uint8))

    # sparse tiny flecks: petal and fibre inclusions
    flecks = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(flecks)
    colours = [(196, 150, 60), (210, 170, 70), (170, 95, 50), (140, 120, 70), (150, 70, 45)]
    for _ in range(46):
        x, y = rng.uniform(0, W), rng.uniform(0, H)
        ang = rng.uniform(0, np.pi)
        ln = rng.uniform(2.0, 7.0)
        c = colours[rng.integers(len(colours))]
        a = int(rng.uniform(110, 185))
        pts = [(x + np.cos(ang + rng.normal(0, 0.4)) * ln * t, y + np.sin(ang + rng.normal(0, 0.4)) * ln * t)
               for t in np.linspace(0, 1, 4)]
        d.line(pts, fill=c + (a,), width=int(rng.choice([1, 2, 2])))
    img = Image.alpha_composite(img, flecks)

    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'images',
                       f'paper_texture{suffix}.png')
    img.save(out, optimize=True)
    print('written', out, os.path.getsize(out) // 1024, 'KB')


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--seed', type=int, default=7)
    main(ap.parse_args().seed)
