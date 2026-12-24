# Lays out the stick concept pictures (tools/blender/preview_sticks.py) on sheets.
# python tools/stick_sheet.py <out folder> [names...]   -> sheet_1.jpg ... (two sticks each)
import os, sys
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
SRC = os.path.join(ROOT, "assets", "stick", "designs")
NAMES = ["duct_tape", "birch", "carbon", "nachos", "resurfacer", "damascus", "icicle", "kintsugi", "northern_lights", "galaxy"]
out, names = sys.argv[1], sys.argv[2:] or NAMES
font = ImageFont.truetype("C:/Windows/Fonts/bahnschrift.ttf", 34)
for s in range(0, len(names), 2):
    page = Image.new("RGB", (1800, 890 * 2), (14, 20, 32))
    for i, n in enumerate(names[s:s + 2]):
        y = 890 * i
        page.paste(Image.open(os.path.join(SRC, n + "_full.png")).convert("RGB"), (0, y))
        for k, shot in enumerate(("blade", "mid", "knob")):
            page.paste(Image.open(os.path.join(SRC, "%s_%s.png" % (n, shot))).convert("RGB"), (600 * k, y + 435))
        ImageDraw.Draw(page).text((24, y + 16), n.replace("_", " ").upper(), font=font, fill="white")
    page.save(os.path.join(out, "sheet_%d.jpg" % (s // 2 + 1)), quality=88)
