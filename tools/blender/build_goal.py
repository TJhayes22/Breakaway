# Breakaway: builds the goal's look (docs/RINK_LOOK_PLAN.md, stage 1).
#
# Run headless:
#   "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b -P tools/blender/build_goal.py
# builds and exports only. GOAL_SHOT=reference_angle|shooter|behind renders that one preview
# instead (run them side by side, with -t to share out the processor).
#
# Writes into assets/goal/: goal.blend, goal.glb (Frame, Net, Padding) and render_*.png.
#
# Look only. The puck, sticks and skaters hit the invisible shapes built from Config.Goal
# (PuckGoal, StickObstacles, RinkBuilder), which don't change; this model is fitted to them.
# All sizes in studs, in goal space: d = behind the goal line, y = up, z = across the mouth.
# Blender axes: X = z, Y = d, Z = y. Origin: middle of the goal line, on the ice.

import math
import os

import bpy
from mathutils import Vector

# ------------------------------------------------ Config.Goal (keep the same)
BAR = 0.1
W = 6 / 2 + BAR  # post centers
TOP = 4 + BAR  # crossbar center
DT, DB = 2.0, 3.5  # net depth at the top and on the ice

# ------------------------------------------------ look
FRAME_R = 0.12  # posts and crossbar (0.02 over the collision bar)
CORNER_R = 0.35  # rounded top corners
MESH = float(os.environ.get("GOAL_MESH", "0.25"))  # gap between strands
STRAND = float(os.environ.get("GOAL_STRAND", "0.035"))  # strand width
BULGE = 0.04  # the net's sides and back sit up to this far outside the collision walls. Was 0.2:
# pucks lying against the outside sank into the padding (2026-12-22 playtest)
SAG = 0.12  # the back hangs inward by this halfway up
TOP_SAG = 0.05
ROUND = 14  # was 6.5: a puck in the back corner poked out through the padding.
# squareness of the curve around the back (2 = ellipse, high = box)
SKIRT_H = 0.42
RAIL_R = 0.045

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "assets", "goal")
TAG = os.environ.get("GOAL_TAG", "")
bpy.ops.wm.read_factory_settings(use_empty=True)


def P(z, d, y):
    return Vector((z, d, y))


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def inset(y):
    """The rounded top edge: matches the posts' rounded corners exactly."""
    k = y - (TOP - CORNER_R)
    return 0.0 if k <= 0 else CORNER_R - math.sqrt(max(0.0, CORNER_R**2 - k * k))


def depth(y):
    t = y / TOP
    return (DB + 0.6 * BULGE) * (1 - t) + (DT + 0.6 * BULGE) * t - SAG * math.sin(math.pi * t) - inset(y)


def ring(y, theta):
    """The net around the back at height y; theta 0 = right post, pi = left post."""
    c, s = math.cos(theta), max(0.0, math.sin(theta))
    d = depth(y) * s ** (2 / ROUND)
    half = W + BULGE * smooth(d / 1.2) - inset(y)
    return math.copysign(half * abs(c) ** (2 / ROUND), c), d


# Angles spaced evenly along the ice outline, so the strands are evenly spaced.
def even_angles(gap):
    # Sample evenly along the back and along the sides: plain angle steps are far too coarse
    # in the middle of each (the curve is nearly a box there).
    n, e = 1500, ROUND / 2
    quarter = {0.0, math.pi / 2}
    for i in range(1, n):
        quarter.add(math.acos((i / n) ** e))
        quarter.add(math.asin((i / n) ** e))
    quarter = sorted(quarter)
    th = quarter + [math.pi - a for a in reversed(quarter[:-1])]
    pts = [ring(0, a) for a in th]
    acc = [0.0]
    for p0, p1 in zip(pts, pts[1:]):
        acc.append(acc[-1] + math.dist(p0, p1))
    count = round(acc[-1] / gap)
    out, j = [], 0
    for k in range(count + 1):
        want = acc[-1] * k / count
        while j < len(th) - 2 and acc[j + 1] < want:
            j += 1
        span = acc[j + 1] - acc[j]
        out.append(th[j] + (th[j + 1] - th[j]) * ((want - acc[j]) / span if span > 0 else 0))
    return out


class Builder:
    def __init__(self, name, color, rough=0.5):
        self.name, self.color, self.rough = name, color, rough
        self.v, self.f = [], []

    def tube(self, path, r, sides, closed_caps=True):
        base = len(self.v)
        up = None
        for i, p in enumerate(path):
            t = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
            if up is None:
                up = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((0, 1, 0))
            up = (up - t * up.dot(t)).normalized()
            side = t.cross(up)
            for k in range(sides):
                a = 2 * math.pi * k / sides
                self.v.append(p + (up * math.cos(a) + side * math.sin(a)) * r)
        for i in range(len(path) - 1):
            for k in range(sides):
                a, b = base + i * sides + k, base + i * sides + (k + 1) % sides
                self.f.append((a, a + sides, b + sides, b))
        if closed_caps:
            self.f.append(tuple(base + k for k in range(sides)))
            last = base + (len(path) - 1) * sides
            self.f.append(tuple(last + k for k in reversed(range(sides))))

    def loft(self, rows, wrap):
        """rows: lists of points, all the same length; wrap closes each row."""
        base, n = len(self.v), len(rows[0])
        for row in rows:
            self.v.extend(row)
        for i in range(len(rows) - 1):
            for k in range(n if wrap else n - 1):
                a, b = base + i * n + k, base + i * n + (k + 1) % n
                self.f.append((a, a + n, b + n, b))
        if wrap:
            self.f.append(tuple(base + k for k in range(n)))
            self.f.append(tuple(base + (len(rows) - 1) * n + k for k in reversed(range(n))))

    def build(self, auto_smooth=True):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata([tuple(p) for p in self.v], [], self.f)
        me.validate()
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.collection.objects.link(ob)
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        if auto_smooth:
            bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40))
        ob.select_set(False)
        mat = bpy.data.materials.new(self.name)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (*self.color, 1)
        bsdf.inputs["Roughness"].default_value = self.rough
        me.materials.append(mat)
        me.calc_loop_triangles()
        print(f"{self.name}: {len(me.loop_triangles)} tris")
        return ob


# ------------------------------------------------ frame
frame = Builder("Frame", (0.60, 0.012, 0.016), 0.35)
path = [P(-W, 0, 0), P(-W, 0, TOP - CORNER_R)]
for i in range(1, 9):
    a = math.pi / 2 * i / 8
    path.append(P(-W + CORNER_R * (1 - math.cos(a)), 0, TOP - CORNER_R + CORNER_R * math.sin(a)))
path += [Vector((-p.x, p.y, p.z)) for p in reversed(path)]
frame.tube(path, FRAME_R, 14)
rail = [P(*ring(SKIRT_H, a), SKIRT_H) for a in even_angles(0.22)]
frame.tube(rail, RAIL_R, 6)

# ------------------------------------------------ net
net = Builder("Net", (0.80, 0.80, 0.77), 0.8)
R = STRAND / math.sqrt(3)  # three-sided strands about STRAND wide
angles = even_angles(MESH)
levels = round((TOP - SKIRT_H) / MESH)
# Down the back and sides: more points through the rounded top edge.
ys = [SKIRT_H + (TOP - CORNER_R - SKIRT_H) * i / 6 for i in range(7)]
ys += [TOP - CORNER_R + CORNER_R * math.sin(math.pi / 2 * i / 4) for i in range(1, 5)]
ends = []
for a in angles[1:-1]:
    line = [P(*ring(y, a), y) for y in ys]
    net.tube(line, R, 3, False)
    ends.append(line[-1])
# Around: level strands, evenly spaced along the back's height (and over the rounded edge).
coarse = even_angles(0.33)
arc = CORNER_R * math.pi / 2
length = (TOP - CORNER_R - SKIRT_H) + arc
for i in range(1, levels + 1):
    s = length * i / (levels + 0.5)
    straight = TOP - CORNER_R - SKIRT_H
    y = SKIRT_H + s if s <= straight else TOP - CORNER_R + CORNER_R * math.sin((s - straight) / CORNER_R)
    net.tube([P(*ring(y, a), y) for a in coarse], R, 3, False)


# Top: the strands from the back and the sides carry on across it.
def top_y(z, d):
    zz, dd = abs(z) / (W - CORNER_R), d / depth(TOP)
    return TOP - TOP_SAG * max(0, 1 - zz**4) * max(0, 4 * dd * (1 - dd))


half_top = W - CORNER_R
for e in ends:
    z, d = e.x, e.y
    if d / depth(TOP) >= abs(z) / half_top - 1e-6:
        net.tube([P(z, d * k / 5, top_y(z, d * k / 5)) for k in range(6)], R, 3, False)
    elif z > 0:
        net.tube([P(z - 2 * z * k / 10, d, top_y(z - 2 * z * k / 10, d)) for k in range(11)], R, 3, False)

# ------------------------------------------------ padding (white canvas)
pad = Builder("Padding", (0.86, 0.87, 0.88), 0.85)
rows = []
pads = even_angles(0.16)
for i, a in enumerate(pads):
    z, d = ring(0, a)
    a0, a1 = pads[max(i - 1, 0)], pads[min(i + 1, len(pads) - 1)]
    (z0, d0), (z1, d1) = ring(0, a0), ring(0, a1)
    t = Vector((z1 - z0, d1 - d0)).normalized()
    out = Vector((t.y, -t.x))
    if out.dot(Vector((z, d - 1))) < 0:
        out = -out
    # Soft folds in the canvas.
    w = 0.014 * math.sin(i * 1.9) + 0.010 * math.sin(i * 0.83 + 1)
    # Up to a lying puck's height it stays within the collision walls' thickness.
    section = [(-0.06, 0.0), (-0.06, 0.2), (-0.055, 0.32), (-0.03, SKIRT_H + 0.01),
               (0.03, SKIRT_H + 0.01), (0.03 + 0.6 * w, 0.32), (0.008, 0.2), (0.008, 0.0)]
    row = []
    for o, y in section:
        # Follow the net's lean as it rises.
        zy, dy = ring(max(y, 0), a)
        row.append(P(zy + out.x * o, dy + out.y * o, y))
    rows.append(row)
pad.loft(rows, True)
# Sleeve on the back and underside of the crossbar.
rows = []
for i in range(41):
    z = (W - CORNER_R - 0.05) * (2 * i / 40 - 1)
    rr = FRAME_R + 0.022 + 0.004 * math.sin(i * 2.1)
    arcpts = []
    for k in range(9):
        a = math.radians(-105 + 150 * k / 8)  # from underneath, around the back
        arcpts.append(P(z, math.cos(a) * rr, TOP + math.sin(a) * rr))
    for k in range(8, -1, -1):
        a = math.radians(-105 + 150 * k / 8)
        arcpts.append(P(z, math.cos(a) * (FRAME_R - 0.01), TOP + math.sin(a) * (FRAME_R - 0.01)))
    rows.append(arcpts)
pad.loft(rows, True)
# Center support: back from the crossbar under the top net, then down the inside of the back.
bar = [P(0, 0.08, TOP - 0.06), P(0, depth(TOP) * 0.5, TOP - TOP_SAG - 0.09), P(0, depth(TOP) - 0.12, TOP - 0.13)]
for i in range(1, 9):
    y = (TOP - 0.13) + (0.1 - (TOP - 0.13)) * i / 8
    bar.append(P(0, depth(min(y, TOP - CORNER_R)) - 0.09, y))
pad.tube(bar, 0.07, 10)

gaps = [math.dist(ring(0, p), ring(0, q)) for p, q in zip(angles, angles[1:])]
print(f"FIT strand gaps {min(gaps):.3f} to {max(gaps):.3f}")
objs = [b.build() for b in (frame, net, pad)]

# ------------------------------------------------ fit against the collision walls
# A puck pushed into the back corner of the collision box: how far past the drawn net it shows.
PUCK, WALL = 0.25, 0.05 + 0.01
cz = W - WALL - PUCK
cd = DB - WALL * math.hypot(TOP, DB - DT) / TOP - PUCK
outline = [ring(0.1, math.pi * i / 2000) for i in range(1001)]
worst = 0
for i in range(91):
    a = math.radians(i)
    q = (cz + PUCK * math.cos(a), cd + PUCK * math.sin(a))
    near = min(outline, key=lambda p: math.dist(p, q))
    outside = math.hypot(*[(q[0] / (W + BULGE)) ** ROUND, 0]) + (q[1] / depth(0.1)) ** ROUND > 1
    if outside:
        worst = max(worst, math.dist(near, q))
print(f"FIT puck in the back corner shows {worst:.2f} past the drawn net")
print(f"FIT back: drawn net minus wall at y=0.1/2/3.5: " + ", ".join(
    f"{depth(y) - (DB + (DT - DB) * y / TOP):+.2f}" for y in (0.1, 2, 3.5)))

# Pucks lying outside against the walls (0.05 thick half + 0.01 skin): how far the padding reaches in.
low = [v.co for v in objs[2].data.vertices if v.co.z <= 0.2]
over_side = max(abs(v.x) for v in low) - (W + WALL)
over_back = max(v.y for v in low) - (DB + WALL)
print(f"FIT padding over a puck lying outside: side {over_side:+.3f}, back {over_back:+.3f} (0 or less = clear)")

SHOT = os.environ.get("GOAL_SHOT")
bpy.ops.object.select_all(action="DESELECT")
for o in objs:
    o.select_set(True)
if not SHOT:
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "goal.glb"), export_format="GLB", use_selection=True)


# ------------------------------------------------ previews
def mat(name, color, rough):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    return m


bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
bpy.context.object.data.materials.append(mat("Ice", (0.80, 0.86, 0.90), 0.3))
bpy.ops.mesh.primitive_circle_add(vertices=96, radius=6, fill_type="NGON", location=(0, 0, 0.004))
crease = bpy.context.object
crease.data.materials.append(mat("Crease", (0.25, 0.60, 0.80), 0.35))
for v in crease.data.vertices:
    v.co.y = min(v.co.y, 0)
bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0.004))
bpy.context.object.scale = (40, 0.2, 0.012)
bpy.context.object.data.materials.append(mat("Line", (0.6, 0.02, 0.02), 0.4))
bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=0.25, depth=0.17, location=(0.7, 1.4, 0.09))
bpy.context.object.data.materials.append(mat("Puck", (0.01, 0.01, 0.01), 0.5))

scene = bpy.context.scene
world = bpy.data.worlds.new("W")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.60, 0.66, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.7
bpy.ops.object.light_add(type="AREA", location=(-5, -6, 11))
key = bpy.context.object
key.data.energy, key.data.size = 900, 7
key.rotation_euler = (Vector((0, 1, 1)) - key.location).to_track_quat("-Z", "Y").to_euler()
scene.render.engine = "CYCLES"
scene.cycles.samples = 32
scene.cycles.use_denoising = True
scene.view_settings.view_transform = "Standard"
scene.render.resolution_x, scene.render.resolution_y = 1500, 1000


def shoot(name, eye, target, lens=40):
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    scene.collection.objects.link(cam)
    cam.data.lens = lens
    cam.location = eye
    cam.rotation_euler = (Vector(target) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    scene.render.filepath = os.path.join(OUT, f"render_{name}{TAG}.png")
    bpy.ops.render.render(write_still=True)


SHOTS = {
    "reference_angle": ((5.6, -6.6, 5.2), (0.2, 1.2, 1.75), 40),
    "shooter": ((1.5, -11, 2.8), (0, 0.5, 1.9), 45),
    "behind": ((-5.5, 8.6, 4.6), (0, 1.4, 1.7), 40),
}
if SHOT:
    shoot(SHOT, *SHOTS[SHOT])
else:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "goal.blend"))
