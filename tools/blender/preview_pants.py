# Breakaway: compares pants options on the red skater, standing and crouched
# (docs/CHARACTER_PLAN.md section 14). Reads assets/character/character.blend (built by
# build_character.py) and writes assets/character/render_pants_options.png; the .blend is
# not changed.
#
#   "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b assets/character/character.blend -P tools/blender/preview_pants.py
#
# Sheet layout: columns = current pants | smaller pants | no pants; top row standing,
# bottom row crouched. The crouch is a rough stand-in for the motion stage: the upper body
# leans forward 20 degrees around the hips and sinks 0.35 studs; pants (if any) squash.

import math
import os

import bpy
import numpy as np
from mathutils import Matrix, Vector

OUT = os.path.join(os.path.dirname(bpy.data.filepath))
OX = -3.2  # the red skater's x
HIPS_Y = 2.30  # crouch pivot height (Roblox y, studs above the ice)
SINK, LEAN = 0.35, math.radians(20)
W, H = 560, 640


def B(p):
    return Vector((p[0], -p[2], p[1]))


scene = bpy.context.scene
red = bpy.data.collections["Skater_Red"]
for c in bpy.data.collections:
    if c.name.startswith("Skater_") and c != red:
        c.hide_render = True

pants = next(o for o in red.objects if o.name.startswith("Pants"))
fixed = {o for o in red.objects if o.name.startswith(("Pants", "PreviewStick", "PreviewBlade"))}
upper = [o for o in red.objects if o not in fixed]
rest = {o: o.matrix_world.copy() for o in red.objects}

pivot = B((OX, HIPS_Y, 0))
crouch = Matrix.Translation(Vector((0, 0, -SINK))) @ Matrix.Translation(pivot) @ Matrix.Rotation(-LEAN, 4, "X") @ Matrix.Translation(-pivot)
pants_top = B((OX, 2.325, 0))


def pants_matrix(scale_xy, scale_h, crouched):
    """Pants scaled around their top center (they stay tucked under the jersey); a crouch squashes them."""
    h = scale_h * (0.62 if crouched else 1.0)
    top = pants_top + (Vector((0, 0, -SINK)) if crouched else Vector())
    S = Matrix.Diagonal((scale_xy, scale_xy, h, 1))
    return Matrix.Translation(top) @ S @ Matrix.Translation(-pants_top) @ rest[pants]


cam = scene.camera
scene.render.resolution_x, scene.render.resolution_y = W, H
eye, target = (OX + 4.2, 4.0, -7.0), (OX, 2.7, 0)
cam.location = B(eye)
cam.rotation_euler = (B(target) - B(eye)).to_track_quat("-Z", "Y").to_euler()
cam.data.lens = 40

options = [("current", 1.0, 1.0, True), ("smaller", 0.88, 0.55, True), ("none", 1.0, 1.0, False)]
tiles = {}
for crouched in (False, True):
    for name, sxy, sh, show in options:
        for o in upper:
            o.matrix_world = (crouch @ rest[o]) if crouched else rest[o]
        pants.hide_render = not show
        if show:
            pants.matrix_world = pants_matrix(sxy, sh, crouched)
        path = os.path.join(OUT, "tmp_pants_%s_%d.png" % (name, crouched))
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(path)
        tiles[(name, crouched)] = np.array(im.pixels[:], dtype=np.float32).reshape(H, W, 4)
        bpy.data.images.remove(im)
        os.remove(path)

rows = []
for crouched in (True, False):  # image rows start at the bottom: crouched row first
    rows.append(np.concatenate([tiles[(n, crouched)] for n, *_ in options], axis=1))
sheet = np.concatenate(rows, axis=0)
img = bpy.data.images.new("PantsOptions", sheet.shape[1], sheet.shape[0], alpha=True)
img.pixels = sheet.ravel()
img.filepath_raw = os.path.join(OUT, "render_pants_options.png")
img.file_format = "PNG"
img.save()
print("PREVIEW_PANTS_DONE")
