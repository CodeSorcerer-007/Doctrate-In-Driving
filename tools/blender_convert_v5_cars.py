"""
Converts verified CC-BY 4.0 hero supercars & CC0 1.0 mint.gg traffic/utility GLBs
into lean, properly scaled (real-world meters), Z=0 grounded, Godot -Z-facing PBR GLBs
inside e:/Doctrate-In-Driving/assets/v5/cars/.
"""
import math
import os
import bpy
from mathutils import Vector

RAW = r"e:\Doctrate-In-Driving\raw_assets"
OUT = r"e:\Doctrate-In-Driving\assets\v5\cars"
os.makedirs(OUT, exist_ok=True)


def bbox_world():
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for o in bpy.data.objects:
        if o.type == 'MESH' and len(o.data.vertices) > 0:
            for c in o.bound_box:
                wc = o.matrix_world @ Vector(c)
                mn.x = min(mn.x, wc.x); mn.y = min(mn.y, wc.y); mn.z = min(mn.z, wc.z)
                mx.x = max(mx.x, wc.x); mx.y = max(mx.y, wc.y); mx.z = max(mx.z, wc.z)
    return mn, mx


def flatten_and_apply():
    root = bpy.data.objects.new("__root", None)
    bpy.context.collection.objects.link(root)
    for o in list(bpy.data.objects):
        if o != root and o.parent is None:
            o.parent = root
    return root


def bake_root(root):
    bpy.context.view_layer.update()
    for o in list(bpy.data.objects):
        if o.type == 'MESH':
            mw = o.matrix_world.copy()
            o.parent = None
            o.matrix_world = mw
    bpy.data.objects.remove(root, do_unlink=True)
    for o in list(bpy.data.objects):
        if o.type == 'EMPTY':
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action='DESELECT')
    for o in bpy.data.objects:
        if o.type == 'MESH':
            o.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def normalize(target_len: float, flip_180: bool = False):
    mn, mx = bbox_world()
    sz = mx - mn
    root = flatten_and_apply()
    if sz.x > sz.y:
        root.rotation_euler.z = math.pi * 0.5
        bpy.context.view_layer.update()
    if flip_180:
        root.rotation_euler.z += math.pi
        bpy.context.view_layer.update()
    sf = target_len / max(sz.x, sz.y, 0.001)
    root.scale = (sf, sf, sf)
    bake_root(root)

    mn, mx = bbox_world()
    cx = (mn.x + mx.x) * 0.5
    cy = (mn.y + mx.y) * 0.5
    cz = mn.z
    root = flatten_and_apply()
    root.location = (-cx, -cy, -cz)
    bake_root(root)
    mn, mx = bbox_world()
    print(f"  norm bbox: {tuple(round(v, 3) for v in mn)} -> {tuple(round(v, 3) for v in mx)} sz={tuple(round(v, 3) for v in (mx-mn))}")


def shrink_images(max_px: int):
    for im in bpy.data.images:
        try:
            if im.size[0] > max_px or im.size[1] > max_px:
                sc = float(max_px) / float(max(im.size[0], im.size[1]))
                im.scale(max(64, int(im.size[0] * sc)), max(64, int(im.size[1] * sc)))
                im.pack()
        except Exception:
            pass


def smooth_all():
    for o in bpy.data.objects:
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


def export_glb(out_path: str, img_fmt='JPEG', jpg_q=84):
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format='GLB',
        export_yup=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_materials='EXPORT',
        export_image_format=img_fmt,
        export_jpeg_quality=jpg_q,
    )
    print(f"  SAVED {os.path.basename(out_path)} ({os.path.getsize(out_path):,} B)")


def convert_ferrari():
    print("\n=== CONVERT ferrari_458 (CC-BY 4.0, vicent091036) ===")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(RAW, "cars", "ferrari.glb"))
    # Remove interior carpets/steering tiny noise that isn't visible from chase/cockpit? Keep cockpit!
    # Orientation check: in Blender +Y is front if headlights are +Y (Godot -Z == Blender +Y!)
    # Check wheel centers vs body before normalizing; Ferrari front has narrower lights at +Y or -Y?
    hl = [o for o in bpy.data.objects if o.type == 'MESH' and o.name == 'lights']
    tl = [o for o in bpy.data.objects if o.type == 'MESH' and o.name == 'lights_red']
    hc = sum((hl[0].matrix_world @ Vector(b) for b in hl[0].bound_box), Vector()) / 8.0 if hl else Vector()
    tc = sum((tl[0].matrix_world @ Vector(b) for b in tl[0].bound_box), Vector()) / 8.0 if tl else Vector()
    print(f"  raw lights={tuple(round(v,2) for v in hc)} lights_red={tuple(round(v,2) for v in tc)}")
    # Godot export_yup maps Blender +Y -> Godot -Z (FORWARD!)
    # So we want headlights at +Y, taillights at -Y!
    flip = hc.y < tc.y
    normalize(4.53, flip_180=flip)

    # Group wheels by FL/FR/RL/RR (keeping tire/wheel/rim round with light decimation!)
    wheel_groups = {"FL": [], "FR": [], "RL": [], "RR": []}
    body_objs = []
    for o in list(bpy.data.objects):
        if o.type != 'MESH':
            continue
        nm = o.name.lower()
        # wheel/tire/rim/nuts/centre/brake/yellow_trim inside wheel assemblies
        c = sum((o.matrix_world @ Vector(b) for b in o.bound_box), Vector()) / 8.0
        is_w = (nm.startswith(("wheel", "tire", "rim", "nuts", "centre", "brake", "yellow_trim")) and abs(c.x) > 0.55 and c.z < 0.72)
        if is_w:
            key = ("F" if c.y >= 0 else "R") + ("L" if c.x < 0 else "R")
            wheel_groups[key].append(o)
        else:
            body_objs.append(o)

    wheel_set = {o for v in wheel_groups.values() for o in v}
    total_body_tris = sum(len(o.data.polygons) for o in body_objs)
    total_wheel_tris = sum(len(o.data.polygons) for o in wheel_set)
    body_ratio = min(1.0, 17500.0 / max(1, total_body_tris))
    wheel_ratio = min(1.0, 8500.0 / max(1, total_wheel_tris))
    for o in body_objs:
        if len(o.data.polygons) > 200:
            mod = o.modifiers.new("Dec", 'DECIMATE')
            mod.ratio = max(0.06, body_ratio)
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=mod.name)
    for o in wheel_set:
        if len(o.data.polygons) > 220 and "tire" not in o.name.lower():
            mod = o.modifiers.new("Dec", 'DECIMATE')
            mod.ratio = max(0.18, wheel_ratio)
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=mod.name)

    smooth_all()
    join_group(body_objs, "CarBody")
    for k, objs in wheel_groups.items():
        if objs:
            wo = join_group(objs, f"Wheel_{k}")
            bb = [wo.matrix_world @ Vector(c) for c in wo.bound_box]
            ctr = (Vector((min(v.x for v in bb), min(v.y for v in bb), min(v.z for v in bb)))
                 + Vector((max(v.x for v in bb), max(v.y for v in bb), max(v.z for v in bb)))) * 0.5
            bpy.context.scene.cursor.location = ctr
            bpy.ops.object.select_all(action='DESELECT')
            wo.select_set(True)
            bpy.context.view_layer.objects.active = wo
            bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
            print(f"  Wheel_{k}: pivot={tuple(round(v,3) for v in ctr)} tris={len(wo.data.polygons)}")

    # Rename key materials semantically so vehicle.gd upgrades clearcoat/emissive cleanly
    for m in bpy.data.materials:
        low = m.name.lower()
        if low == "body_color": m.name = "Mat_Paint"
        elif "glass_gray" in low: m.name = "Mat_Glass"
        elif "taillight" in low: m.name = "Mat_Taillight"
        elif "projector" in low: m.name = "Mat_Headlight"
        elif "turn_signal" in low: m.name = "Mat_Signal"
        elif "metal_chrome" in low: m.name = "Mat_Alloy"

    shrink_images(512)
    final_tris = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')
    print(f"  final tris={final_tris}")
    export_glb(os.path.join(OUT, "ferrari_458.glb"))


def convert_static_super(out_name: str, src_path: str, target_len: float, target_tris: int, flip_180: bool):
    print(f"\n=== CONVERT {out_name} (CC-BY 4.0) ===")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src_path)
    # Remove giant underbody stray vertices only if needed; check headlight Y first!
    for o in bpy.data.objects:
        if o.type == 'MESH' and 'headlight' in o.name.lower():
            c = sum((o.matrix_world @ Vector(b) for b in o.bound_box), Vector()) / 8.0
            print(f"  headlight hint {o.name}: {tuple(round(v,2) for v in c)}")
    normalize(target_len, flip_180=flip_180)
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    total = sum(len(o.data.polygons) for o in meshes)
    ratio = min(1.0, float(target_tris) / max(1, total))
    for o in meshes:
        if len(o.data.polygons) > 120:
            mod = o.modifiers.new("Dec", 'DECIMATE')
            mod.ratio = max(0.06, ratio)
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=mod.name)
    smooth_all()
    join_group(meshes, "CarBody")
    shrink_images(512)
    final_tris = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')
    print(f"  {total} -> {final_tris} tris")
    export_glb(os.path.join(OUT, f"{out_name}.glb"))


def convert_mint_traffic(out_name: str, slug: str, target_len: float, target_tris: int, flip_180: bool = False):
    src = os.path.join(RAW, "candidates", "mint", f"{slug}.glb")
    if not os.path.exists(src):
        print(f"  [MISS] {slug}")
        return
    print(f"\n=== CONVERT {out_name} <- mint.gg/{slug} (CC0 1.0) ===")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    normalize(target_len, flip_180=flip_180)
    total = sum(len(o.data.polygons) for o in meshes)
    if total > target_tris:
        for o in meshes:
            mod = o.modifiers.new("Dec", 'DECIMATE')
            mod.ratio = max(0.18, float(target_tris) / max(1, total))
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=mod.name)
    smooth_all()
    shrink_images(512)
    # Give semantic name so vehicle.gd knows to apply glossy clearcoat finish!
    for m in bpy.data.materials:
        m.name = "Mat_TrafficBaked"
    final_tris = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')
    print(f"  {total} -> {final_tris} tris")
    export_glb(os.path.join(OUT, f"{out_name}.glb"))


if __name__ == "__main__":
    convert_ferrari()
    # gt3rs headlight center was +Y (0.7) -> already +Y forward (no flip needed!)
    convert_static_super("gt3rs", os.path.join(RAW, "candidates", "veloce", "992-gt3rs.glb"), 4.57, 25000, flip_180=False)
    convert_static_super("m4", os.path.join(RAW, "candidates", "veloce", "m4.glb"), 4.79, 25000, flip_180=False)

    # Check mint.gg forward axis: in preview render camera was (+X, -Y, +Z) and showed FRONT LEFT!
    # That means mint.gg front faces -Y in Blender -> flip_180=True so front faces +Y (Godot -Z)!
    traffic_specs = [
        ("hatch",  "blue-hatchback-car",         3.96, 6500),
        ("sedan",  "silver-sedan-car",           4.56, 7000),
        ("taxi",   "yellow-taxi-cab",            4.56, 7000),
        ("coupe",  "red-sports-car",             4.46, 7500),
        ("suv",    "black-suv",                  4.84, 7000),
        ("police", "black-and-white-police-car", 4.78, 7500),
        ("van",    "white-delivery-van",         5.30, 6500),
        ("truck",  "white-box-truck",            6.56, 6500),
        ("bus",    "city-transit-bus",           7.10, 6500),
    ]
    for out_n, slug, tlen, ttris in traffic_specs:
        convert_mint_traffic(out_n, slug, tlen, ttris, flip_180=True)

    print("\nALL V5 CARS CONVERTED")
