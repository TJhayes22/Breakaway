# Breakaway: concept pictures of the stick cosmetics (docs/COSMETICS_PLAN.md section 4). Looks only,
# nothing here is exported or uploaded.
#
#   blender.exe -b -P tools/blender/preview_sticks.py -- [names...]     (all when left out)
#   ... -- clip northern_lights     frames of a 5 second loop, into the folder in STICK_FRAMES
#   ... -- tape northern_lights     the same stick with each tape choice
#
# Uses the real stick's pieces (assets/stick/stick.blend, made by build_stick.py), turned so the
# shaft lies along +X from the heel point at the origin: grip from x = 3.8 to the butt at 5.2, the
# blade hanging down to the left. Y is the blade's face normal, the camera looks from -Y.
# Writes assets/stick/designs/<name>_{full,blade,mid,knob}.png; tools/stick_sheet.py lays them out.
import math, os, random, sys
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "stick", "designs")
FONTS = os.path.join(ROOT, "assets", "fonts")
C = S = math.sqrt(0.5)
BUTT, GRIP = 5.2, 3.8
rnd = random.Random(7)
MOVING = False
MOVES = []  # functions of the loop time (0..1) that move something
TAPE = "own"  # own, both, handle or none (only northern_lights knows these)

bpy.ops.wm.open_mainfile(filepath=os.path.join(ROOT, "assets", "stick", "stick.blend"))
scene = bpy.context.scene
BASE = {}
heel, d = Vector((-0.7, 0, 0)), Vector((-C, S, 0))
for name in ("Blade", "BladeTape", "Hosel", "Knob"):
    o = bpy.data.objects[name]
    m = o.data.copy()
    m.transform(o.matrix_world)
    for v in m.vertices:
        p = Vector((v.co.x, v.co.z, -v.co.y)) - heel  # Roblox axes, from the heel
        v.co = (p.x * d.x + p.y * d.y, -p.z, -(p.x * S + p.y * C))
    m.materials.clear()
    BASE[name] = m
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)


def B(t, h=0.0, n=0.0):
    """A spot on the blade: t from the heel (0..1.4), h up from its middle, n off its face."""
    return Vector((-C * t + S * h, n, -S * t - C * h))


def blade_loop(t, pad=0.008):
    s, out = t / 1.4, []
    for k in range(40):
        a = k * math.pi / 20
        h = -0.025 + 0.015 * s + (0.125 + 0.015 * s + pad) * math.copysign(abs(math.cos(a)) ** 0.35, math.cos(a))
        out.append(B(t, h, 0.05 * s * s + (0.025 - 0.01 * s + pad) * math.copysign(abs(math.sin(a)) ** 0.35, math.sin(a))))
    return out


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def section(x):
    t = smooth((x - 0.45) / 1.4)
    return 0.125 + 0.035 * t, 0.095 + 0.025 * t


# ------------------------------------------------------------------ materials
class Mat:
    """Small helper around a node tree; sockets can be passed wherever a value can."""

    def __init__(self, name):
        self.m = bpy.data.materials.new(name)
        self.m.use_nodes = True
        self.t = self.m.node_tree
        self.b = next(n for n in self.t.nodes if n.type == "BSDF_PRINCIPLED")
        self.pos = self.add("ShaderNodeTexCoord").outputs["Object"]

    def put(self, sock, v):
        if isinstance(v, bpy.types.NodeSocket):
            self.t.links.new(v, sock)
        elif sock.type == "RGBA" and len(v) == 3:
            sock.default_value = (*v, 1)
        else:
            sock.default_value = v

    def add(self, kind, inputs=None, **props):
        n = self.t.nodes.new(kind)
        for k, v in props.items():
            setattr(n, k, v)
        for k, v in (inputs or {}).items():
            self.put(n.inputs[k], v)
        return n

    def math(self, op, a, b=0.0):
        return self.add("ShaderNodeMath", {0: a, 1: b}, operation=op).outputs[0]

    def scale(self, x=1, y=1, z=1, vec=None, rot=(0, 0, 0)):
        return self.add("ShaderNodeMapping", {"Vector": vec or self.pos, "Scale": (x, y, z), "Rotation": rot}).outputs[0]

    def noise(self, scale, vec=None, detail=4, rough=0.55, warp=0.0):
        return self.add("ShaderNodeTexNoise", {"Vector": vec or self.pos, "Scale": scale, "Detail": detail, "Roughness": rough, "Distortion": warp}).outputs[0]

    def cells(self, scale, vec=None, edge=False, rand=1.0):
        n = self.add("ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE" if edge else "F1")
        self.put(n.inputs["Vector"], vec or self.pos)
        self.put(n.inputs["Scale"], scale)
        self.put(n.inputs["Randomness"], rand)
        return n

    def warp(self, amount, scale):
        """Object position pushed around by noise."""
        n = self.add("ShaderNodeTexNoise", {"Vector": self.pos, "Scale": scale})
        off = self.add("ShaderNodeVectorMath", {0: n.outputs[1], 1: (0.5, 0.5, 0.5)}, operation="SUBTRACT").outputs[0]
        off = self.add("ShaderNodeVectorMath", {0: off, 1: (amount,) * 3}, operation="MULTIPLY").outputs[0]
        return self.add("ShaderNodeVectorMath", {0: self.pos, 1: off}, operation="ADD").outputs[0]

    def xyz(self, vec=None):
        return self.add("ShaderNodeSeparateXYZ", {0: vec or self.pos}).outputs

    def ramp(self, fac, stops, hard=False):
        n = self.add("ShaderNodeValToRGB", {0: fac})
        r = n.color_ramp
        r.interpolation = "CONSTANT" if hard else "LINEAR"
        while len(r.elements) < len(stops):
            r.elements.new(0.5)
        for e, (p, c) in zip(r.elements, stops):
            c = (c, c, c) if isinstance(c, (int, float)) else c
            e.position, e.color = p, (*c, 1)
        return n.outputs[0]

    def mix(self, fac, a, b):
        n = self.add("ShaderNodeMix", data_type="RGBA")
        self.put(n.inputs[0], fac), self.put(n.inputs[6], a), self.put(n.inputs[7], b)
        return n.outputs[2]

    def bump(self, height, strength=0.4, dist=0.01):
        n = self.add("ShaderNodeBump", {"Height": height, "Strength": strength, "Distance": dist})
        self.put(self.b.inputs["Normal"], n.outputs[0])
        return self

    def set(self, color=None, rough=None, metal=None, glass=None, coat=None, glow=None, power=None, ior=None, alpha=None):
        for key, v in (("Base Color", color), ("Roughness", rough), ("Metallic", metal), ("Transmission Weight", glass), ("Coat Weight", coat), ("Emission Color", glow), ("Emission Strength", power), ("IOR", ior), ("Alpha", alpha)):
            if v is not None:
                self.put(self.b.inputs[key], v)
        return self


def plain(color, rough=0.5, metal=0.0, **more):
    return Mat("Plain").set(color=color, rough=rough, metal=metal, **more)


def wood(light, dark, rough=0.6):
    m = Mat("Wood")
    grain = m.noise(6, m.scale(0.5, 9, 9), 8, 0.65, 0.6)
    return m.set(color=m.ramp(grain, [(0.3, dark), (0.7, light)]), rough=rough).bump(grain, 0.25, 0.006)


# ------------------------------------------------------------------ shapes
def obj(name, mesh, mat, flat=False):
    o = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(o)
    if mat:
        mesh.materials.clear()
        mesh.materials.append(mat.m)
    if not flat and isinstance(mesh, bpy.types.Mesh):
        for p in mesh.polygons:
            p.use_smooth = True
    return o


def base(name, mat):
    return obj(name, BASE[name].copy(), mat, flat=name in ("Blade", "BladeTape"))


def sleeve(x0, x1, mat, pad=0.0, bend=None, rings=600, per=48, square=0.45, cap=True, flat=False, grow=None):
    """The shaft's own rounded shape from x0 to x1, `pad` outside it, pushed out by bend(x, angle)."""
    verts, faces = [], []
    for i in range(rings + 1):
        x = x0 + (x1 - x0) * i / rings
        w, dd = section(x)
        g = grow(x) if grow else 0
        for k in range(per):
            a = 2 * math.pi * k / per
            c, s = math.cos(a), math.sin(a)
            y = (dd / 2) * math.copysign(abs(c) ** square, c)
            z = (w / 2) * math.copysign(abs(s) ** square, s)
            n = Vector((y, z)).normalized()
            out = pad + g + (bend(x, a) if bend else 0)
            verts.append((x, y + n.x * out, z + n.y * out))
    for i in range(rings):
        for k in range(per):
            j = (k + 1) % per
            faces.append((i * per + k, i * per + j, (i + 1) * per + j, (i + 1) * per + k))
    if cap:
        faces.append(tuple(range(per)))
        faces.append(tuple(rings * per + k for k in reversed(range(per))))
    m = bpy.data.meshes.new("Sleeve")
    m.from_pydata(verts, [], faces)
    m.update()
    return obj("Sleeve", m, mat, flat)


def wrap(pitch, height):
    """Tape or leather wound round: each turn overlaps the last."""
    return lambda x, a: height * ((x / pitch + a / (2 * math.pi)) % 1.0)


def line(points, radius, mat, closed=False, taper=None):
    c = bpy.data.curves.new("Line", "CURVE")
    c.dimensions, c.bevel_depth, c.bevel_resolution = "3D", radius, 5
    s = c.splines.new("POLY")
    s.points.add(len(points) - 1)
    for i, p in enumerate(points):
        s.points[i].co = (*p, 1)
        s.points[i].radius = taper(i / max(1, len(points) - 1)) if taper else 1
    s.use_cyclic_u = closed
    s.use_smooth = True
    o = bpy.data.objects.new("Line", c)
    scene.collection.objects.link(o)
    c.materials.append(mat.m)
    return o


def coil(x0, x1, radius, mat, pad=0.0, step=2.0):
    pts = []
    turns = (x1 - x0) / (radius * step)
    n = int(turns * 28)
    for i in range(n + 1):
        x = x0 + (x1 - x0) * i / n
        a = 2 * math.pi * turns * i / n
        w, dd = section(x)
        c, s = math.cos(a), math.sin(a)
        pts.append((x, (dd / 2 + pad) * math.copysign(abs(c) ** 0.5, c), (w / 2 + pad) * math.copysign(abs(s) ** 0.5, s)))
    return line(pts, radius, mat)


def ball(p, r, mat, squash=(1, 1, 1), rot=(0, 0, 0), sub=4):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, radius=r, location=p, rotation=rot)
    o = bpy.context.active_object
    o.scale = squash
    o.data.materials.append(mat.m)
    for f in o.data.polygons:
        f.use_smooth = sub > 1
    return o


def cone(p, to, r, mat, r2=0.0, sides=24):
    p, to = Vector(p), Vector(to)
    bpy.ops.mesh.primitive_cone_add(vertices=sides, radius1=r, radius2=r2, depth=(to - p).length, location=(p + to) / 2, rotation=(to - p).to_track_quat("Z", "Y").to_euler())
    o = bpy.context.active_object
    o.data.materials.append(mat.m)
    for f in o.data.polygons:
        f.use_smooth = len(f.vertices) == 4 and sides > 8
    return o


def box(p, size, mat, rot=(0, 0, 0), bevel=0.004):
    bpy.ops.mesh.primitive_cube_add(size=1, location=p, rotation=rot)
    o = bpy.context.active_object
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    o.data.materials.append(mat.m)
    if bevel:
        b = o.modifiers.new("B", "BEVEL")
        b.width, b.segments = bevel, 3
    return o


def ring(p, r, thick, mat, rot=(0, 0, 0), squash=(1, 1, 1)):
    bpy.ops.mesh.primitive_torus_add(location=p, rotation=rot, major_radius=r, minor_radius=thick, major_segments=64, minor_segments=14)
    o = bpy.context.active_object
    o.scale = squash
    o.data.materials.append(mat.m)
    for f in o.data.polygons:
        f.use_smooth = True
    return o


def sheet(points, mat, thick=0.004, faces=None):
    """A thin flat shape through the points (a grid when faces are given)."""
    m = bpy.data.meshes.new("Sheet")
    m.from_pydata([tuple(p) for p in points], [], faces or [tuple(range(len(points)))])
    m.update()
    o = obj("Sheet", m, mat)
    s = o.modifiers.new("S", "SOLIDIFY")
    s.thickness, s.offset = thick, 0
    return o


def write(text, x, size, mat, font=None, z=0.0, pad=0.002, spacing=1.0):
    c = bpy.data.curves.new("Text", "FONT")
    c.body, c.size, c.extrude, c.space_character = text, size, 0.0008, spacing
    c.align_x, c.align_y = "CENTER", "CENTER"
    if font and os.path.exists(font):
        c.font = bpy.data.fonts.load(font)
    c.materials.append(mat.m)
    o = bpy.data.objects.new("Text", c)
    o.rotation_euler = (math.pi / 2, 0, 0)
    o.location = (x, -section(x)[1] / 2 - pad, z)
    scene.collection.objects.link(o)
    return o


def blobs(elements, mat, res=0.012):
    mb = bpy.data.metaballs.new("Blob")
    mb.resolution = mb.render_resolution = res
    mb.threshold = 0.35
    for p, r in elements:
        e = mb.elements.new()
        e.co, e.radius = p, r
    mb.materials.append(mat.m)
    o = bpy.data.objects.new("Blob" + str(len(bpy.data.metaballs)) + "x", mb)
    scene.collection.objects.link(o)
    return o


def stars(m, scale, size, vec=None):
    v = m.cells(scale, vec)
    dot = m.math("LESS_THAN", v.outputs["Distance"], size)
    keep = m.xyz(v.outputs["Color"])[0]
    return m.math("MULTIPLY", dot, m.math("POWER", keep, 3))


# ------------------------------------------------------------------ the sticks
MARKER = "C:/Windows/Fonts/Inkfree.ttf"
CLEAN = "C:/Windows/Fonts/bahnschrift.ttf"
VARSITY = os.path.join(FONTS, "Graduate-Regular.ttf")


def duct_tape():
    old = wood((0.50, 0.30, 0.13), (0.22, 0.11, 0.04), 0.75)
    tape = Mat("Duct")
    lines = tape.add("ShaderNodeTexWave", {"Vector": tape.pos, "Scale": 75, "Distortion": 0.6}, bands_direction="X").outputs[1]
    wrinkle = tape.noise(16, tape.scale(1, 3, 3), 6)
    tape.set(color=tape.ramp(wrinkle, [(0.3, 0.30), (0.7, 0.52)]), rough=0.42, metal=0.55).bump(tape.math("ADD", lines, tape.math("MULTIPLY", wrinkle, 9)), 0.35, 0.006)
    ink, raw = plain((0.01, 0.01, 0.015), 0.6), wood((0.85, 0.62, 0.34), (0.6, 0.38, 0.17), 0.9)
    base("Blade", old), base("Hosel", old)
    for x0, x1, turn in ((0.45, 2.36, 0.0), (BUTT, 2.44, 0.045)):  # snapped: both ends torn, a little bent
        o = sleeve(x0, x1, old, cap=False)
        way = 1 if x1 > x0 else -1
        for i, v in enumerate(o.data.vertices):
            if i >= 600 * 48:
                k = i % 48
                v.co.x += way * (0.035 * abs(math.sin(k * 1.9)) + 0.03 * abs(math.sin(k * 0.7 + turn * 40)))
    for i in range(70):  # splinters
        a, q = rnd.uniform(0, 6.28), math.sqrt(rnd.random())
        y, z = 0.045 * q * math.cos(a), 0.062 * q * math.sin(a)
        side = rnd.choice((-1, 1))
        x = 2.40 - side * 0.07
        cone((x, y, z), (x + side * rnd.uniform(0.07, 0.19), y * 1.1, z * rnd.uniform(0.9, 1.15)), rnd.uniform(0.006, 0.013), raw, sides=5)

    def band(x, width, lean, pad):
        w, dd = section(x)
        o = sleeve(x - width / 2, x + width / 2, tape, pad, lambda xx, a: 0.003 * math.sin(a * 5 + xx * 40) + 0.002 * math.sin(xx * 90), rings=40)
        o.data.transform(Matrix.Translation((x, 0, 0)) @ Matrix.Rotation(lean, 4, "Y") @ Matrix.Translation((-x, 0, 0)))

    def flap(x, size, up):
        """A loose tape end peeling off the front face."""
        w, dd = section(x)
        pts, fs = [], []
        for i in range(15):
            t = i / 14
            for q in (0, 1):
                out = 0.016 + 0.075 * smooth((t - 0.25) / 0.75) ** 1.3
                pts.append((x + size * (q - 0.5) + 0.03 * t * t, -dd / 2 - out, up * (-w * 0.2 + 0.19 * t - 0.03 * t ** 3)))
        for i in range(14):
            fs.append((2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2))
        sheet(pts, tape, 0.003, fs)

    band(2.16, 0.30, 0.10, 0.010), band(2.62, 0.28, -0.12, 0.010), band(2.27, 0.10, -0.25, 0.017)
    flap(2.68, 0.13, 1), flap(2.10, 0.11, -1)
    band(3.22, 0.62, 0.0, 0.009)
    write("MINE", 3.22, 0.15, ink, MARKER, pad=0.014)
    band(0.72, 0.30, 0.06, 0.02), flap(0.78, 0.11, 1)
    base("BladeTape", tape)
    sleeve(GRIP, BUTT, tape, 0.012, wrap(0.17, 0.012))
    base("Knob", tape)


def birch():
    bark = Mat("Bark")
    v = bark.warp(0.05, 6)
    dash = bark.noise(9, bark.scale(5.5, 0.9, 0.9, v), 5, 0.6)
    peel = bark.noise(2.6, bark.scale(1.3, 2, 2, v), 5)
    white = bark.ramp(bark.noise(30), [(0.3, (0.72, 0.68, 0.60)), (0.7, (0.92, 0.90, 0.85))])
    c = bark.mix(bark.ramp(dash, [(0.60, 0.0), (0.64, 1.0)]), white, (0.035, 0.03, 0.028))
    c = bark.mix(bark.ramp(peel, [(0.61, 0.0), (0.63, 1.0)]), c, (0.62, 0.34, 0.16))
    bark.set(color=c, rough=0.85).bump(bark.math("ADD", dash, peel), 0.8, 0.012)
    pale, twine = wood((0.82, 0.62, 0.38), (0.62, 0.42, 0.22), 0.7), Mat("Twine")
    strand = twine.add("ShaderNodeTexWave", {"Vector": twine.pos, "Scale": 26, "Distortion": 2}, bands_direction="DIAGONAL").outputs[1]
    twine.set(color=twine.ramp(strand, [(0.1, (0.25, 0.15, 0.06)), (0.8, (0.66, 0.47, 0.25))]), rough=0.95).bump(strand, 0.9, 0.006)
    knots = [(1.7, 1.2), (2.65, -2.0), (3.35, 1.9)]

    def shape(x, a):
        out = 0.006 * math.sin(x * 5.1 + a) + 0.005 * math.sin(x * 11 + 2 * a) + 0.003 * math.sin(x * 31)
        for kx, ka in knots:
            away = math.hypot((x - kx) / 0.07, ((a - ka + math.pi) % (2 * math.pi) - math.pi) / 0.6)
            out += 0.022 * math.exp(-away * away)
        return out

    sleeve(0.45, BUTT, bark, 0.0, shape, square=0.7)
    base("Blade", pale), base("Hosel", bark)
    twig = plain((0.16, 0.10, 0.06), 0.9)
    stem = [(2.62, -0.02, 0.07), (2.66, -0.03, 0.13), (2.72, -0.04, 0.17), (2.80, -0.05, 0.19)]
    line(stem, 0.012, twig, taper=lambda t: 1 - 0.6 * t)
    leaf = Mat("Leaf")
    vein = leaf.noise(14)
    leaf.set(color=leaf.ramp(vein, [(0.35, (0.12, 0.33, 0.04)), (0.7, (0.50, 0.58, 0.08))]), rough=0.5)
    pts, fs = [], []
    for i in range(13):
        t = i / 12
        half = 0.062 * math.sin(math.pi * t ** 0.75) * (1 + 0.10 * (i % 2))
        for s in (-1, 0, 1):
            pts.append((2.79 + 0.21 * t, -0.055 - 0.018 * abs(s), 0.19 + 0.05 * math.sin(t * 2.6) + half * s))
    for i in range(12):
        for k in (0, 1):
            q = i * 3 + k
            fs.append((q, q + 1, q + 4, q + 3))
    sheet(pts, leaf, 0.003, fs)
    line([(2.79 + 0.21 * t / 8, -0.060, 0.19 + 0.05 * math.sin(t / 8 * 2.6)) for t in range(9)], 0.0025, plain((0.6, 0.65, 0.25), 0.6))
    coil(GRIP + 0.02, 5.05, 0.014, twine, 0.012)
    for t in [0.18 + 0.035 * i for i in range(27)]:  # twine round the blade
        loop = [q + B(0.012 * (k / 20 - 1), 0) for k, q in enumerate(blade_loop(t))]
        line(loop, 0.013, twine, closed=True)
    end = Mat("Rings")
    p = end.xyz()
    dist = end.math("SQRT", end.math("ADD", end.math("POWER", p[1], 2), end.math("POWER", p[2], 2)))
    end.set(color=end.ramp(end.math("FRACT", end.math("MULTIPLY", dist, 55)), [(0.2, (0.80, 0.60, 0.36)), (0.9, (0.50, 0.30, 0.14))]), rough=0.8)
    sleeve(5.04, 5.21, bark, 0.02, shape, rings=20, square=0.8)
    cone((5.205, 0, 0), (5.215, 0, 0), 0.085, end, 0.085)


def nachos():
    corn = Mat("Corn")
    spots, blister = corn.noise(26, detail=3), corn.noise(9, detail=6)
    c = corn.ramp(blister, [(0.3, (0.93, 0.60, 0.17)), (0.62, (0.80, 0.42, 0.09)), (0.8, (0.45, 0.19, 0.04))])
    corn.set(color=corn.mix(corn.ramp(spots, [(0.66, 0.0), (0.70, 1.0)]), c, (0.35, 0.14, 0.03)), rough=0.75).bump(corn.math("ADD", blister, spots), 0.8, 0.012)
    cheese = plain((1.0, 0.36, 0.015), 0.16, coat=0.6)
    skin, flesh, seed = plain((0.05, 0.22, 0.02), 0.25), plain((0.42, 0.60, 0.12), 0.35), plain((0.92, 0.86, 0.60), 0.5)
    olive = plain((0.02, 0.015, 0.02), 0.2)
    sleeve(0.45, BUTT, corn, 0, lambda x, a: 0.004 * math.sin(x * 23 + 3 * a) + 0.003 * math.sin(x * 51))
    base("Blade", corn), base("Hosel", corn)

    def chip(x, turn, size, y, z=0.0, tilt=0.0):
        n, pts = 10, []
        corners = [Vector((math.cos(a), math.sin(a))) * size for a in (turn, turn + 2.094, turn + 4.189)]
        rim = []
        for i in range(3):
            a, b, c2 = corners[i - 1], corners[i], corners[(i + 1) % 3]
            for k in range(n):
                t = k / (n - 1)
                p, q = b.lerp(a, 0.16), b.lerp(c2, 0.16)
                rim.append(p.lerp(b, t).lerp(b.lerp(q, t), t))
        pts = [(x, y, z)]
        fs = []
        for r in (0.35, 0.7, 1.0):
            for p in rim:
                p = p * r
                pts.append((x + p.x, y - 0.9 * p.length_squared * math.cos(p.angle(Vector((1, 0)), 0) * 2) + tilt * p.x, z + p.y))
        m = len(rim)
        for i in range(m):
            j = (i + 1) % m
            fs.append((0, 1 + i, 1 + j))
            for r in (0, 1):
                fs.append((1 + r * m + i, 1 + (r + 1) * m + i, 1 + (r + 1) * m + j, 1 + r * m + j))
        sheet(pts, corn, 0.014, fs)

    x = 1.15
    while x < 3.7:  # a layer of chips along the shaft
        chip(x, rnd.uniform(0, 6.28), rnd.uniform(0.125, 0.15), -0.075 - rnd.uniform(0, 0.012), rnd.uniform(-0.015, 0.015), 0.10)
        chip(x + 0.08, rnd.uniform(0, 6.28), 0.13, 0.075, 0, -0.1)
        x += 0.185
    el = []
    x = 0.95
    while x < 3.75:  # a melted sheet with an uneven lower edge
        low = -0.035 + 0.035 * math.sin(x * 5.3) + 0.025 * math.sin(x * 12.7)
        z = 0.085
        while z > low:
            el.append(((x, -0.080 - 0.008 * math.sin(x * 17 + z * 30), z), 0.052))
            z -= 0.030
        x += 0.030
    for dx, drop, fat in ((1.15, 0.13, 1.0), (1.30, 0.07, 0.8), (1.62, 0.18, 1.15), (1.76, 0.10, 0.8), (2.12, 0.09, 0.9), (2.26, 0.20, 1.1), (2.55, 0.08, 0.8), (2.92, 0.17, 1.15), (3.06, 0.09, 0.85), (3.45, 0.13, 1.0)):
        for i in range(26):
            t = i / 25
            neck = 0.062 * (1 - t) ** 2.2 + 0.027 + 0.012 * smooth((t - 0.6) / 0.4)
            el.append(((dx, -0.088 + 0.012 * t, 0.0 - (drop + 0.02) * t), neck * fat))
    blobs(el, cheese)
    for x, z, tip in ((1.36, 0.02, 0.2), (2.0, 0.045, -0.3), (2.62, 0.0, 0.25), (3.25, 0.03, -0.2)):
        r = (math.pi / 2 + tip * 0.5, tip, 0)
        ring((x, -0.128, z), 0.050, 0.013, skin, r), ring((x, -0.128, z), 0.040, 0.010, flesh, r)
        for k in range(3):
            a = k * 2.1 + x
            line([(x, -0.128, z), (x + 0.036 * math.cos(a), -0.128, z + 0.036 * math.sin(a))], 0.006, flesh)
            ball((x + 0.020 * math.cos(a + 1), -0.133, z + 0.020 * math.sin(a + 1)), 0.008, seed, sub=2)
    for x, z in ((1.70, 0.07), (2.30, 0.06), (2.92, 0.07)):
        ring((x, -0.122, z), 0.026, 0.013, olive, (1.2, 0.3, 0))
    dip = []  # the blade was dipped
    for i in range(44):
        t = 0.60 + 0.76 * i / 43
        edge = 0.05 * math.sin(i * 0.9)
        for k in range(12):
            h = -0.145 + 0.25 * k / 11
            if t > 1.24 and abs(h + 0.02) > 0.09:
                continue
            if t < 0.70 and math.sin(k * 1.3) * 0.05 + 0.65 > t:
                continue
            dip.append((B(t, h, 0.05 * (t / 1.4) ** 2), 0.050))
    for t, l in ((0.70, 0.07), (0.86, 0.13), (0.98, 0.06), (1.12, 0.10)):
        for i in range(16):
            q = i / 15
            dip.append((B(t, 0.10, 0.02) + Vector((0, 0, -0.03 - l * q)), 0.050 * (1 - q) ** 2 + 0.027))
    blobs(dip, cheese)
    paper = Mat("Paper")
    px = paper.xyz()
    chk = paper.add("ShaderNodeTexChecker", {"Vector": paper.scale(1, 1, 1), "Scale": 18, "Color1": (0.75, 0.03, 0.03, 1), "Color2": (0.92, 0.90, 0.85, 1)}).outputs[0]
    paper.set(color=chk, rough=0.7)
    sleeve(GRIP, 5.0, paper, 0.012, wrap(0.22, 0.008))
    cup = plain((0.85, 0.05, 0.04), 0.35)
    cone((4.99, 0, 0), (5.20, 0, 0), 0.088, cup, 0.135, 40)
    ring((5.20, 0, 0), 0.133, 0.011, cup, (0, math.pi / 2, 0))
    blobs([((5.205, 0.055 * math.cos(a), 0.055 * math.sin(a)), 0.085) for a in (0, 1.05, 2.1, 3.14, 4.2, 5.25)] + [((5.23, 0, 0), 0.09), ((5.20, -0.11, 0.05), 0.055), ((5.15, -0.13, 0.05), 0.045), ((5.10, -0.125, 0.05), 0.04)], cheese)


def resurfacer():
    def paint(color):
        m = Mat("Paint")
        dirt = m.noise(7, detail=8, rough=0.7)
        return m.set(color=m.mix(m.ramp(dirt, [(0.60, 0.0), (0.72, 0.5)]), color, (0.14, 0.12, 0.10)), rough=0.35, coat=0.4)
    white, blue = paint((0.82, 0.84, 0.86)), paint((0.02, 0.16, 0.50))
    steel = Mat("Steel")
    brush = steel.noise(40, steel.scale(0.4, 6, 6, rot=(0, math.radians(45), 0)), 4)
    steel.set(color=steel.ramp(brush, [(0.3, 0.42), (0.7, 0.68)]), metal=1.0, rough=0.3).bump(brush, 0.2, 0.003)
    dark, rubber = plain((0.03, 0.035, 0.04), 0.45, 0.3), plain((0.02, 0.02, 0.022), 0.85)
    hazard = Mat("Hazard")
    p = hazard.xyz()
    stripe = hazard.math("FRACT", hazard.math("MULTIPLY", hazard.math("ADD", p[0], p[2]), 6.5))
    hazard.set(color=hazard.ramp(stripe, [(0.0, (0.95, 0.55, 0.0)), (0.5, (0.02, 0.02, 0.02))], True), rough=0.45)
    lamp = plain((1, 0.95, 0.8), 0.2, glow=(1.0, 0.85, 0.55), power=14.0)
    amber = plain((1, 0.4, 0.02), 0.2, glow=(1.0, 0.33, 0.01), power=5.0)
    base("Blade", steel), base("BladeTape", hazard), base("Hosel", dark)
    x, k = 0.45, 0
    for length, mat in ((0.42, dark), (0.70, white), (0.36, blue), (0.86, white), (0.36, blue), (0.62, white)):
        sleeve(x + 0.006, x + length - 0.006, mat, 0.006 if mat is not dark else 0, square=0.28, rings=60)
        for bx in (x + 0.045, x + length - 0.045):
            for z in (-0.050, 0.050):
                if mat is not dark:
                    cone((bx, -section(bx)[1] / 2 - 0.004, z), (bx, -section(bx)[1] / 2 - 0.016, z), 0.011, steel, 0.009, 6)
        x += length
    sleeve(0.86, 3.8, rubber, -0.004, square=0.3, rings=80)
    write("PUDDLE CREEK", 2.36, 0.095, plain((0.02, 0.16, 0.50), 0.4), VARSITY, pad=0.008)
    write("74", 1.72, 0.12, white, VARSITY, pad=0.008)
    for i in range(6):  # a vent
        box((2.90 + 0.036 * i, -0.068, 0), (0.014, 0.012, 0.09), dark, (0, 0.35, 0), 0.002)
    ring((3.38, -0.070, 0.0), 0.042, 0.008, steel, (math.pi / 2, 0, 0))  # a gauge
    cone((3.38, -0.06, 0), (3.38, -0.072, 0), 0.040, plain((0.95, 0.95, 0.9), 0.3), 0.040, 40)
    line([(3.38, -0.076, 0), (3.405, -0.076, 0.022)], 0.003, plain((0.8, 0.02, 0.02), 0.4))
    pipe = [(1.05, -0.03, 0.085), (1.10, -0.03, 0.115), (1.45, -0.03, 0.115), (1.9, -0.03, 0.118), (2.4, -0.03, 0.118), (2.46, -0.03, 0.085)]
    line(pipe, 0.013, steel)
    for cx in (1.3, 1.8, 2.25):
        box((cx, -0.03, 0.105), (0.03, 0.04, 0.045), dark)
    for wx in (0.62, 0.80):  # little wheels by the blade
        for y in (-0.062, 0.062):
            ring((wx, y, -0.085), 0.034, 0.017, rubber, (math.pi / 2, 0, 0))
            ball((wx, y, -0.085), 0.020, steel, sub=2)
    sleeve(GRIP, 5.02, hazard, 0.012, square=0.35)
    sleeve(5.0, 5.12, dark, 0.03, square=0.4, rings=10)
    cone((5.10, 0, 0), (5.20, 0, 0), 0.085, steel, 0.110, 40)
    ring((5.20, 0, 0), 0.105, 0.012, steel, (0, math.pi / 2, 0))
    ball((5.19, 0, 0), 0.095, lamp, (0.42, 1, 1))
    cone((4.93, 0, 0.09), (4.93, 0, 0.125), 0.036, dark, 0.034), ball((4.93, 0, 0.13), 0.034, amber, (1, 1, 1.1))


def ice_mat(frost=0.0):
    m = Mat("Ice")
    crack = m.ramp(m.cells(7, m.warp(0.12, 5), edge=True).outputs["Distance"], [(0.0, 1.0), (0.025, 0.0)])
    snow = m.ramp(m.noise(11, detail=8, rough=0.7), [(0.56 - frost, 0.0), (0.72 - frost, 1.0)])
    white = m.math("MAXIMUM", snow, m.math("MULTIPLY", crack, 0.55))
    m.set(color=m.mix(white, (0.50, 0.80, 1.0), (0.90, 0.96, 1.0)), rough=m.math("ADD", 0.04, m.math("MULTIPLY", white, 0.6)), glass=m.math("SUBTRACT", 1.0, m.math("MULTIPLY", white, 0.85)), ior=1.25)
    return m.bump(m.noise(5, detail=5), 0.5, 0.03)


def icicle():
    clear, frosty = ice_mat(0.0), ice_mat(0.05)
    snow = Mat("Snow")
    snow.set(color=(0.93, 0.96, 1.0), rough=0.9).bump(snow.noise(60, detail=6), 0.6, 0.01)

    def carved(x, a):
        return 0.008 * math.sin(x * 4 + a) + 0.006 * math.sin(x * 9.5 + 2 * a) + 0.004 * math.sin(3 * a + x * 17)

    sleeve(0.45, 1.45, frosty, 0.006, carved, square=0.6, rings=300), sleeve(1.45, 3.25, clear, 0.012, carved, square=0.6, rings=300), sleeve(3.25, 5.06, frosty, 0.006, carved, square=0.6, rings=300)
    base("Blade", frosty), base("Hosel", frosty)
    for i in range(30):  # hanging ice
        x = rnd.uniform(0.7, 3.75)
        r, l = rnd.uniform(0.016, 0.030), rnd.uniform(0.07, 0.22)
        cone((x, rnd.uniform(-0.02, 0.02), -0.066), (x, 0, -0.066 - l), r, clear, 0.001)
    orange = Mat("Fish")
    sc = orange.cells(46).outputs["Distance"]
    orange.set(color=orange.ramp(orange.xyz()[2], [(0.0, (1.0, 0.24, 0.01)), (0.03, (0.95, 0.12, 0.01))]), rough=0.3, glow=(1.0, 0.2, 0.01), power=0.7).bump(sc, 0.4, 0.004)
    fx = 2.35
    ball((fx, 0, 0), 0.05, orange, (2.1, 0.62, 1.0))
    sheet([(fx + 0.08, 0, 0), (fx + 0.18, 0, 0.055), (fx + 0.155, 0, 0), (fx + 0.18, 0, -0.055)], orange, 0.006)
    sheet([(fx - 0.03, 0, 0.040), (fx + 0.02, 0, 0.068), (fx + 0.06, 0, 0.030)], orange, 0.006)
    for y in (-1, 1):
        ball((fx - 0.068, y * 0.022, 0.012), 0.013, plain((0.95, 0.95, 0.95), 0.2)), ball((fx - 0.071, y * 0.032, 0.012), 0.007, plain((0, 0, 0), 0.1))
    air = plain((1, 1, 1), 0.0, glass=1.0, ior=1.0)
    for i in range(14):
        ball((fx - 0.12 - rnd.uniform(0, 0.4), rnd.uniform(-0.025, 0.025), rnd.uniform(-0.04, 0.05)), rnd.uniform(0.004, 0.010), air, sub=2)
    lump = [((x, rnd.uniform(-0.03, 0.03), 0.068 + rnd.uniform(-0.01, 0.01)), rnd.uniform(0.04, 0.07)) for x in [0.7 + 0.05 * i for i in range(13)] + [3.35 + 0.05 * i for i in range(9)]]
    blobs(lump, snow)
    pack = []  # snow caught along the blade's top edge, thinning out below
    for i in range(46):
        t = 0.16 + 1.08 * i / 45
        for k in range(5):
            if rnd.random() < 1.0 - 0.21 * k:
                pack.append((B(t, 0.095 - 0.032 * k, 0.05 * (t / 1.4) ** 2), rnd.uniform(0.045, 0.062)))
    blobs(pack, snow)
    sleeve(GRIP, 5.05, snow, 0.010, lambda x, a: wrap(0.16, 0.012)(x, a) + 0.004 * math.sin(x * 60 + a * 3))
    ball((5.14, 0, 0), 0.125, clear, (0.9, 0.95, 1.0), (0.3, 0.5, 0.2), sub=1)
    for a in range(5):
        aa = a * 1.257
        cone((5.16, 0.05 * math.cos(aa), 0.05 * math.sin(aa)), (5.30, 0.10 * math.cos(aa), 0.10 * math.sin(aa)), 0.030, clear, 0.001, 6)


def flow(m):
    """Moving noise, and a path along the stick, for a material."""
    M = m.math
    turn = 2 * math.pi

    def clock(speed, reach=None):
        """A value that follows the loop: rising by whole turns, or circling (cos, sin)."""
        nodes = [m.add("ShaderNodeValue") for _ in range(1 if reach is None else 2)]

        def move(t):
            nodes[0].outputs[0].default_value = turn * t * speed if reach is None else reach * math.cos(turn * t * speed)
            if reach is not None:
                nodes[1].outputs[0].default_value = reach * math.sin(turn * t * speed)
        move(0.0)
        MOVES.append(move)
        return [n.outputs[0] for n in nodes]

    def drift(scale, u, v, speed, reach, detail=2):
        a, b = clock(speed, reach)
        n = m.add("ShaderNodeTexNoise", noise_dimensions="4D")
        for key, val in (("Vector", m.add("ShaderNodeCombineXYZ", {0: u, 1: a, 2: v}).outputs[0]), ("W", b), ("Scale", scale), ("Detail", detail)):
            m.put(n.inputs[key], val)
        return n.outputs[0]

    # u runs down the shaft, round the heel and out along the blade; v is the way across (-1..1)
    x, _, z = m.xyz()
    round_heel = M("ADD", M("MULTIPLY", x, math.cos(math.pi / 8)), M("MULTIPLY", z, math.sin(math.pi / 8)))
    w = m.add("ShaderNodeMapRange", {0: round_heel, 1: -0.30, 2: 0.30}, interpolation_type="SMOOTHERSTEP").outputs[0]

    def both(on_blade, on_shaft):
        return M("ADD", M("MULTIPLY", w, on_shaft), M("MULTIPLY", M("SUBTRACT", 1.0, w), on_blade))

    u = both(M("MULTIPLY", M("ADD", x, z), S), x)
    v = both(M("DIVIDE", M("ADD", M("MULTIPLY", M("SUBTRACT", z, x), S), -0.02), 0.14), M("DIVIDE", z, 0.08))
    return M, turn, clock, drift, u, v


def northern_lights():
    m = Mat("Aurora")
    M, turn, clock, drift, u, v = flow(m)

    def curtain(low, waves, soft, seed, fall):
        edge = low
        for size, count, speed, phase in waves:
            tick = clock(speed)[0]
            edge = M("ADD", edge, M("MULTIPLY", M("SINE", M("ADD", M("ADD", M("MULTIPLY", u, count * turn), tick), phase)), size))
        edge = M("ADD", edge, M("MULTIPLY", M("SUBTRACT", drift(1.1, M("ADD", u, seed), 0.0, 1, 0.35), 0.5), 0.9))
        high = M("SUBTRACT", v, edge)
        rays = drift(5.0, M("ADD", M("MULTIPLY", u, 1.5), seed), M("MULTIPLY", v, 0.02), 1, 0.12, 3)
        light = m.ramp(M("MULTIPLY", high, 0.5), [(0.0, 0.0), (soft, 1.0), (soft + fall * 0.45, 0.42), (soft + fall, 0.0)])
        return high, M("MULTIPLY", light, m.ramp(rays, [(0.30, 0.45), (0.68, 1.0)]))

    h1, front = curtain(-0.62, ((0.26, 0.42, 1, 0.0), (0.12, 0.95, 2, 1.3)), 0.14, 0.0, 0.85)
    h2, back = curtain(-0.15, ((0.34, 0.31, 1, 2.4), (0.14, 0.77, 1, 0.4)), 0.24, 7.0, 0.80)
    shift = M("MULTIPLY", M("SUBTRACT", drift(0.7, u, 3.0, 1, 0.25), 0.5), 0.55)
    c1 = m.ramp(M("ADD", M("MULTIPLY", h1, 0.5), shift), [(0.05, (0.02, 1.0, 0.28)), (0.32, (0.0, 0.85, 0.60)), (0.58, (0.06, 0.28, 1.0)), (0.85, (0.55, 0.06, 0.95))])
    c2 = m.ramp(M("ADD", M("MULTIPLY", h2, 0.5), shift), [(0.10, (0.0, 0.55, 0.80)), (0.40, (0.30, 0.10, 1.0)), (0.75, (1.0, 0.05, 0.55))])

    def lit(color, amount):
        return m.add("ShaderNodeVectorMath", {0: color, "Scale": amount}, operation="SCALE").outputs[0]

    def plus(a, b):
        return m.add("ShaderNodeVectorMath", {0: a, 1: b}, operation="ADD").outputs[0]

    star = stars(m, 34, 0.085)
    night_sky = m.ramp(M("ADD", M("MULTIPLY", v, 0.5), 0.5), [(0.0, (0.001, 0.006, 0.012)), (1.0, (0.010, 0.002, 0.035))])
    total = plus(plus(lit(c1, M("MULTIPLY", front, 1.15)), lit(c2, M("MULTIPLY", back, 0.75))), plus(night_sky, lit((0.9, 0.95, 1.0), M("MULTIPLY", star, 3.0))))
    m.set(color=(0.004, 0.008, 0.025), rough=0.08, coat=0.6, glow=total, power=1.0)
    sleeve(0.45, 5.04, m, 0.0, square=0.5)
    base("Hosel", m), base("Blade", m)
    sleeve(3.768, 3.792, plain((0.45, 0.50, 0.56), 0.2, 1.0), 0.010, rings=6)
    grip = Mat("Grip")
    edge = grip.math("FRACT", grip.math("MULTIPLY", grip.xyz()[0], 1 / 0.17))
    grip.set(color=(0.008, 0.010, 0.018), rough=0.7)
    if TAPE != "none":
        sleeve(GRIP, 5.04, grip, 0.012, wrap(0.17, 0.012))
        pts = []
        for i in range(360):
            a = i / 359 * 2 * math.pi * 7
            x = GRIP + 0.05 + 1.14 * i / 359
            w, dd = section(x)
            c, s = math.cos(a), math.sin(a)
            pts.append((x, (dd / 2 + 0.022) * math.copysign(abs(c) ** 0.5, c), (w / 2 + 0.022) * math.copysign(abs(s) ** 0.5, s)))
        line(pts, 0.0045, plain((0, 0.2, 0.1), 0.3, glow=(0.02, 1.0, 0.45), power=4.0))
    sleeve(5.0, 5.08, plain((0.45, 0.50, 0.56), 0.2, 1.0), 0.028, rings=8)
    gem = Mat("Gem")
    g = gem.xyz()
    gem.set(color=(0.02, 0.10, 0.08), rough=0.05, coat=1.0, glow=gem.ramp(gem.math("ADD", gem.math("MULTIPLY", g[2], 5.0), 0.5), [(0.1, (0.0, 1.0, 0.35)), (0.55, (0.0, 0.5, 0.9)), (0.95, (0.55, 0.05, 0.9))]), power=1.6)
    ball((5.16, 0, 0), 0.105, gem, (1.25, 0.95, 1.0), (0.2, 0.3, 0), sub=1)
    if TAPE == "both":
        cloth = Mat("Cloth")
        turns = cloth.math("FRACT", cloth.math("MULTIPLY", cloth.math("ADD", cloth.xyz()[0], cloth.xyz()[2]), -S / 0.115))
        cloth.set(color=cloth.ramp(turns, [(0.0, 0.012), (0.12, 0.045), (1.0, 0.030)]), rough=0.8).bump(turns, 0.7, 0.012)
        base("BladeTape", cloth)


def carbon():
    m = Mat("Carbon")
    p = m.xyz()
    cell = 0.0125
    ix = m.math("FLOOR", m.math("DIVIDE", p[0], cell))
    iz = m.math("FLOOR", m.math("DIVIDE", m.math("ADD", p[2], p[1]), cell))
    twill = m.math("LESS_THAN", m.math("FLOORED_MODULO", m.math("ADD", ix, iz), 4.0), 2.0)
    fx = m.math("ABSOLUTE", m.math("SUBTRACT", m.math("FRACT", m.math("DIVIDE", p[0], cell)), 0.5))
    fz = m.math("ABSOLUTE", m.math("SUBTRACT", m.math("FRACT", m.math("DIVIDE", m.math("ADD", p[2], p[1]), cell)), 0.5))
    round_ = m.math("ADD", m.math("MULTIPLY", twill, fz), m.math("MULTIPLY", m.math("SUBTRACT", 1.0, twill), fx))
    m.set(color=m.mix(twill, (0.012, 0.013, 0.015), (0.075, 0.08, 0.09)), rough=0.32, metal=0.55, coat=0.7).bump(m.math("SUBTRACT", 1.0, round_), 0.5, 0.004)
    matte, etched = plain((0.014, 0.014, 0.016), 0.55), plain((0.55, 0.57, 0.60), 0.3, 0.9)
    copper = plain((0.80, 0.30, 0.10), 0.25, 1.0)

    def ribs(x, a):
        inside = smooth((x - 1.0) / 0.5) * smooth((3.75 - x) / 0.35)
        return inside * 0.010 * max(0.0, math.cos(a * 8)) ** 2

    sleeve(0.45, BUTT, m, 0, ribs, square=0.38, per=96)
    base("Blade", m), base("Hosel", m)
    plate = box((2.45, -0.064, 0), (0.94, 0.012, 0.096), matte, bevel=0.006)
    write("BREAKAWAY", 2.33, 0.074, etched, CLEAN, pad=0.0115, spacing=1.25)
    write("PROTOTYPE 07\nFLEX 85", 2.80, 0.027, etched, CLEAN, pad=0.0115)
    for x in (1.90, 1.93, 1.96, 3.00, 3.03, 3.06):
        sleeve(x, x + 0.010, copper, 0.011, square=0.38, rings=4)
    sleeve(0.90, 0.915, copper, 0.004, rings=4)
    tape = Mat("Grippy")
    dots = tape.cells(60, rand=0.0).outputs["Distance"]
    tape.set(color=(0.018, 0.018, 0.020), rough=0.75).bump(dots, 0.8, 0.006)
    base("BladeTape", tape), sleeve(GRIP, 5.02, tape, 0.012, wrap(0.20, 0.007))
    for i in range(5):
        sleeve(5.01 + 0.038 * i, 5.035 + 0.038 * i, matte, 0.036, rings=6)
        sleeve(5.02 + 0.038 * i, 5.055 + 0.038 * i, copper if i == 2 else matte, 0.026, rings=6)
    write("07", 2.02, 0.05, copper, CLEAN, pad=0.0)
    cone((5.20, 0, 0), (5.212, 0, 0), 0.060, copper, 0.055, 40)


def damascus():
    m = Mat("Damascus")
    v = m.warp(0.16, 3.2)
    fold = m.noise(3.0, v, 5, 0.5, 1.4)
    band = m.math("FRACT", m.math("MULTIPLY", fold, 15))
    line_ = m.ramp(band, [(0.0, 0.10), (0.25, 0.62), (0.55, 0.72), (0.80, 0.16), (1.0, 0.10)])
    m.set(color=line_, metal=1.0, rough=m.ramp(band, [(0.2, 0.42), (0.6, 0.18)])).bump(band, 0.25, 0.004)
    brass = Mat("Brass")
    brass.set(color=(0.78, 0.46, 0.14), metal=1.0, rough=0.24).bump(brass.noise(20), 0.1, 0.004)
    leather = Mat("Leather")
    pore = leather.cells(75).outputs["Distance"]
    leather.set(color=leather.ramp(leather.noise(5, detail=6), [(0.3, (0.10, 0.035, 0.014)), (0.7, (0.27, 0.10, 0.04))]), rough=0.55).bump(pore, 0.5, 0.004)
    thread = plain((0.72, 0.55, 0.32), 0.8)
    sleeve(0.45, 5.02, m, 0, square=0.30)
    base("Blade", m), base("Hosel", m)
    for x, wide in ((0.62, 0.05), (1.05, 0.10), (3.74, 0.14)):
        sleeve(x, x + wide, brass, 0.012, lambda xx, a: 0.004 * math.sin((xx) * 200), rings=60)
    # engraved vines along the shaft
    cut = plain((0.035, 0.03, 0.028), 0.6, 0.6)
    y = -0.0615
    vine = [(1.35 + 2.25 * i / 240, y, 0.034 * math.sin(i / 240 * 2 * math.pi * 5)) for i in range(241)]
    line(vine, 0.0045, brass)
    for i in range(5 * 2):
        x = 1.35 + 2.25 * (i + 0.5) / 10
        s = 1 if i % 2 == 0 else -1
        curl = [(x + 0.050 * (1 - t / 24) * math.cos(t / 24 * 7.5 + 1.2), y, -s * 0.010 + s * 0.030 * (1 - t / 24) * math.sin(t / 24 * 7.5 + 1.2)) for t in range(25)]
        line(curl, 0.0033, brass)
        ball((x, y, -s * 0.010), 0.008, brass, (1, 0.5, 1), sub=2)
    # the blade's bevel, inlaid in brass
    inlay = [B(0.30 + 0.85 * i / 40, 0.055 + 0.012 * i / 40, -0.030 - 0.0 * i) for i in range(41)]
    tape = sleeve(GRIP + 0.08, 5.02, leather, 0.012, wrap(0.15, 0.018))
    for i in range(60):  # stitching
        x = GRIP + 0.12 + 0.87 * i / 59
        line([(x, -0.092, -0.010), (x + 0.007, -0.092, 0.010)], 0.0035, thread)
    band2 = base("BladeTape", leather)
    band2.scale = (1, 1, 1)
    for t in (0.17, 1.24):
        loop = blade_loop(t)
        line(loop, 0.010, brass, closed=True)
    sleeve(5.0, 5.07, brass, 0.03, rings=10)
    ball((5.15, 0, 0), 0.105, m, (0.95, 0.9, 1.0)), ring((5.15, 0, 0), 0.103, 0.010, brass, (0, 0, 0), (0.95, 0.9, 1)), ball((5.25, 0, 0), 0.026, brass, (0.7, 1, 1))


def kintsugi():
    def china(scale=3.4):
        m = Mat("China")
        v = m.warp(0.22, 2.4)
        seam = m.cells(scale, v, edge=True).outputs["Distance"]
        fine = m.cells(scale * 2.3, v, edge=True).outputs["Distance"]
        gate = m.ramp(m.noise(1.3, detail=2), [(0.52, 0.0), (0.54, 1.0)])
        gold = m.math("MAXIMUM", m.math("LESS_THAN", seam, 0.017), m.math("MULTIPLY", m.math("LESS_THAN", fine, 0.018), gate))
        shard = m.cells(scale, v)
        pick = m.math("GREATER_THAN", m.xyz(shard.outputs["Color"])[0], 0.80)
        flower = m.math("LESS_THAN", m.math("ABSOLUTE", m.math("SUBTRACT", m.math("FRACT", m.math("MULTIPLY", m.cells(15).outputs["Distance"], 3.0)), 0.5)), 0.13)
        white = m.mix(flower, (0.88, 0.89, 0.86), (0.03, 0.10, 0.42))
        body = m.mix(pick, (0.006, 0.007, 0.010), white)
        m.set(color=m.mix(gold, body, (1.0, 0.56, 0.12)), metal=gold, rough=m.math("ADD", 0.06, m.math("MULTIPLY", gold, 0.22)), coat=m.math("SUBTRACT", 1.0, gold), glow=(1.0, 0.36, 0.03), power=m.math("MULTIPLY", gold, 0.35))
        return m.bump(m.ramp(seam, [(0.0, 1.0), (0.025, 0.0)]), 0.7, 0.012)
    pot = china()
    gold = Mat("Gold")
    gold.set(color=(1.0, 0.56, 0.14), metal=1.0, rough=0.25, glow=(1.0, 0.42, 0.05), power=0.15).bump(gold.noise(14, detail=5), 0.35, 0.01)
    silk = Mat("Silk")
    weave = silk.add("ShaderNodeTexWave", {"Vector": silk.pos, "Scale": 30}, bands_direction="DIAGONAL").outputs[1]
    silk.set(color=silk.ramp(weave, [(0.2, (0.010, 0.012, 0.022)), (0.8, (0.035, 0.040, 0.065))]), rough=0.5).bump(weave, 0.4, 0.004)
    sleeve(0.45, 5.02, pot, 0.0, square=0.55)
    base("Blade", china(3.0)), base("Hosel", pot)
    sleeve(3.74, 3.80, gold, 0.014, rings=20), sleeve(0.60, 0.635, gold, 0.008, rings=12)
    sleeve(GRIP, 5.02, silk, 0.012)
    for side in (1, -1):  # a crossed cord over the grip, like a sword's
        pts = []
        for i in range(420):
            a = side * i / 419 * 2 * math.pi * 5 + (0 if side > 0 else math.pi)
            x = GRIP + 0.03 + 1.17 * i / 419
            w, dd = section(x)
            c, s = math.cos(a), math.sin(a)
            pts.append((x, (dd / 2 + 0.018) * math.copysign(abs(c) ** 0.5, c), (w / 2 + 0.018) * math.copysign(abs(s) ** 0.5, s)))
        line(pts, 0.011, gold)
    sleeve(5.0, 5.05, gold, 0.03, rings=10)
    ball((5.14, 0, 0), 0.115, china(4.0), (0.85, 0.95, 1.0))
    ring((5.225, 0, 0), 0.045, 0.012, gold, (0, math.pi / 2, 0))


def galaxy():
    def space():
        m = Mat("Space")
        M, turn, clock, drift, u, v = flow(m)
        bend = M("SUBTRACT", drift(1.3, u, M("MULTIPLY", v, 0.10), 1, 0.30, 3), 0.5)
        curl = M("SUBTRACT", drift(3.6, M("ADD", u, 5.0), M("MULTIPLY", v, 0.10), 1, 0.12, 4), 0.5)

        def arm(count, lean, speed, phase, push, fine):
            """Bright bands winding round the stick and travelling along it."""
            a = M("ADD", M("MULTIPLY", u, count * turn), M("MULTIPLY", v, lean))
            a = M("ADD", M("ADD", a, clock(speed)[0]), phase)
            a = M("ADD", a, M("ADD", M("MULTIPLY", bend, push), M("MULTIPLY", curl, fine)))
            return M("ADD", M("MULTIPLY", M("SINE", a), 0.5), 0.5)

        wide, thin = arm(0.75, 2.2, 1, 0.0, 11.0, 9.0), arm(1.5, 3.2, 2, 1.7, 14.0, 15.0)
        hue = M("ADD", M("MULTIPLY", arm(0.27, 0.5, 1, 0.6, 5.0, 1.5), 0.75), M("MULTIPLY", thin, 0.25))
        color = m.ramp(hue, [(0.08, (0.02, 0.20, 1.0)), (0.36, (0.22, 0.03, 1.0)), (0.62, (0.85, 0.03, 0.75)), (0.92, (1.0, 0.07, 0.30))])
        glow = M("ADD", M("MULTIPLY", M("POWER", wide, 2.2), 0.75), M("MULTIPLY", M("POWER", thin, 5.0), 0.85))
        star = M("MULTIPLY", M("ADD", stars(m, 40, 0.07), stars(m, 75, 0.09)), 2.0)
        cloud = m.add("ShaderNodeVectorMath", {0: color, "Scale": glow}, operation="SCALE").outputs[0]
        light = m.add("ShaderNodeVectorMath", {0: cloud, 1: m.add("ShaderNodeCombineXYZ", {0: star, 1: star, 2: star}).outputs[0]}, operation="ADD").outputs[0]
        return m.set(color=(0.003, 0.002, 0.012), rough=0.06, coat=0.8, glow=light, power=1.0)
    deep = space()
    sleeve(0.45, 4.92, deep, 0, square=0.5), base("Blade", deep), base("Hosel", deep)
    trim = plain((0.60, 0.55, 0.75), 0.15, 1.0)
    base("BladeTape", deep)
    # white motes drifting from the grip to the toe, winding round the stick
    mote = plain((1, 1, 1), 0.3, glow=(0.90, 0.94, 1.0), power=7.0)

    def round_stick(q, a, off):
        """A spot q along the path (shaft above 0, blade below), at angle a, `off` outside it."""
        w, dd = section(max(q, 0.45))
        shaft = Vector((q, (dd / 2 + off) * math.cos(a), (w / 2 + off) * math.sin(a)))
        t = min(1.4, max(0.0, -q))
        blade = B(t, -0.02 - (0.125 + off) * math.sin(a), 0.05 * (t / 1.4) ** 2 + (0.026 + off) * math.cos(a))
        return blade.lerp(shaft, smooth((q + 0.30) / 0.60))

    top, long = 3.74, 5.08
    for i in range(60):
        a0, size, off = rnd.uniform(0, 6.28), rnd.choice((0.0022, 0.0028, 0.0036, 0.0052)), abs(rnd.gauss(0, 0.022)) + 0.004
        start, wind = rnd.random(), rnd.uniform(1.0, 2.2)
        for part in range(4):  # four followers in each other's tracks, so the loop closes
            o = ball((0, 0, 0), size, mote, sub=2)

            def move(t, o=o, at=start + part, wind=wind, a0=a0, off=off):
                f = ((at + t) / 4) % 1.0
                o.location = round_stick(top - long * f, a0 + wind * long * f, off)
                o.scale = (max(0.001, smooth(f / 0.06) * smooth((1 - f) / 0.06)),) * 3
            move(0.0)
            MOVES.append(move)
    grip = Mat("Grip")
    grip.set(color=(0.010, 0.008, 0.024), rough=0.65, glow=(0.8, 0.8, 1.0), power=grip.math("MULTIPLY", stars(grip, 45, 0.07), 3.0))
    sleeve(GRIP, 4.90, grip, 0.012, wrap(0.17, 0.010))
    sleeve(3.77, 3.80, trim, 0.012, rings=8), sleeve(4.90, 4.94, trim, 0.020, rings=8)
    sun = Mat("Sun")
    boil = sun.noise(16, detail=6, warp=1.0)
    hot = sun.ramp(boil, [(0.3, (1.0, 0.20, 0.01)), (0.6, (1.0, 0.62, 0.12)), (0.8, (1.0, 0.92, 0.55))])
    sun.set(color=(0, 0, 0), glow=hot, power=1.3)
    c = Vector((5.10, 0, 0))
    ball(c, 0.105, sun)

    def orbit(r, tilt, where, size, mat, saturn=False):
        rot = Matrix.Rotation(tilt[0], 3, "X") @ Matrix.Rotation(tilt[1], 3, "Y")
        ring(c, r, 0.0022, trim, rot.to_euler())
        planet = [ball(c, size, mat)]
        if saturn:
            planet.append(ring(c, size * 1.75, size * 0.22, plain((0.85, 0.70, 0.45), 0.5), (0.5, 0.4, 0), (1, 1, 0.25)))
        laps = {0.155: 3, 0.205: 2}.get(r, 1)

        def move(t):
            a = where + 2 * math.pi * laps * t
            for o in planet:
                o.location = c + rot @ Vector((r * math.cos(a), r * math.sin(a), 0))
        move(0.0)
        MOVES.append(move)

    earth = Mat("Earth")
    land = earth.noise(24, detail=5)
    earth.set(color=earth.ramp(land, [(0.50, (0.02, 0.16, 0.60)), (0.54, (0.08, 0.38, 0.10))]), rough=0.4, glow=(0.05, 0.2, 0.6), power=0.25)
    orbit(0.155, (0.45, 0.15), -2.2, 0.018, plain((0.60, 0.30, 0.18), 0.8))
    orbit(0.205, (0.45, 0.15), -0.7, 0.026, earth)
    orbit(0.275, (0.45, 0.15), -1.75, 0.034, plain((0.90, 0.66, 0.36), 0.6), True)


STICKS = {f.__name__: f for f in (duct_tape, birch, carbon, nachos, resurfacer, damascus, icicle, kintsugi, northern_lights, galaxy)}

# ------------------------------------------------------------------ pictures
scene.render.engine = "CYCLES"
prefs = bpy.context.preferences.addons["cycles"].preferences
prefs.compute_device_type = "OPTIX"
prefs.get_devices()
for dev in prefs.devices:
    dev.use = dev.type == "OPTIX"
scene.cycles.device = "GPU"
scene.cycles.samples = 160
scene.cycles.use_denoising = True
scene.cycles.max_bounces, scene.cycles.transmission_bounces, scene.cycles.transparent_max_bounces = 14, 12, 8
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.render.image_settings.file_format = "PNG"
world = bpy.data.worlds.new("Studio")
scene.world = world
world.use_nodes = True
bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs[0].default_value, bg.inputs[1].default_value = (0.45, 0.55, 0.70, 1), 0.35
SHOTS = {  # center x, z, width across, pixels, turn round the stick, height
    "full": ((2.12, -0.32), 6.75, (1800, 430), 0.0, 0.10),
    "blade": ((-0.22, -0.38), 1.75, (600, 440), 0.22, 0.18),
    "mid": ((2.38, 0.02), 1.30, (600, 440), -0.16, 0.22),
    "knob": ((4.78, 0.02), 1.25, (600, 440), 0.35, 0.22),
}


def stage():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    wall = Mat("Wall").set(color=(0.055, 0.085, 0.14), rough=0.9)
    sheet([(-30, 6, -20), (30, 6, -20), (30, 6, 20), (-30, 6, 20)], wall)

    def lamp(p, to, size, power, color=(1, 1, 1)):
        l = bpy.data.lights.new("L", "AREA")
        l.shape, l.size, l.size_y, l.energy, l.color = "RECTANGLE", size[0], size[1], power, color
        o = bpy.data.objects.new("L", l)
        o.location = p
        o.rotation_euler = (Vector(to) - Vector(p)).to_track_quat("-Z", "Y").to_euler()
        o.visible_glossy = p[2] > 0
        scene.collection.objects.link(o)

    lamp((1.5, -4, 5), (2, 0, 0), (8, 1.5), 330, (1, 0.96, 0.9))
    lamp((2, -6, -3), (2, 0, 0), (9, 2), 90, (0.7, 0.82, 1))
    lamp((2, 4, 2.5), (2, 0, 0), (9, 1), 260, (0.65, 0.8, 1))


cam = bpy.data.cameras.new("Cam")
names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
mode = names.pop(0) if names and names[0] in ("clip", "tape") else None
only = [n[1:] for n in names if n.startswith("@")]
for name in [n for n in names if not n.startswith("@")] or list(STICKS):
    stage()
    rnd.seed(7)
    MOVES.clear()
    MOVING = mode == "clip"
    if mode != "tape":
        STICKS[name]()
    eye = bpy.data.objects.new("Cam", cam)
    scene.collection.objects.link(eye)
    scene.camera = eye
    cam.lens = 85
    if mode:  # a wider view of the whole stick, for the clip or the tape choices
        (x, z), wide = SHOTS["full"][0], 6.75
        far = wide * cam.lens / cam.sensor_width
        eye.location = (x, -far * math.cos(0.1), z + far * math.sin(0.1))
        eye.rotation_euler = (math.pi / 2 - 0.1, 0, 0)
        scene.render.resolution_x, scene.render.resolution_y = 1600, 382
    if mode == "clip":
        scene.cycles.samples = 24
        scene.render.use_persistent_data = True
        first, last = (int(q) for q in os.environ.get("STICK_RANGE", "0,120").split(","))
        for f in range(first, last):
            for move in MOVES:
                move(f / 120)
            scene.render.filepath = os.path.join(os.environ["STICK_FRAMES"], name + "_%03d.png" % f)
            bpy.ops.render.render(write_still=True)
        continue
    if mode == "tape":
        for TAPE in ("both", "handle", "none"):
            stage()
            rnd.seed(7)
            STICKS[name]()
            eye = bpy.data.objects.new("Cam", cam)
            scene.collection.objects.link(eye)
            scene.camera = eye
            eye.location = (x, -far * math.cos(0.1), z + far * math.sin(0.1))
            eye.rotation_euler = (math.pi / 2 - 0.1, 0, 0)
            scene.render.filepath = os.path.join(OUT, name + "_tape_" + TAPE + ".png")
            bpy.ops.render.render(write_still=True)
        continue
    for shot, ((x, z), wide, px, turn, up) in SHOTS.items():
        if only and shot not in only:
            continue
        far = wide * cam.lens / cam.sensor_width
        at = Vector((x, 0, z))
        eye.location = at + Vector((far * math.sin(turn), -far * math.cos(turn) * math.cos(up), far * math.sin(up)))
        eye.rotation_euler = (at - eye.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.resolution_x, scene.render.resolution_y = px
        scene.render.filepath = os.path.join(OUT, name + "_" + shot + ".png")
        bpy.ops.render.render(write_still=True)
    print("DONE", name, flush=True)
