"""
Fixed CarConcept.glb converter: properly detects orientation before normalizing,
verifies wheels split cleanly into FL/FR/RL/RR, decimates cleanly to ~22k tris,
resizes textures to max 512px, grounds at Z=0 with length=4.42m facing +Y (Godot -Z).
"""
import os
import math
import bpy
from mathutils import Vector

SRC = r"e:\Doctrate-In-Driving\raw_assets\cars\CarConcept.glb"
OUT = r"e:\Doctrate-In-Driving\assets\v5\cars\super_hero.glb"

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)

REMOVE_KEYWORDS = (
    "Engine", "Pedal", "Floormat", "InteriorFloor", "InteriorCage",
    "InteriorRearHatch", "BodyHoodInterior", "BodyHoodUnder", "BodyUnderside",
    "SteeringBase", "SteeringCylinder", "SteeringDashColumn", "SteeringHandle",
    "BodyWindshieldWipersBase", "DoorLInner", "DoorRInner",
)
for obj in list(bpy.data.objects):
    if obj.type == 'MESH' and any(k.lower() in obj.name.lower() for k in REMOVE_KEYWORDS):
        bpy.data.objects.remove(obj, do_unlink=True)

# Blender's glTF importer automatically converts glTF +Y-up into Blender +Z-up!
# Print actual bounds & key landmark centers FIRST (zero assumptions!)
def bbox_world():
    mn = Vector((1e9, 1e9, 1e9)); mx = Vector((-1e9, -1e9, -1e9))
    for o in bpy.data.objects:
        if o.type == 'MESH':
            for c in o.bound_box:
                wc = o.matrix_world @ Vector(c)
                mn.x = min(mn.x, wc.x); mn.y = min(mn.y, wc.y); mn.z = min(mn.z, wc.z)
                mx.x = max(mx.x, wc.x); mx.y = max(mx.y, wc.y); mx.z = max(mx.z, wc.z)
    return mn, mx

mn, mx = bbox_world()
print("RAW:", tuple(round(v, 3) for v in mn), "->", tuple(round(v, 3) for v in mx), "sz:", tuple(round(v, 3) for v in (mx - mn)))
for nm in ("BodyRoofPanel", "BodyHeadlights", "BodyTaillights", "BodyWheelFL", "Wheel", "Tire", "Rim"):
    hits = [o for o in bpy.data.objects if o.type == 'MESH' and nm.lower() in o.name.lower()]
    if hits:
        o = hits[0]
        c = sum((o.matrix_world @ Vector(b) for b in o.bound_box), Vector()) / 8.0
        print(f"  sample {o.name}: {tuple(round(v, 3) for v in c)}")

# Determine horizontal length & orientation:
# Blender imports glTF: CarConcept length is along Y (size.y) or X (size.x) or Z (wait!)
sz = mx - mn
# Parent all to Root empty to apply clean uniform scale + rotation if needed
root = bpy.data.objects.new("HeroRoot", None)
bpy.context.collection.objects.link(root)
for o in list(bpy.data.objects):
    if o != root and o.parent is None:
        o.parent = root

# Check if roof is above wheels (+Z), otherwise rotate X!
roof_o = next((o for o in bpy.data.objects if o.type == 'MESH' and "roof" in o.name.lower()), None)
tire_o = next((o for o in bpy.data.objects if o.type == 'MESH' and "tire" in o.name.lower()), None)
if roof_o and tire_o:
    rc = sum((roof_o.matrix_world @ Vector(b) for b in roof_o.bound_box), Vector()) / 8.0
    tc = sum((tire_o.matrix_world @ Vector(b) for b in tire_o.bound_box), Vector()) / 8.0
    d_rt = rc - tc
    print("roof-tire vec:", tuple(round(v, 3) for v in d_rt))
    if abs(d_rt.y) > abs(d_rt.z):
        root.rotation_euler.x = math.pi * 0.5 if d_rt.y > 0 else -math.pi * 0.5
        bpy.context.view_layer.update()

# Now flatten transforms & apply!
for o in list(bpy.data.objects):
    if o.type == 'MESH':
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
bpy.data.objects.remove(root, do_unlink=True)
bpy.ops.object.select_all(action='DESELECT')
for o in bpy.data.objects:
    if o.type == 'MESH':
        o.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

mn, mx = bbox_world()
sz = mx - mn
print("UPRIGHT:", tuple(round(v, 3) for v in mn), "->", tuple(round(v, 3) for v in mx), "sz:", tuple(round(v, 3) for v in sz))

# Ensure length along Y (rotate Z 90° if X is longer) and scale length to 4.42m
root = bpy.data.objects.new("HeroRoot2", None)
bpy.context.collection.objects.link(root)
for o in list(bpy.data.objects):
    if o != root and o.parent is None:
        o.parent = root
if sz.x > sz.y:
    root.rotation_euler.z = math.pi * 0.5
    bpy.context.view_layer.update()
sf = 4.42 / max(sz.x, sz.y)
root.scale = (sf, sf, sf)
bpy.context.view_layer.update()

for o in list(bpy.data.objects):
    if o.type == 'MESH':
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
bpy.data.objects.remove(root, do_unlink=True)
bpy.ops.object.select_all(action='DESELECT')
for o in bpy.data.objects:
    if o.type == 'MESH':
        o.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

# Check headlights vs taillights Y; rotate 180° around Z if headlights are -Y
hl_y = [ (sum((o.matrix_world @ Vector(b) for b in o.bound_box), Vector())/8.0).y for o in bpy.data.objects if o.type=='MESH' and 'headlight' in o.name.lower() ]
tl_y = [ (sum((o.matrix_world @ Vector(b) for b in o.bound_box), Vector())/8.0).y for o in bpy.data.objects if o.type=='MESH' and 'taillight' in o.name.lower() ]
print(f"hl_y={hl_y} tl_y={tl_y}")
flip_z = bool(hl_y and tl_y and (sum(hl_y)/len(hl_y)) < (sum(tl_y)/len(tl_y)))
mn, mx = bbox_world()
cx = (mn.x + mx.x) * 0.5
cy = (mn.y + mx.y) * 0.5
cz = mn.z

root = bpy.data.objects.new("HeroRoot3", None)
bpy.context.collection.objects.link(root)
for o in list(bpy.data.objects):
    if o != root and o.parent is None:
        o.parent = root
root.location = (-cx, -cy, -cz)
bpy.context.view_layer.update()
for o in list(bpy.data.objects):
    if o.type == 'MESH':
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
bpy.data.objects.remove(root, do_unlink=True)

if flip_z:
    root = bpy.data.objects.new("HeroRoot4", None)
    bpy.context.collection.objects.link(root)
    for o in list(bpy.data.objects):
        if o != root and o.parent is None:
            o.parent = root
    root.rotation_euler.z = math.pi
    bpy.context.view_layer.update()
    for o in list(bpy.data.objects):
        if o.type == 'MESH':
            mw = o.matrix_world.copy()
            o.parent = None
            o.matrix_world = mw
    bpy.data.objects.remove(root, do_unlink=True)

bpy.ops.object.select_all(action='DESELECT')
for o in bpy.data.objects:
    if o.type == 'MESH':
        o.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

mn, mx = bbox_world()
print("FINAL:", tuple(round(v, 3) for v in mn), "->", tuple(round(v, 3) for v in mx), "sz:", tuple(round(v, 3) for v in (mx - mn)))

# Classify wheels using exact bounding box centers AFTER centering!
wheel_groups = {"FL": [], "FR": [], "RL": [], "RR": []}
body_objs = []
for o in list(bpy.data.objects):
    if o.type != 'MESH':
        continue
    nm = o.name.lower()
    c = sum((o.matrix_world @ Vector(b) for b in o.bound_box), Vector()) / 8.0
    is_w = ("steering" not in nm) and (
        any(k in nm for k in ("wheel", "tire", "rim", "disc", "brake"))
        or (nm.isdigit() and int(nm) >= 89 and int(nm) <= 96)
        or (abs(c.x) > 0.72 and c.z < 0.72 and max((o.matrix_world @ Vector(b)).y for b in o.bound_box) - min((o.matrix_world @ Vector(b)).y for b in o.bound_box) < 0.92 and abs(c.y) > 0.85)
    )
    if is_w:
        key = ("F" if c.y >= 0 else "R") + ("L" if c.x < 0 else "R")
        wheel_groups[key].append(o)
    else:
        body_objs.append(o)

total_tris = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')
target_ratio = min(1.0, 24000.0 / max(1, total_tris))
wheel_obj_set = {o for objs in wheel_groups.values() for o in objs}
for o in bpy.data.objects:
    if o.type == 'MESH' and len(o.data.polygons) > 100:
        mod = o.modifiers.new("Dec", 'DECIMATE')
        if o in wheel_obj_set:
            # Keep tires & rims silky round on mobile — never collapse wheel silhouettes!
            nm = o.name.lower()
            mod.ratio = 1.0 if ("tire" in nm or "tyre" in nm) else (0.72 if "rim" in nm else 0.40)
            if mod.ratio >= 0.99:
                o.modifiers.remove(mod)
                mod = None
        else:
            mod.ratio = max(0.11, target_ratio)
        if mod is not None:
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=mod.name)
    if o.type == 'MESH':
        bpy.ops.object.select_all(action='DESELECT')
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.shade_smooth()

def join_group(objs, name):
    if not objs:
        return None
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    res = bpy.context.view_layer.objects.active
    res.name = name
    return res

join_group(body_objs, "CarBody")
for k, objs in wheel_groups.items():
    if objs:
        wo = join_group(objs, f"Wheel_{k}")
        bb = [wo.matrix_world @ Vector(c) for c in wo.bound_box]
        center = (Vector((min(v.x for v in bb), min(v.y for v in bb), min(v.z for v in bb)))
                + Vector((max(v.x for v in bb), max(v.y for v in bb), max(v.z for v in bb)))) * 0.5
        bpy.context.scene.cursor.location = center
        bpy.ops.object.select_all(action='DESELECT')
        wo.select_set(True)
        bpy.context.view_layer.objects.active = wo
        bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
        print(f"Wheel_{k}: pivot={tuple(round(v, 3) for v in center)} count={len(objs)} tris={len(wo.data.polygons)}")

for im in bpy.data.images:
    if im.size[0] > 512 or im.size[1] > 512:
        try:
            sc = 512.0 / max(im.size[0], im.size[1])
            im.scale(max(64, int(im.size[0] * sc)), max(64, int(im.size[1] * sc)))
            im.pack()
        except Exception:
            pass

for m in bpy.data.materials:
    low = (m.name or "").lower()
    if "paint 1" in low and "carmine" in low: m.name = "Mat_Paint"
    elif low == "glass": m.name = "Mat_Glass"
    elif "brakelight" in low: m.name = "Mat_Taillight"
    elif "headlight" in low: m.name = "Mat_Headlight"
    elif "signallight" in low: m.name = "Mat_SignalL"
    elif "rim1" in low or "rim2" in low: m.name = "Mat_Alloy"

final_tris = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')
print(f"Final super_hero.glb tris={final_tris}")
bpy.ops.export_scene.gltf(
    filepath=OUT, export_format='GLB', export_yup=True, export_apply=False,
    export_texcoords=True, export_normals=True, export_materials='EXPORT',
    export_image_format='JPEG', export_jpeg_quality=84,
)
print(f"Saved {OUT} ({os.path.getsize(OUT):,} B)")
