# Silhouette beasties: soft parts drawn as a mask, melted together (blur +
# threshold, so every join flows), then eyes and mouth cut out of the shape.
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
S = 4                      # supersample
W, H = 400, 520

def bez(p0, p1, p2, n=60):
    return [((1-t)**2*p0[0] + 2*(1-t)*t*p1[0] + t*t*p2[0], (1-t)**2*p0[1] + 2*(1-t)*t*p1[1] + t*t*p2[1]) for t in (i/n for i in range(n+1))]

class Beast:
    def __init__(self):
        self.mask = Image.new('L', (W*S, H*S), 0)
        self.d = ImageDraw.Draw(self.mask)
        self.feat = []          # (kind, args) drawn after melting
    def ell(self, cx, cy, rx, ry, rot=0):
        pts = []
        for i in range(72):
            a = i / 72 * 2 * math.pi
            x, y = rx * math.cos(a), ry * math.sin(a)
            c, s = math.cos(rot), math.sin(rot)
            pts.append(((cx + x*c - y*s)*S, (cy + x*s + y*c)*S))
        self.d.polygon(pts, fill=255)
    def blob(self, pts):
        # a smooth closed shape through pts (Catmull-Rom)
        out = []
        n = len(pts)
        for i in range(n):
            p0, p1, p2, p3 = pts[i-1], pts[i], pts[(i+1) % n], pts[(i+2) % n]
            for k in range(16):
                t = k / 16
                t2, t3 = t*t, t*t*t
                x = 0.5*((2*p1[0]) + (-p0[0]+p2[0])*t + (2*p0[0]-5*p1[0]+4*p2[0]-p3[0])*t2 + (-p0[0]+3*p1[0]-3*p2[0]+p3[0])*t3)
                y = 0.5*((2*p1[1]) + (-p0[1]+p2[1])*t + (2*p0[1]-5*p1[1]+4*p2[1]-p3[1])*t2 + (-p0[1]+3*p1[1]-3*p2[1]+p3[1])*t3)
                out.append((x*S, y*S))
        self.d.polygon(out, fill=255)
    def limb(self, p0, ctrl, p1, r0, r1):
        pts = bez(p0, ctrl, p1, 80)
        for i, (x, y) in enumerate(pts):
            r = max(3.5, r0 + (r1 - r0) * i / (len(pts) - 1)) * S
            self.d.ellipse([x*S - r, y*S - r, x*S + r, y*S + r], fill=255)
    def foot(self, x, y, dirx=1, size=9):
        self.ell(x + dirx*size*0.6, y, size*1.15, size*0.55)
    def hand(self, x, y, ang, size=7):
        # three little fingers fanning out
        for k in (-0.55, 0, 0.55):
            a = ang + k
            self.limb((x, y), (x + math.cos(a)*size*0.6, y + math.sin(a)*size*0.6), (x + math.cos(a)*size*1.3, y + math.sin(a)*size*1.3), 3.2, 2.6)
    def arm(self, sh, el, wr, r0, r1, r2, hand_ang, hand=8):
        # upper arm to the elbow, a slight bulge there, lower arm to the wrist
        mid1 = ((sh[0]+el[0])/2, (sh[1]+el[1])/2)
        mid2 = ((el[0]+wr[0])/2, (el[1]+wr[1])/2)
        self.limb(sh, mid1, el, r0, r1)
        self.ell(el[0], el[1], r1*1.05, r1*1.05)
        self.limb(el, mid2, wr, r1, r2)
        self.hand(wr[0], wr[1], hand_ang, hand)
    def leg(self, hip, knee, ankle, r0, r1, r2, dirx=1, size=9):
        self.limb(hip, ((hip[0]+knee[0])/2, (hip[1]+knee[1])/2), knee, r0, r1)
        self.limb(knee, ((knee[0]+ankle[0])/2, (knee[1]+ankle[1])/2), ankle, r1, r2)
        self.foot(ankle[0], ankle[1]+4, dirx, size)
    def eye(self, cx, cy, rx, ry, look=(0, 0), pupil=0.42, lid=None, lidtilt=0):
        self.feat.append(('eye', (cx, cy, rx, ry, look, pupil, lid, lidtilt)))
    def mouth(self, pts, teeth=()):
        self.feat.append(('mouth', (pts, teeth)))
    def render(self, ink=(28, 27, 34), bg=None):
        m = self.mask.filter(ImageFilter.GaussianBlur(3*S))
        a = np.array(m).astype(np.float32)
        a = np.clip((a - 100) * 24, 0, 255).astype(np.uint8)   # melt, then a crisp edge
        sil = Image.fromarray(a)
        img = Image.new('RGBA', (W*S, H*S), bg or (0, 0, 0, 0))
        col = Image.new('RGBA', (W*S, H*S), ink + (255,))
        img.paste(col, (0, 0), sil)
        d = ImageDraw.Draw(img)
        inkc = ink + (255,)
        for kind, args in self.feat:
            if kind == 'eye':
                cx, cy, rx, ry, look, pupil, lid, tilt = args
                d.ellipse([(cx-rx)*S, (cy-ry)*S, (cx+rx)*S, (cy+ry)*S], fill=(255, 255, 255, 255))
                pr = min(rx, ry) * pupil
                px, py = cx + look[0]*rx*0.55, cy + look[1]*ry*0.55
                d.ellipse([(px-pr)*S, (py-pr)*S, (px+pr)*S, (py+pr)*S], fill=inkc)
                if lid is not None:   # a heavy lid: covers the top of the eye down to lid (0..1)
                    y0 = cy - ry - 2
                    yl = cy - ry + 2*ry*lid
                    d.polygon([((cx-rx-2)*S, y0*S), ((cx+rx+2)*S, y0*S), ((cx+rx+2)*S, (yl - tilt)*S), ((cx-rx-2)*S, (yl + tilt)*S)], fill=inkc)
            if kind == 'mouth':
                pts, teeth = args
                d.polygon([(x*S, y*S) for x, y in pts], fill=(255, 255, 255, 255))
                for t in teeth:
                    d.polygon([(x*S, y*S) for x, y in t], fill=inkc)
        return img.resize((W, H), Image.LANCZOS)

# ---------------------------------------------------------------- the cast
# Grit is the template: a big readable body, long arms with an elbow, legs
# with a knee, and a face with attitude.
def grit():   # hunched, long dangling arms, heavy lids, underbite fangs
    b = Beast()
    b.blob([(150, 170), (205, 120), (265, 140), (290, 220), (285, 330), (240, 380), (170, 385), (125, 340), (118, 250)])
    b.ell(230, 150, 50, 42, -0.3)
    b.arm((138, 220), (100, 320), (112, 432), 17, 10, 6, 1.7, 9)
    b.arm((282, 225), (322, 320), (306, 432), 17, 10, 6, 1.4, 9)
    b.leg((178, 372), (166, 425), (172, 474), 11, 8, 6, -1)
    b.leg((236, 372), (250, 425), (240, 474), 11, 8, 6, 1)
    b.eye(215, 140, 13, 11, look=(0.6, 0.3), lid=0.45, lidtilt=-2)
    b.eye(250, 136, 13, 11, look=(0.6, 0.3), lid=0.45, lidtilt=2)
    b.mouth([(205, 178), (268, 170), (262, 186), (212, 192)], teeth=[[(214, 192), (220, 178), (226, 191)], [(252, 186), (258, 172), (263, 185)]])
    return b
def snark():  # lanky, long neck, one big side-eye, lopsided smirk
    b = Beast()
    b.blob([(160, 270), (205, 240), (250, 260), (268, 330), (258, 400), (205, 418), (158, 400), (146, 335)])
    b.limb((205, 255), (192, 190), (214, 128), 20, 22)
    b.ell(222, 110, 42, 35, 0.2)
    b.limb((238, 84), (258, 44), (288, 34), 6, 3); b.ell(292, 33, 7, 7)
    b.arm((158, 290), (110, 330), (118, 410), 12, 8, 5, 1.7, 8)
    b.arm((256, 292), (300, 250), (296, 190), 12, 8, 5, -1.5, 8)
    b.leg((185, 405), (176, 445), (180, 480), 9, 7, 5, -1)
    b.leg((230, 405), (240, 445), (234, 480), 9, 7, 5, 1)
    b.eye(226, 104, 20, 17, look=(-0.9, 0.1), pupil=0.38, lid=0.38, lidtilt=-3)
    b.mouth([(205, 131), (240, 127), (252, 118), (246, 133), (210, 138)], teeth=[[(232, 129), (236, 136), (240, 128)]])
    return b
def bolt():   # wired: spiky head on a body, wide stance, big grin, pin pupils
    b = Beast()
    b.ell(205, 150, 62, 50)                                          # head
    for x, h, lean in ((158, 50, -0.4), (185, 68, -0.15), (210, 76, 0.05), (236, 64, 0.25), (258, 46, 0.5)):
        b.limb((x, 120), (x + lean*25, 120 - h*0.6), (x + lean*50, 120 - h), 13, 2)
    b.blob([(160, 190), (250, 190), (280, 270), (270, 350), (205, 375), (140, 350), (130, 270)])   # body
    b.arm((150, 225), (95, 225), (70, 165), 13, 9, 5, -1.7, 9)
    b.arm((262, 225), (318, 225), (342, 165), 13, 9, 5, -1.4, 9)
    b.leg((170, 352), (138, 410), (122, 470), 11, 8, 6, -1)
    b.leg((240, 352), (272, 410), (288, 470), 11, 8, 6, 1)
    b.eye(184, 140, 16, 16, pupil=0.2); b.eye(228, 140, 16, 16, pupil=0.2, look=(0.2, 0))
    b.mouth([(165, 172), (247, 172), (236, 196), (176, 196)],
            teeth=[[(172 + 12*i, 172), (178 + 12*i, 182), (184 + 12*i, 172)] for i in range(6)])
    return b
def mope():   # slumped pear, droopy ears, half-shut eyes, flat mouth
    b = Beast()
    b.blob([(175, 160), (230, 160), (262, 230), (295, 340), (270, 400), (135, 400), (110, 340), (142, 230)])
    b.limb((180, 175), (130, 165), (95, 220), 14, 8)
    b.limb((225, 175), (275, 165), (310, 220), 14, 8)
    b.arm((132, 290), (104, 350), (112, 425), 12, 8, 5, 1.7, 8)
    b.arm((276, 290), (304, 350), (296, 425), 12, 8, 5, 1.4, 8)
    b.leg((172, 395), (166, 440), (168, 476), 10, 7, 6, -1)
    b.leg((234, 395), (240, 440), (238, 476), 10, 7, 6, 1)
    b.eye(182, 225, 14, 12, look=(0, 0.5), lid=0.62); b.eye(225, 225, 14, 12, look=(0, 0.5), lid=0.62)
    b.mouth([(185, 265), (222, 265), (222, 270), (185, 270)])
    return b
def brawn():  # all shoulders, fists on hips, scowl
    b = Beast()
    b.blob([(95, 175), (150, 145), (260, 145), (315, 175), (305, 250), (262, 330), (205, 352), (148, 330), (105, 250)])
    b.ell(205, 138, 38, 30)
    b.arm((108, 190), (58, 250), (112, 300), 24, 15, 11, 0.4, 10)
    b.arm((302, 190), (352, 250), (298, 300), 24, 15, 11, 2.7, 10)
    b.leg((180, 340), (172, 388), (176, 430), 13, 10, 8, -1, 11)
    b.leg((230, 340), (238, 388), (234, 430), 13, 10, 8, 1, 11)
    b.eye(188, 134, 11, 10, lid=0.45, lidtilt=4); b.eye(222, 134, 11, 10, lid=0.45, lidtilt=-4)
    b.mouth([(185, 160), (225, 160), (222, 170), (188, 170)], teeth=[[(195, 160), (205, 170), (215, 160)]])
    return b
def wisp():   # floaty, tapering body, curling antennae, wide eyes
    b = Beast()
    b.blob([(200, 110), (258, 130), (275, 210), (258, 300), (232, 370), (205, 405), (180, 370), (150, 300), (130, 210), (145, 130)])
    b.limb((175, 122), (150, 62), (110, 67), 6, 3); b.ell(104, 70, 9, 9)
    b.limb((225, 122), (250, 62), (290, 67), 6, 3); b.ell(296, 70, 9, 9)
    b.arm((140, 230), (92, 262), (70, 220), 10, 7, 4, -2.2, 8)
    b.arm((265, 230), (312, 262), (334, 220), 10, 7, 4, -0.9, 8)
    b.leg((192, 390), (178, 430), (178, 470), 8, 6, 5, -1, 8)
    b.leg((218, 390), (230, 430), (230, 470), 8, 6, 5, 1, 8)
    b.eye(178, 180, 22, 25, pupil=0.3, look=(0.2, -0.2)); b.eye(226, 180, 22, 25, pupil=0.3, look=(0.2, -0.2))
    b.mouth([(195, 228), (210, 228), (208, 240), (197, 240)])
    return b
def chomp():  # a horned head that is mostly jaw, on a stocky body
    b = Beast()
    b.ell(205, 140, 85, 62)                                          # head
    b.limb((140, 100), (118, 62), (130, 40), 11, 4); b.limb((270, 100), (292, 62), (280, 40), 11, 4)
    b.blob([(150, 185), (260, 185), (285, 270), (272, 350), (205, 372), (138, 350), (125, 270)])
    b.arm((140, 225), (92, 285), (90, 360), 14, 10, 6, 1.6, 9)
    b.arm((270, 225), (318, 285), (320, 360), 14, 10, 6, 1.5, 9)
    b.leg((172, 352), (162, 405), (166, 452), 12, 9, 7, -1, 10)
    b.leg((238, 352), (248, 405), (244, 452), 12, 9, 7, 1, 10)
    b.eye(178, 108, 10, 10, look=(0.5, 0)); b.eye(232, 108, 10, 10, look=(0.5, 0))
    b.mouth([(145, 135), (265, 135), (252, 182), (158, 182)],
            teeth=[[(152 + 16*i, 135), (160 + 16*i, 150), (168 + 16*i, 135)] for i in range(7)] +
                  [[(166 + 16*i, 182), (174 + 16*i, 168), (182 + 16*i, 182)] for i in range(5)])
    return b
def sly():    # cat ears, curling tail, sideways slit eyes, smug grin
    b = Beast()
    b.blob([(150, 195), (200, 165), (255, 190), (278, 280), (262, 372), (200, 398), (142, 372), (126, 280)])
    b.limb((165, 185), (150, 145), (140, 115), 18, 3); b.limb((240, 185), (255, 145), (268, 115), 18, 3)
    b.limb((262, 360), (340, 380), (335, 290), 10, 4); b.limb((335, 290), (330, 255), (305, 262), 4, 2)
    b.arm((132, 270), (92, 320), (108, 380), 12, 8, 5, 1.2, 8)
    b.arm((272, 268), (312, 240), (300, 185), 12, 8, 5, -1.7, 8)
    b.leg((176, 388), (166, 432), (168, 474), 10, 7, 6, -1)
    b.leg((228, 388), (238, 432), (234, 474), 10, 7, 6, 1)
    b.eye(180, 240, 16, 9, look=(0.9, 0), pupil=0.55); b.eye(225, 240, 16, 9, look=(0.9, 0), pupil=0.55)
    b.mouth([(178, 280), (238, 270), (230, 287), (190, 291)], teeth=[[(196, 279), (201, 288), (206, 278)]])
    return b

CAST = [('grit', 'Grit', grit), ('snark', 'Snark', snark), ('bolt', 'Bolt', bolt), ('mope', 'Mope', mope),
        ('brawn', 'Brawn', brawn), ('wisp', 'Wisp', wisp), ('chomp', 'Chomp', chomp), ('sly', 'Sly', sly)]
