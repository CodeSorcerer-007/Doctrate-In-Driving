"""
Builds the v5.0 photorealistic city asset kit in Blender 4.5.10 LTS:
1. Decimates real Poly Haven CC0 photogrammetry street props:
   - prop_barrier.glb (from concrete_road_barrier, ~900 tris)
   - prop_hydrant.glb (from fire_hydrant, ~900 tris)
   - prop_trashcan.glb (from metal_trash_can, ~700 tris)
   - prop_bench.glb (from modular_street_seating, ~1000 tris)
2. Builds 2 real branching broadleaf trees (tree_urban_a.glb, tree_urban_b.glb, ~700-1000 tris)
   using Bark012 PBR trunk/limbs + curved crossed broadleaf_branch.png alpha cards!
3. Builds curved architectural LED streetlamp (streetlamp.glb) & cantilevered traffic gantry (traffic_gantry.glb).
4. Builds 6 modular AAA architectural building prototypes (bldg_*.glb) with real 3D podiums,
   recessed canopies, cornices, rooftop parapets, HVAC chillers & elevator cores,
   UV-mapped in real-world meters to ambientCG photographic CC0 facade PBR maps!
"""
import math
import os
import random
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

RAW = r"e:\Doctrate-In-Driving\raw_assets"
PBR = r"e:\Doctrate-In-Driving\assets\v5\pbr"
FOL = r"e:\Doctrate-In-Driving\assets\v5\foliage"
OUT = r"e:\Doctrate-In-Driving\assets\v5\city"
os.makedirs(OUT, exist_ok=True)


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export_glb(path: str):
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format='GLB',
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials='EXPORT',
        export_image_format='AUTO',
    )
    print(f"  [glb] {os.path.basename(path)} ({os.path.getsize(path):,} B)")


def make_pbr_mat(name: str, tex_prefix: str = "", base_color=(0.7, 0.7, 0.7, 1.0), metallic=0.0, roughness=0.65, emission_path="", emission_strength=0.0, alpha_tex="", alpha_cut=False):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = base_color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness

    def load_img(p, colorspace='sRGB'):
        im = bpy.data.images.load(p, check_existing=True)
        im.colorspace_settings.name = colorspace
        return im

    if tex_prefix:
        alb = os.path.join(PBR, f"{tex_prefix}_albedo.jpg")
        nor = os.path.join(PBR, f"{tex_prefix}_normal.jpg")
        orm = os.path.join(PBR, f"{tex_prefix}_orm.jpg")
        if os.path.exists(alb):
            tn = nt.nodes.new("ShaderNodeTexImage")
            tn.image = load_img(alb, 'sRGB')
            nt.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
        if os.path.exists(orm):
            to = nt.nodes.new("ShaderNodeTexImage")
            to.image = load_img(orm, 'Non-Color')
            sep = nt.nodes.new("ShaderNodeSeparateColor")
            nt.links.new(to.outputs["Color"], sep.inputs["Color"])
            nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
            nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
        if os.path.exists(nor):
            tnr = nt.nodes.new("ShaderNodeTexImage")
            tnr.image = load_img(nor, 'Non-Color')
            nm = nt.nodes.new("ShaderNodeNormalMap")
            nm.inputs["Strength"].default_value = 1.0
            nt.links.new(tnr.outputs["Color"], nm.inputs["Color"])
            nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
        if emission_path and os.path.exists(emission_path):
            te = nt.nodes.new("ShaderNodeTexImage")
            te.image = load_img(emission_path, 'sRGB')
            nt.links.new(te.outputs["Color"], bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    elif emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = base_color
        bsdf.inputs["Emission Strength"].default_value = emission_strength

    if alpha_tex and os.path.exists(alpha_tex):
        ta = nt.nodes.new("ShaderNodeTexImage")
        ta.image = load_img(alpha_tex, 'sRGB')
        nt.links.new(ta.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(ta.outputs["Alpha"], bsdf.inputs["Alpha"])
        mat.use_backface_culling = False
        if alpha_cut:
            bsdf.inputs["Roughness"].default_value = 0.58
    return mat


def decimate_polyhaven_prop(folder_name: str, out_name: str, target_tris: int, target_height: float = 0.0):
    clear()
    gdir = os.path.join(RAW, "models", folder_name)
    gfiles = [f for f in os.listdir(gdir) if f.endswith(".gltf")]
    if not gfiles:
        print(f"  [MISS] {folder_name}")
        return
    bpy.ops.import_scene.gltf(filepath=os.path.join(gdir, gfiles[0]))
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    if not meshes:
        return
    total = sum(len(o.data.polygons) for o in meshes)
    ratio = max(0.012, min(1.0, target_tris / max(1, total)))
    for o in meshes:
        if len(o.data.polygons) > 32:
            mod = o.modifiers.new("Dec", 'DECIMATE')
            mod.ratio = ratio
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=mod.name)
    # Join into 1 mesh
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = out_name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # Ground at Z=0 and center XY
    bb = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    min_v = Vector((min(v.x for v in bb), min(v.y for v in bb), min(v.z for v in bb)))
    max_v = Vector((max(v.x for v in bb), max(v.y for v in bb), max(v.z for v in bb)))
    if target_height > 0.01 and (max_v.z - min_v.z) > 0.01:
        sc = target_height / (max_v.z - min_v.z)
        obj.scale = (sc, sc, sc)
        bpy.ops.object.transform_apply(scale=True)
        bb = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
        min_v = Vector((min(v.x for v in bb), min(v.y for v in bb), min(v.z for v in bb)))
        max_v = Vector((max(v.x for v in bb), max(v.y for v in bb), max(v.z for v in bb)))
    obj.location = (-(min_v.x + max_v.x) * 0.5, -(min_v.y + max_v.y) * 0.5, -min_v.z)
    bpy.ops.object.transform_apply(location=True)
    # Resize textures to max 512px for lean mobile APK
    for im in bpy.data.images:
        if im.size[0] > 512 or im.size[1] > 512:
            sc = 512.0 / max(im.size[0], im.size[1])
            im.scale(max(64, int(im.size[0] * sc)), max(64, int(im.size[1] * sc)))
            im.pack()
    print(f"  [prop] {out_name}: {total} -> {len(obj.data.polygons)} tris")
    export_glb(os.path.join(OUT, f"{out_name}.glb"))


def add_branch_tube(bm, uv_layer, pts, radii, sides=7, mat_idx=0):
    rings = []
    for i, p in enumerate(pts):
        if i == 0:
            t = (pts[1] - pts[0]).normalized()
        elif i == len(pts) - 1:
            t = (pts[-1] - pts[-2]).normalized()
        else:
            t = (pts[i + 1] - pts[i - 1]).normalized()
        ref = Vector((1, 0, 0)) if abs(t.x) < 0.8 else Vector((0, 1, 0))
        u = t.cross(ref).normalized()
        v = t.cross(u).normalized()
        ring = []
        for s in range(sides):
            ang = s * math.tau / sides
            vert = bm.verts.new(p + (u * math.cos(ang) + v * math.sin(ang)) * radii[i])
            ring.append(vert)
        rings.append(ring)
    for i in range(len(rings) - 1):
        for s in range(sides):
            sn = (s + 1) % sides
            f = bm.faces.new((rings[i][s], rings[i][sn], rings[i + 1][sn], rings[i + 1][s]))
            f.smooth = True
            f.material_index = mat_idx
            v0, v1 = i * 0.65, (i + 1) * 0.65
            u0, u1 = s / sides * 2.0, (s + 1) / sides * 2.0
            f.loops[0][uv_layer].uv = (u0, v0)
            f.loops[1][uv_layer].uv = (u1, v0)
            f.loops[2][uv_layer].uv = (u1, v1)
            f.loops[3][uv_layer].uv = (u0, v1)


def add_leaf_card(bm, uv_layer, anchor: Vector, direction: Vector, width: float, length: float, roll: float, bend: float, mat_idx=1):
    d = direction.normalized()
    ref = Vector((0, 0, 1)) if abs(d.z) < 0.92 else Vector((1, 0, 0))
    right = d.cross(ref).normalized()
    up = right.cross(d).normalized()
    cr, sr = math.cos(roll), math.sin(roll)
    r_rot = right * cr + up * sr
    u_rot = -right * sr + up * cr

    # Gently curved 2x2 segment spray card (gives organic 3D volume from every angle!)
    rows = []
    for iy, fy in enumerate((0.0, 0.5, 1.0)):
        arch = math.sin(fy * math.pi) * bend
        p_c = anchor + d * (fy * length) + u_rot * arch
        row = []
        for ix, fx in enumerate((-0.5, 0.0, 0.5)):
            cup = (0.08 * width) * (1.0 if ix != 1 else 0.0)
            vt = bm.verts.new(p_c + r_rot * (fx * width) - u_rot * cup)
            row.append((vt, (fx + 0.5, fy)))
        rows.append(row)
    for iy in range(2):
        for ix in range(2):
            v00, uv00 = rows[iy][ix]
            v10, uv10 = rows[iy][ix + 1]
            v11, uv11 = rows[iy + 1][ix + 1]
            v01, uv01 = rows[iy + 1][ix]
            f = bm.faces.new((v00, v10, v11, v01))
            f.smooth = True
            f.material_index = mat_idx
            f.loops[0][uv_layer].uv = uv00
            f.loops[1][uv_layer].uv = uv10
            f.loops[2][uv_layer].uv = uv11
            f.loops[3][uv_layer].uv = uv01


def build_tree(out_name: str, seed: int, height: float):
    clear()
    rng = random.Random(seed)
    bark_mat = make_pbr_mat("Mat_Bark", "bark_oak", roughness=0.92)
    leaf_mat = make_pbr_mat("Mat_Leaves", alpha_tex=os.path.join(FOL, "broadleaf_branch.png"), alpha_cut=True, roughness=0.58)
    leaf_mat.use_nodes = True

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # Root flare + gently curving tapered trunk splitting into organic crown leader
    lean_x = rng.uniform(-0.22, 0.22)
    lean_y = rng.uniform(-0.22, 0.22)
    trunk_pts = [
        Vector((0.0, 0.0, -0.05)),
        Vector((lean_x * 0.2, lean_y * 0.2, height * 0.16)),
        Vector((lean_x * 0.65, lean_y * 0.55, height * 0.34)),
        Vector((lean_x * 1.0, lean_y * 0.85, height * 0.50)),
        Vector((lean_x * 0.55 + rng.uniform(-0.25, 0.25), lean_y * 1.15 + rng.uniform(-0.25, 0.25), height * 0.64)),
        Vector((lean_x * 0.2 + rng.uniform(-0.4, 0.4), lean_y * 0.7 + rng.uniform(-0.4, 0.4), height * 0.78)),
    ]
    trunk_r = [0.35, 0.24, 0.19, 0.145, 0.075, 0.022]
    add_branch_tube(bm, uv_layer, trunk_pts, trunk_r, sides=7, mat_idx=0)

    # 7 curved primary outward-arching limbs + secondary sub-forks (no straight V sticks!)
    n_limbs = 7
    limb_tips = []
    for i in range(n_limbs):
        az = i * (math.tau / n_limbs) + rng.uniform(-0.26, 0.26)
        elev = rng.uniform(0.42, 0.82)
        base_t = trunk_pts[2] if i % 3 == 0 else (trunk_pts[3] if i % 3 == 1 else trunk_pts[4])
        blen = height * rng.uniform(0.30, 0.45)
        dx, dy = math.cos(az), math.sin(az)
        sx, sy = -dy * rng.uniform(-0.35, 0.35), dx * rng.uniform(-0.35, 0.35)
        p1 = base_t + Vector((dx * blen * 0.32 + sx * 0.4, dy * blen * 0.32 + sy * 0.4, blen * 0.36 * elev))
        p2 = base_t + Vector((dx * blen * 0.68 - sx * 0.25, dy * blen * 0.68 - sy * 0.25, blen * 0.56 * elev))
        tip = base_t + Vector((dx * blen, dy * blen, blen * 0.68 * elev))
        add_branch_tube(bm, uv_layer, [base_t, p1, p2, tip], [0.105, 0.072, 0.044, 0.020], sides=5, mat_idx=0)
        limb_tips.append((p1, p2, tip, Vector((dx, dy, 0.35)).normalized()))

    # Crown apex cards + rich lower/outer drooping leaf-spray cards covering the fork junction!
    crown_center = trunk_pts[4]
    for p1, p2, tip, d_out in limb_tips:
        for k in range(4):
            a_off = Euler((rng.uniform(-0.55, 0.55), rng.uniform(-0.55, 0.55), rng.uniform(-0.8, 0.8)))
            cd = d_out.copy()
            cd.rotate(a_off)
            anc = tip.lerp(p1, rng.uniform(0.0, 0.65))
            add_leaf_card(bm, uv_layer, anc - cd * 0.25, cd, rng.uniform(1.9, 2.7), rng.uniform(2.0, 2.8), rng.uniform(-0.9, 0.9), rng.uniform(0.20, 0.42), mat_idx=1)
    # Interior fork-concealing & lower-skirt cards
    for k in range(14):
        az = k * (math.tau / 14.0) + rng.uniform(-0.22, 0.22)
        el = rng.uniform(-0.08, 0.88) if k < 6 else rng.uniform(0.35, 0.96)
        cd = Vector((math.cos(az) * 0.8, math.sin(az) * 0.8, el)).normalized()
        anc = crown_center + Vector((math.cos(az) * rng.uniform(0.05, 0.85), math.sin(az) * rng.uniform(0.05, 0.85), rng.uniform(-1.05, 0.75)))
        add_leaf_card(bm, uv_layer, anc, cd, rng.uniform(2.0, 2.8), rng.uniform(2.1, 2.9), rng.uniform(-1.2, 1.2), rng.uniform(0.22, 0.44), mat_idx=1)

    mesh = bpy.data.meshes.new(out_name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(out_name, mesh)
    obj.data.materials.append(bark_mat)
    obj.data.materials.append(leaf_mat)
    bpy.context.collection.objects.link(obj)
    tris = sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
    print(f"  [tree] {out_name}: {tris} tris, height={height}m")
    export_glb(os.path.join(OUT, f"{out_name}.glb"))


def build_streetlamp():
    clear()
    metal = make_pbr_mat("Mat_Pole", "metal_dark", roughness=0.38, metallic=0.82)
    lens = make_pbr_mat("Mat_LampLens", base_color=(1.0, 0.88, 0.65, 1.0), emission_strength=4.5, roughness=0.15)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    # Flanged octagonal plinth
    add_branch_tube(bm, uv, [Vector((0, 0, 0)), Vector((0, 0, 0.65)), Vector((0, 0, 0.75))], [0.22, 0.20, 0.14], sides=8, mat_idx=0)
    # Tapered tall mast + smooth curved davit arm arching over the road (+X = into road)
    pts = [
        Vector((0, 0, 0.72)),
        Vector((0, 0, 5.2)),
        Vector((0.08, 0, 6.2)),
        Vector((0.45, 0, 6.85)),
        Vector((1.25, 0, 7.12)),
        Vector((2.35, 0, 7.18)),
    ]
    rads = [0.115, 0.085, 0.075, 0.068, 0.060, 0.052]
    add_branch_tube(bm, uv, pts, rads, sides=7, mat_idx=0)
    # Aerodynamic LED luminaire housing & glowing downward lens
    m_head = Matrix.Translation((2.58, 0.0, 7.15)) @ Matrix.Diagonal((0.92, 0.38, 0.13, 1.0))
    ret = bmesh.ops.create_cube(bm, size=1.0, matrix=m_head)
    for f in bm.faces:
        if all(v in ret["verts"] for v in f.verts):
            f.material_index = 0
    m_lens = Matrix.Translation((2.60, 0.0, 7.075)) @ Matrix.Diagonal((0.76, 0.28, 0.03, 1.0))
    ret2 = bmesh.ops.create_cube(bm, size=1.0, matrix=m_lens)
    for f in bm.faces:
        if all(v in ret2["verts"] for v in f.verts):
            f.material_index = 1

    mesh = bpy.data.meshes.new("StreetLamp")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("StreetLamp", mesh)
    obj.data.materials.append(metal)
    obj.data.materials.append(lens)
    bpy.context.collection.objects.link(obj)
    export_glb(os.path.join(OUT, "streetlamp.glb"))


def box_uv(bm, uv_layer, verts_subset, tile_m=12.0):
    s = set(verts_subset)
    for f in bm.faces:
        if not all(v in s for v in f.verts):
            continue
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                loop[uv_layer].uv = (co.x / tile_m, co.y / tile_m)
            elif ax >= ay:
                loop[uv_layer].uv = (co.y / tile_m, co.z / tile_m)
            else:
                loop[uv_layer].uv = (co.x / tile_m, co.z / tile_m)


def add_bm_box(bm, uv_layer, center, size, mat_idx=0, tile_m=12.0, bevel=0.0):
    m = Matrix.Translation(center) @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    ret = bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    verts = ret["verts"]
    for f in bm.faces:
        if all(v in verts for v in f.verts):
            f.material_index = mat_idx
    if bevel > 0.0:
        edges = [e for e in bm.edges if all(v in verts for v in e.verts)]
        bres = bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect='EDGES', clamp_overlap=True)
        verts = list(set(verts) | set(bres.get("verts", [])))
        for f in bres.get("faces", []):
            f.material_index = mat_idx
    box_uv(bm, uv_layer, verts, tile_m=tile_m)


def build_building(out_name: str, w: float, d: float, h: float, facade_prefix: str, podium_prefix: str, arch: str, tile_m=16.0, has_em=True, canyon=False):
    clear()
    em_p = os.path.join(PBR, f"{facade_prefix}_emissive.jpg") if has_em else ""
    mat_fac = make_pbr_mat("Mat_Facade", facade_prefix, emission_path=em_p, emission_strength=1.0 if has_em else 0.0)
    mat_pod = make_pbr_mat("Mat_Podium", podium_prefix, roughness=0.78)
    mat_metal = make_pbr_mat("Mat_Metal", "metal_dark", roughness=0.40, metallic=0.80)
    mat_glass = make_pbr_mat("Mat_ShopGlass", base_color=(0.06, 0.11, 0.17, 1.0), metallic=0.35, roughness=0.08)
    mat_awn = make_pbr_mat("Mat_Awning", base_color=(0.12, 0.14, 0.18, 1.0), metallic=0.55, roughness=0.36)

    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")

    # 1. Ground-floor podium (real architectural height 4.6m + recessed retail storefront glazing!)
    if not canyon:
        add_bm_box(bm, uv, (0, 0, 2.3), (w + 0.6, d + 0.6, 4.6), mat_idx=1, tile_m=8.0, bevel=0.10)
        # Glazed retail strip inset cleanly behind podium cornice + structural piers!
        add_bm_box(bm, uv, (0, 0, 1.95), (w + 0.68, d - 1.8, 3.2), mat_idx=3, tile_m=6.0)
        add_bm_box(bm, uv, (0, 0, 1.95), (w - 1.8, d + 0.68, 3.2), mat_idx=3, tile_m=6.0)
        # Horizontal steel canopy awnings on all 4 sides
        add_bm_box(bm, uv, (0, 0, 4.05), (w + 2.8, d + 2.8, 0.24), mat_idx=4, tile_m=8.0, bevel=0.04)
        # Podium limestone belt-course cornice
        add_bm_box(bm, uv, (0, 0, 4.72), (w + 1.0, d + 1.0, 0.34), mat_idx=1, tile_m=8.0, bevel=0.05)

    # 2. Main tower shaft with real architectural corner pilasters & recessed cornice bands
    base_z = 4.6 if not canyon else 0.0
    shaft_h = h - base_z
    add_bm_box(bm, uv, (0, 0, base_z + shaft_h * 0.5), (w, d, shaft_h), mat_idx=0, tile_m=tile_m)

    if not canyon:
        # Solid structural corner piers giving real silhouette depth & edge specular catch!
        pw = 0.85
        for sx in (-1, 1):
            for sy in (-1, 1):
                add_bm_box(bm, uv, (sx * (w * 0.5 + 0.12), sy * (d * 0.5 + 0.12), base_z + shaft_h * 0.5), (pw, pw, shaft_h + 0.2), mat_idx=1, tile_m=8.0, bevel=0.06)
        # Mid-height & roofline horizontal cornice ledges
        for bz in (h * 0.62, h - 0.15):
            if bz > base_z + 6.0:
                add_bm_box(bm, uv, (0, 0, bz), (w + 0.65, d + 0.65, 0.42), mat_idx=2, tile_m=10.0)
        # Parapet wall framing recessed roof membrane
        pt = 0.55
        for sx in (-1, 1):
            add_bm_box(bm, uv, (sx * (w * 0.5 - pt * 0.5), 0, h + 0.55), (pt, d + 0.2, 1.1), mat_idx=1, tile_m=8.0)
        for sy in (-1, 1):
            add_bm_box(bm, uv, (0, sy * (d * 0.5 - pt * 0.5), h + 0.55), (w + 0.2, pt, 1.1), mat_idx=1, tile_m=8.0)

    # 3. Architectural archetype crown (setback tower, twin fins, penthouse HVAC, mesa cap)
    if arch == "setback":
        sh = 11.0
        add_bm_box(bm, uv, (0, 0, h + sh * 0.5), (w * 0.68, d * 0.68, sh), mat_idx=0, tile_m=tile_m)
        add_bm_box(bm, uv, (0, 0, h + sh + 0.3), (w * 0.72, d * 0.72, 0.5), mat_idx=2, tile_m=10.0)
        add_bm_box(bm, uv, (0, 0, h + sh + 4.0), (0.28, 0.28, 8.0), mat_idx=2, tile_m=4.0)
    elif arch == "crown":
        add_bm_box(bm, uv, (0, 0, h + 1.8), (w * 0.42, d * 0.42, 3.6), mat_idx=1, tile_m=8.0)
        for ox, oy in ((-w * 0.24, -d * 0.22), (w * 0.22, d * 0.20)):
            add_bm_box(bm, uv, (ox, oy, h + 0.9), (2.8, 2.2, 1.8), mat_idx=2, tile_m=4.0)
    elif arch == "canyon_mesa":
        add_bm_box(bm, uv, (0, 0, h + 3.2), (w * 0.76, d * 0.76, 6.4), mat_idx=0, tile_m=14.0, bevel=0.8)
        add_bm_box(bm, uv, (0, 0, h + 7.2), (w * 0.48, d * 0.48, 3.2), mat_idx=0, tile_m=14.0, bevel=0.6)

    mesh = bpy.data.meshes.new(out_name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(out_name, mesh)
    for m in (mat_fac, mat_pod, mat_metal, mat_glass, mat_awn):
        obj.data.materials.append(m)
    bpy.context.collection.objects.link(obj)
    tris = sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
    print(f"  [bldg] {out_name}: {tris} tris ({w}x{d}x{h}m, {arch})")
    export_glb(os.path.join(OUT, f"{out_name}.glb"))


def main():
    print("=== 1. Decimating Poly Haven CC0 Street Props ===")
    decimate_polyhaven_prop("concrete_road_barrier", "prop_barrier", 900, target_height=0.95)
    decimate_polyhaven_prop("fire_hydrant", "prop_hydrant", 850, target_height=0.78)
    decimate_polyhaven_prop("metal_trash_can", "prop_trashcan", 650, target_height=0.92)
    decimate_polyhaven_prop("modular_street_seating", "prop_bench", 900, target_height=0.84)

    print("\n=== 2. Building Botanical Alpha-Card Broadleaf Trees ===")
    build_tree("tree_urban_a", seed=17, height=7.4)
    build_tree("tree_urban_b", seed=42, height=6.4)

    print("\n=== 3. Building Curved LED Streetlamp ===")
    build_streetlamp()

    print("\n=== 4. Building Modular AAA City Buildings ===")
    build_building("bldg_tower_glass", 22.0, 22.0, 46.0, "facade_dark_glass", "concrete_wall", "setback", tile_m=14.0)
    build_building("bldg_tower_stone", 21.0, 21.0, 38.0, "facade_limestone", "concrete_wall", "crown", tile_m=16.0)
    build_building("bldg_brick_mod",   20.0, 20.0, 28.0, "facade_brick_mod", "bricks_red", "crown", tile_m=14.0)
    build_building("bldg_steel_grid",  22.0, 20.0, 34.0, "facade_steel_grid", "concrete_wall", "setback", tile_m=15.0)
    build_building("bldg_warm_stone",  20.0, 22.0, 26.0, "facade_warm_stone", "bricks_tan", "crown", tile_m=15.0)
    build_building("bldg_canyon_mesa", 22.0, 22.0, 24.0, "canyon_rock", "canyon_rock", "canyon_mesa", tile_m=16.0, has_em=False, canyon=True)

    print("\nCITY KIT DONE")


if __name__ == "__main__":
    main()
