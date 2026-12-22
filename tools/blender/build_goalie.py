# Breakaway: builds the AI goalie look (docs/CHARACTER_PLAN.md section 21, step 1: style renders).
#
# Run headless:
#   "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b -P tools/blender/build_goalie.py
#
# Writes (into assets/goalie/): goalie.blend and render_*.png. Nothing is uploaded.
#
# Same style, axes and units as build_character.py (whose helpers it loads): studs, ROBLOX
# axes (X right, Y up, -Z is the goalie's front, y = 0 is the ice), the root's center 2.85
# above the ice.
#
# The rule (section 21): what a shooter sees is what blocks. The look fills the goalie's
# puck collider (SkaterFactory, Config.Goalie) seen from the front:
#   * two leg pads from the ice to PAD_HEIGHT, PAD_SPAN across both, a five-hole FIVE_HOLE_W
#     wide between them, closed at FIVE_HOLE_H by the bottom of the goalie pants;
#   * above that the body, BODY_W wide (the pants, chest, shoulder caps), nothing wider.
# The pads' front faces sit on the collider's front. The collider boxes are drawn as
# wireframes in render_goalie_collider.png to check it.
#
# Pieces are split by paint, like the skater:
#   PadBase (white), PadTrim (team: knee blocks, outer rolls, stripes), PadBoot (dark),
#   Pants, Jersey (+sleeve caps), Hem/Wide/Thin (+sleeve bands), Collar, Head (skin),
#   Face (face image), MaskShell (team), Cage (metal), MaskVents (dark).

import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))

# Load build_character.py's helpers and constants (everything before its build section).
_src = open(os.path.join(HERE, "build_character.py"), encoding="utf-8").read()
_cut = _src.index("# ---------------------------------------------------------------- build")
_ns = {"__file__": os.path.join(HERE, "build_character.py")}
exec(compile(_src[:_cut], "build_character.py", "exec"), _ns)
globals().update({k: v for k, v in _ns.items() if not k.startswith("__")})

OUT = os.path.join(ROOT, "assets", "goalie")
os.makedirs(OUT, exist_ok=True)

# ---------------------------------------------------------------- the collider (Config)
SKATER_W, SKATER_D = 2.2, 1.4  # Config.Skater.BodySize X, Z
PAD_SPAN_SCALE = float(os.environ.get("BREAKAWAY_PAD_SPAN", "1.7"))  # was 1.3: option B, wide and low
PAD_SPAN = SKATER_W * PAD_SPAN_SCALE  # across both pads
PAD_HEIGHT = float(os.environ.get("BREAKAWAY_PAD_HEIGHT", "1.0"))
TAG = os.environ.get("BREAKAWAY_TAG", "")  # suffix for the render names (to compare options)
FIVE_HOLE_W = 0.6
FIVE_HOLE_H = 0.9
BODY_W = SKATER_W * 1.0
FRONT = -SKATER_D / 2  # the collider's front face (z)

# ---------------------------------------------------------------- the look (studs, Roblox axes)
PAD = dict(x0=FIVE_HOLE_W / 2, x1=PAD_SPAN / 2 - 0.01, front=FRONT, d=0.46, r=0.07)
# The body is the skater's (TORSO, SLEEVE, PANTS, bands, TAPER, PROPORTIONS from
# build_character.py), so goalies and skaters look like one family. Only the pads and the mask
# are the goalie's own.
PANTS_STYLE = os.environ.get("BREAKAWAY_GOALIE_PANTS", "skater")  # you picked "skater" (round 3)  # "skater" (floats, like Puck) or "long" (down to the pads)
MASK_NECK = 3.95  # the neck height the mask numbers below were shaped around
# Goalie crouch, baked into the look: the whole body drops so the pants sit just above the
# pads, the torso leans forward around the hips and the head stays up (counter-lean).
CROUCH_DROP = float(os.environ.get("BREAKAWAY_CROUCH_DROP", "0.60"))  # pants bottom 1.75 -> 1.15 (pads top 1.0)
CROUCH_LEAN = math.radians(float(os.environ.get("BREAKAWAY_CROUCH_LEAN", "15")))
HEAD_COUNTER = 0.6  # like Config.Look.Pose.HeadCounter
HIP_Y, POSE_NECK_Y = 2.30, 4.25  # Config.Look.Pose
GOAL_W, GOAL_H, MIN_DEPTH = 6.0, 4.0, 1.5  # Config.Goal, Config.Goalie.MinDepth

# Mask (shape from your two reference pictures: a modern one-piece mask with a long chin, a
# wire cage over the face opening, ear holes on the sides, vents on top).
MASK = dict(cy=4.40, rx=0.51, rz=0.60, top=5.00, brow=4.60, chin_top=4.10, open_half=42,
            chin_out=0.24, chin_bottom=3.74, jaw_bottom=4.00, back_bottom=3.92, cheek_out=0.11, thick=0.035)

LINEUP = [("Blue", "light", "HALVORSEN", "30", -2.4), ("Red", "classic", "MOREAU", "1", 2.4)]  # made-up names

# ---------------------------------------------------------------- pieces


def pad(coll, side, ox, k):
    """One leg pad on `side` (-1 = left, +1 = right): white block, team knee block, outer roll
    and two stripes, dark boot strip at the bottom. Its outermost point is at x1."""
    p = PAD
    xa, xb = sorted((side * p["x0"], side * p["x1"]))
    cx, w = ox + (xa + xb) / 2, xb - xa
    front = p["front"]
    pieces = []
    # The main block sits 0.03 behind the front; the rolls and the knee block are the front.
    pieces.append(finish(rounded_box("PadBlock", coll, cx, PAD_HEIGHT / 2 + 0.06, front + 0.03 + p["d"] / 2,
                                     w, PAD_HEIGHT - 0.12, p["d"], p["r"]), M(k, "pad_base")))
    roll_x = ox + side * (p["x1"] - 0.065)
    pieces.append(finish(rounded_box("PadRoll", coll, roll_x, PAD_HEIGHT / 2 + 0.02, front + 0.09,
                                     0.13, PAD_HEIGHT - 0.08, 0.18, 0.06), M(k, "pad_trim")))
    pieces.append(finish(rounded_box("PadKnee", coll, cx - side * 0.03, PAD_HEIGHT - 0.16, front + 0.10,
                                     w - 0.12, 0.30, 0.20, 0.07), M(k, "pad_trim")))
    for y in (PAD_HEIGHT * 0.30, PAD_HEIGHT * 0.56):
        pieces.append(finish(rounded_box("PadStripe", coll, cx - side * 0.03, y, front + 0.04,
                                         w - 0.16, 0.07, 0.04, 0.015), M(k, "pad_trim")))
    pieces.append(finish(rounded_box("PadBoot", coll, cx, 0.07, front + 0.03 + p["d"] / 2,
                                     w - 0.04, 0.14, p["d"] + 0.02, 0.05), material("PadBoot", DARK, 0.7)))
    return pieces


def mask_bottom(theta):
    """Height of the mask's lower edge: the chin drops lowest at the front, the jaw is highest
    at the sides, the back plate comes down again behind."""
    c = math.cos(theta)
    front = max(0.0, c) ** 4
    back = max(0.0, -c) ** 2
    return MASK["jaw_bottom"] + (MASK["chin_bottom"] - MASK["jaw_bottom"]) * front + (MASK["back_bottom"] - MASK["jaw_bottom"]) * back


def mask_radius(theta, y):
    """Distance from the mask's vertical axis at angle theta (0 = front, +x = 90 deg) and height y."""
    m = MASK
    s, c = math.sin(theta), math.cos(theta)
    r = 1.0 / math.sqrt((s / m["rx"]) ** 2 + (c / m["rz"]) ** 2)
    if y > m["cy"]:  # dome, a little flatter on top
        t = (y - m["cy"]) / (m["top"] - m["cy"])
        r *= max(0.0, 1 - t ** 2.6) ** 0.5
        # A raised ridge front to back along the middle of the top.
        r += 0.025 * math.exp(-(s / 0.16) ** 2) * min(1.0, t * 2)
    else:  # jaw: the sides pull in toward the bottom
        t = (m["cy"] - y) / (m["cy"] - 3.9)
        r *= 1 - 0.16 * t * t * (s * s)
    # Cheeks: the shell reaches forward around the sides of the cage (one-piece mask look).
    a = abs(math.degrees(theta))
    if 3.95 < y < 4.66:
        band = math.sin(math.pi * (y - 3.95) / 0.71) ** 0.5
        r += m["cheek_out"] * math.exp(-((a - 56) / 16) ** 2) * band
    # Chin: the front juts forward and down below the mouth, like a jaw guard.
    front = max(0.0, c) ** 3
    if y < m["chin_top"] + 0.10:
        u = min(1.0, (m["chin_top"] + 0.10 - y) / 0.30)
        r += m["chin_out"] * front * (u ** 0.8)
    return r


def mask_point(ox, theta, y, out=0.0):
    r = mask_radius(theta, y) + out
    return B((ox + r * math.sin(theta), y, -r * math.cos(theta)))


def mask_shell(coll, ox, k, nt=72, ny=26):
    m = MASK
    bm = bmesh.new()
    rows = []
    for j in range(ny + 1):
        row = []
        for i in range(nt):
            th = 2 * math.pi * i / nt
            y0 = mask_bottom(th)
            row.append(bm.verts.new(mask_point(ox, th, y0 + (m["top"] - 0.002 - y0) * j / ny)))
        rows.append(row)
    top = bm.verts.new(B((ox, m["top"], 0)))
    half = math.radians(m["open_half"])
    for j in range(ny):
        for i in range(nt):
            th = 2 * math.pi * (i + 0.5) / nt
            th = th - 2 * math.pi if th > math.pi else th
            ymid = (rows[j][i].co.z + rows[j + 1][(i + 1) % nt].co.z) / 2  # Blender z = height
            if abs(th) < half and m["chin_top"] < ymid < m["brow"]:
                continue  # the face opening (the cage covers it)
            a, b = rows[j], rows[j + 1]
            bm.faces.new((a[i], a[(i + 1) % nt], b[(i + 1) % nt], b[i]))
    for i in range(nt):
        bm.faces.new((rows[-1][i], rows[-1][(i + 1) % nt], top))
    # Outward normals: check one face against the direction away from the axis.
    bm.normal_update()
    bm.faces.ensure_lookup_table()
    f = bm.faces[0]
    away = f.calc_center_median() - B((ox, f.calc_center_median().z, 0))
    away = Vector((away.x, away.y, 0))
    if f.normal.dot(away) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    obj = new_obj("MaskShell", bm, coll)
    mod = obj.modifiers.new("Thickness", "SOLIDIFY")
    mod.thickness = m["thick"]
    mod.offset = 1.0
    return finish(obj, M(k, "shell", 0.3), 45)


def tube(name, coll, points, radius, mat):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = radius
    cu.bevel_resolution = 1
    cu.use_fill_caps = True
    sp = cu.splines.new("POLY")
    sp.points.add(len(points) - 1)
    for pt, co in zip(sp.points, points):
        pt.co = (co.x, co.y, co.z, 1)
    obj = bpy.data.objects.new(name, cu)
    obj.data.materials.append(mat)
    coll.objects.link(obj)
    return obj


def cage(coll, ox):
    """The wire cage over the face opening: it bulges out in front of the face and pulls back
    in to the shell at the edges."""
    m = MASK
    metal = material("Cage", (225, 228, 232), 0.25, 1.0)
    half = math.radians(m["open_half"] + 3)
    y0, y1 = m["chin_top"] - 0.08, m["brow"] + 0.02

    def cage_pt(theta, y):
        v = (y - y0) / (y1 - y0)  # 0 .. 1 up
        theta = theta * (0.62 + 0.38 * v ** 0.7)  # narrows toward the chin
        u = theta / half  # -1 .. 1 across
        bulge = 0.15 * max(0.0, 1 - u * u) ** 0.5 * (0.6 + 0.4 * math.sin(math.pi * min(1.0, v * 1.1)))
        return mask_point(ox, theta, y, 0.02 + bulge)

    objs = []
    for deg in (-36, -21, -7, 7, 21, 36):  # vertical bars
        th = math.radians(deg)
        objs.append(tube("CageBar", coll, [cage_pt(th, y0 + (y1 - y0) * i / 12) for i in range(13)], 0.011, metal))
    for v in (0.22, 0.48, 0.74):  # horizontal bars
        y = y0 + (y1 - y0) * v
        objs.append(tube("CageBar", coll, [cage_pt(-half + 2 * half * i / 24, y) for i in range(25)], 0.011, metal))
    # The frame along the opening's edge.
    edge = [cage_pt(-half, y0 + (y1 - y0) * i / 10) for i in range(11)]
    edge += [cage_pt(-half + 2 * half * i / 24, y1) for i in range(1, 25)]
    edge += [cage_pt(half, y1 - (y1 - y0) * i / 10) for i in range(1, 11)]
    edge += [cage_pt(half - 2 * half * i / 24, y0) for i in range(1, 25)]
    objs.append(tube("CageFrame", coll, edge, 0.016, metal))
    return objs


def mask_hole(coll, ox, theta_deg, y, rx, ry, mat):
    """A dark oval hole on the mask's surface (ear holes, vents), facing out."""
    th = math.radians(theta_deg)
    c = mask_point(ox, th, y, MASK["thick"] + 0.004)
    n = (mask_point(ox, th, y, 1.0) - mask_point(ox, th, y, 0.0)).normalized()
    up = Vector((0, 0, 1))
    side = up.cross(n).normalized()
    up2 = n.cross(side).normalized()
    bm = bmesh.new()
    ring = [bm.verts.new(c + side * rx * math.cos(2 * math.pi * i / 20) + up2 * ry * math.sin(2 * math.pi * i / 20)) for i in range(20)]
    bm.faces.new(ring)
    bm.normal_update()
    bm.faces.ensure_lookup_table()
    if bm.faces[0].normal.dot(n) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    return finish(new_obj("MaskVent", bm, coll), mat, 80)


def collider_wire(coll, ox):
    """The collider boxes (pads and body) as orange wireframes, for the check render."""
    mat = material("ColliderWire", (255, 140, 0), 0.5)
    mat.node_tree.nodes.get("Principled BSDF").inputs["Emission Color"].default_value = lin((255, 140, 0))
    mat.node_tree.nodes.get("Principled BSDF").inputs["Emission Strength"].default_value = 2.0
    boxes = [(-PAD_SPAN / 2, -FIVE_HOLE_W / 2, 0, PAD_HEIGHT), (FIVE_HOLE_W / 2, PAD_SPAN / 2, 0, PAD_HEIGHT),
             (-BODY_W / 2, BODY_W / 2, FIVE_HOLE_H, 5.65)]
    for x0, x1, y0, y1 in boxes:
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=Vector((x1 - x0, SKATER_D, y1 - y0)), verts=bm.verts)
        bmesh.ops.translate(bm, vec=B((ox + (x0 + x1) / 2, (y0 + y1) / 2, 0)), verts=bm.verts)
        obj = new_obj("ColliderBox", bm, coll)
        w = obj.modifiers.new("Wire", "WIREFRAME")
        w.thickness = 0.025
        obj.data.materials.append(mat)


def M(k, key, rough=0.65):
    colors = dict(KITS_G[k])
    return material("G_" + k + "_" + key, colors[key], rough)


KITS_G = {}
for kn, kit in KITS.items():
    g = dict(kit)
    g["pad_base"] = WHITE
    g["pad_trim"] = kit["jersey"] if kit["jersey"] != WHITE else BLUE
    KITS_G[kn] = g

# ---------------------------------------------------------------- build
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
scene = bpy.context.scene
face_img = bpy.data.images.load(os.path.join(ROOT, "assets", "character", "face_default.png"))
face_mat = material("Face", (255, 255, 255), rough=0.6, image=face_img)

for kit_name, skin, name, number, ox in LINEUP:
    k = KITS_G[kit_name]
    coll = bpy.data.collections.new("Goalie_" + kit_name)
    scene.collection.children.link(coll)
    T, S, P = TORSO, SLEEVE, PANTS  # the skater's own body (build_character.py)

    pads = pad(coll, -1, ox, kit_name) + pad(coll, 1, ox, kit_name)
    if PANTS_STYLE == "long":  # skater-width pants reaching down to the pads (closes the gap)
        pants = finish(rounded_box("Pants", coll, ox, (FIVE_HOLE_H + 2.30) / 2, 0, P["w"], 2.30 - FIVE_HOLE_H, P["d"], P["r"]), M(kit_name, "pants"))
    else:  # exactly the skater's pants: the body floats above the pads, like the skaters
        pants = finish(rounded_box("Pants", coll, ox, P["cy"], 0, P["w"], P["h"], P["d"], P["r"]), M(kit_name, "pants"))

    body = [
        pants,
        finish(rounded_box("Jersey", coll, ox, T["cy"], 0, T["w"], T["h"], T["d"], T["r"]), M(kit_name, "jersey")),
        finish(band("HemBand", coll, ox, 0, T["w"], T["d"], T["r"], *HEM_BAND), M(kit_name, "hem")),
        finish(band("WideBand", coll, ox, 0, T["w"], T["d"], T["r"], *WIDE_BAND), M(kit_name, "wide")),
        finish(band("ThinBand", coll, ox, 0, T["w"], T["d"], T["r"], *THIN_BAND), M(kit_name, "thin")),
        finish(collar("Collar", coll, ox, 0), M(kit_name, "collar")),
    ]
    for side in (-1, 1):
        sx = ox + side * S["cx"]
        body.append(finish(rounded_box("Sleeve", coll, sx, S["cy"], 0, S["w"], S["h"], S["d"], S["r"]), M(kit_name, "jersey")))
        body.append(finish(band("SleeveWide", coll, sx, 0, S["w"], S["d"], S["r"], *SLEEVE_WIDE), M(kit_name, "sleeve_wide")))
        body.append(finish(band("SleeveThin", coll, sx, 0, S["w"], S["d"], S["r"], *SLEEVE_THIN), M(kit_name, "sleeve_thin")))

    # The V shape, exactly as build_character.py does it (TAPER).
    def taper_x(obj, factor_at):
        me = obj.data
        for v in me.vertices:
            v.co.x = ox + (v.co.x - ox) * factor_at(v.co.z)  # Blender z = height
        me.update()
        try:
            me.set_sharp_from_angle(angle=math.radians(35))
        except AttributeError:
            pass

    def torso_factor(y):
        t = min(1.0, max(0.0, (y - TAPER["waist_y"]) / (TAPER["full_y"] - TAPER["waist_y"])))
        return TAPER["waist"] + (1.0 - TAPER["waist"]) * t

    for obj in body[1:5]:
        if obj.name.startswith("Jersey"):
            bm = bmesh.new()
            bm.from_mesh(obj.data)
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
                                   plane_co=(0, 0, TAPER["full_y"]), plane_no=(0, 0, 1))
            bm.to_mesh(obj.data)
            bm.free()
        taper_x(obj, torso_factor)
    taper_x(pants, lambda y: TAPER["pants"])

    # Preview-only lettering (in game: SurfaceGuis, like the skaters), at the skater's spots.
    txt = M(kit_name, "text", 0.5)
    back_z = T["d"] / 2 + 0.004
    if k["outline"]:
        ol = M(kit_name, "outline", 0.5)
        body.append(text("PreviewName_Outline", coll, name, 0.22, (ox, 4.02, back_z), (90, 0, 0), ol, 0.022))
        body.append(text("PreviewNumber_Outline", coll, number, 0.80, (ox, 3.42, back_z), (90, 0, 0), ol, 0.045))
    body.append(text("PreviewName", coll, name, 0.22, (ox, 4.02, back_z + 0.006), (90, 0, 0), txt, 0.004))
    body.append(text("PreviewNumber", coll, number, 0.80, (ox, 3.42, back_z + 0.006), (90, 0, 0), txt, 0.018))
    for side in (-1, 1):
        fx = ox + side * (S["cx"] + S["w"] / 2 + 0.01)
        body.append(text("PreviewShoulder", coll, number, 0.30, (fx, 3.95, 0.0), (90, 0, 90 * side), txt, 0.007))

    # The skater's head and face (scaled about the neck like the skater's) under the mask.
    head = finish(rounded_cylinder("Head", coll, ox, 0, HEAD["y0"], HEAD["y1"], HEAD["r"], HEAD["bevel"]), material("Skin_" + skin, SKINS[skin], 0.55))
    face = face_patch("Face", coll, ox, 0, face_mat)
    mask = [mask_shell(coll, ox, kit_name)] + cage(coll, ox)
    dark = material("MaskVent", DARK, 0.8)
    for th, y, rx, ry in ((90, 4.30, 0.06, 0.06), (-90, 4.30, 0.06, 0.06), (70, 4.12, 0.035, 0.035), (-70, 4.12, 0.035, 0.035),
                          (115, 4.52, 0.03, 0.03), (-115, 4.52, 0.03, 0.03), (22, 4.86, 0.045, 0.025), (-22, 4.86, 0.045, 0.025),
                          (150, 4.70, 0.04, 0.04), (-150, 4.70, 0.04, 0.04)):
        mask.append(mask_hole(coll, ox, th, y, rx, ry, dark))

    bpy.context.view_layer.update()  # text objects only get their matrix_world here
    neck = B((ox, NECK_Y, 0))
    head_m = Matrix.Translation(neck) @ Matrix.Scale(PROPORTIONS[0], 4) @ Matrix.Translation(-neck)
    for obj in (head, face):
        obj.matrix_world = head_m @ obj.matrix_world
    # The mask was shaped around a head on a neck at MASK_NECK; move it up onto this one.
    for obj in mask:
        obj.matrix_world = Matrix.Translation(B((0, NECK_Y - MASK_NECK, 0))) @ obj.matrix_world
    # Slimmer from stomach to back, like the skater (depth only).
    mid = B((ox, 0, 0))
    body_m = Matrix.Translation(mid) @ Matrix.Diagonal((1, PROPORTIONS[1], 1, 1)) @ Matrix.Translation(-mid)
    for obj in body:
        obj.matrix_world = body_m @ obj.matrix_world

    # The crouch.
    drop = Matrix.Translation(B((0, -CROUCH_DROP, 0)))
    hip = B((ox, HIP_Y - CROUCH_DROP, 0))
    lean = Matrix.Translation(hip) @ Matrix.Rotation(-CROUCH_LEAN, 4, "X") @ Matrix.Translation(-hip)
    neck = lean @ B((ox, POSE_NECK_Y - CROUCH_DROP, 0))
    counter = Matrix.Translation(neck) @ Matrix.Rotation(HEAD_COUNTER * CROUCH_LEAN, 4, "X") @ Matrix.Translation(-neck)
    for obj in body:
        obj.matrix_world = (drop if obj is pants else lean @ drop) @ obj.matrix_world
    for obj in [head, face] + mask:
        obj.matrix_world = counter @ lean @ drop @ obj.matrix_world

    # The stick, held low in front (the normal stick: the goalie's physics stick is the normal one).
    butt, heel = Vector((ox + 0.55, 2.7, -1.0)), Vector((ox + 0.15, 0.16, -2.6))
    mid, along = (butt + heel) / 2, (heel - butt)
    shaft = rounded_box("PreviewStick", coll, 0, 0, 0, 0.13, along.length, 0.10, 0.03, 2)
    rot = B(tuple(along.normalized())).to_track_quat("Z", "Y")
    shaft.matrix_world = Matrix.Translation(B(tuple(mid))) @ rot.to_matrix().to_4x4()
    finish(shaft, material("StickShaft", (40, 40, 44), 0.4))
    finish(rounded_box("PreviewBlade", coll, heel.x - 0.65, 0.16, heel.z, 1.4, 0.28, 0.08, 0.03, 2), material("StickTape", (235, 235, 235), 0.7))

# A skater next to them for scale (its proportions as in the game are not rebuilt here: a
# plain stand-in box would mislead, so the scale shot uses the skater renders instead).

# The collider wireframes go in their own collection, shown only in the check render.
wires = bpy.data.collections.new("ColliderWires")
scene.collection.children.link(wires)
for _, _, _, _, ox in LINEUP:
    collider_wire(wires, ox)

# Triangle counts (per goalie, the Red one).
dg = bpy.context.evaluated_depsgraph_get()
tris = 0
for obj in bpy.data.collections["Goalie_Red"].objects:
    if obj.type in ("MESH", "CURVE") and not obj.name.startswith("Preview"):
        me = obj.evaluated_get(dg).to_mesh()
        me.calc_loop_triangles()
        tris += len(me.loop_triangles)
        obj.evaluated_get(dg).to_mesh_clear()
print("GOALIE_TRIS", tris)

# ---------------------------------------------------------------- scene and renders
try:
    scene.render.engine = "BLENDER_EEVEE"
except TypeError:
    scene.render.engine = "BLENDER_WORKBENCH"
scene.view_settings.view_transform = "Standard"
scene.render.resolution_x, scene.render.resolution_y = 1600, 1000
world = bpy.data.worlds.new("World")
scene.world = world
world.use_nodes = True
bg = world.node_tree.nodes.get("Background")
bg.inputs["Color"].default_value = (0.55, 0.62, 0.72, 1)
bg.inputs["Strength"].default_value = 0.9
bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, 0))
ice = bpy.context.active_object
ice.name = "PreviewIce"
ice.data.materials.append(material("Ice", (232, 240, 248), 0.2))
sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
sun.data.energy = 3.2
sun.data.angle = math.radians(8)
sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(-35))
scene.collection.objects.link(sun)
fill = bpy.data.objects.new("Fill", bpy.data.lights.new("Fill", "AREA"))
fill.data.energy = 900
fill.data.size = 10
fill.location = B((-6, 9, -8))
fill.rotation_euler = (B((6, -6, 8)) - Vector((0, 0, 0))).to_track_quat("-Z", "Y").to_euler()
scene.collection.objects.link(fill)
cam_data = bpy.data.cameras.new("PreviewCam")
cam = bpy.data.objects.new("PreviewCam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam


# The goal (Config.Goal), behind the Red goalie at the closest it plays (MinDepth), for the
# height check render only.
goal = bpy.data.collections.new("PreviewGoal")
scene.collection.children.link(goal)
red_post = material("GoalPost", (210, 30, 30), 0.35)
gx, gz, pr = LINEUP[1][4], MIN_DEPTH, 0.12
for x in (gx - GOAL_W / 2 - pr, gx + GOAL_W / 2 + pr):
    tube("GoalPost", goal, [B((x, 0, gz)), B((x, GOAL_H + pr, gz))], pr, red_post)
tube("GoalBar", goal, [B((gx - GOAL_W / 2 - pr, GOAL_H + pr, gz)), B((gx + GOAL_W / 2 + pr, GOAL_H + pr, gz))], pr, red_post)
goal.hide_render = True


def shoot(name, eye, target, lens=40, wires_on=False, goal_on=False):
    wires.hide_render = not wires_on
    goal.hide_render = not goal_on
    bpy.data.collections["Goalie_Blue"].hide_render = goal_on
    cam.location = B(eye)
    cam.rotation_euler = (B(target) - B(eye)).to_track_quat("-Z", "Y").to_euler()
    cam_data.lens = lens
    scene.render.filepath = os.path.join(OUT, "render_" + name + TAG + ".png")
    bpy.ops.render.render(write_still=True)


shoot("goalie_front", (2.5, 3.6, -12.0), (0, 2.4, 0), 40)
shoot("goalie_back", (-2.5, 4.2, 12.0), (0, 2.6, 0), 40)
shoot("goalie_side", (2.4 + 8.0, 3.2, -2.5), (2.4, 2.5, -0.3), 40)
shoot("goalie_collider", (0, 2.8, -14.0), (0, 2.6, 0), 45, wires_on=True)
shoot("mask_closeup", (2.4 + 2.2, 4.9, -3.4), (2.4, 4.38, 0), 50)
shoot("mask_side", (2.4 + 4.2, 4.5, -0.2), (2.4, 4.35, 0), 50)
shoot("mask_front", (2.4, 4.5, -4.2), (2.4, 4.35, 0), 50)
shoot("shooter_view", (0.6, 4.6, -9.0), (0, 1.2, 0), 32)
shoot("goal_height", (2.4, 2.4, -13.0), (2.4, 2.4, 0), 40, goal_on=True)
shoot("goal_height_side", (2.4 + 11.0, 2.6, -1.0), (2.4, 2.4, 0.4), 40, goal_on=True)
wires.hide_render = True

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "goalie.blend"))
print("GOALIE_DONE")
