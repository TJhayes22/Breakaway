# Breakaway: exports the skater body for Roblox (docs/CHARACTER_PLAN.md section 17).
# Reads assets/character/character.blend (built by build_character.py) and writes
# assets/export/SkaterBody.glb plus assets/export/SkaterBody_pieces.json. The .blend is not
# changed (everything is done on temporary copies).
#
#   "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b assets/character/character.blend -P tools/blender/export_character.py
#
# One mesh per paint slot (the game colors each slot from the team's kit), white materials
# except the face, which keeps its image. Units are studs (1 Blender unit = 1 stud, which the
# GLB importer reads as 1 stud). Heights are above the ice; the skater is centered on x = z = 0,
# facing -Z in Roblox. The JSON lists each slot's bounding box in Roblox axes, so the import can
# be checked (size, orientation) and each MeshPart placed exactly.

import json
import os

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(bpy.data.filepath), "..", ".."))
OUT_DIR = os.path.join(ROOT, "assets", "export")
SOURCE = "Skater_Red"
SOURCE_X = -3.2  # where that skater stands in the build

# Paint slot -> the build's object names (before any .001 suffix).
SLOTS = {
    "Jersey": ["Jersey", "SleeveL", "SleeveR"],
    "Pants": ["Pants"],
    "Hem": ["HemBand"],
    "Wide": ["WideBand", "SleeveWideL", "SleeveWideR"],
    "Thin": ["ThinBand", "SleeveThinL", "SleeveThinR"],
    "Collar": ["Collar"],
    "Head": ["Head"],
    "Face": ["Face"],
    "Shell": ["HelmetShell"],
    "Trim": ["HelmetRim", "ChinStrap"],
    "Vents": ["VentFront", "VentSideL", "VentSideL2", "VentSideR", "VentSideR2", "VentBack"],
    "Rivets": ["Rivet0", "Rivet1", "Rivet2", "Rivet3", "Rivet4", "Rivet5"],
    "Visor": ["Visor"],
}


def base(name):
    return name.split(".")[0]


os.makedirs(OUT_DIR, exist_ok=True)
src = {base(o.name): o for o in bpy.data.collections[SOURCE].objects}
missing = [n for names in SLOTS.values() for n in names if n not in src]
assert not missing, "missing pieces: %s" % missing

out_coll = bpy.data.collections.new("Export")
bpy.context.scene.collection.children.link(out_coll)
dg = bpy.context.evaluated_depsgraph_get()
white = bpy.data.materials.new("Paint")
white.diffuse_color = (1, 1, 1, 1)

info = {}
for slot, names in SLOTS.items():
    meshes = []
    for n in names:
        o = src[n]
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), depsgraph=dg)  # curves + modifiers applied
        me.transform(o.matrix_world)
        meshes.append(me)
    # Join into one mesh object at the origin.
    obj = bpy.data.objects.new(slot, meshes[0])
    out_coll.objects.link(obj)
    for extra in meshes[1:]:
        tmp = bpy.data.objects.new(slot + "_tmp", extra)
        out_coll.objects.link(tmp)
        bpy.ops.object.select_all(action="DESELECT")
        tmp.select_set(True)
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.join()
    obj.data.transform(__import__("mathutils").Matrix.Translation((-SOURCE_X, 0, 0)))
    obj.data.name = slot
    if slot != "Face":
        obj.data.materials.clear()
        mat = white.copy()
        mat.name = slot
        obj.data.materials.append(mat)
    # Bounding box in Roblox axes: Blender (x, y, z) -> Roblox (x, z, -y).
    vs = [v.co for v in obj.data.vertices]
    lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    rlo = (lo.x, lo.z, -hi.y)
    rhi = (hi.x, hi.z, -lo.y)
    info[slot] = {
        "center": [round((a + b) / 2, 4) for a, b in zip(rlo, rhi)],
        "size": [round(b - a, 4) for a, b in zip(rlo, rhi)],
        "tris": sum(len(p.vertices) - 2 for p in obj.data.polygons),
    }

bpy.ops.object.select_all(action="DESELECT")
for o in out_coll.objects:
    o.select_set(True)
path = os.path.join(OUT_DIR, "SkaterBody.glb")
bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                          export_apply=True, export_materials="EXPORT", export_cameras=False, export_lights=False)
with open(os.path.join(OUT_DIR, "SkaterBody_pieces.json"), "w") as f:
    json.dump(info, f, indent=1)
print("EXPORT_DONE", path, os.path.getsize(path), "bytes;", sum(v["tris"] for v in info.values()), "tris")
for k, v in info.items():
    print("SLOT", k, v)
