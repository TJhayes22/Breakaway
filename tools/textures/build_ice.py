"""Draws the ice material's three tileable maps (docs/RINK_LOOK_PLAN.md stage 2):
faint crossed skate cuts on near-white ice. Run: python tools/textures/build_ice.py
Writes assets/ice/ice_color.png, ice_normal.png, ice_roughness.png."""
import math
import os

import numpy as np
from PIL import Image

N = 1024
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "ice")
rng = np.random.default_rng(20261)
cut = np.zeros((N, N))  # 0 = clean ice, 1 = deepest cut


def stamp(x, y, a):
    """Soft one-pixel dots that wrap around the edges, so the tile repeats cleanly."""
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - x0, y - y0
    for j in (0, 1):
        for i in (0, 1):
            w = np.abs(1 - i - fx) * np.abs(1 - j - fy)
            np.maximum.at(cut, ((y0 + j) % N, (x0 + i) % N), a * w)


def stroke(x, y, angle, length, curve, strength, wide):
    n = max(2, int(length * 2))
    t = np.linspace(0, 1, n)
    ang = angle + curve * t * length
    xs, ys = x + np.cumsum(np.cos(ang)) * 0.5, y + np.cumsum(np.sin(ang)) * 0.5
    fade = np.minimum(1, np.minimum(t, 1 - t) * 6)
    a = strength * fade * (0.75 + 0.25 * np.sin(t * 23 + rng.random() * 6.28))
    stamp(xs, ys, a)
    if wide:
        stamp(xs - np.sin(ang) * 0.8, ys + np.cos(ang) * 0.8, a * 0.8)


r = rng.random
for _ in range(130):  # single cuts
    stroke(r() * N, r() * N, r() * 6.28, 150 + r() * 750, (r() - 0.5) * 0.003, 0.2 + 0.6 * r() ** 2, r() < 0.15)
for _ in range(16):  # bundles of nearly parallel cuts
    x, y, a, c, l = r() * N, r() * N, r() * 6.28, (r() - 0.5) * 0.006, 300 + r() * 500
    for _ in range(3 + int(r() * 5)):
        stroke(x + (r() - 0.5) * 70, y + (r() - 0.5) * 70, a + (r() - 0.5) * 0.16, l * (0.5 + r() * 0.6), c,
               0.25 + 0.65 * r() ** 1.5, r() < 0.2)
for _ in range(60):  # nicks
    stroke(r() * N, r() * N, r() * 6.28, 6 + r() * 22, (r() - 0.5) * 0.1, 0.4 + 0.5 * r(), True)

yy, xx = np.mgrid[0:N, 0:N] * (2 * math.pi / N)
cloud = (np.sin(xx + 2 * yy + 1) + np.sin(3 * xx - yy + 2.2) + np.sin(2 * xx + 3 * yy + 4)) / 3

base = np.stack([222 + cloud * 3, 230 + cloud * 3, 238 + cloud * 2], -1)
color = base + (255 - base) * cut[..., None]
dx = (np.roll(cut, -1, 1) - np.roll(cut, 1, 1)) * 0.35
dy = (np.roll(cut, -1, 0) - np.roll(cut, 1, 0)) * 0.35
nz = np.ones_like(cut)
length = np.sqrt(dx * dx + dy * dy + nz)
normal = np.stack([dx / length, -dy / length, nz / length], -1) * 127.5 + 127.5
rough = np.clip(24 + cloud * 6 + cut * 190, 0, 255)

os.makedirs(OUT, exist_ok=True)
for name, img in (("ice_color", color), ("ice_normal", normal), ("ice_roughness", rough)):
    Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).save(os.path.join(OUT, name + ".png"), optimize=True)
