"""Turn Blender's figure renders into the app's assets.

glass_###.png -> glass_###.webp (lossy with alpha, much smaller)
<region>_###.png -> <region>_###.png at half size, alpha only (the mist's
edge is feathered anyway)
path_###.png -> path_###.png at half size, grey = place on Quick Scan's
route through the body (0 feet .. 1 crown), alpha = the body; not blurred
(the values must stay true)
body.json -> copied (the light body for the Transformation sphere)

Run:  python tool/convert_figure_frames.py <render_dir> assets/innerlands/figures/<woman|man>
Needs: pillow.
"""
import os
import shutil
import sys

from PIL import Image, ImageChops, ImageFilter

src, dst = sys.argv[1], sys.argv[2]
os.makedirs(dst, exist_ok=True)
total = 0
for name in sorted(os.listdir(src)):
    if name == 'body.json':
        out = os.path.join(dst, name)
        shutil.copyfile(os.path.join(src, name), out)
        total += os.path.getsize(out)
        continue
    if not name.endswith('.png'):
        continue
    img = Image.open(os.path.join(src, name)).convert('RGBA')
    if name.startswith('path_'):
        la = Image.merge('LA', (img.getchannel('R'), img.getchannel('A')))
        la = la.resize((img.width // 2, img.height // 2), Image.LANCZOS)
        out = os.path.join(dst, name)
        la.save(out, optimize=True)
    elif name.startswith('glass_'):
        out = os.path.join(dst, name[:-4] + '.webp')
        img.save(out, 'WEBP', quality=86, method=6)
    else:
        # the region, softened, then kept inside the body's outline (from
        # the same frame's glass), so the mist never leaves the figure
        region = img.getchannel('A').filter(ImageFilter.GaussianBlur(10))
        frame = name.split('_')[-1]
        body = Image.open(os.path.join(src, 'glass_' + frame)).getchannel('A')
        body = body.point(lambda v: 255 if v > 8 else 0).filter(ImageFilter.MinFilter(9)).filter(ImageFilter.GaussianBlur(4))
        a = ImageChops.multiply(region, body).resize((img.width // 2, img.height // 2), Image.LANCZOS)
        la = Image.merge('LA', (Image.new('L', a.size, 255), a))
        out = os.path.join(dst, name)
        la.save(out, optimize=True)
    total += os.path.getsize(out)
print(f'{len(os.listdir(dst))} files, {total / 1e6:.1f} MB in {dst}')
