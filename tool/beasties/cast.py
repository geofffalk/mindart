"""Inner Beasties' cast (Dec 2026 redesign, user-approved sheet): heavy bodies on
stubby legs, thin arms with claws, one bold feature each (curly horns, bat
wings, drips, long ears, a dragon tail, tentacles, shaggy arms), fur fringes.
The body is one silhouette; eyes are anchors for the face layers
(gen_beasties.py draws the faces). Inspired by printable monster-silhouette
sheets; no design copied.
"""
import math, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
S, W, H = 4, 400, 520

def cubic(p0, p1, p2, p3, t):
    u = 1 - t
    return (u**3*p0[0] + 3*u*u*t*p1[0] + 3*u*t*t*p2[0] + t**3*p3[0], u**3*p0[1] + 3*u*u*t*p1[1] + 3*u*t*t*p2[1] + t**3*p3[1])

class B:
    def __init__(s, seed=1):
        s.m = Image.new('L', (W*S, H*S), 0); s.d = ImageDraw.Draw(s.m); s.eyes = []; s.arms = []; s.bobbles = []; s.rnd = random.Random(seed)
    def poly(s, pts): s.d.polygon([(x*S, y*S) for x, y in pts], fill=255)
    def circ(s, x, y, r): s.d.ellipse([(x-r)*S, (y-r)*S, (x+r)*S, (y+r)*S], fill=255)
    def body(s, cx, cy, rx, ry, bell=0.0, lump=0.04, fur=None, furamp=9, furn=46, skirt=0, skirtn=5, top=0.0):
        """Polar outline. bell widens the bottom, top narrows the top; fur: list of
        (a0, a1) angle ranges (degrees, 0 = right, 90 = down) with a jagged fringe;
        skirt: wavy lobes hanging below (a ghost)."""
        ph = [s.rnd.uniform(0, 6.3) for _ in range(3)]
        pts = []
        for i in range(720):
            a = i / 720 * 2*math.pi
            c, si = math.cos(a), math.sin(a)
            k = 1 + lump*(math.sin(3*a + ph[0]) + 0.6*math.sin(5*a + ph[1]))
            x = rx*c*k*(1 + bell*max(0, si) - top*max(0, -si))
            y = ry*si*k
            deg = math.degrees(a) % 360
            if fur:
                for a0, a1 in fur:
                    if a0 <= deg <= a1 or (a0 > a1 and (deg >= a0 or deg <= a1)):
                        saw = (i * furn / 720) % 1
                        amp = furamp*(0.6 + 0.4*math.sin(i*0.37 + ph[2]))
                        x += c*amp*(1 - saw)**1.6; y += si*amp*(1 - saw)**1.6
            if skirt and si > 0.15:
                y += skirt*max(0, si - 0.15)*(0.5 + 0.5*math.cos(skirtn*a*2))
            pts.append((cx + x, cy + y))
        s.poly(pts)
        s.c = (cx, cy, rx, ry)
    def edge(s, deg, inset=6):
        cx, cy, rx, ry = s.c; a = math.radians(deg)
        return (cx + (rx - inset)*math.cos(a), cy + (ry - inset)*math.sin(a))
    def noodle(s, p0, p1, p2, p3, r0, r1, n=90):
        for i in range(n+1):
            x, y = cubic(p0, p1, p2, p3, i/n); s.circ(x, y, max(2.2, r0 + (r1-r0)*i/n))
    def claw(s, x, y, ang, k=1.0):
        for a in (-0.75, -0.1, 0.55):
            aa = ang + a
            s.noodle((x, y), (x+math.cos(aa)*6*k, y+math.sin(aa)*6*k), (x+math.cos(aa+0.25)*12*k, y+math.sin(aa+0.25)*12*k), (x+math.cos(aa+0.45)*17*k, y+math.sin(aa+0.45)*17*k), 3.6*k, 1.6, 16)
    def arms2(s, deg, length=1.0, r0=7, r1=4.5, claw=1.0, inset=10):
        """A pair of arms at deg up from the sides. Not drawn here: the app
        draws them (lib/kids/beastie_arms.dart), held as the feeling is."""
        for side, d in ((-1, 180 + deg), (1, 360 - deg)):
            x, y = s.edge(d, inset)
            s.arms.append(dict(x=round(x, 1), y=round(y, 1), side=side, r0=r0, r1=r1, length=length, claw=claw))
    def stubby(s, x, ytop, d, h=46, w=17, foot=1.0):
        s.d.rounded_rectangle([(x-w)*S, ytop*S, (x+w)*S, (ytop+h)*S], radius=w*S, fill=255)
        fy = ytop + h
        s.d.ellipse([(x-w*1.1 + d*4)*S, (fy-11)*S, (x+w*1.35*foot + d*10)*S, (fy+7)*S], fill=255)
    def tentacle(s, x, ytop, d, length=80, r=9):
        s.noodle((x, ytop), (x+d*18, ytop+length*0.4), (x-d*14, ytop+length*0.7), (x+d*16, ytop+length), r, 3)
    def horn_curl(s, x, y, d, size=1.0):
        # a thick horn rising then curling outwards into a hook
        pts = [(x, y), (x+d*4*size, y-30*size), (x+d*2*size, y-58*size), (x+d*16*size, y-70*size),
               (x+d*34*size, y-70*size), (x+d*40*size, y-55*size), (x+d*30*size, y-45*size)]
        for i in range(len(pts)-1):
            r0 = 12*size*(1 - i/len(pts))+3; r1 = 12*size*(1 - (i+1)/len(pts))+3
            a, b = pts[i], pts[i+1]
            s.noodle(a, a, b, b, r0, r1, 20)
    def hair(s, cx, y, w):
        """The app icon's hairline (user): a crown of five chunky, uneven
        spikes, w wide each side of cx, standing on y (inside the head)."""
        tips = [(-0.97, 0.32), (-0.56, 0.68), (-0.02, 0.84), (0.54, 0.7), (0.97, 0.34)]
        dips = [(-1, 0), (-0.68, 0.16), (-0.24, 0.25), (0.22, 0.25), (0.67, 0.16), (1, 0)]
        pts = [(-0.92, -0.35)]
        for i, t in enumerate(tips): pts += [dips[i], t]
        pts += [dips[-1], (0.92, -0.35)]
        s.poly([(cx + px*w, y - py*w*1.45) for px, py in pts])
    def pigtail(s, x, y, d, k=1.0):
        """Out at 45 degrees from a bobble, a bunch of three
        strands flopping over at their ends (user)."""
        at = lambda px, py: (x + d*px*k, y + py*k)
        s.noodle(at(-10, 10), at(-4, 4), at(0, 0), at(6, -6), 8*k, 6*k, 20)
        s.circ(*at(9, -9), 12*k); s.bobbles.append([round(at(9, -9)[0], 1), round(at(9, -9)[1], 1), 12*k])   # (coloured by the app)
        s.noodle(at(16, -16), at(20, -20), at(24, -24), at(28, -28), 6*k, 13*k, 20)
        for c1, c2, end, r in (((44, -50), (84, -76), (100, -14), 15), ((42, -44), (76, -62), (84, 2), 17), ((40, -36), (62, -46), (66, 8), 15)):
            s.noodle(at(26, -26), at(*c1), at(*c2), at(*end), r*k, 4*k)
    def horn(s, x, y, d, size=1.0):
        s.noodle((x, y), (x+d*14*size, y-24*size), (x+d*30*size, y-36*size), (x+d*42*size, y-62*size), 15*size, 2)
    def wing(s, x, y, d, size=1.0):
        tip = (x + d*120*size, y - 40*size)
        pts = [(x, y+10), (x + d*40*size, y - 45*size), tip]
        # scalloped trailing edge back to the body
        for i in range(1, 4):
            t = i/4
            px, py = tip[0] + (x - tip[0])*t, tip[1] + (y+30 - tip[1])*t
            pts += [(px + d*8, py + 26*size), (px, py)]
        pts.append((x, y+30))
        s.poly(pts)
    def stalk_eye(s, x, y, ex, ey, r=14):
        s.noodle((x, y), (x, y + (ey-y)*0.5), (ex, ey + 18), (ex, ey), 5, 4)
        s.circ(ex, ey, r + 3); s.eyes.append((ex, ey, r))
    def drips(s, xs, ybase):
        for x, L in xs:
            s.noodle((x, ybase-10), (x, ybase), (x+1, ybase+L*0.6), (x, ybase+L), 9, 9)
    def eye(s, x, y, r): s.eyes.append((x, y, r))
    def mask(s):
        """The melted silhouette (L, supersampled)."""
        m = s.m.filter(ImageFilter.GaussianBlur(1.6*S))
        a = np.clip((np.array(m).astype(np.float32) - 110)*18, 0, 255).astype(np.uint8)
        return Image.fromarray(a)
    def render(s, colour):
        m = s.m.filter(ImageFilter.GaussianBlur(1.6*S))
        a = np.clip((np.array(m).astype(np.float32) - 110)*18, 0, 255).astype(np.uint8)
        img = Image.new('RGBA', (W*S, H*S), (0, 0, 0, 0))
        img.paste(Image.new('RGBA', (W*S, H*S), colour + (255,)), (0, 0), Image.fromarray(a))
        d = ImageDraw.Draw(img)
        for x, y, r in s.eyes:
            d.ellipse([(x-r)*S, (y-r)*S, (x+r)*S, (y+r)*S], fill=(255, 255, 255, 255))
            pr = r*0.48; d.ellipse([(x-pr+r*0.18)*S, (y-pr+r*0.12)*S, (x+pr+r*0.18)*S, (y+pr+r*0.12)*S], fill=colour + (255,))
        return img.resize((W, H), Image.LANCZOS)

def fuzzhorn():   # big fur ball, curly horns, thin waving arms, stubby legs
    b = B(1); b.body(200, 270, 112, 118, fur=[(0, 360)], furamp=10)
    b.horn_curl(150, 180, -1, 1.0); b.horn_curl(250, 180, 1, 1.0)
    b.arms2(8, 1.1)
    b.stubby(160, 370, -1); b.stubby(240, 370, 1)
    b.eye(172, 250, 22); b.eye(228, 250, 22); return b
def batling():    # round furry body, bat wings, tiny legs
    b = B(2); b.body(200, 300, 95, 100, fur=[(200, 340)], furamp=8)
    b.wing(130, 250, -1); b.wing(270, 250, 1)
    b.horn(170, 215, -1, 0.5); b.horn(230, 215, 1, 0.5)
    b.stubby(172, 385, -1, h=40, w=12); b.stubby(228, 385, 1, h=40, w=12)
    b.eye(178, 280, 18); b.eye(222, 280, 18); return b
def drippy():     # tall egg melting into drips, three little horns, one big eye
    b = B(3); b.body(200, 260, 92, 128, bell=0.05, top=0.1)
    for x, d, k in ((165, -1, 0.45), (200, 1, 0.55), (235, 1, 0.45)):
        b.horn(x, 145, d if x != 200 else 0.2, k)
    b.drips([(135, 100), (162, 125), (192, 92), (222, 135), (250, 108), (270, 80)], 330)
    b.arms2(5, 1.05)
    b.eye(200, 230, 34); return b
def bunny():      # tall rounded body, long ears, furry sides, big feet
    b = B(6); b.body(200, 285, 92, 118, fur=[(150, 210), (330, 30)], furamp=9)
    b.noodle((170, 185), (155, 140), (140, 95), (148, 60), 22, 14); b.noodle((230, 185), (245, 140), (262, 95), (255, 60), 22, 14)
    b.arms2(-5, 0.95, 10, 7)
    b.stubby(168, 385, -1, h=40, w=16, foot=1.4); b.stubby(232, 385, 1, h=40, w=16, foot=1.4)
    b.eye(180, 245, 17); b.eye(220, 245, 17); return b
def dragon():     # pear body leaning, spiky tail, claws up, horns
    b = B(7); b.body(195, 295, 100, 110, bell=0.25, top=0.2)
    b.horn(160, 200, -1, 0.8); b.horn(225, 200, 1, 0.8)
    b.noodle((265, 360), (330, 390), (360, 350), (370, 300), 22, 5)
    for t in (0.35, 0.6, 0.82):
        x, y = cubic((265, 360), (330, 390), (360, 350), (370, 300), t)
        b.poly([(x-10, y-6), (x+8, y-34), (x+12, y+2)])
    b.arms2(12)
    b.stubby(160, 380, -1, h=46, w=17, foot=1.3); b.stubby(230, 380, 1, h=46, w=17, foot=1.3)
    b.eye(178, 245, 18); b.eye(218, 245, 18); return b
def squid():      # furry ball on tentacles, antenna
    b = B(8); b.body(200, 240, 105, 98, fur=[(0, 360)], furamp=8, furn=60)
    b.noodle((200, 150), (195, 110), (215, 90), (235, 75), 5, 4); b.circ(238, 72, 11)
    for x, d, L in ((140, -1, 120), (175, 1, 140), (215, -1, 140), (255, 1, 120)):
        b.tentacle(x, 315, d, L, 11)
    b.arms2(0, 0.95)
    b.eye(175, 230, 20); b.eye(225, 230, 20); return b
def yeti():       # tall, long furry arms hanging, short legs, curly horns
    b = B(9); b.body(200, 250, 92, 140, fur=[(110, 250), (290, 70)], furamp=7, top=0.15)
    b.horn_curl(165, 130, -1, 0.85); b.horn_curl(235, 130, 1, 0.85)
    b.arms2(20, 1.4, 21, 14, 1.4, inset=14)
    b.stubby(172, 378, -1, h=56, w=19, foot=1.2); b.stubby(228, 378, 1, h=56, w=19, foot=1.2)
    b.eye(182, 190, 14); b.eye(218, 190, 14); return b

def spiky():      # the app icon's: a shock of hair, furry sides, big eyes
    b = B(11); b.body(200, 288, 104, 108, bell=0.12, fur=[(140, 220), (320, 40)], furamp=9)
    b.hair(200, 206, 82)
    b.arms2(6, 1.05, 8.5, 6, 1.1)
    b.stubby(164, 376, -1, foot=1.2); b.stubby(236, 376, 1, foot=1.2)
    b.eye(172, 268, 22); b.eye(228, 268, 22); return b

def pigtails():   # a smooth pear with two floppy pigtails, big feet
    b = B(12); b.body(200, 285, 92, 112, bell=0.2, top=0.08, lump=0.02)
    b.pigtail(146, 194, -1); b.pigtail(254, 194, 1)
    b.arms2(0, 1.0, 7, 5)
    b.stubby(166, 378, -1, foot=1.4, w=16); b.stubby(234, 378, 1, foot=1.4, w=16)
    b.eye(174, 262, 20); b.eye(226, 262, 20); return b


# id, design, colour (deep, so white eyes and felt-tips show)
CAST = [
    # mid-tones (user): they read against the dark space sky with a rim glow,
    # and the white eyes and felt-tips still show
    ('fuzz', fuzzhorn, '#5B4B8A'), ('bat', batling, '#7A4E9E'), ('drip', drippy, '#3E7F86'),
    ('bunny', bunny, '#4F6FA8'), ('dragon', dragon, '#A0525E'), ('squid', squid, '#3F8C7A'),
    ('yeti', yeti, '#8A6A45'), ('spiky', spiky, '#C2743B'),
    ('pigtails', pigtails, '#B4527F'),
]
