"""The bosses of Inner Lands' Beastie Drift: each of the cast large, its body white (coloured as it warms) and its faces
apart from it. A strip each: BODY, then FACES. Run from the project folder with Pillow installed; writes
assets/innerlands/beasties/boss_<row>.png (lib/games/beastie_painter.dart knows the layout; rows as in feelings.png)."""
import json, os
from PIL import Image
D, OUT = 'assets/kids/beasties/', 'assets/innerlands/beasties/'
CELL = (340, 442)
FACES = ['sad', 'scared', 'neutral', 'happy', 'excited']
total = 0
for r, b in enumerate(json.load(open(D + 'beasties.json'))['beasties']):
    i = b['id']
    strip = Image.new('RGBA', (CELL[0] * (1 + len(FACES)), CELL[1]))
    body = Image.open(f'{D}{i}_body.png').convert('RGBA')
    white = Image.new('RGBA', body.size, '#FFFFFF')
    white.putalpha(body.split()[3])
    for c, p in enumerate([white] + [Image.open(f'{D}{i}_{f}.png').convert('RGBA') for f in FACES]):
        strip.paste(p.resize(CELL, Image.LANCZOS), (CELL[0] * c, 0))
    strip.quantize(128, method=Image.Quantize.FASTOCTREE).save(f'{OUT}boss_{r}.png', optimize=True)
    total += os.path.getsize(f'{OUT}boss_{r}.png')
print(strip.size, total // 1024, 'KB in all')
