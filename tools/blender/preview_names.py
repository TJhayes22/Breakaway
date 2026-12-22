# Breakaway: how the back name fits as it gets longer (docs/CHARACTER_PLAN.md section 16).
# Reads assets/character/character.blend (built by build_character.py), writes
# assets/character/render_name_lengths.png; the .blend is not changed.
#
#   "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b assets/character/character.blend -P tools/blender/preview_names.py
#
# Fitting rule (the same one the game will use):
#   1. Full size while the name fits in NAME_MAX_W.
#   2. Then squeeze the letters narrower, down to SQUEEZE_MIN of their width (real jerseys do this).
#   3. Past that, shrink the whole name (height too) so it still fits.

import os

import bpy
import numpy as np
from mathutils import Vector

NAME_MAX_W = 1.30  # studs across the upper back (the jersey is 1.70 wide)
SQUEEZE_MIN = 0.65
NAMES = ["LI", "BISCUIT", "VANDERHOEVEN", "MACKENZIE-JONES", "XXHOCKEYGOD2009XX", "SUPERLONGUSERNAME20X"]
W, H = 640, 400
OUT = os.path.dirname(bpy.data.filepath)


def B(p):
    return Vector((p[0], -p[2], p[1]))


scene = bpy.context.scene
red = bpy.data.collections["Skater_Red"]
for c in bpy.data.collections:
    if c.name.startswith("Skater_") and c != red:
        c.hide_render = True
labels = [o for o in red.objects if o.name.startswith("PreviewName")]


def fit(name):
    for o in labels:
        o.data.body = name
        o.scale = (1, 1, 1)
    bpy.context.view_layer.update()
    fill = next(o for o in labels if not o.name.endswith("_Outline"))
    w = fill.dimensions.x
    sx = sy = 1.0
    if w > NAME_MAX_W:
        sx = max(NAME_MAX_W / w, SQUEEZE_MIN)
        if w * sx > NAME_MAX_W:
            sy = NAME_MAX_W / (w * sx)
            sx *= sy
    for o in labels:
        o.scale = (sx, sy, 1)
    return sx, sy


cam = scene.camera
cam.data.lens = 50
eye, target = (-3.2, 4.05, 3.4), (-3.2, 3.85, 0)
cam.location = B(eye)
cam.rotation_euler = (B(target) - B(eye)).to_track_quat("-Z", "Y").to_euler()
scene.render.resolution_x, scene.render.resolution_y = W, H

tiles = []
for name in NAMES:
    sx, sy = fit(name)
    print("NAME", name, len(name), "width x%.2f height x%.2f" % (sx, sy))
    path = os.path.join(OUT, "tmp_name.png")
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(path)
    tiles.append(np.array(im.pixels[:], dtype=np.float32).reshape(H, W, 4))
    bpy.data.images.remove(im)
    os.remove(path)

top = np.concatenate(tiles[:3], axis=1)
bottom = np.concatenate(tiles[3:], axis=1)
sheet = np.concatenate([bottom, top], axis=0)  # image rows start at the bottom
img = bpy.data.images.new("NameLengths", sheet.shape[1], sheet.shape[0], alpha=True)
img.pixels = sheet.ravel()
img.filepath_raw = os.path.join(OUT, "render_name_lengths.png")
img.file_format = "PNG"
img.save()
print("PREVIEW_NAMES_DONE")
