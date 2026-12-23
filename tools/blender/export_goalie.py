# Breakaway: exports the goalie body for Roblox (docs/CHARACTER_PLAN.md section 21).
# Reads assets/goalie/goalie.blend (built by build_goalie.py) and writes
# assets/export/GoalieBody.glb plus assets/export/GoalieBody_pieces.json. The .blend is not
# changed (everything is done on temporary copies).
#
#   "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b assets/goalie/goalie.blend -P tools/blender/export_goalie.py
#
# Given assets/goalie/loose/goalie_loose.blend instead (preview_goalie_loose.py, section 22), it
# exports the loose-jersey body, with separate legs, as GoalieBodyV2.glb / _pieces.json.
#
# Same rules as export_character.py: one mesh per paint slot, white materials except the face,
# studs, heights above the ice, centered on x = z = 0, facing -Z in Roblox. The goalie crouch
# is baked into the pieces. The JSON lists each slot's bounding box in Roblox axes.

import json
import os

import bpy
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
LOOSE = os.path.basename(bpy.data.filepath) == "goalie_loose.blend"
NAME = "GoalieBodyV2" if LOOSE else "GoalieBody"
OUT_DIR = os.path.join(ROOT, "assets", "export")
SOURCE = "Goalie_Red"
SOURCE_X = 2.4  # where that goalie stands in the build

# Paint slot -> the build's object names (every object with that name, before any .001).
SLOTS = {
    "Jersey": ["Jersey", "Sleeve"],
    "Pants": ["Pants"],
    "Hem": ["HemBand"],
    "Wide": ["WideBand", "SleeveWide"],
    "Thin": ["ThinBand", "SleeveThin"],
    "Collar": ["Collar"],
    "Head": ["Head"],
    "Face": ["Face"],
    "Mask": ["MaskShell"],
    "Cage": ["CageBar", "CageFrame"],
    "MaskVents": ["MaskVent"],
    "PadBase": ["PadBlock"],
    "PadTrim": ["PadRoll", "PadKnee", "PadStripe"],
    "PadBoot": ["PadBoot"],
}
if LOOSE:
    del SLOTS["Pants"]
    SLOTS.update({
        "Jersey": ["Jersey", "SleeveL", "SleeveR"],
        "LegL": ["LegL"],
        "LegR": ["LegR"],
        "Wide": ["WideBand", "SleeveWideL", "SleeveWideR"],
        "Thin": ["ThinBand", "SleeveThinL", "SleeveThinR"],
    })


def base(name):
    return name.split(".")[0]


os.makedirs(OUT_DIR, exist_ok=True)
by_name = {}
for o in bpy.data.collections[SOURCE].objects:
    by_name.setdefault(base(o.name), []).append(o)
missing = [n for names in SLOTS.values() for n in names if n not in by_name]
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
        for o in by_name[n]:
            me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), depsgraph=dg)  # curves + modifiers applied
            me.transform(o.matrix_world)
            meshes.append(me)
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
    obj.data.transform(Matrix.Translation((-SOURCE_X, 0, 0)))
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
path = os.path.join(OUT_DIR, NAME + ".glb")
bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                          export_apply=True, export_materials="EXPORT", export_cameras=False, export_lights=False)
with open(os.path.join(OUT_DIR, NAME + "_pieces.json"), "w") as f:
    json.dump(info, f, indent=1)
print("EXPORT_DONE", path, os.path.getsize(path), "bytes;", sum(v["tris"] for v in info.values()), "tris")
for k, v in info.items():
    print("SLOT", k, v)
