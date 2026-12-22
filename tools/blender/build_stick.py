# Breakaway: builds the realistic stick look (docs/STICK_LOOK_PLAN.md section 9).
#
# Run headless:
#   "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b -P tools/blender/build_stick.py
#
# Writes (into assets/stick/ next to the repo root):
#   stick.blend   - open it in Blender to look at or hand-tweak the pieces
#   stick.glb     - the six pieces, for upload to Roblox (1 Blender unit = 1 stud)
#   preview_*.png - renders for the look review
#
# All dimensions are in studs and use ROBLOX axes (X right, Y up, -Z forward); the script
# converts to Blender's Z-up axes itself, and the glTF exporter converts back on export.
#
# Frames (they match how StickVisuals places the look on the physical stick):
#   Blade pieces: the physical blade box's frame. Center at the box center, X toward the
#     toe (heel at -X), Y up, Z through the faces (the forehand face is -Z for a right shot).
#     The box is 1.4 x 0.3 x 0.12 (Config.Stick.BladeSize); its bottom (y = -0.15) sits on the ice.
#   Shaft pieces: the shaft's frame. Z runs along the stick, +Z toward the heel, -Z toward
#     the butt; the heel point is at z = +STICK/2, the butt at z = -STICK/2. X is the wide
#     side (in the blade's plane), Y the narrow side (the blade's face normal).
# For the exported model the shaft pieces are placed in a canonical pose: the shaft leaves
# the heel point (BLADE_X0, 0, 0) of the blade at CANON_LIE degrees in the blade's plane.

import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

# ---------------------------------------------------------------- dimensions (studs)
STICK = 5.2  # heel point to butt (Config.Stick.Reach.StickLength)
CANON_LIE = 45.0  # shaft angle to the blade in the exported pose (StickVisuals needs the same)

# Shaft: rounded-rectangle cross-section, tapering toward the blade.
SHAFT_W_TOP, SHAFT_D_TOP = 0.16, 0.12  # wide (X) and narrow (Y) sides above the taper (was 0.14 x 0.10)
SHAFT_W_LOW, SHAFT_D_LOW = 0.125, 0.095  # just above the hosel (was 0.11 x 0.08)
SHAFT_CORNER = 0.03  # corner radius
TAPER_LENGTH = 1.4  # the taper runs over this much of the shaft, ending at the hosel
SHAFT_INTO_HOSEL = 0.45  # the shaft body ends this far up from the heel point (inside the hosel)

# Hosel: neck from the shaft into a rounded knuckle at the heel point.
# Hosel: a molded neck that runs from the blade's heel up into the shaft, curving between
# them. It is skinned to two bones at the heel point (BladeBone follows the blade, ShaftBone
# the shaft), so in game it bends smoothly as the shaft-to-blade angle changes (about 25 to
# 80 degrees), instead of creasing.
HOSEL_BLADE_X = -0.57  # where it starts on the blade (just before the blade tape)
HOSEL_UP_SHAFT = 0.50  # where it ends up the shaft, from the heel point (past SHAFT_INTO_HOSEL)
HOSEL_BLADE_W = 0.24  # its height where it starts on the blade
HOSEL_PAD = 0.0035  # it sits this far outside the blade and the shaft it covers
HOSEL_RINGS = 18
SMOOTH_ANGLE = 30  # edges sharper than this (degrees) shade crisp, the rest smooth

# Grip tape and knob at the butt.
GRIP_LENGTH = 1.4
TAPE_PAD = 0.012  # tape sits this far outside what it wraps
KNOB_LENGTH = 0.16
KNOB_BULGE = 0.035  # extra over the shaft section at the widest point

# Blade (in the blade box's frame).
BLADE_X0, BLADE_X1 = -0.70, 0.70  # back of the heel .. tip of the toe (inside the 1.4 box; was 1.1)
BLADE_BOTTOM = -0.15  # on the ice
HEEL_HEIGHT, TOE_HEIGHT = 0.25, 0.28
HEEL_R = 0.125  # rounded heel (half of the heel height)
TOE_TOP_R, TOE_BOTTOM_R = 0.14, 0.05  # toe corner radii
ROCKER = 0.015  # the bottom edge lifts this much toward the toe
THICK_HEEL, THICK_TOE = 0.05, 0.03
CURVE_DEPTH = 0.05  # the toe bends this far toward the forehand (-Z) side
BLADE_TAPE_X0, BLADE_TAPE_X1 = -0.55, 0.55  # blade tape wraps this part of the blade

UV_TILE = 0.25  # texture repeats every this many studs (carbon weave, tape patterns)

# ---------------------------------------------------------------- output paths
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "stick")
os.makedirs(OUT, exist_ok=True)

# ---------------------------------------------------------------- helpers


def to_blender(p):
    """Roblox (x, y, z) -> Blender (x, -z, y)."""
    return Vector((p[0], -p[2], p[1]))


def lerp(a, b, t):
    return a + (b - a) * t


def smoothstep(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def rounded_rect(w, d, r, per_corner=5):
    """Closed outline (counter-clockwise, seen from +Z) of a w x d rectangle with corner radius r."""
    r = min(r, w / 2 - 1e-4, d / 2 - 1e-4)
    cx, cy = w / 2 - r, d / 2 - r
    pts = []
    for cxs, cys, a0 in ((cx, cy, 0), (-cx, cy, 90), (-cx, -cy, 180), (cx, -cy, 270)):
        for i in range(per_corner + 1):
            a = math.radians(a0 + 90 * i / per_corner)
            pts.append((cxs + r * math.cos(a), cys + r * math.sin(a)))
    return pts


def perimeter_u(outline):
    """Cumulative length around an outline, in UV tiles (the closing point gets the full length)."""
    us = [0.0]
    for i in range(1, len(outline) + 1):
        a, b = outline[i - 1], outline[i % len(outline)]
        us.append(us[-1] + math.dist(a, b) / UV_TILE)
    return us


class MeshBuilder:
    """Collects vertices (Roblox coords), UVs and faces, then makes a Blender object."""

    def __init__(self, name):
        self.name = name
        self.verts = []
        self.faces = []  # (vertex indices, uv per corner, smooth)

    def v(self, p):
        self.verts.append(to_blender(p))
        return len(self.verts) - 1

    def face(self, idx, uvs, smooth=True):
        self.faces.append((idx, uvs, smooth))

    def build(self, color, transform=None):
        mesh = bpy.data.meshes.new(self.name)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(obj)
        bm = bmesh.new()
        bverts = []
        for p in self.verts:
            bverts.append(bm.verts.new(transform(p) if transform else p))
        bm.verts.ensure_lookup_table()
        uv_layer = bm.loops.layers.uv.new("UVMap")
        for idx, uvs, smooth in self.faces:
            try:
                f = bm.faces.new([bverts[i] for i in idx])
            except ValueError:
                continue  # duplicate face (degenerate column); skip
            f.smooth = smooth
            for loop, uv in zip(f.loops, uvs):
                loop[uv_layer].uv = uv
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        # Crisp shading on sharp edges (blade faces vs its edges), smooth elsewhere.
        limit = math.radians(SMOOTH_ANGLE)
        for e in bm.edges:
            if len(e.link_faces) == 2 and e.calc_face_angle(0) > limit:
                e.smooth = False
        bm.to_mesh(mesh)
        bm.free()
        mat = bpy.data.materials.new(self.name + "Mat")
        mat.diffuse_color = (*color, 1.0)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (*color, 1.0)
            bsdf.inputs["Roughness"].default_value = 0.7
        mesh.materials.append(mat)
        return obj


def loft(builder, rings, cap_start=False, cap_end=False, smooth=True):
    """rings: list of (z, outline) in the shaft frame; joins consecutive rings into a tube."""
    n = len(rings[0][1])
    idx_rings = []
    for z, outline in rings:
        idx_rings.append([builder.v((x, y, z)) for x, y in outline])
    us = perimeter_u(rings[0][1])
    for k in range(len(rings) - 1):
        za, zb = rings[k][0], rings[k + 1][0]
        a, b = idx_rings[k], idx_rings[k + 1]
        for i in range(n):
            j = (i + 1) % n
            builder.face(
                [a[i], a[j], b[j], b[i]],
                [(us[i], za / UV_TILE), (us[i + 1], za / UV_TILE), (us[i + 1], zb / UV_TILE), (us[i], zb / UV_TILE)],
                smooth,
            )
    for use, which in ((cap_start, 0), (cap_end, len(rings) - 1)):
        if use:
            z, outline = rings[which]
            c = builder.v((0, 0, z))
            ring = idx_rings[which]
            for i in range(n):
                j = (i + 1) % n
                builder.face([c, ring[i], ring[j]], [(0.5, 0.5), (0.5 + outline[i][0], 0.5 + outline[i][1]), (0.5 + outline[j][0], 0.5 + outline[j][1])], False)


# ---------------------------------------------------------------- shaft-frame pieces

HEEL_Z, BUTT_Z = STICK / 2, -STICK / 2


def shaft_section(z):
    """(width, depth) of the shaft body at z (shaft frame)."""
    from_heel = HEEL_Z - z
    t = smoothstep((from_heel - SHAFT_INTO_HOSEL) / TAPER_LENGTH)
    return lerp(SHAFT_W_LOW, SHAFT_W_TOP, t), lerp(SHAFT_D_LOW, SHAFT_D_TOP, t)


def build_shaft():
    b = MeshBuilder("Shaft")
    rings = []
    z_top = HEEL_Z - SHAFT_INTO_HOSEL
    steps = 12
    for i in range(steps + 1):  # dense through the taper
        z = z_top - TAPER_LENGTH * i / steps
        w, d = shaft_section(z)
        rings.append((z, rounded_rect(w, d, SHAFT_CORNER)))
    for z in (BUTT_Z + 1.0, BUTT_Z):  # straight above the taper
        w, d = shaft_section(z)
        rings.append((z, rounded_rect(w, d, SHAFT_CORNER)))
    loft(b, rings)
    return b


def build_grip():
    b = MeshBuilder("GripTape")
    rings = []
    for z in (BUTT_Z + GRIP_LENGTH, BUTT_Z):
        w, d = shaft_section(z)
        rings.append((z, rounded_rect(w + 2 * TAPE_PAD, d + 2 * TAPE_PAD, SHAFT_CORNER + TAPE_PAD)))
    loft(b, rings)
    return b


def build_knob():
    b = MeshBuilder("Knob")
    w, d = shaft_section(BUTT_Z)
    profile = (  # (distance up the shaft from the butt, extra size each side)
        (KNOB_LENGTH, TAPE_PAD + 0.004),
        (KNOB_LENGTH * 0.6, KNOB_BULGE * 0.85),
        (KNOB_LENGTH * 0.25, KNOB_BULGE),
        (0.0, KNOB_BULGE * 0.85),
        (-0.02, KNOB_BULGE * 0.45),
        (-0.03, KNOB_BULGE * 0.1),
    )
    rings = [(BUTT_Z + up, rounded_rect(w + 2 * pad, d + 2 * pad, SHAFT_CORNER + pad)) for up, pad in profile]
    loft(b, rings, cap_end=True)
    return b


def build_hosel():
    """Built in the BLADE frame (canonical pose). Returns the builder and, per ring, its center
    and its position along the hosel (0 = blade end, 1 = shaft end), for the bone weights."""
    b = MeshBuilder("Hosel")
    blade_end = Vector((HOSEL_BLADE_X, BLADE_BOTTOM + HEEL_HEIGHT / 2, 0))
    shaft_end = HEEL_POINT + DIR * HOSEL_UP_SHAFT
    p0, p3 = blade_end, shaft_end
    p1 = p0 + Vector((-1, 0, 0)) * 0.12
    p2 = p3 - DIR * 0.22
    w_shaft, d_shaft = shaft_section(HEEL_Z - HOSEL_UP_SHAFT)
    _, _, _, th_blade = blade_profile(HOSEL_BLADE_X)
    rings, info = [], []
    for i in range(HOSEL_RINGS + 1):
        t = i / HOSEL_RINGS
        mt = 1 - t
        pos = p0 * mt ** 3 + p1 * 3 * mt * mt * t + p2 * 3 * mt * t * t + p3 * t ** 3
        tan = (p1 - p0) * 3 * mt * mt + (p2 - p1) * 6 * mt * t + (p3 - p2) * 3 * t * t
        tan.normalize()
        n_in = Vector((-tan.y, tan.x, 0))  # in the blade's plane, across the hosel
        n_out = Vector((0, 0, 1))  # the blade's face normal
        e = smoothstep(t)
        w = lerp(HOSEL_BLADE_W, w_shaft + 2 * HOSEL_PAD, e)
        d = lerp(th_blade + 2 * HOSEL_PAD, d_shaft + 2 * HOSEL_PAD, e)
        outline = rounded_rect(w, d, min(0.03, d / 2 - 0.002))
        rings.append([b.v(pos + n_in * x + n_out * y) for x, y in outline])
        info.append((pos.copy(), t))
    n = len(rings[0])
    us = perimeter_u(rounded_rect(HOSEL_BLADE_W, th_blade, 0.02))
    for k in range(HOSEL_RINGS):
        va, vb = k / HOSEL_RINGS * 2, (k + 1) / HOSEL_RINGS * 2
        for i in range(n):
            j = (i + 1) % n
            b.face([rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]], [(us[i], va), (us[i + 1], va), (us[i + 1], vb), (us[i], vb)], True)
    c0 = b.v(info[0][0])
    for i in range(n):  # close the blade end
        j = (i + 1) % n
        b.face([c0, rings[0][j], rings[0][i]], [(0.5, 0.5), (0.6, 0.5), (0.5, 0.6)], False)
    return b, info


def rig_hosel(obj, info):
    """Armature with BladeBone and ShaftBone at the heel point; vertex weights blend from the
    blade bone to the shaft bone along the hosel."""
    arm_data = bpy.data.armatures.new("HoselRig")
    arm = bpy.data.objects.new("HoselRig", arm_data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, d in (("BladeBone", Vector((1, 0, 0))), ("ShaftBone", DIR)):
        eb = arm_data.edit_bones.new(name)
        eb.head = to_blender(HEEL_POINT)
        eb.tail = to_blender(HEEL_POINT + d * 0.2)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.parent = arm
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    vg_blade = obj.vertex_groups.new(name="BladeBone")
    vg_shaft = obj.vertex_groups.new(name="ShaftBone")
    centers = [(to_blender(p), t) for p, t in info]
    for v in obj.data.vertices:
        t = min(centers, key=lambda c: (c[0] - v.co).length)[1]
        ws = smoothstep((t - 0.1) / 0.8)
        vg_shaft.add([v.index], ws, "REPLACE")
        vg_blade.add([v.index], 1 - ws, "REPLACE")
    return arm


# ---------------------------------------------------------------- blade-frame pieces


def blade_profile(x):
    """(y_bottom, y_top, z_center, thickness) of the blade at x (blade frame)."""
    s = (x - BLADE_X0) / (BLADE_X1 - BLADE_X0)
    heel_cx, heel_cy = BLADE_X0 + HEEL_R, BLADE_BOTTOM + HEEL_R
    y_bot = BLADE_BOTTOM + ROCKER * smoothstep((s - 0.75) / 0.25)
    y_top = BLADE_BOTTOM + lerp(HEEL_HEIGHT, TOE_HEIGHT, s)
    if x < heel_cx:  # rounded heel
        dy = math.sqrt(max(HEEL_R * HEEL_R - (x - heel_cx) ** 2, 0))
        y_bot, y_top = heel_cy - dy, min(y_top, heel_cy + dy)
    toe_top_y = BLADE_BOTTOM + TOE_HEIGHT
    tcx, tcy = BLADE_X1 - TOE_TOP_R, toe_top_y - TOE_TOP_R
    if x > tcx:
        y_top = min(y_top, tcy + math.sqrt(max(TOE_TOP_R ** 2 - (x - tcx) ** 2, 0)))
    bcx, bcy = BLADE_X1 - TOE_BOTTOM_R, BLADE_BOTTOM + ROCKER + TOE_BOTTOM_R
    if x > bcx:
        y_bot = max(y_bot, bcy - math.sqrt(max(TOE_BOTTOM_R ** 2 - (x - bcx) ** 2, 0)))
    z_center = -CURVE_DEPTH * s * s
    thick = lerp(THICK_HEEL, THICK_TOE, s)
    return y_bot, y_top, z_center, thick


def blade_columns(x0, x1, n, pad=0.0):
    """Cross-sections along the blade: (x, y_bot, y_top, z_front, z_back), padded outward."""
    cols = []
    for i in range(n + 1):
        t = i / n
        # denser near the rounded ends
        t = 0.5 - 0.5 * math.cos(math.pi * t)
        x = lerp(x0, x1, t)
        yb, yt, zc, th = blade_profile(x)
        cols.append((x, yb - pad, yt + pad, zc - th / 2 - pad, zc + th / 2 + pad))
    return cols


def thick_strip(b, cols, cap_start=True, cap_end=True):
    """A closed shell around the blade columns: front, back, top and bottom strips (each with
    its own vertices so edges stay crisp), plus end caps."""
    def u(x):
        return (x - BLADE_X0) / UV_TILE

    def vrt(y):
        return (y - BLADE_BOTTOM) / UV_TILE

    for side in ("front", "back"):
        idx = []
        for x, yb, yt, zf, zk in cols:
            z = zf if side == "front" else zk
            idx.append((b.v((x, yb, z)), b.v((x, yt, z)), x, yb, yt))
        for k in range(len(idx) - 1):
            (b0, t0, x0, yb0, yt0), (b1, t1, x1, yb1, yt1) = idx[k], idx[k + 1]
            b.face([b0, b1, t1, t0], [(u(x0), vrt(yb0)), (u(x1), vrt(yb1)), (u(x1), vrt(yt1)), (u(x0), vrt(yt0))], True)
    for edge in ("top", "bottom"):
        idx = []
        for x, yb, yt, zf, zk in cols:
            y = yt if edge == "top" else yb
            idx.append((b.v((x, y, zf)), b.v((x, y, zk)), x))
        for k in range(len(idx) - 1):
            (f0, k0, x0), (f1, k1, x1) = idx[k], idx[k + 1]
            b.face([f0, f1, k1, k0], [(u(x0), 0), (u(x1), 0), (u(x1), 0.2), (u(x0), 0.2)], True)
    for use, col in ((cap_start, cols[0]), (cap_end, cols[-1])):
        if use and col[2] - col[1] > 1e-4:
            x, yb, yt, zf, zk = col
            q = [b.v((x, yb, zf)), b.v((x, yt, zf)), b.v((x, yt, zk)), b.v((x, yb, zk))]
            b.face(q, [(0, 0), (0, 1), (0.2, 1), (0.2, 0)], False)


def build_blade():
    b = MeshBuilder("Blade")
    thick_strip(b, blade_columns(BLADE_X0, BLADE_X1, 48))
    return b


def build_blade_tape():
    b = MeshBuilder("BladeTape")
    thick_strip(b, blade_columns(BLADE_TAPE_X0, BLADE_TAPE_X1, 32, pad=TAPE_PAD * 0.5))
    return b


# ---------------------------------------------------------------- assemble

for obj in list(bpy.data.objects):
    bpy.data.objects.remove(obj, do_unlink=True)

c, s = math.cos(math.radians(CANON_LIE)), math.sin(math.radians(CANON_LIE))
HEEL_POINT = Vector((BLADE_X0, 0, 0))
DIR = Vector((-c, s, 0))  # heel -> butt, in the blade's plane
XS, YS, ZS = Vector((s, c, 0)), Vector((0, 0, 1)), -DIR  # shaft frame axes in blade frame
CENTER = HEEL_POINT + DIR * (STICK / 2)


def shaft_to_blade_frame(p_blender):
    # p_blender is already in Blender axes; convert back, transform in Roblox axes, convert again.
    x, y, z = p_blender.x, p_blender.z, -p_blender.y
    w = CENTER + XS * x + YS * y + ZS * z
    return to_blender(w)


WOOD = (0.61, 0.43, 0.21)
DARK = (0.02, 0.02, 0.02)
WHITE = (0.85, 0.85, 0.82)
pieces = [
    build_blade().build((0.40, 0.25, 0.10)),
    build_blade_tape().build(WHITE),
    build_shaft().build(WOOD, shaft_to_blade_frame),
    build_grip().build(DARK, shaft_to_blade_frame),
    build_knob().build(DARK, shaft_to_blade_frame),
]
hosel_builder, hosel_info = build_hosel()
hosel = hosel_builder.build((0.40, 0.25, 0.10))
pieces.append(hosel)
rig = rig_hosel(hosel, hosel_info)
tri_counts = {}
for obj in pieces:
    obj.data.calc_loop_triangles()
    tri_counts[obj.name] = len(obj.data.loop_triangles)

# ---------------------------------------------------------------- previews
scene = bpy.context.scene
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "STUDIO"
scene.display.shading.color_type = "MATERIAL"
scene.display.shading.show_shadows = True
scene.display.shading.show_cavity = True
scene.render.resolution_x, scene.render.resolution_y = 1600, 900
scene.render.film_transparent = False
world = bpy.data.worlds.new("World") if not scene.world else scene.world
scene.world = world

bpy.ops.mesh.primitive_plane_add(size=40, location=to_blender((0, BLADE_BOTTOM - 0.002, 0)))
ice = bpy.context.active_object
ice.name = "PreviewIce"
ice_mat = bpy.data.materials.new("IceMat")
ice_mat.diffuse_color = (0.86, 0.9, 0.95, 1)
ice.data.materials.append(ice_mat)

cam_data = bpy.data.cameras.new("PreviewCam")
cam = bpy.data.objects.new("PreviewCam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam


def shoot(name, eye, target, lens=50):
    cam.location = to_blender(eye)
    direction = to_blender(target) - to_blender(eye)
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    cam_data.lens = lens
    scene.render.filepath = os.path.join(OUT, "preview_" + name + ".png")
    bpy.ops.render.render(write_still=True)


butt = CENTER - ZS * (STICK / 2)
mid = (Vector((0, 0, 0)) + butt) / 2
shoot("full", (mid.x + 0.3, mid.y + 0.4, 7.5), (mid.x, mid.y, 0), 35)
shoot("blade", (0.9, 0.55, -1.6), (-0.15, 0.0, 0), 50)  # forehand side, 3/4
shoot("heel", (-1.75, 0.35, 1.2), (-0.65, 0.15, 0), 50)  # back side, at the hosel
shoot("butt", (butt.x + 1.0, butt.y + 0.3, 1.0), (butt.x, butt.y, 0), 50)

# The hosel bending: the shaft pieces and ShaftBone turned about the heel point (around the
# blade's face normal) to show 25 / 45 / 75 degree shaft-to-blade angles.
from mathutils import Matrix
heel_b = to_blender(HEEL_POINT)
axis_b = to_blender((0, 0, 1))
shaft_pieces = [o for o in pieces if o.name in ("Shaft", "GripTape", "Knob")]
rest = {o.name: o.matrix_world.copy() for o in shaft_pieces}
pb = rig.pose.bones["ShaftBone"]
for lie in (25, 45, 75):
    turn = math.radians(CANON_LIE - lie)
    R = Matrix.Translation(heel_b) @ Matrix.Rotation(turn, 4, axis_b) @ Matrix.Translation(-heel_b)
    for o in shaft_pieces:
        o.matrix_world = R @ rest[o.name]
    pb.matrix = R @ pb.bone.matrix_local
    bpy.context.view_layer.update()
    shoot("hosel_%d" % lie, (-0.9, 0.35, -2.4), (-0.85, 0.25, 0), 50)
for o in shaft_pieces:
    o.matrix_world = rest[o.name]
pb.matrix = pb.bone.matrix_local
bpy.context.view_layer.update()

# ---------------------------------------------------------------- save + export
ice.select_set(False)
bpy.ops.object.select_all(action="DESELECT")
for obj in pieces + [rig]:
    obj.select_set(True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "stick.blend"))
try:
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT, "stick.glb"),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
    )
except TypeError:
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "stick.glb"), export_format="GLB", use_selection=True)

print("BUILD_STICK_RESULT", {k: v for k, v in tri_counts.items()}, "total", sum(tri_counts.values()))
