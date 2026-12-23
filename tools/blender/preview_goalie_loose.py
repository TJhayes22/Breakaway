# Breakaway: preview of the goalie in the loose jersey (body v3, CHARACTER_PLAN.md section 22).
#
#   "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b assets/goalie/goalie.blend -P tools/blender/preview_goalie_loose.py
#
# Keeps the approved pads, mask, cage and crouch from goalie.blend and swaps the body for the
# skater's v3 body, slightly narrower so it still fills the game's hit boxes (Config.Goalie
# BodyBoxes: waist 0.75 and chest 1.21 to each side). The legs stop above the pads, so the
# five-hole stays open. Writes renders and goalie_loose.blend to assets/goalie/loose/;
# goalie.blend is not saved over and nothing is uploaded.

import math
import os

import bpy
from mathutils import Matrix, Vector

PREVIEW = os.path.join(os.path.dirname(os.path.abspath(__file__)), "preview_loose.py")
exec(compile(open(PREVIEW, encoding="utf-8").read().split("# ---------------------------------------------------------------- preview\n")[0], PREVIEW, "exec"), globals())
OUT = os.path.join(ROOT, "assets", "goalie", "loose")
os.makedirs(OUT, exist_ok=True)

WIDTH = 0.92
ANGLE = 18  # the sleeves hang a little closer than the skater's 24
LEGS_X = 0.38
LEGS = [(2.30, 0.60, 0.74, 0.22), (2.05, 0.66, 0.82, 0.26), (1.90, 0.65, 0.80, 0.26), (1.80, 0.56, 0.70, 0.24), (1.75, 0.42, 0.56, 0.19)]
DROP, LEAN, COUNTER = 0.60, 15, 0.6  # build_goalie.py CROUCH_*
LIFT = 0.10  # the head floats, like the skaters'
BODY = ("Pants", "Jersey", "HemBand", "WideBand", "ThinBand", "Collar", "Sleeve", "PreviewName", "PreviewNumber", "PreviewShoulder")
HEADS = ("Head", "Face", "MaskShell", "MaskVent", "CageBar", "CageFrame")


def goalie(kit, ox, name, number):
    k = KITS[kit]
    coll = bpy.data.collections["Goalie_" + kit]
    for o in list(coll.objects):
        if o.name.startswith(BODY):
            bpy.data.objects.remove(o, do_unlink=True)
    M = lambda key, rough=0.7: material("LG_" + kit + "_" + key, k[key], rough)
    at = Matrix.Translation(B((ox, -DROP, 0)))
    torso = at @ lean(2.30, LEAN)
    head_shift = torso @ lean(4.25, -COUNTER * LEAN) @ Matrix.Translation(B((0, LIFT, 0))) @ (torso @ lean(4.25, -COUNTER * LEAN)).inverted()
    for o in coll.objects:
        if o.name.startswith(HEADS):
            o.matrix_world = head_shift @ o.matrix_world
    rings, slope = JERSEYS["straight"]
    shift = lambda y, d: jersey_shift(y, d, slope)
    narrow = torso @ Matrix.Diagonal((WIDTH, 1, 1, 1))
    loft("Jersey", coll, rings, 2.12, 4.25, 26, M("jersey"), narrow, shift=shift, lip=(0.07, 0.10))
    for slot, (a, b) in STRIPES.items():
        loft(slot + "Band", coll, rings, a, b, 5, M(slot.lower()), narrow, pad=0.012, shift=shift, caps=False)
    c = finish(collar("Collar", coll, 0, 0), M("collar"))
    c.data.transform(Matrix.Translation(B((0, 0.0, 0.03))))
    c.matrix_world = torso @ Matrix.Diagonal((0.95 * WIDTH, 0.84, 1, 1))
    for side in (-1, 1):
        s = "L" if side < 0 else "R"
        sm = torso @ Matrix.Translation(B((side * SLEEVE_AT[0] * WIDTH, SLEEVE_AT[1], 0.0))) @ Matrix.Rotation(math.radians(-side * ANGLE), 4, "Y")
        loft("Sleeve" + s, coll, SLEEVE_RINGS, -SLEEVE_L, 0.0, 18, M("jersey"), sm, lip=(0.06, 0.14))
        for slot, (a, b) in SLEEVE_STRIPES.items():
            loft("Sleeve" + slot + s, coll, SLEEVE_RINGS, a, b, 4, M("sleeve_" + slot.lower()), sm, pad=0.012, caps=False)
        loft("Leg" + s, coll, LEGS, 1.75, 2.30, 14, M("pants"), at @ Matrix.Translation(B((side * LEGS_X, 0, 0))))
        w, _, _ = sample(SLEEVE_RINGS, -0.28)
        t = text("PreviewShoulder" + s, coll, number, 0.27, (0, 0, 0), (0, 0, 0), M("text", 0.5), 0.007)
        t.matrix_world = sm @ Matrix.Translation(B((side * (w / 2 + 0.022), -0.28, 0))) @ Matrix.Rotation(math.radians(90 * side), 4, "Z") @ Matrix.Rotation(math.radians(93), 4, "X")
    rot = Matrix.Rotation(math.radians(90), 4, "X")
    for body, size, y, off, oloff in ((name, 0.21, 3.86, 0.004, 0.022), (number, 0.80, 3.30, 0.018, 0.045)):
        if k["outline"]:
            o = text("PreviewOutline", coll, body, size, (0, 0, 0), (0, 0, 0), M("outline", 0.5), oloff)
            o.matrix_world = torso @ Matrix.Translation(B((0, y, BACK_Z + 0.008))) @ rot
        o = text("PreviewText", coll, body, size, (0, 0, 0), (0, 0, 0), M("text", 0.5), off)
        o.matrix_world = torso @ Matrix.Translation(B((0, y, BACK_Z + 0.014))) @ rot
    # How the drawn body compares with the hit boxes (Roblox axes, x from the goalie's middle).
    bpy.context.view_layer.update()
    for label, starts in (("jersey body", ("Jersey",)), ("sleeves", ("Sleeve",)), ("legs", ("Leg",)), ("mask+head", ("Head", "MaskShell"))):
        vs = [o.matrix_world @ v.co for o in coll.objects if o.type == "MESH" and o.name.startswith(starts) for v in o.data.vertices]
        print("SPAN", kit, label, "half width %.2f" % max(abs(v.x - ox) for v in vs), "height %.2f..%.2f" % (min(v.z for v in vs), max(v.z for v in vs)),
              "front/back %.2f/%.2f" % (min(-v.y for v in vs), max(-v.y for v in vs)))


# ---------------------------------------------------------------- preview
scene = bpy.context.scene
bpy.context.view_layer.update()
cam = scene.camera
cam_data = cam.data
goalie("Blue", -2.4, "HALVORSEN", "30")
goalie("Red", 2.4, "MOREAU", "1")
bpy.data.collections["Goalie_Blue"].hide_render = False  # saved hidden by build_goalie.py
for c in ("ColliderWires", "PreviewGoal"):
    bpy.data.collections[c].hide_render = True


def shoot(name, eye, target, lens, res):
    cam.location = B(eye)
    cam.rotation_euler = (B(target) - B(eye)).to_track_quat("-Z", "Y").to_euler()
    cam_data.lens = lens
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)


shoot("front", (1.0, 3.4, -12.0), (0, 2.4, 0), 42, (1400, 850))
shoot("back", (-1.0, 4.2, 12.0), (0, 2.6, 0), 42, (1400, 850))
shoot("angle", (2.4 + 4.6, 3.6, -5.6), (2.4, 2.4, -0.2), 42, (700, 850))
bpy.data.collections["Goalie_Blue"].hide_render = True
shoot("side", (2.4 + 8.0, 3.0, -0.5), (2.4, 2.5, -0.3), 50, (700, 850))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "goalie_loose.blend"), copy=True)
