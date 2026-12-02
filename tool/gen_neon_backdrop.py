"""Generate the Neon Glow backdrop (assets/images/neon_backdrop.png, and
neon_backdrop_landscape.png laid out wide for landscape screens).

A transparent overlay for the dark background: a faint cyan grid and two soft
colour glows (magenta top right, cyan bottom left). Youthful, but quiet enough
not to compete with the drawings.

Run:  python tool/gen_neon_backdrop.py
Needs: numpy, scipy, pillow.
"""
import os

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

W, H = 720, 1560
GRID = 48


def main():
    global W, H
    for (w, h, suffix) in [(720, 1560, ''), (1560, 720, '_landscape')]:
        W, H = w, h
        render(suffix)


def render(suffix):
    rgb = np.zeros((H, W, 3))
    alpha = np.zeros((H, W))

    # soft colour glows
    yy, xx = np.mgrid[0:H, 0:W]
    for cx, cy, r, col, a in [(W * 0.95, H * 0.08, 520, (255, 79, 216), 0.30),
                              (W * 0.05, H * 0.9, 560, (92, 232, 247), 0.26),
                              (W * 0.5, H * 0.5, 700, (120, 90, 255), 0.10)]:
        g = np.exp(-(((xx - cx) ** 2 + (yy - cy) ** 2) / (2 * r ** 2))) * a
        rgb = rgb * (1 - g[..., None]) + np.array(col)[None, None, :] * g[..., None]
        alpha = alpha + g * (1 - alpha)

    # faint grid, slightly glowing
    grid = np.zeros((H, W))
    grid[::GRID, :] = 1
    grid[:, ::GRID] = 1
    grid = np.maximum(grid * 0.55, gaussian_filter(grid, 1.5) * 1.6)
    ga = np.clip(grid, 0, 1) * 0.09
    rgb = rgb * (1 - ga[..., None]) + np.array([92, 232, 247])[None, None, :] * ga[..., None]
    alpha = alpha + ga * (1 - alpha)

    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'images',
                       f'neon_backdrop{suffix}.png')
    rgb_u = np.where(alpha[..., None] > 0, rgb / np.maximum(alpha[..., None], 1e-6) * alpha[..., None], 0)
    Image.fromarray(np.dstack([np.clip(rgb, 0, 255), alpha * 255]).astype(np.uint8)).save(out, optimize=True)
    print('written', os.path.getsize(out) // 1024, 'KB')


if __name__ == '__main__':
    main()
