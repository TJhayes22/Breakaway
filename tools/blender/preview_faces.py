# Breakaway: renders each face drawing (tools/art_faces.py) on the real skater head.
#   blender -b assets/character/loose/loose.blend -P tools/blender/preview_faces.py
# Writes assets/character/faces/render_<id>.png (add -- and ids for only those). Nothing is saved or uploaded.
import os
import sys

import bpy
from mathutils import Vector

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUT = os.path.abspath(os.path.join(ROOT, "assets", "character", "faces"))
scene = bpy.context.scene
keep = bpy.data.collections["Loose_Red_-3.2"]
for o in bpy.data.objects:
    if o.type not in ("LIGHT", "CAMERA") and o.name not in keep.objects and any(c.name.startswith(("Loose_", "Skater_")) for c in o.users_collection):
        o.hide_render = True
face = next(o for o in keep.objects if o.name.startswith("Face"))
mat = face.data.materials[0].copy()
face.data.materials[0] = mat
tex = next(n for n in mat.node_tree.nodes if n.type == "TEX_IMAGE")
box = [face.matrix_world @ Vector(c) for c in face.bound_box]
mid = sum(box, Vector()) / 8
print("FACE at", mid)
cam = scene.camera


def shoot(name, off, lens, res):
    cam.location = mid + Vector(off)
    cam.rotation_euler = (mid + Vector((0, 0, 0.06)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    scene.render.resolution_x = scene.render.resolution_y = res
    scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)


only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
front = -1 if mid.y < 0 else 1  # the side the face looks to
for f in sorted(os.listdir(OUT)):
    if f.endswith(".png") and not f.startswith(("render_", "sheet")) and (not only or f[:-4] in only):
        tex.image = bpy.data.images.load(os.path.join(OUT, f))
        shoot("render_" + f[:-4], (0.9, front * 4.2, 0.15), 100, 700)
