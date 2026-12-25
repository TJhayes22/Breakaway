"""Breakaway: concept drawings of the faces (docs/COSMETICS_PLAN.md section 4). Looks only, nothing is uploaded.

  python tools/art_faces.py          draws assets/character/faces/<id>.png (clear background); add ids to draw only those
  blender -b assets/character/loose/loose.blend -P tools/blender/preview_faces.py
  python tools/art_faces.py game     the pictures the game uses, in faces/game (animation frames, glow masks)
  python tools/art_faces.py sheet    puts the renders on one page, sheet.png

The face piece wraps around the head and is about 1.7 times as wide as it is tall, so faces are
drawn on a 1700 x 1000 canvas and squeezed into a square picture.
"""
import math
import os
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "assets", "character", "faces")
W, H, SS = 1700, 1000, 2
INK = (12, 12, 16, 255)
WHITE = (250, 250, 250, 255)
LX, RX, EY = 612, 1088, 380  # the eyes

# id, name, group, the idea
FACES = [
    ("default", "Classic", "Free", "The one everybody has now"),
    ("game_face", "Game Face", "Free", "Brows down, not here to chat"),
    ("smirk", "Smirk", "Free", "Knows where the shot is going"),
    ("sleepy", "6 AM Practice", "Free", "Technically awake"),
    ("lost_tooth", "Lost a Tooth", "Uncommon", "Proud of the gap, and the bandage"),
    ("cocoa", "Cocoa Mustache", "Uncommon", "Caught straight from the snack bar"),
    ("brain_freeze", "Brain Freeze", "Uncommon", "Drank the slushie too fast"),
    ("playoff_beard", "Playoff Beard", "Uncommon", "Can't shave until the season ends"),
    ("took_a_puck", "Took a Puck", "Rare", "Big shiner, seeing spirals, still playing"),
    ("nacho_thief", "Nacho Thief", "Rare", "The evidence is all over their face"),
    ("scoreboard", "Scoreboard", "Epic", "A face made of scoreboard bulbs. It blinks"),
    ("cold_fire", "Cold Fire", "Legendary", "Burning blue eyes. The flames move"),
]


class Pen:
    def __init__(self):
        self.im = Image.new("RGBA", (W * SS, H * SS), (0, 0, 0, 0))

    def _on(self, draw, color):  # shapes blend over what's there, also see-through ones
        layer = Image.new("L", self.im.size, 0)
        draw(ImageDraw.Draw(layer))
        self.paste(layer, color)

    def paste(self, mask, color):
        solid = Image.new("RGBA", self.im.size, color[:3] + (255,))
        solid.putalpha(mask.point(lambda v: v * color[3] // 255))
        self.im = Image.alpha_composite(self.im, solid)

    def oval(self, x, y, rx, ry, color):
        self._on(lambda d: d.ellipse([(x - rx) * SS, (y - ry) * SS, (x + rx) * SS, (y + ry) * SS], fill=255), color)

    def poly(self, pts, color):
        self._on(lambda d: d.polygon([(x * SS, y * SS) for x, y in pts], fill=255), color)

    def line(self, pts, width, color=INK):
        r = width * SS / 2

        def draw(d):
            for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
                d.line([x0 * SS, y0 * SS, x1 * SS, y1 * SS], fill=255, width=int(2 * r))
            for x, y in pts:
                d.ellipse([x * SS - r, y * SS - r, x * SS + r, y * SS + r], fill=255)
        self._on(draw, color)

    def shape(self, pts, color, edge=22, edge_color=INK):  # filled, with an outline
        self.poly(pts, color)
        self.line(pts + pts[:1], edge, edge_color)

    def eye(self, x, y=EY, rx=88, ry=92):
        self.oval(x, y, rx, ry, INK)
        self.oval(x + rx * 0.3, y - ry * 0.4, rx * 0.3, ry * 0.26, WHITE)

    def spin(self, x, y, w, h, deg, color, r=20):  # a turned rounded bar
        a = math.radians(deg)
        k = (w - h) / 2
        self.line([(x - k * math.cos(a), y - k * math.sin(a)), (x + k * math.cos(a), y + k * math.sin(a))], h, color)

    def save(self, name):
        self.im.resize((1024, 1024), Image.LANCZOS).save(os.path.join(OUT, name + ".png"))


def curve(p0, p1, p2, n=40):  # quadratic bezier
    return [tuple((1 - t) ** 2 * a + 2 * t * (1 - t) * b + t * t * c for a, b, c in zip(p0, p1, p2)) for t in (i / n for i in range(n + 1))]


def bandage(p, x, y, deg, size=1.0):
    p.spin(x, y, 230 * size, 84 * size, deg, (150, 100, 66, 255))
    p.spin(x, y, 212 * size, 66 * size, deg, (233, 180, 132, 255))
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    q = 30 * size
    p.poly([(x + c * u - s * v, y + s * u + c * v) for u, v in ((-q, -q), (q, -q), (q, q), (-q, q))], (250, 214, 176, 255))


def default(p):
    p.eye(LX)
    p.eye(RX)
    p.line(curve((640, 672), (850, 800), (1060, 672)), 32)


def game_face(p):
    p.eye(LX, 410)
    p.eye(RX, 410)
    p.line([(470, 262), (748, 352)], 58)
    p.line([(1230, 262), (952, 352)], 58)
    p.line(curve((690, 742), (850, 690), (1010, 742)), 34)


def smirk(p):
    p.eye(LX)
    p.eye(RX)
    p.line(curve((480, 262), (610, 232), (740, 280)), 44)
    p.line(curve((960, 232), (1100, 130), (1222, 206)), 44)
    p.line(curve((690, 740), (940, 790), (1090, 628)), 34)
    p.line(curve((1052, 610), (1096, 606), (1124, 650)), 26)


def sleepy(p):
    for x in (LX, RX):
        p.oval(x, 398, 92, 80, INK)
        p.poly([(x - 110, 300), (x + 110, 300), (x + 110, 398), (x - 110, 398)], (0, 0, 0, 0))
        half = Image.new("L", p.im.size, 255)  # wipe the top half: the eyelid is skin
        ImageDraw.Draw(half).rectangle([(x - 110) * SS, 280 * SS, (x + 110) * SS, 398 * SS], fill=0)
        p.im.putalpha(ImageChops.multiply(p.im.getchannel("A"), half))
        p.line([(x - 104, 398), (x + 104, 398)], 32)
        p.line(curve((x - 74, 522), (x, 556), (x + 74, 522)), 18, (60, 30, 60, 130))
    p.oval(860, 730, 62, 50, INK)
    p.line([(914, 752), (934, 830)], 26, (150, 205, 245, 235))
    p.oval(934, 842, 24, 30, (150, 205, 245, 235))


def grin(p, x0, x1, top, deep, teeth, missing=()):
    """An open smile with a row of teeth."""
    low = curve((x0, top), ((x0 + x1) / 2, top + deep * 2), (x1, top))
    up = curve((x1, top), ((x0 + x1) / 2, top + 46), (x0, top))
    p.shape(low + up, (92, 22, 32, 255), 30)
    mask = Image.new("L", p.im.size, 0)
    d = ImageDraw.Draw(mask)
    step = (x1 - x0) / teeth
    for i in range(teeth):
        if i not in missing:
            d.rounded_rectangle([(x0 + i * step + 4) * SS, (top - 20) * SS, (x0 + (i + 1) * step - 4) * SS, (top + deep * 0.56) * SS], 16 * SS, fill=255)
    inside = Image.new("L", p.im.size, 0)
    ImageDraw.Draw(inside).polygon([(x * SS, y * SS) for x, y in low + up], fill=255)
    p.paste(ImageChops.multiply(mask, inside), WHITE)
    p.line(low + up + low[:1], 26)


def lost_tooth(p):
    p.eye(LX, 360)
    p.eye(RX, 360)
    grin(p, 560, 1140, 610, 118, 6, missing=(3,))
    bandage(p, 1330, 560, -28)


def cocoa(p):
    p.line(curve((520, 410), (612, 280), (704, 410)), 40)  # happy closed eyes
    p.line(curve((996, 410), (1088, 280), (1180, 410)), 40)
    brown, dark = (112, 62, 34, 255), (78, 40, 22, 255)
    top = curve((560, 690), (640, 540), (850, 606)) + curve((850, 606), (1060, 540), (1140, 690))
    low = curve((1140, 690), (1000, 720), (850, 672)) + curve((850, 672), (700, 720), (560, 690))
    p.shape(top + low, brown, 16, dark)
    for x, y, h in ((640, 700, 48), (1046, 704, 72)):  # drips
        p.line([(x, y), (x, y + h)], 34, brown)
    p.oval(790, 612, 40, 20, (250, 244, 232, 255))  # marshmallows
    p.oval(930, 626, 32, 18, (250, 244, 232, 255))
    p.line(curve((730, 762), (850, 850), (970, 762)), 32)


def brain_freeze(p):
    cold = Image.new("L", p.im.size, 0)  # blue from the forehead down
    d = ImageDraw.Draw(cold)
    for y in range(0, 560 * SS):
        d.line([0, y, W * SS, y], fill=int(215 * (1 - y / (560 * SS)) ** 0.8))
    side = Image.new("L", p.im.size, 0)
    ImageDraw.Draw(side).ellipse([150 * SS, -700 * SS, 1550 * SS, 600 * SS], fill=255)
    p.paste(ImageChops.multiply(cold, side.filter(ImageFilter.GaussianBlur(70 * SS))), (90, 185, 250, 255))
    p.line([(500, 300), (704, 390), (500, 480)], 42)
    p.line([(1200, 300), (996, 390), (1200, 480)], 42)
    p.shape([(620, 640), (1080, 640), (1110, 700), (1080, 770), (620, 770), (590, 700)], WHITE, 30)
    p.line([(600, 704), (1100, 704)], 16)
    for x in (690, 770, 850, 930, 1010):
        p.line([(x, 650), (x, 760)], 14)
    for cx, cy, r in ((850, 268, 84), (380, 300, 50), (1330, 330, 50)):  # snowflakes
        for k in range(3):
            a = math.radians(30 + 60 * k)
            p.line([(cx - r * math.cos(a), cy - r * math.sin(a)), (cx + r * math.cos(a), cy + r * math.sin(a))], r * 0.2, WHITE)


def playoff_beard(p):
    rng = random.Random(7)
    p.eye(LX, 350)
    p.eye(RX, 350)
    base, light, dark = (110, 62, 30, 255), (152, 92, 48, 255), (72, 38, 18, 255)
    p.poly([(150, 300), (330, 470), (470, 590), (640, 560), (850, 600), (1060, 560), (1230, 590), (1370, 470), (1550, 300), (1700, 300), (1700, 1000), (0, 1000), (0, 300)], base)
    for _ in range(620):  # strands
        x, y = rng.uniform(20, 1680), rng.uniform(420, 990)
        edge = 590 if 470 < x < 1230 else 590 - (470 - x if x < 470 else x - 1230) * 0.9
        if y > edge + 16:
            lean, long = (x - 850) / 850 * 34, rng.uniform(34, 70)
            p.line([(x, y), (x + lean, y + long)], rng.uniform(7, 12), rng.choice((light, dark, dark)))
    for x in range(180, 1540, 34):  # a scruffy top edge
        edge = 590 if 470 < x < 1230 else 590 - (470 - x if x < 470 else x - 1230) * 0.9
        p.line([(x, edge + 26), (x + rng.uniform(-14, 14), edge - rng.uniform(8, 34))], 16, base)
    trim = Image.new("L", p.im.size, 0)  # the beard's own outline, inside the face piece's edges
    d = ImageDraw.Draw(trim)
    d.rectangle([0, 0, W * SS, 440 * SS], fill=255)
    outline = [(850 + 640 * math.copysign(abs(math.cos(a)) ** 0.6, math.cos(a)), 440 + 500 * math.sin(a) ** 0.75) for a in (math.pi * i / 90 for i in range(91))]
    d.polygon([((x + rng.uniform(-16, 16)) * SS, (y + (i % 2) * 34) * SS) for i, (x, y) in enumerate(outline)], fill=255)
    d.polygon([(0, 0), (330 * SS, 0), (210 * SS, 445 * SS), (0, 445 * SS)], fill=0)  # sideburns
    d.polygon([(W * SS, 0), (1370 * SS, 0), (1490 * SS, 445 * SS), (W * SS, 445 * SS)], fill=0)
    p.im.putalpha(ImageChops.multiply(p.im.getchannel("A"), trim))
    p.shape(curve((680, 720), (850, 840), (1020, 720)) + curve((1020, 720), (850, 752), (680, 720)), WHITE, 22)


def took_a_puck(p):
    for r, a in ((190, 70), (165, 90), (138, 120)):  # the shiner
        p.oval(RX, 392, r, r * 0.92, (92, 40, 130, a))
    p.oval(RX + 30, 470, 120, 60, (60, 90, 60, 70))
    p.line(curve((996, 384), (1088, 436), (1180, 384)), 40)
    p.line(curve((1010, 470), (1088, 505), (1166, 470)), 18, (50, 16, 70, 255))
    p.oval(LX, EY, 122, 122, WHITE)  # a spiral eye
    p.line([(LX + 122 * math.cos(t / 30), EY + 122 * math.sin(t / 30)) for t in range(0, 190)], 20)
    p.line([(LX + (6 + 100 * t / 420) * math.cos(t / 24), EY + (6 + 100 * t / 420) * math.sin(t / 24)) for t in range(0, 421, 3)], 20)
    wave = [(620 + i * 4.6, 720 + 26 * math.sin(i / 100 * math.pi * 5)) for i in range(101)]
    p.line(wave, 32)
    bandage(p, 420, 610, 35)
    bandage(p, 420, 610, -55)


def nacho_thief(p):
    for x in (LX, RX):  # looking away, as if nothing happened
        p.oval(x, EY, 116, 112, INK)
        p.oval(x, EY, 92, 88, WHITE)
        p.oval(x + 42, EY - 26, 48, 50, INK)
    p.line(curve((490, 236), (600, 190), (716, 232)), 34)
    p.line(curve((984, 232), (1100, 190), (1210, 236)), 34)
    cheese, deep = (255, 178, 24, 255), (214, 126, 10, 255)
    blob = curve((530, 690), (560, 560), (850, 590)) + curve((850, 590), (1150, 560), (1180, 690)) + curve((1180, 690), (1130, 850), (850, 830)) + curve((850, 830), (560, 850), (530, 690))
    p.shape(blob, cheese, 16, deep)
    for x, y, h in ((612, 780, 90), (1090, 790, 120), (1000, 810, 60)):
        p.line([(x, y), (x, y + h)], 40, cheese)
    p.oval(660, 650, 44, 18, (255, 226, 130, 255))
    p.oval(1290, 590, 32, 26, cheese)
    p.line(curve((640, 690), (850, 760), (1060, 690)), 32)
    chip = [(740, 706), (980, 716), (880, 930)]
    p.shape(chip, (240, 190, 92, 255), 20, (150, 96, 30, 255))
    for x, y in ((830, 760), (900, 780), (868, 840), (800, 736), (930, 742)):
        p.oval(x, y, 10, 8, (170, 104, 36, 255))
    p.oval(1170, 730, 48, 44, (58, 122, 44, 255))  # a jalapeno slice on the cheek
    p.oval(1170, 730, 30, 27, (176, 214, 120, 255))


def scoreboard(p, blink=False):
    p._on(lambda d: d.rounded_rectangle([250 * SS, 180 * SS, 1450 * SS, 905 * SS], 80 * SS, fill=255), (14, 15, 20, 255))
    p._on(lambda d: d.rounded_rectangle([250 * SS, 180 * SS, 1450 * SS, 905 * SS], 80 * SS, outline=255, width=20 * SS), (92, 98, 110, 255))
    art = ["......................",
           "...####........####...",
           "...####........####...",
           "...####........####...",
           "...####........####...",
           "......................",
           "......................",
           "....#............#....",
           "....##..........##....",
           ".....############.....",
           "......##########......",
           "......................"]
    if blink:
        art[1:5] = [art[0], art[0], "...####........####...", art[0]]
    cell, x0, y0 = 51, 850 - 51 * 10.5, 268
    lit = Image.new("L", p.im.size, 0)
    d = ImageDraw.Draw(lit)
    for j, row in enumerate(art):
        for i, c in enumerate(row):
            x, y = x0 + i * cell, y0 + j * cell
            if c == "#":
                d.ellipse([(x - 21) * SS, (y - 21) * SS, (x + 21) * SS, (y + 21) * SS], fill=255)
            else:
                p.oval(x, y, 17, 17, (52, 34, 26, 255))
    p.lit = lit
    p.paste(lit.filter(ImageFilter.GaussianBlur(26 * SS)), (255, 110, 20, 210))
    p.paste(lit, (255, 176, 40, 255))
    p.paste(lit.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(9 * SS)).point(lambda v: max(0, v - 120)), (255, 246, 190, 255))


def flame(x, y, w, h, lean=0.0, phase=0.0):
    """A flame's outline, its base at (x, y)."""
    side = [(-0.50, -0.30), (-0.46, -0.62), (-0.60, -0.92), (-0.26, -0.72), (-0.16, -1.18), (0.06, -0.80), (0.34, -1.04), (0.36, -0.68), (0.62, -0.76), (0.50, -0.28)]
    # Each tip and dent flickers on its own; whole turns of `phase` loop.
    side = [(u + 0.07 * -v * math.sin(phase + 1.9 * i), v * (1 + 0.13 * math.sin(phase * (1 + i % 2) + 2.3 * i))) for i, (u, v) in enumerate(side)]
    pts = [(x + (u + lean * -v) * w, y + v * h) for u, v in side]
    out = curve((x + 0.5 * w, y - 0.28 * h), (x + 0.42 * w, y + 0.10 * h), (x, y + 0.10 * h), 16) + curve((x, y + 0.10 * h), (x - 0.42 * w, y + 0.10 * h), (x - 0.5 * w, y - 0.30 * h), 16)
    return pts + out


def cold_fire(p, phase=0.0, mask=False):
    def layer(k):
        m = Image.new("L", p.im.size, 0)
        d = ImageDraw.Draw(m)
        for x, lean in ((LX, -0.10), (RX, 0.10)):
            d.polygon([(a * SS, b * SS) for a, b in flame(x, 500 - 40 * (1 - k), 250 * k, 270 * k, lean, phase + (0 if x == LX else 2.1))], fill=255)
        return m.filter(ImageFilter.GaussianBlur(5 * SS))
    teeth = [(540, 640), (640, 700), (690, 664), (770, 736), (850, 684), (930, 736), (1010, 664), (1060, 700), (1160, 640)]
    low = curve((1160, 640), (1060, 860), (850, 862)) + curve((850, 862), (640, 860), (540, 640))
    mouth = Image.new("L", p.im.size, 0)
    ImageDraw.Draw(mouth).polygon([(a * SS, b * SS) for a, b in teeth + low], fill=255)
    glow = ImageChops.lighter(layer(1.0), mouth)
    if mask:
        return ImageChops.lighter(glow, glow.filter(ImageFilter.GaussianBlur(60 * SS)).point(lambda v: v * 2 // 5))
    p.paste(glow.filter(ImageFilter.GaussianBlur(46 * SS)), (20, 90, 255, 255))
    dark = Image.new("L", p.im.size, 0)
    d = ImageDraw.Draw(dark)
    for x in (LX, RX):
        d.ellipse([(x - 150) * SS, 262 * SS, (x + 150) * SS, 548 * SS], fill=255)
    p.paste(dark.filter(ImageFilter.GaussianBlur(8 * SS)), (8, 14, 40, 255))
    p.line(teeth + low, 34, (8, 14, 40, 255))
    p.paste(layer(1.0), (28, 110, 255, 255))
    p.paste(layer(0.72), (90, 205, 255, 255))
    p.paste(layer(0.42), (240, 253, 255, 255))
    p.paste(mouth, (40, 130, 255, 255))
    p.paste(mouth.filter(ImageFilter.GaussianBlur(26 * SS)).point(lambda v: max(0, v - 150) * 2), (190, 240, 255, 255))


def sheet():
    colors = {"Free": (170, 178, 190), "Uncommon": (80, 200, 90), "Rare": (60, 140, 255), "Epic": (170, 85, 245), "Legendary": (255, 165, 40)}
    font = lambda s: ImageFont.truetype(os.path.join(ROOT, "assets", "fonts", "Graduate-Regular.ttf"), s)
    tw, th, foot = 520, 520, 128
    page = Image.new("RGB", (tw * 4 + 20 * 5, (th + foot) * 3 + 20 * 4), (24, 28, 38))
    d = ImageDraw.Draw(page)
    for i, (id_, name, group, idea) in enumerate(FACES):
        x, y = 20 + (i % 4) * (tw + 20), 20 + (i // 4) * (th + foot + 20)
        page.paste(Image.open(os.path.join(OUT, "render_" + id_ + ".png")).convert("RGB").resize((tw, th), Image.LANCZOS), (x, y))
        d.rectangle([x, y + th, x + tw, y + th + foot], fill=(38, 44, 58))
        d.rectangle([x, y + th, x + tw, y + th + 6], fill=colors[group])
        d.text((x + 18, y + th + 18), "%d. %s" % (i + 1, name), font=font(32), fill=(255, 255, 255))
        d.text((x + 18, y + th + 60), group.upper(), font=font(18), fill=colors[group])
        size = 19
        while font(size).getlength(idea) > tw - 36:
            size -= 1
        d.text((x + 18, y + th + 90), idea, font=font(size), fill=(200, 206, 216))
    page.save(os.path.join(OUT, "sheet.png"))


FIRE_FRAMES = 6


def picture(name):
    """One picture for the game, 512 x 512."""
    id_, _, part = name.partition("-")
    pen = Pen()
    if part.startswith("glow"):
        if id_ == "cold_fire":
            m = None  # one mask for all frames
            for k in range(FIRE_FRAMES):
                one = cold_fire(pen, 2 * math.pi * k / FIRE_FRAMES, mask=True)
                m = one if m is None else ImageChops.lighter(m, one)
        else:
            scoreboard(pen, part == "glow2")
            m = pen.lit
        out = m.resize((512, 512), Image.LANCZOS).convert("RGB")
    else:
        if id_ == "cold_fire":
            cold_fire(pen, 2 * math.pi * (int(part) - 1) / FIRE_FRAMES)
        elif id_ == "scoreboard":
            scoreboard(pen, part == "2")
        else:
            globals()[id_](pen)
        im = pen.im.resize((512, 512), Image.LANCZOS)
        # Clear pixels get their neighbors' color, or edges show a dark line in the game.
        under = Image.new("RGB", im.size, (0, 0, 0))
        for r in (64, 24, 8, 3):
            soft = im.convert("RGBa").filter(ImageFilter.GaussianBlur(r)).convert("RGBA")
            under.paste(soft.convert("RGB"), (0, 0), soft.getchannel("A").point(lambda v: 255 if v > 2 else 0))
        under.paste(im.convert("RGB"), (0, 0), im.getchannel("A").point(lambda v: 255 if v > 8 else 0))
        out = under.convert("RGBA")
        out.putalpha(im.getchannel("A"))
    out.save(os.path.join(OUT, "game", name + ".png"))
    return name


def game():
    from multiprocessing import Pool
    names = [f[0] for f in FACES if f[0] not in ("default", "scoreboard", "cold_fire")]
    names += ["scoreboard-1", "scoreboard-2", "scoreboard-glow1", "scoreboard-glow2", "cold_fire-glow"]
    names += ["cold_fire-%d" % (k + 1) for k in range(FIRE_FRAMES)]
    os.makedirs(os.path.join(OUT, "game"), exist_ok=True)
    with Pool(4) as pool:
        print("drew", *pool.map(picture, names))


if __name__ != "__main__":
    pass
elif "game" in sys.argv:
    game()
elif "sheet" in sys.argv:
    sheet()
else:
    os.makedirs(OUT, exist_ok=True)
    for id_, *_ in FACES:
        if len(sys.argv) > 1 and id_ not in sys.argv:
            continue
        pen = Pen()
        globals()[id_](pen)
        pen.save(id_)
        print("drew", id_)
