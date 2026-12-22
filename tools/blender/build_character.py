# Breakaway: builds the floating skater look (docs/CHARACTER_PLAN.md, stage 1: style renders).
#
# Run headless:
#   "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b -P tools/blender/build_character.py
#
# Writes (into assets/character/):
#   character.blend  - open it in Blender to look at or hand-tweak the pieces
#   face_default.png - the default face image
#   render_*.png     - renders for the style review (three kits side by side)
#
# Nothing is uploaded. All dimensions are in studs, in ROBLOX axes (X right, Y up, -Z is the
# player's front, y = 0 is the ice); the script converts to Blender's Z-up axes itself.
#
# Pieces are split by paint (one mesh per color zone) so Roblox code can paint each kit:
#   Jersey, Sleeves, HemBand, WideBand, ThinBand, SleeveWide, SleeveThin, Collar - jersey slot
#   Pants - pants slot;  Head - skin;  Face - face image (swappable)
#   HelmetShell (team color), HelmetRim + ChinStrap (trim color), HelmetVents (dark),
#   HelmetRivets (metal), Visor (glass tint)
# Back name/number and shoulder numbers are preview-only text here; in game they're drawn
# with SurfaceGuis (text players choose, filtered on the server).

import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

# ---------------------------------------------------------------- dimensions (studs)
# Today's hitbox (the Root) is 2.2 wide x 5.6 tall x 1.4 deep, top at 5.65 above the ice.
PANTS = dict(cy=2.025, w=1.40, h=0.55, d=1.00, r=0.20)  # smaller pants, tucked under the jersey (1.75 .. 2.30)
TORSO = dict(cy=3.25, w=1.70, h=2.00, d=1.20, r=0.22)  # 2.25 .. 4.25
SLEEVE = dict(cx=1.00, cy=3.83, w=0.42, h=0.80, d=0.95, r=0.16)  # short sleeve caps (no arms)
HEAD = dict(y0=4.28, y1=5.18, r=0.50, bevel=0.18)  # classic rounded-cylinder head
HELMET = dict(cy=4.86, rx=0.585, ry=0.645, rz=0.645, brow=4.98, ear=4.52, ear_arch=0.20, back=4.45, thick=0.05)  # slimmer (was 0.63 x 0.68 x 0.69)
VISOR = dict(y_top=4.96, y_bot=4.67, half_angle=70, flare=0.05, thick=0.02)  # half visor: stops above the mouth
COLLAR = dict(y=4.25, major=0.40, minor=0.07)
# Proportions (CHARACTER_PLAN.md 19): (head scale, body depth scale), see the build loop.
# Option B: head -15 %, body 20 % thinner from stomach to back.
PROPORTIONS = tuple(float(v) for v in os.environ["BREAKAWAY_PROPORTIONS"].split(",")) if os.environ.get("BREAKAWAY_PROPORTIONS") else (0.85, 0.80)
# V shape: the torso keeps its full width down to just under the sleeve caps (full_y), then
# narrows in a straight line to `waist` of its width at the hem (waist_y). Stripes follow it;
# the sleeve caps stay put, so the shoulders stay wide. The pants narrow to sit under the waist.
TAPER = dict(full_y=3.45, waist_y=2.25, waist=float(os.environ.get("BREAKAWAY_WAIST", "0.70")), pants=0.86)
NECK_Y = 4.25  # the head group shrinks toward this height
HEAD_GROUP = ("Head", "Face", "Helmet", "Vent", "Rivet", "Visor", "ChinStrap")

# Stripes near the jersey's hem and the sleeves' ends (heights above the ice).
HEM_BAND = (2.43, 2.51)
WIDE_BAND = (2.57, 2.81)
THIN_BAND = (2.87, 2.93)
SLEEVE_WIDE = (3.50, 3.62)
SLEEVE_THIN = (3.66, 3.70)
BAND_PAD = 0.012  # stripes sit this far outside the jersey

# ---------------------------------------------------------------- kits (sRGB 0-255)
RED = (200, 16, 46)
BLUE = (0, 48, 150)
WHITE = (245, 245, 245)
DARK = (24, 24, 28)
KITS = {
    "Red": dict(jersey=RED, pants=RED, hem=WHITE, wide=DARK, thin=WHITE, sleeve_wide=DARK, sleeve_thin=WHITE,
                collar=DARK, shell=RED, trim=DARK, text=WHITE, outline=DARK),
    "Blue": dict(jersey=BLUE, pants=BLUE, hem=BLUE, wide=WHITE, thin=WHITE, sleeve_wide=WHITE, sleeve_thin=WHITE,
                 collar=WHITE, shell=BLUE, trim=WHITE, text=WHITE, outline=None),
    "WhiteAlt": dict(jersey=WHITE, pants=BLUE, hem=WHITE, wide=BLUE, thin=BLUE, sleeve_wide=BLUE, sleeve_thin=BLUE,
                     collar=BLUE, shell=BLUE, trim=WHITE, text=BLUE, outline=None),
}
SKINS = {"light": (255, 214, 170), "classic": (245, 205, 48), "dark": (110, 70, 45)}
LINEUP = [  # kit, skin, name, number, x offset
    ("Red", "light", "BISCUIT", "24", -3.2),
    ("Blue", "classic", "SNIPE", "91", 0.0),
    ("WhiteAlt", "dark", "WALLY", "7", 3.2),
]
VISOR_TINT = (215, 235, 255)
# Varsity-style jersey lettering: Graduate (SIL Open Font License, assets/fonts/OFL_graduate.txt).
# BREAKAWAY_FONT overrides it for comparison renders.
FONT_PATH = os.environ.get("BREAKAWAY_FONT") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "fonts", "Graduate-Regular.ttf")

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "character")
os.makedirs(OUT, exist_ok=True)

# ---------------------------------------------------------------- helpers


def B(p):
    """Roblox (x, y, z) -> Blender (x, -z, y)."""
    return Vector((p[0], -p[2], p[1]))


def lin(c):
    """sRGB 0-255 -> linear 0-1 (Blender colors are linear)."""
    out = []
    for v in c:
        v = v / 255
        out.append(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4)
    return (*out, 1.0)


_mats = {}


def material(name, rgb, rough=0.6, metal=0.0, alpha=1.0, image=None):
    key = (name, rgb, rough, metal, alpha, image)
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = lin(rgb)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if image:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = image
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
        alpha = None
    if alpha is not None:
        bsdf.inputs["Alpha"].default_value = alpha
    if image or (alpha is not None and alpha < 1):
        try:
            m.surface_render_method = "BLENDED"
        except AttributeError:
            m.blend_method = "BLEND"
    m.diffuse_color = lin(rgb)
    _mats[key] = m
    return m


def finish(obj, mat, smooth_angle=35):
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    try:
        obj.data.shade_smooth()
        obj.data.set_sharp_from_angle(angle=math.radians(smooth_angle))
    except AttributeError:
        for p in obj.data.polygons:
            p.use_smooth = True
    return obj


def new_obj(name, bm, coll):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    coll.objects.link(obj)
    return obj


def rounded_box(name, coll, cx, cy, cz, w, h, d, r, seg=5):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector((w, d, h)), verts=bm.verts)  # Blender x = w, y = d, z = h
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=r, segments=seg, profile=0.5, affect="EDGES", clamp_overlap=True)
    bmesh.ops.translate(bm, vec=B((cx, cy, cz)), verts=bm.verts)
    return new_obj(name, bm, coll)


def rounded_rect(w, d, r, per_corner=6):
    """Closed outline in the x/z plane (Roblox), corner radius r."""
    r = min(r, w / 2 - 1e-4, d / 2 - 1e-4)
    cx, cz = w / 2 - r, d / 2 - r
    pts = []
    for sx, sz, a0 in ((cx, cz, 0), (-cx, cz, 90), (-cx, -cz, 180), (cx, -cz, 270)):
        for i in range(per_corner + 1):
            a = math.radians(a0 + 90 * i / per_corner)
            pts.append((sx + r * math.cos(a), sz + r * math.sin(a)))
    return pts


def band(name, coll, cx, cz, w, d, r, y0, y1, pad=BAND_PAD):
    """A stripe: a rounded-rectangle ring hugging a box's sides between heights y0 and y1."""
    bm = bmesh.new()
    rings = []
    e = min(0.012, (y1 - y0) / 4)
    for y, p in ((y0, pad * 0.25), (y0 + e, pad), (y1 - e, pad), (y1, pad * 0.25)):
        outline = rounded_rect(w + 2 * p, d + 2 * p, r + p)
        rings.append([bm.verts.new(B((cx + x, y, cz + z))) for x, z in outline])
    n = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return new_obj(name, bm, coll)


def rounded_cylinder(name, coll, cx, cz, y0, y1, r, bevel, seg=48, bevel_seg=6):
    """Classic Roblox head: a vertical cylinder with rounded top and bottom edges."""
    bm = bmesh.new()
    profile = []  # (radius, y) from bottom center up to top center
    profile.append((0.0, y0))
    for i in range(bevel_seg + 1):
        a = math.radians(-90 + 90 * i / bevel_seg)
        profile.append((r - bevel + bevel * math.cos(a), y0 + bevel + bevel * math.sin(a)))
    for i in range(bevel_seg + 1):
        a = math.radians(90 * i / bevel_seg)
        profile.append((r - bevel + bevel * math.cos(a), y1 - bevel + bevel * math.sin(a)))
    profile.append((0.0, y1))
    rows = []
    for rad, y in profile:
        if rad == 0:
            rows.append([bm.verts.new(B((cx, y, cz)))])
        else:
            rows.append([bm.verts.new(B((cx + rad * math.sin(2 * math.pi * k / seg), y, cz - rad * math.cos(2 * math.pi * k / seg)))) for k in range(seg)])
    for a, b in zip(rows, rows[1:]):
        if len(a) == 1:
            for k in range(seg):
                bm.faces.new((a[0], b[(k + 1) % seg], b[k]))
        elif len(b) == 1:
            for k in range(seg):
                bm.faces.new((a[k], a[(k + 1) % seg], b[0]))
        else:
            for k in range(seg):
                bm.faces.new((a[k], a[(k + 1) % seg], b[(k + 1) % seg], b[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return new_obj(name, bm, coll)


def head_radius_at(y):
    """Radius of the head's side at height y (for the face patch and checks)."""
    h = HEAD
    if y < h["y0"] + h["bevel"]:
        dy = h["y0"] + h["bevel"] - y
        return h["r"] - h["bevel"] + math.sqrt(max(h["bevel"] ** 2 - dy * dy, 0))
    if y > h["y1"] - h["bevel"]:
        dy = y - (h["y1"] - h["bevel"])
        return h["r"] - h["bevel"] + math.sqrt(max(h["bevel"] ** 2 - dy * dy, 0))
    return h["r"]


def face_patch(name, coll, cx, cz, image_mat, y0=4.38, y1=4.98, half_angle=58, pad=0.006, nu=24, nv=12):
    """The face: a patch on the front of the head, UV-mapped 0..1 so a face image fills it."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    grid = []
    for j in range(nv + 1):
        y = y0 + (y1 - y0) * j / nv
        rad = head_radius_at(y) + pad
        row = []
        for i in range(nu + 1):
            t = math.radians(-half_angle + 2 * half_angle * i / nu)
            row.append(bm.verts.new(B((cx + rad * math.sin(t), y, cz - rad * math.cos(t)))))
        grid.append(row)
    for j in range(nv):
        for i in range(nu):
            f = bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
            for loop, (u, v) in zip(f.loops, ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))):
                loop[uv_layer].uv = (u / nu, v / nv)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = new_obj(name, bm, coll)
    return finish(obj, image_mat, 80)


# ---- hockey helmet (CHARACTER_PLAN.md 14): a parametric shell, not a cut sphere.
# Around the head: theta = 0 is the front (-Z), 90 the right side (+X), 180 the back.
# Up the shell: e = elevation angle; e = 90 is the top. The bottom edge (rim) height depends
# on theta: high over the brow, dropping into ear guards at the sides and lower at the back.


def smooth(a, b, t):
    t = max(0.0, min(1.0, (t - a) / (b - a)))
    return t * t * (3 - 2 * t)


def rim_y(theta):
    """Height of the helmet's bottom edge at angle theta (degrees, 0 = front)."""
    h = HELMET
    t = abs(((theta + 180) % 360) - 180)
    y = h["brow"]
    y += (h["ear"] - h["brow"]) * smooth(50, 73, t)  # temples drop into the ear guards
    if 79 < t < 121:  # a rounded arch, a little in front of the ear, between the ear guard's two flaps
        y += h["ear_arch"] * (0.5 - 0.5 * math.cos(2 * math.pi * (t - 79) / 42))
    y += (h["back"] - h["ear"]) * smooth(128, 165, t)  # the back comes down a little lower
    return y


def shell_point(theta, y, out=0.0):
    """Point on the shell's outer surface at angle theta (deg) and height y, pushed out by out."""
    h = HELMET
    th = math.radians(theta)
    if y >= h["cy"]:
        se = min((y - h["cy"]) / h["ry"], 1.0)
        f = math.sqrt(max(1 - se * se, 0))
    else:
        f = 1 - 0.035 * min((h["cy"] - y) / 0.4, 1.0)  # near-vertical sides below the widest point (clears the head)
    s, c = math.sin(th), math.cos(th)
    # A little boxy (superellipse), like a real shell.
    n = 2.5
    sx = math.copysign(abs(s) ** (2 / n), s)
    cz = math.copysign(abs(c) ** (2 / n), c)
    norm = math.sqrt(sx * sx + cz * cz) or 1
    x = h["rx"] * f * sx / norm * math.sqrt(sx * sx + cz * cz) ** 0.0
    z = -h["rz"] * f * cz / norm
    x = h["rx"] * f * sx
    z = -h["rz"] * f * cz
    # Scale back so the superellipse stays inside rx/rz.
    k = 1 / max(math.hypot(sx, cz), 1e-6)
    k = 1.0 if k > 1 else k ** 0.35
    x, z = x * k, z * k
    # Outward offset, roughly along the surface normal.
    if out:
        ny = (y - h["cy"]) / h["ry"] if y >= h["cy"] else 0.0
        hn = math.sqrt(max(1 - ny * ny, 0))
        x += s * hn * out
        z -= c * hn * out
        y += ny * out
    return x, y, z


def shell_detail(theta, y):
    """Outward bumps and inward channels (studs) at a point: ridged top, raised brow panel."""
    h = HELMET
    x, _, z = shell_point(theta, y)
    d = 0.0
    if y > h["cy"] + 0.05:
        top = smooth(h["cy"] + 0.05, h["cy"] + 0.25, y)
        for gx in (-0.21, 0.21):
            d -= 0.045 * top * math.exp(-((x - gx) / 0.05) ** 2)  # two channels front to back
    t = abs(((theta + 180) % 360) - 180)
    band = (1 - smooth(50, 58, t)) * (1 - smooth(rim_y(theta) + 0.15, rim_y(theta) + 0.17, y))
    d += 0.03 * band  # raised brow panel over the face
    return d


def helmet_shell(name, coll, cx, cz, nt=60, ne=14):  # ~3,400 tris with the thickness
    h = HELMET
    bm = bmesh.new()
    rows = []
    for j in range(ne + 1):
        row = []
        for i in range(nt):
            theta = 360 * i / nt
            y0 = rim_y(theta)
            t = j / ne
            # Heights from the rim up to the top, denser near the rim (detail lives there).
            y = y0 + (h["cy"] + h["ry"] - y0) * (1 - math.cos(t * math.pi / 2)) if j < ne else h["cy"] + h["ry"]
            if j == ne:
                row.append(None)
                continue
            x, yy, z = shell_point(theta, y, shell_detail(theta, y))
            row.append(bm.verts.new(B((cx + x, yy, cz + z))))
        rows.append(row)
    top = bm.verts.new(B((cx, h["cy"] + h["ry"], cz)))
    for j in range(ne - 1):
        for i in range(nt):
            k = (i + 1) % nt
            bm.faces.new((rows[j][i], rows[j][k], rows[j + 1][k], rows[j + 1][i]))
    for i in range(nt):
        k = (i + 1) % nt
        bm.faces.new((rows[ne - 1][i], rows[ne - 1][k], top))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = new_obj(name, bm, coll)
    mod = obj.modifiers.new("Thickness", "SOLIDIFY")
    mod.thickness = h["thick"]
    mod.offset = -1.0
    mod.use_even_offset = True
    return obj


def helmet_rim(name, coll, cx, cz, n=96):
    """Accent: a rounded edge strip all along the helmet's bottom edge."""
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = 0.026
    cu.bevel_resolution = 2
    sp = cu.splines.new("POLY")
    sp.points.add(n - 1)
    for i in range(n):
        theta = 360 * i / n
        y = rim_y(theta)
        x, yy, z = shell_point(theta, y + 0.012, shell_detail(theta, y + 0.012) - 0.02)
        p = B((cx + x, yy, cz + z))
        sp.points[i].co = (p.x, p.y, p.z, 1)
    sp.use_cyclic_u = True
    obj = bpy.data.objects.new(name, cu)
    coll.objects.link(obj)
    return obj


def surface_frame(cx, cz, theta, y, out):
    """A matrix on the shell at (theta, y): +Z out of the surface, +Y up along it."""
    x, yy, z = shell_point(theta, y, shell_detail(theta, y) + out)
    p = B((cx + x, yy, cz + z))
    x2, y2, z2 = shell_point(theta, y + 0.02, shell_detail(theta, y + 0.02) + out)
    x3, y3, z3 = shell_point(theta + 1.0, y, shell_detail(theta + 1.0, y) + out)
    up = (B((cx + x2, y2, cz + z2)) - p).normalized()
    side = (B((cx + x3, y3, cz + z3)) - p).normalized()
    normal = side.cross(up).normalized()
    side = up.cross(normal).normalized()
    m = Matrix((side, up, normal)).transposed().to_4x4()
    m.translation = p
    return m


def vent(name, coll, cx, cz, theta, y, w, hgt, rings=4, n=24):
    """A dark vent slot lying flush on the shell (it follows the surface; nothing sticks out)."""
    _, _, z0 = shell_point(theta, y)
    x0, _, _ = shell_point(theta, y)
    radius = max(math.hypot(x0, z0), 0.3)
    outline = []  # rounded slot (superellipse) in (arc length, height)
    for k in range(n):
        a = 2 * math.pi * k / n
        c, s_ = math.cos(a), math.sin(a)
        outline.append((w / 2 * math.copysign(abs(c) ** 0.5, c), hgt / 2 * math.copysign(abs(s_) ** 0.5, s_)))
    bm = bmesh.new()

    def on_shell(u, v):
        th = theta + math.degrees(u / radius)
        yy = y + v
        px, py, pz = shell_point(th, yy, shell_detail(th, yy) + 0.004)
        return bm.verts.new(B((cx + px, py, cz + pz)))

    center = on_shell(0, 0)
    ring_verts = [[on_shell(u * r / rings, v * r / rings) for u, v in outline] for r in range(1, rings + 1)]
    for k in range(n):
        bm.faces.new((center, ring_verts[0][k], ring_verts[0][(k + 1) % n]))
    for r in range(rings - 1):
        a_, b_ = ring_verts[r], ring_verts[r + 1]
        for k in range(n):
            bm.faces.new((a_[k], b_[k], b_[(k + 1) % n], a_[(k + 1) % n]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return new_obj(name, bm, coll)


def rivet(name, coll, cx, cz, theta, y):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=0.028)
    obj = new_obj(name, bm, coll)
    obj.matrix_world = surface_frame(cx, cz, theta, y, 0.0)
    return obj


def visor(name, coll, cx, cz, n=40):
    """Half visor: from temple to temple under the brow panel, flaring out a little at the bottom."""
    v = VISOR
    bm = bmesh.new()
    top, bot = [], []
    for i in range(n + 1):
        theta = -v["half_angle"] + 2 * v["half_angle"] * i / n
        x, y, z = shell_point(theta, v["y_top"], 0.03 + 0.022)
        top.append(bm.verts.new(B((cx + x, v["y_top"], cz + z))))
        th = math.radians(theta)
        xb, _, zb = shell_point(theta, v["y_top"], 0.03 + 0.022 + v["flare"])
        bot.append(bm.verts.new(B((cx + xb, v["y_bot"], cz + zb))))
    for i in range(n):
        bm.faces.new((bot[i], bot[i + 1], top[i + 1], top[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = new_obj(name, bm, coll)
    mod = obj.modifiers.new("Thickness", "SOLIDIFY")
    mod.thickness = v["thick"]
    return obj


def chin_strap(name, coll, cx, cz):
    """From the bottom of each ear guard, under the chin."""
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = 0.03
    cu.bevel_resolution = 3
    sp = cu.splines.new("BEZIER")
    xr, yr, zr = shell_point(75, rim_y(75) + 0.04, -0.03)  # from the front of the ear guard
    pts = [(-xr, yr, zr), (-0.44, 4.36, -0.22), (0.0, 4.29, -0.47), (0.44, 4.36, -0.22), (xr, yr, zr)]
    sp.bezier_points.add(len(pts) - 1)
    for bp, p in zip(sp.bezier_points, pts):
        bp.co = B((cx + p[0], p[1], cz + p[2]))
        bp.handle_left_type = bp.handle_right_type = "AUTO"
    obj = bpy.data.objects.new(name, cu)
    coll.objects.link(obj)
    return obj


def collar(name, coll, cx, cz):
    c = COLLAR
    bm = bmesh.new()
    nu, nv = 36, 6
    rows = []
    for i in range(nu):
        a = 2 * math.pi * i / nu
        ring = []
        for j in range(nv):
            b = 2 * math.pi * j / nv
            rr = c["major"] + c["minor"] * math.cos(b)
            ring.append(bm.verts.new(B((cx + rr * math.sin(a), c["y"] + c["minor"] * 0.8 * math.sin(b), cz - rr * math.cos(a)))))
        rows.append(ring)
    for i in range(nu):
        for j in range(nv):
            a, b2 = rows[i], rows[(i + 1) % nu]
            bm.faces.new((a[j], b2[j], b2[(j + 1) % nv], a[(j + 1) % nv]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return new_obj(name, bm, coll)


def text(name, coll, body, size, loc, rot_deg, mat, offset=0.0):
    cu = bpy.data.curves.new(name, "FONT")
    cu.body = body
    cu.size = size
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.offset = offset
    try:
        cu.font = bpy.data.fonts.load(FONT_PATH, check_existing=True)
    except Exception:
        pass
    obj = bpy.data.objects.new(name, cu)
    obj.location = B(loc)
    obj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
    obj.data.materials.append(mat)
    coll.objects.link(obj)
    return obj


def face_image(path, size=512):
    """Default face: two tall eyes with a shine, a small smile. Drawn in our own simple style."""
    img = np.zeros((size, size, 4), dtype=np.float32)
    ys, xs = np.mgrid[0:size, 0:size] / (size - 1)  # row 0 = bottom (Blender images start at the bottom)
    ink = np.array([0.04, 0.04, 0.05, 1.0])
    for ex in (0.36, 0.64):
        eye = ((xs - ex) / 0.055) ** 2 + ((ys - 0.62) / 0.095) ** 2 <= 1
        img[eye] = ink
        shine = ((xs - ex - 0.018) / 0.018) ** 2 + ((ys - 0.66) / 0.022) ** 2 <= 1
        img[shine] = (1, 1, 1, 1)
    rr = np.sqrt((xs - 0.5) ** 2 + ((ys - 0.40) / 0.8) ** 2)
    smile = (np.abs(rr - 0.16) <= 0.018) & (ys < 0.36) & (np.abs(xs - 0.5) < 0.13)
    img[smile] = ink
    im = bpy.data.images.new("FaceDefault", size, size, alpha=True)
    im.pixels = img.ravel()
    im.filepath_raw = path
    im.file_format = "PNG"
    im.save()
    return im


# ---------------------------------------------------------------- build
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
scene = bpy.context.scene

face_png = os.path.join(OUT, "face_default.png")
face_mat = material("Face", (255, 255, 255), rough=0.6, image=face_image(face_png))
glass = material("VisorGlass", VISOR_TINT, rough=0.05, alpha=0.07)

tri_counts = {}
for kit_name, skin, name, number, ox in LINEUP:
    k = KITS[kit_name]
    coll = bpy.data.collections.new("Skater_" + kit_name)
    scene.collection.children.link(coll)
    M = lambda key, rough=0.65: material(kit_name + "_" + key, k[key], rough)
    T, S, P = TORSO, SLEEVE, PANTS
    pieces = [
        finish(rounded_box("Pants", coll, ox, P["cy"], 0, P["w"], P["h"], P["d"], P["r"]), M("pants")),
        finish(rounded_box("Jersey", coll, ox, T["cy"], 0, T["w"], T["h"], T["d"], T["r"]), M("jersey")),
        finish(band("HemBand", coll, ox, 0, T["w"], T["d"], T["r"], *HEM_BAND), M("hem")),
        finish(band("WideBand", coll, ox, 0, T["w"], T["d"], T["r"], *WIDE_BAND), M("wide")),
        finish(band("ThinBand", coll, ox, 0, T["w"], T["d"], T["r"], *THIN_BAND), M("thin")),
        finish(collar("Collar", coll, ox, 0), M("collar")),
    ]
    for side in (-1, 1):
        sx = ox + side * S["cx"]
        tag = "L" if side < 0 else "R"
        pieces.append(finish(rounded_box("Sleeve" + tag, coll, sx, S["cy"], 0, S["w"], S["h"], S["d"], S["r"]), M("jersey")))
        pieces.append(finish(band("SleeveWide" + tag, coll, sx, 0, S["w"], S["d"], S["r"], *SLEEVE_WIDE), M("sleeve_wide")))
        pieces.append(finish(band("SleeveThin" + tag, coll, sx, 0, S["w"], S["d"], S["r"], *SLEEVE_THIN), M("sleeve_thin")))
    pieces.append(finish(rounded_cylinder("Head", coll, ox, 0, HEAD["y0"], HEAD["y1"], HEAD["r"], HEAD["bevel"]), material("Skin_" + skin, SKINS[skin], 0.55)))
    pieces.append(face_patch("Face", coll, ox, 0, face_mat))
    pieces.append(finish(helmet_shell("HelmetShell", coll, ox, 0), M("shell", 0.25), 50))
    rim = helmet_rim("HelmetRim", coll, ox, 0)
    rim.data.materials.append(M("trim", 0.45))
    strap = chin_strap("ChinStrap", coll, ox, 0)
    strap.data.materials.append(M("trim", 0.5))
    vent_mat = material("HelmetVent", (30, 30, 34), 0.8)
    for vname, th, vy, vw, vh in (("VentFront", 0, 5.27, 0.26, 0.07), ("VentSideL", -62, 5.10, 0.18, 0.05),
                                  ("VentSideL2", -62, 5.18, 0.14, 0.04), ("VentSideR", 62, 5.10, 0.18, 0.05),
                                  ("VentSideR2", 62, 5.18, 0.14, 0.04), ("VentBack", 180, 5.05, 0.24, 0.06)):
        pieces.append(finish(vent(vname, coll, ox, 0, th, vy, vw, vh), vent_mat))
    metal = material("Rivet", (190, 195, 205), 0.3, 1.0)
    for i, (th, ry) in enumerate(((-22, 5.05), (22, 5.05), (-71, 4.70), (71, 4.70), (-73, 4.59), (73, 4.59))):
        pieces.append(finish(rivet("Rivet%d" % i, coll, ox, 0, th, ry), metal))
    pieces.append(finish(visor("Visor", coll, ox, 0), glass, 80))

    # Preview-only text: name and number on the back, numbers on the shoulders.
    txt = M("text", 0.5)
    back_z = T["d"] / 2 + 0.004
    lift = 0.006
    if k["outline"]:
        ol = M("outline", 0.5)
        text("PreviewName_Outline", coll, name, 0.22, (ox, 4.02, back_z), (90, 0, 0), ol, 0.022)
        text("PreviewNumber_Outline", coll, number, 0.80, (ox, 3.42, back_z), (90, 0, 0), ol, 0.045)
    # Graduate is a light face; a small offset thickens it toward chunky twill jersey lettering.
    text("PreviewName", coll, name, 0.22, (ox, 4.02, back_z + lift), (90, 0, 0), txt, 0.004)
    text("PreviewNumber", coll, number, 0.80, (ox, 3.42, back_z + lift), (90, 0, 0), txt, 0.018)
    for side in (-1, 1):
        face_x = ox + side * (S["cx"] + S["w"] / 2 + 0.004)
        text("PreviewShoulder" + ("L" if side < 0 else "R"), coll, number, 0.30, (face_x + side * lift, 3.95, 0.0), (90, 0, 90 * side), txt, 0.007)

    # A floating stick in front (no gloves), roughly where the game draws it.
    butt, heel = Vector((ox + 0.75, 3.55, -0.85)), Vector((ox + 0.35, 0.16, -4.4))
    mid, along = (butt + heel) / 2, (heel - butt)
    shaft = rounded_box("PreviewStick", coll, 0, 0, 0, 0.13, along.length, 0.10, 0.03, 2)
    rot = B(tuple(along.normalized())).to_track_quat("Z", "Y")
    shaft.matrix_world = Matrix.Translation(B(tuple(mid))) @ rot.to_matrix().to_4x4()
    finish(shaft, material("StickShaft", (40, 40, 44), 0.4))
    blade = rounded_box("PreviewBlade", coll, heel.x - 0.65, 0.16, heel.z, 1.4, 0.28, 0.08, 0.03, 2)
    finish(blade, material("StickTape", (235, 235, 235), 0.7))

    # V-shaped torso (see TAPER): straight-line narrowing below full_y, in place, before scaling.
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

    for obj in list(coll.objects):
        base_name = obj.name.split(".")[0]
        if base_name == "Jersey":
            # Add an edge ring at full_y so the sides stay straight above it.
            bm = bmesh.new()
            bm.from_mesh(obj.data)
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
                                   plane_co=(0, 0, TAPER["full_y"]), plane_no=(0, 0, 1))
            bm.to_mesh(obj.data)
            bm.free()
        if base_name in ("Jersey", "HemBand", "WideBand", "ThinBand"):
            taper_x(obj, torso_factor)
        elif base_name == "Pants":
            taper_x(obj, lambda y: TAPER["pants"])

    # Proportions (CHARACTER_PLAN.md section 19): the head group shrinks evenly toward the
    # neck, the body (jersey, sleeves, bands, pants, collar, lettering) gets thinner from
    # stomach to back (depth only; shoulder width and height stay). BREAKAWAY_PROPORTIONS="head,body" overrides them for comparison renders.
    head_s, body_s = PROPORTIONS
    if (head_s, body_s) != (1.0, 1.0):
        neck = B((ox, NECK_Y, 0))
        head_m = Matrix.Translation(neck) @ Matrix.Scale(head_s, 4) @ Matrix.Translation(-neck)
        mid = B((ox, 0, 0))
        body_m = Matrix.Translation(mid) @ Matrix.Diagonal((1, body_s, 1, 1)) @ Matrix.Translation(-mid)  # Blender y = front-back
        bpy.context.view_layer.update()  # text objects only get their matrix_world here
        for obj in list(coll.objects):
            base_name = obj.name.split(".")[0]
            if base_name.startswith(("PreviewStick", "PreviewBlade")):
                continue
            head_part = base_name.startswith(HEAD_GROUP)
            obj.matrix_world = (head_m if head_part else body_m) @ obj.matrix_world

    for obj in pieces:
        if obj.type == "MESH":
            dg = bpy.context.evaluated_depsgraph_get()
            ev = obj.evaluated_get(dg)
            me = ev.to_mesh()
            me.calc_loop_triangles()
            tri_counts[obj.name.split(".")[0]] = len(me.loop_triangles)
            ev.to_mesh_clear()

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
fill.location = B((-6, 9, 8))
fill.rotation_euler = (B((6, -6, -8)) - Vector((0, 0, 0))).to_track_quat("-Z", "Y").to_euler()
scene.collection.objects.link(fill)

cam_data = bpy.data.cameras.new("PreviewCam")
cam = bpy.data.objects.new("PreviewCam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam


def shoot(name, eye, target, lens=40):
    cam.location = B(eye)
    cam.rotation_euler = (B(target) - B(eye)).to_track_quat("-Z", "Y").to_euler()
    cam_data.lens = lens
    scene.render.filepath = os.path.join(OUT, "render_" + name + ".png")
    bpy.ops.render.render(write_still=True)


shoot("lineup_front", (3.5, 4.6, -12.5), (0, 2.9, 0), 38)
shoot("lineup_back", (-3.0, 4.6, 12.5), (0, 3.0, 0), 38)
shoot("side_red", (-3.2 - 6.5, 3.6, -1.5), (-3.2, 3.0, -0.6), 40)
shoot("head_closeup", (0.9, 5.2, -2.6), (0.0, 4.75, 0), 50)
shoot("helmet_side", (2.6, 5.1, -0.9), (0.0, 4.85, 0), 50)
shoot("helmet_back", (-1.6, 5.4, 2.2), (0.0, 4.85, 0), 50)
shoot("back_closeup", (-3.2 + 1.2, 3.9, 4.2), (-3.2, 3.4, 0), 45)

# Visor tint options (first unlock set, CHARACTER_PLAN.md 5.1), on the blue skater's head.
TINTS = [  # name, sRGB, roughness, metallic, alpha
    ("Clear", (215, 235, 255), 0.05, 0.0, 0.07),
    ("Smoke", (40, 44, 52), 0.05, 0.0, 0.55),
    ("Amber", (255, 170, 30), 0.05, 0.0, 0.45),
    ("Ice Blue", (80, 180, 255), 0.05, 0.0, 0.45),
    ("Rose", (255, 90, 150), 0.05, 0.0, 0.45),
    ("Emerald", (40, 200, 110), 0.05, 0.0, 0.45),
    ("Gold Mirror", (255, 196, 60), 0.08, 1.0, 0.9),
    ("Chrome Mirror", (225, 230, 240), 0.05, 1.0, 0.9),
]
blue_visor = bpy.data.collections["Skater_Blue"].objects["Visor" if "Visor" in bpy.data.collections["Skater_Blue"].objects else [o.name for o in bpy.data.collections["Skater_Blue"].objects if o.name.startswith("Visor")][0]]
scene.render.resolution_x, scene.render.resolution_y = 480, 400
tiles = []
for tname, rgb, rough, metal, alpha in TINTS:
    m = material("Visor_" + tname, rgb, rough, metal, alpha)
    blue_visor.data.materials[0] = m
    path = os.path.join(OUT, "tint_" + tname.replace(" ", "_").lower() + ".png")
    cam.location = B((0.75, 5.0, -2.2))
    cam.rotation_euler = (B((0, 4.82, 0)) - B((0.75, 5.0, -2.2))).to_track_quat("-Z", "Y").to_euler()
    cam_data.lens = 55
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(path)
    tiles.append(np.array(im.pixels[:], dtype=np.float32).reshape(400, 480, 4))
blue_visor.data.materials[0] = glass
cols = 4
rows = [np.concatenate(tiles[r * cols:(r + 1) * cols], axis=1) for r in range(len(tiles) // cols)]
sheet = np.concatenate(rows[::-1], axis=0)  # first row on top (image rows start at the bottom)
out = bpy.data.images.new("VisorTints", sheet.shape[1], sheet.shape[0], alpha=True)
out.pixels = sheet.ravel()
out.filepath_raw = os.path.join(OUT, "render_visor_tints.png")
out.file_format = "PNG"
out.save()
for tname, *_ in TINTS:
    os.remove(os.path.join(OUT, "tint_" + tname.replace(" ", "_").lower() + ".png"))

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "character.blend"))
print("BUILD_CHARACTER_RESULT", tri_counts, "total per skater", sum(tri_counts.values()))
