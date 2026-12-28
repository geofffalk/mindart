"""The feelings in Inner Lands' Beastie Drift: one picture of the beastie cast (tool/beasties), small and coloured.
Rows: the nine beasties. Columns: FEELINGS. Run from the project folder with Pillow installed; writes
assets/innerlands/beasties/feelings.png (lib/games/beastie_drift.dart knows its layout)."""
import json, os
from PIL import Image
D = 'assets/kids/beasties/'
OUT = 'assets/innerlands/beasties/feelings.png'
CELL = (200, 260)
# (face, two colours so that neighbours differ): the hard ones dusky, the good ones warm and light
FEELINGS = [('cross', '#A8434F', '#8E3B5E'), ('scared', '#6A5B9E', '#56699F'), ('sad', '#4A6C96', '#4B5F87'),
            ('worried', '#7C6483', '#66708A'), ('lonely', '#5C6B7C', '#705F8C'),
            ('happy', '#FFC24D', '#FFB07A'), ('excited', '#FF9E7D', '#FFD166'), ('calm', '#8FE0C0', '#A5DDF0')]
ids = [b['id'] for b in json.load(open(D + 'beasties.json'))['beasties']]
sheet = Image.new('RGBA', (CELL[0] * len(FEELINGS), CELL[1] * len(ids)))
for r, i in enumerate(ids):
    body = Image.open(f'{D}{i}_body.png').convert('RGBA')
    for c, (face, *tints) in enumerate(FEELINGS):
        t = Image.new('RGBA', body.size, tints[r % 2])
        t.putalpha(body.split()[3])
        t.alpha_composite(Image.open(f'{D}{i}_{face}.png').convert('RGBA'))
        sheet.paste(t.resize(CELL, Image.LANCZOS), (CELL[0] * c, CELL[1] * r))
os.makedirs(os.path.dirname(OUT), exist_ok=True)
sheet.quantize(256, method=Image.Quantize.FASTOCTREE).save(OUT, optimize=True)
print(sheet.size, os.path.getsize(OUT) // 1024, 'KB', ids)
