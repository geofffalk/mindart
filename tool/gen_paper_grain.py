"""The paper grain for Inner Lands' Paper look (ivory cold-pressed watercolour
paper; the colour is lib/config/paper_stock.dart). Each is a 512 px tile of light and shadow only: white where the
paper's tooth catches the light, black in its hollows, the rest transparent.

    venv/bin/python tool/gen_paper_grain.py
Writes assets/innerlands/paper/grain/cold.png
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(__file__), '..')
N = 512
rng = np.random.default_rng(11)


def field(scale, power=2.0):
    """Tileable noise: white noise filtered in frequency (wraps at the edges)."""
    f = np.fft.fft2(rng.standard_normal((N, N)))
    k = np.fft.fftfreq(N)[:, None] ** 2 + np.fft.fftfreq(N)[None, :] ** 2
    k = np.sqrt(k) * N
    f *= 1.0 / (1.0 + (k / scale) ** power)
    out = np.real(np.fft.ifft2(f))
    return (out - out.mean()) / out.std()


def relief(height, strength):
    """Lit from the top left: light on slopes facing it, shadow away."""
    gy, gx = np.gradient(height)
    shade = -(gx * 0.7 + gy * 0.7)
    shade /= np.abs(shade).max() + 1e-9
    a = np.clip(np.abs(shade) * strength, 0, 1)
    rgb = np.where(shade[..., None] > 0, 255, 0).astype(np.uint8).repeat(3, -1)
    return np.dstack([rgb, (a * 255).astype(np.uint8)])


def fibres(img, count, colourful):
    """A few fibres, as in handmade paper."""
    from PIL import ImageDraw
    d = ImageDraw.Draw(img)
    for _ in range(count):
        x, y = rng.uniform(0, N, 2)
        ang = rng.uniform(0, np.pi)
        length = rng.uniform(4, 14)
        pts = []
        for t in np.linspace(0, 1, 6):
            pts.append((x + np.cos(ang) * length * t + rng.normal(0, 0.6),
                        y + np.sin(ang) * length * t + rng.normal(0, 0.6)))
        c = (rng.choice([150, 190, 120]), rng.choice([110, 140, 160]), rng.choice([90, 120, 150]), 70) if colourful \
            else (255, 255, 255, 60)
        # drawn three times shifted by the tile size so fibres wrap
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                d.line([(px + ox, py + oy) for px, py in pts], fill=tuple(int(v) for v in c), width=1)


def make(name, layers, strength, fibre_count=0):
    h = sum(w * field(s) for s, w in layers)
    img = Image.fromarray(relief(h, strength), 'RGBA')
    if fibre_count:
        fibres(img, fibre_count, colourful=True)
    path = os.path.join(ROOT, 'assets', 'innerlands', 'paper', 'grain', f'{name}.png')
    img.save(path, optimize=True)
    print(path)


if __name__ == '__main__':
    # cold-pressed: an even, fine tooth
    make('cold', [(40, 1.0), (120, 0.4)], 0.42)
