"""Generate Inner Lands' backdrop: deep space above a horizon of misty
nebula ridges, as six layers that tile seamlessly left to right, for a slow
parallax drift (lib/widgets/space_backdrop.dart). Back to front:

  space_nebula.png       faint nebula in the sky (slowest)
  space_stars_far.png    fine, distant stars
  space_stars_near.png   fewer, brighter stars with halos
  space_ridge_far.png    the distant ridge of mist: pale violet
  space_ridge_mid.png    violet-blue
  space_ridge_near.png   deep blue-teal, in front (fastest)

All in assets/images/innerlands/, transparent overlays for the dark Neon
background, square (drawn at the screen's height and repeated sideways).
Everything wraps horizontally (noise, glows, star halos, ridge shapes use
whole cycles per tile), so the repeat has no seam. Deterministic.

Run:  python tool/gen_space_backdrop.py
Needs: numpy, scipy, pillow.
"""
import os

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, zoom

OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'images', 'innerlands')
N = 1400


def tile_noise(rng, octaves=5, first=3):
    """Fractal noise in 0..1 that wraps at every edge."""
    out = np.zeros((N, N))
    amp, total = 1.0, 0.0
    for o in range(octaves):
        cells = first * 2 ** o
        grid = rng.random((cells, cells))
        out += zoom(grid, N / cells, order=3, mode='grid-wrap', grid_mode=True)[:N, :N] * amp
        total += amp
        amp *= 0.5
    out /= total
    return (out - out.min()) / (out.max() - out.min())


def blur(a, sigma):
    return gaussian_filter(a, sigma, mode='wrap')


def save(rgb, alpha, name):
    img = np.dstack([np.clip(rgb, 0, 255), np.clip(alpha * 255, 0, 255)]).astype(np.uint8)
    path = os.path.join(OUT, name)
    Image.fromarray(img).save(path, optimize=True)
    print('wrote', os.path.relpath(path), f'{os.path.getsize(path) / 1e6:.2f} MB')


def flat(col):
    return np.broadcast_to(np.array(col, float), (N, N, 3)).copy()


def nebula(rng):
    rgb, alpha = np.zeros((N, N, 3)), np.zeros((N, N))
    yy, xx = np.mgrid[0:N, 0:N] / N
    for col, cx, cy, spread, strength in [
        ((120, 90, 255), 0.30, 0.28, 0.30, 0.55),   # violet
        ((92, 232, 247), 0.78, 0.42, 0.24, 0.28),   # cyan
        ((255, 79, 216), 0.58, 0.18, 0.20, 0.22),   # magenta
    ]:
        dx = np.minimum(abs(xx - cx), 1 - abs(xx - cx))   # wraps sideways
        falloff = np.exp(-((dx ** 2 + (yy - cy) ** 2) / (2 * spread ** 2)))
        wisps = np.clip((tile_noise(rng) - 0.38) * 1.9, 0, 1) ** 1.3
        a = np.clip(blur(wisps * falloff, 3) * strength, 0, 1)
        rgb = rgb * (1 - a[..., None]) + np.array(col, float) * a[..., None]
        alpha = alpha + a * (1 - alpha)
    save(rgb, alpha, 'space_nebula.png')


def stars(rng, count, size, brightness, halo, col, name, below=0.8):
    point = np.zeros((N, N))
    ys = rng.integers(0, int(N * below), count)   # the sky, above the ridges
    xs = rng.integers(0, N, count)
    point[ys, xs] = rng.uniform(0.35, 1.0, count)
    core = blur(point, size)
    core = core / max(core.max(), 1e-6) * brightness
    if halo:
        glow = blur(point, halo)
        core = core + glow / max(glow.max(), 1e-6) * brightness * 0.35
    save(flat(col), np.clip(core, 0, 1), name)


def ridge(rng, crest, amp, col, strength, name):
    """A bank of mist whose crest rolls like distant hills (whole sine cycles
    per tile, so it wraps), filling downward, with mist rising off the top."""
    x = np.arange(N)
    top = np.full(N, crest * N)
    for cycles, a in [(1, 1.0), (2, 0.45), (5, 0.18)]:
        top += amp * N * a * np.sin(2 * np.pi * cycles * x / N + rng.uniform(0, 2 * np.pi))
    yy = np.arange(N)[:, None]
    body = np.clip((yy - top[None, :]) / (0.1 * N), 0, 1) ** 0.7
    rising = np.exp(-np.clip(top[None, :] - yy, 0, None) / (0.03 * N)) * (yy < top[None, :])
    mist = 0.6 * tile_noise(rng, octaves=4, first=4) + 0.4 * tile_noise(rng, octaves=3, first=10)
    a = blur((body * 0.85 + rising * 0.6) * (0.6 + 0.4 * mist) * strength, 6)
    save(flat(col), np.clip(a, 0, 1), name)


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    rng = np.random.default_rng(7)
    nebula(rng)
    stars(rng, 1400, 0.6, 0.6, 0, (235, 245, 255), 'space_stars_far.png')
    stars(rng, 150, 0.9, 0.95, 5, (215, 235, 255), 'space_stars_near.png')
    ridge(rng, 0.66, 0.030, (170, 140, 255), 0.55, 'space_ridge_far.png')
    ridge(rng, 0.74, 0.040, (120, 100, 240), 0.65, 'space_ridge_mid.png')
    ridge(rng, 0.83, 0.050, (60, 140, 190), 0.80, 'space_ridge_near.png')
