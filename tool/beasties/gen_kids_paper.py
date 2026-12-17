"""Inner Beasties' drawing paper: a fine, subtle grain that tiles seamlessly.

    python3 tool/beasties/gen_kids_paper.py   # writes assets/kids/paper/fine.png

Drawn at one grain pixel to one screen pixel over the sheet colour, it reads
as good smooth cartridge paper: a faint tooth, nothing coarse.
"""
import os
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

N = 256
rng = np.random.default_rng(7)
fine = gaussian_filter(rng.normal(0, 1, (N, N)), 0.6, mode='wrap')        # the tooth
fibres = gaussian_filter(rng.normal(0, 1, (N, N)), (0.7, 2.2), mode='wrap')  # faint long fibres
mottle = gaussian_filter(rng.normal(0, 1, (N, N)), 18, mode='wrap')       # very soft unevenness
g = fine / fine.std() * 0.6 + fibres / fibres.std() * 0.3 + mottle / mottle.std() * 0.35
# dark specks only (lighter areas stay the sheet itself), kept very faint
a = np.clip(g, 0, None)
a = (a / a.max()) ** 1.2 * 0.13
img = np.zeros((N, N, 4), np.uint8)
img[..., 0:3] = (90, 78, 62)          # a warm grey, not black
img[..., 3] = (a * 255).astype(np.uint8)
out = os.path.join(os.path.dirname(__file__), '..', '..', 'assets', 'kids', 'paper', 'fine.png')
Image.fromarray(img).save(out)
print('wrote', os.path.normpath(out), 'max alpha', img[..., 3].max())
