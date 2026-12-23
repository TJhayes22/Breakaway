# Breakaway: preview of the loose-jersey body (body v3, CHARACTER_PLAN.md section 22).
#
#   "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b assets/character/character.blend -P tools/blender/preview_loose.py
#
# Shape reference: reference_images/BreakawaySkater.glb (long flared jersey, open sleeves angled
# out, two short legs with cuffs), in our smooth style. The head and helmet come from the
# approved model. Writes renders and loose.blend to assets/character/loose/; character.blend
# is not saved over and nothing is uploaded.

import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE_ = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE_, "build_character.py")
code = open(SRC, encoding="utf-8").read().split("# ---------------------------------------------------------------- build\n")[0]
exec(compile(code, SRC, "exec"), globals())  # helpers, kits and colors only
OUT = os.path.join(ROOT, "assets", "character", "loose")
os.makedirs(OUT, exist_ok=True)

# Rings as (height, width, depth, corner radius, z shift), top to bottom. Final sizes in studs.
BACK_Z = 0.49  # the back stays flat and upright here from the shoulders to the number
TOP = [(4.25, 0.74, 0.66, 0.30), (4.20, 1.02, 0.78, 0.33), (4.10, 1.34, 0.92, 0.33), (3.95, 1.52, 0.97, 0.31), (3.60, 1.56, 0.98, 0.29)]
# Below the chest: rings, and how far the back moves out per stud below the number.
JERSEYS = {
    "flared": (TOP + [(3.00, 1.62, 1.02, 0.29), (2.50, 1.73, 1.09, 0.31), (2.12, 1.84, 1.17, 0.33)], 0.07),  # round 1: too loose
    "straight": (TOP + [(3.00, 1.60, 1.01, 0.29), (2.50, 1.63, 1.04, 0.30), (2.12, 1.64, 1.05, 0.31)], 0.02),
    "tucked": (TOP + [(3.00, 1.61, 1.02, 0.29), (2.62, 1.63, 1.05, 0.31), (2.35, 1.58, 1.02, 0.31), (2.12, 1.48, 0.95, 0.30)], -0.02),
}
STRIPES = {"Wide": (2.32, 2.56), "Thin": (2.62, 2.68), "Hem": (2.13, 2.22)}
SLEEVE_L, SLEEVE_ANGLE, SLEEVE_AT = 0.86, 24, (0.70, 4.09)
SLEEVE_RINGS = [  # along the sleeve: 0 = the shoulder, down to the open end
    (0.0, 0.20, 0.34, 0.09), (-0.03, 0.34, 0.50, 0.15), (-0.12, 0.45, 0.62, 0.20), (-0.35, 0.50, 0.68, 0.22),
    (-SLEEVE_L, 0.60, 0.78, 0.26),
]
SLEEVE_STRIPES = {"Wide": (-0.70, -0.54), "Thin": (-0.49, -0.45)}
LEG_X = 0.37
PER_CORNER, DETAIL = 5, 0.62  # mesh density (points per rounded corner, share of the rings)
LEG = [(2.30, 0.60, 0.74, 0.22), (1.95, 0.66, 0.84, 0.26), (1.66, 0.64, 0.82, 0.26), (1.52, 0.56, 0.72, 0.25), (1.47, 0.46, 0.60, 0.21)]
CUFF = [(1.50, 0.45, 0.58, 0.20), (1.38, 0.44, 0.56, 0.20), (1.31, 0.36, 0.48, 0.17), (1.29, 0.24, 0.36, 0.11)]


def sample(rings, y):
    """Smooth (monotone-ish Catmull-Rom) width/depth/radius at height y."""
    r = sorted(rings)
    y = min(max(y, r[0][0]), r[-1][0])
    i = next(i for i in range(len(r) - 1) if y <= r[i + 1][0])
    a, b = r[i], r[i + 1]
    t = (y - a[0]) / (b[0] - a[0])
    out = []
    for c in range(1, 4):
        def slope(j):
            if j == 0 or j == len(r) - 1:
                k = 0 if j == 0 else len(r) - 2
                return (r[k + 1][c] - r[k][c]) / (r[k + 1][0] - r[k][0])
            s0 = (r[j][c] - r[j - 1][c]) / (r[j][0] - r[j - 1][0])
            s1 = (r[j + 1][c] - r[j][c]) / (r[j + 1][0] - r[j][0])
            return 0 if s0 * s1 <= 0 else 2 * s0 * s1 / (s0 + s1)
        h = b[0] - a[0]
        t2, t3 = t * t, t * t * t
        out.append((2 * t3 - 3 * t2 + 1) * a[c] + (t3 - 2 * t2 + t) * h * slope(i) + (-2 * t3 + 3 * t2) * b[c] + (t3 - t2) * h * slope(i + 1))
    return out


def loft(name, coll, rings, y0, y1, n, mat, m, pad=0.0, shift=None, lip=None, caps=True):
    """Rounded-rectangle rings from y0 to y1. lip = open bottom: rolls inside by (thickness, depth)."""
    n = max(3, round(n * DETAIL))
    levels = []
    ys_ = [y1 + (y0 - y1) * i / n for i in range(n + 1)]
    if not pad:  # whole pieces: rings where the shape bends (between the profile's key heights)
        keys = sorted((r[0] for r in rings), reverse=True)
        ys_ = [a + (b - a) * i / 3 for a, b in zip(keys, keys[1:]) for i in range(3)] + [keys[-1]]
        n = len(ys_) - 1
    for i, y in enumerate(ys_):
        p = pad * (0.2 if pad and i in (0, n) else 1)
        levels.append((y, y, p))
    if lip:
        th, deep = lip
        levels += [(y0 - 0.02, y0, -th * 0.35), (y0 - 0.015, y0, -th * 0.8), (y0 + 0.03, y0, -th), (y0 + deep, y0, -th * 1.2)]
    bm = bmesh.new()
    vs = []
    for y, ys, p in levels:
        w, d, r = sample(rings, ys)
        z = shift(ys, d) if shift else 0.0
        vs.append([bm.verts.new(B((x, y, z + zz))) for x, zz in rounded_rect(w + 2 * p, d + 2 * p, max(r + p, 0.02), PER_CORNER)])
    k = len(vs[0])
    for a, b in zip(vs, vs[1:]):
        for i in range(k):
            bm.faces.new((a[i], a[(i + 1) % k], b[(i + 1) % k], b[i]))
    if caps:
        bm.faces.new(vs[0])
        bm.faces.new(vs[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = new_obj(name, bm, coll)
    obj.matrix_world = m
    return finish(obj, mat, 75)


def jersey_shift(y, d, slope):
    """Keep the back flat: above the number's bottom edge the extra depth goes to the front."""
    back = BACK_Z if y > 3.0 else BACK_Z + (3.0 - y) * slope
    back = min(back, back - max(0, y - 4.0) * 0.55)
    return back - d / 2


def lean(pivot_y, deg):  # positive = forward (toward -Z in Roblox axes)
    p = B((0, pivot_y, 0))
    return Matrix.Translation(p) @ Matrix.Rotation(-math.radians(deg), 4, "X") @ Matrix.Translation(-p)


def skater(kit, src_x, ox, name, number, style, crouch=False, lift=0.10):  # lift: the head floats over the collar
    rings, slope = JERSEYS[style]
    shift = lambda y, d: jersey_shift(y, d, slope)
    k = KITS[kit]
    coll = bpy.data.collections.new("Loose_%s_%g" % (kit, ox))
    bpy.context.scene.collection.children.link(coll)
    M = lambda key, rough=0.7: material("L_" + kit + "_" + key, k[key], rough)
    at = Matrix.Translation(B((ox, 0, 0)))
    torso = at @ Matrix.Translation(B((0, -0.35, 0))) @ lean(2.30, 20) if crouch else at
    head = torso @ lean(4.25, -12) if crouch else at
    head = head @ Matrix.Translation(B((0, lift, 0)))
    loft("Jersey", coll, rings, 2.12, 4.25, 26, M("jersey"), torso, shift=shift, lip=(0.07, 0.10))
    for slot, (a, b) in STRIPES.items():
        loft(slot + "Band", coll, rings, a, b, 5, M(slot.lower()), torso, pad=0.012, shift=shift, caps=False)
    c = finish(collar("Collar", coll, 0, 0), M("collar"))
    c.matrix_world = torso @ Matrix.Diagonal((0.95, 0.84, 1, 1))
    c.data.transform(Matrix.Translation(B((0, 0.0, 0.03))))
    for side in (-1, 1):
        s = "L" if side < 0 else "R"
        sm = torso @ Matrix.Translation(B((side * SLEEVE_AT[0], SLEEVE_AT[1], 0.0))) @ Matrix.Rotation(math.radians(-side * SLEEVE_ANGLE), 4, "Y")
        loft("Sleeve" + s, coll, SLEEVE_RINGS, -SLEEVE_L, 0.0, 18, M("jersey"), sm, lip=(0.06, 0.14))
        for slot, (a, b) in SLEEVE_STRIPES.items():
            loft("Sleeve" + slot + s, coll, SLEEVE_RINGS, a, b, 4, M("sleeve_" + slot.lower()), sm, pad=0.012, caps=False)
        lm = at @ Matrix.Translation(B((side * LEG_X, 0, 0)))
        loft("Leg" + s, coll, LEG, 1.47, 2.30, 14, M("pants"), lm)
        loft("Cuff" + s, coll, CUFF, 1.29, 1.50, 7, M("wide"), lm)
        t = text("PreviewShoulder" + s, coll, number, 0.27, (0, 0, 0), (0, 0, 0), M("text", 0.5), 0.007)
        w, _, _ = sample(SLEEVE_RINGS, -0.28)
        t.matrix_world = sm @ Matrix.Translation(B((side * (w / 2 + 0.022), -0.28, 0))) @ Matrix.Rotation(math.radians(90 * side), 4, "Z") @ Matrix.Rotation(math.radians(90 + 3), 4, "X")
    for body, size, y, off, oloff in ((name, 0.21, 3.86, 0.004, 0.022), (number, 0.80, 3.30, 0.018, 0.045)):
        rot = Matrix.Rotation(math.radians(90), 4, "X")
        if k["outline"]:
            o = text("PreviewOutline", coll, body, size, (0, 0, 0), (0, 0, 0), M("outline", 0.5), oloff)
            o.matrix_world = torso @ Matrix.Translation(B((0, y, BACK_Z + 0.008))) @ rot
        o = text("PreviewText", coll, body, size, (0, 0, 0), (0, 0, 0), M("text", 0.5), off)
        o.matrix_world = torso @ Matrix.Translation(B((0, y, BACK_Z + 0.014))) @ rot
    back = Matrix.Translation(B((-src_x, 0, 0)))
    for o in list(bpy.data.collections["Skater_" + kit].objects):
        b = o.name.split(".")[0]
        if b.startswith(HEAD_GROUP) or b.startswith(("PreviewStick", "PreviewBlade")):
            q = o.copy()
            coll.objects.link(q)
            q.matrix_world = (head if b.startswith(HEAD_GROUP) else at) @ back @ o.matrix_world
    tris = 0
    dg = bpy.context.evaluated_depsgraph_get()
    for o in coll.objects:
        if not o.name.startswith("Preview"):
            me = o.evaluated_get(dg).to_mesh()
            me.calc_loop_triangles()
            tris += len(me.loop_triangles)
    print("LOOSE", kit, ox, "tris", tris)
    return coll


# ---------------------------------------------------------------- preview
scene = bpy.context.scene
bpy.context.view_layer.update()
old = [bpy.data.collections["Skater_" + n] for n in ("Red", "Blue", "WhiteAlt")]
cam = scene.camera
# Round 3: straight hem picked; how far the head floats (0.10 leaves a gap of only 0.04).
skater("Red", -3.2, -3.2, "BISCUIT", "24", "straight", lift=0.10)
skater("Red", -3.2, 0.0, "BISCUIT", "24", "straight", lift=0.20)
skater("Red", -3.2, 3.2, "BISCUIT", "24", "straight", lift=0.30)
skater("Blue", 0.0, 6.4, "SNIPE", "91", "straight", lift=0.20)
skater("Red", -3.2, 20.0, "BISCUIT", "24", "straight", True, lift=0.20)
skater("Red", -3.2, 23.2, "BISCUIT", "24", "straight", True, lift=0.30)
for c in old:
    for o in c.objects:
        o.hide_render = True


def shoot(name, eye, target, lens, res):
    cam.location = B(eye)
    cam.rotation_euler = (B(target) - B(eye)).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)


W = (1800, 850)
shoot("front", (1.6, 4.0, -15), (1.6, 3.2, 0), 42, W)
shoot("back", (1.6, 4.0, 15), (1.6, 3.2, 0), 42, W)
shoot("crouch", (28.5, 4.2, -9), (21.6, 2.8, 0), 45, (1300, 850))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "loose.blend"), copy=True)
