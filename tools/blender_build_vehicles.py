"""
Sculpts 8 distinct, curved, smooth-shaded, Subdivision-beveled PBR vehicle .glb assets
in Blender 4.5.10 LTS (NO Minecraft boxes!):
  - hatch.glb, sedan.glb, coupe.glb, suv.glb, police.glb, van.glb, truck.glb, bus.glb
Orientation: +Y forward in Blender -> -Z forward in Godot (export_yup=True).
Separate named wheel nodes: Wheel_FL, Wheel_FR, Wheel_RL, Wheel_RR (pivots at exact axle centers!).
Consistent PBR material names so Godot can apply dynamic metallic clearcoat paint, rim tint,
brake/head/signal/beacon emissives, glass transmission & reflection probes!
"""
import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix

OUT = r"e:\Doctrate-In-Driving\assets\v5\cars"
os.makedirs(OUT, exist_ok=True)


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color=(0.5, 0.5, 0.5, 1.0), metallic=0.0, roughness=0.5, coat=0.0, coat_rough=0.05, emissive=0.0, alpha=1.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat
        bsdf.inputs["Coat Roughness"].default_value = coat_rough
    if emissive > 0.0:
        bsdf.inputs["Emission Color"].default_value = color
        bsdf.inputs["Emission Strength"].default_value = emissive
    if alpha < 0.99:
        bsdf.inputs["Alpha"].default_value = alpha
    return m


def make_palette():
    return {
        "paint": make_mat("Mat_Paint", (0.06, 0.36, 0.88, 1.0), metallic=0.72, roughness=0.26, coat=1.0, coat_rough=0.05),
        "paint2": make_mat("Mat_Paint2", (0.94, 0.95, 0.97, 1.0), metallic=0.45, roughness=0.28, coat=1.0, coat_rough=0.06),
        "trim": make_mat("Mat_Trim", (0.045, 0.050, 0.060, 1.0), metallic=0.18, roughness=0.52),
        "rubber": make_mat("Mat_Rubber", (0.028, 0.030, 0.034, 1.0), metallic=0.0, roughness=0.86),
        "glass": make_mat("Mat_Glass", (0.015, 0.025, 0.042, 1.0), metallic=0.15, roughness=0.04, coat=1.0, coat_rough=0.02),
        "interior": make_mat("Mat_Interior", (0.055, 0.058, 0.068, 1.0), metallic=0.0, roughness=0.85),
        "alloy": make_mat("Mat_Alloy", (0.76, 0.79, 0.84, 1.0), metallic=0.92, roughness=0.22),
        "rotor": make_mat("Mat_Rotor", (0.42, 0.44, 0.48, 1.0), metallic=0.88, roughness=0.38),
        "caliper": make_mat("Mat_Caliper", (0.86, 0.09, 0.06, 1.0), metallic=0.40, roughness=0.32, coat=0.6),
        "chrome": make_mat("Mat_Chrome", (0.92, 0.94, 0.96, 1.0), metallic=1.0, roughness=0.09),
        "head": make_mat("Mat_Headlight", (1.0, 0.96, 0.86, 1.0), metallic=0.1, roughness=0.10, emissive=3.2),
        "tail": make_mat("Mat_Taillight", (0.95, 0.04, 0.025, 1.0), metallic=0.1, roughness=0.12, emissive=2.0),
        "sig_l": make_mat("Mat_SignalL", (1.0, 0.52, 0.02, 1.0), metallic=0.0, roughness=0.18, emissive=0.0),
        "sig_r": make_mat("Mat_SignalR", (1.0, 0.52, 0.02, 1.0), metallic=0.0, roughness=0.18, emissive=0.0),
        "bar_r": make_mat("Mat_BeaconR", (1.0, 0.03, 0.06, 1.0), metallic=0.0, roughness=0.15, emissive=3.5),
        "bar_b": make_mat("Mat_BeaconB", (0.04, 0.34, 1.0, 1.0), metallic=0.0, roughness=0.15, emissive=3.5),
        "cargo": make_mat("Mat_Cargo", (0.86, 0.87, 0.85, 1.0), metallic=0.22, roughness=0.48, coat=0.25),
        "plate": make_mat("Mat_Plate", (0.94, 0.93, 0.88, 1.0), metallic=0.05, roughness=0.42),
    }


def add_lofted_shell(name, stations, mats, mat_idx=0, cap_ends=True, subd=1, smooth=True):
    """
    Lofts a closed cross-section loop across longitudinal Y stations!
    Each station: (y, half_width_bottom, half_width_mid, half_width_top, z_bottom, z_mid, z_top, crown)
    Wait: we build a smooth 12-point symmetric closed ring around the X axis with realistic tumblehome,
    rocker tuck, fender flare, hood crown, and smooth curved shoulders!
    """
    bm = bmesh.new()
    rings = []
    for st in stations:
        y, wb, wm, wt, zb, zm, zt, crown = st
        # 12 points CCW around cross-section (from bottom-center up right side to roof crown, back down left)
        pts = [
            (0.0, y, zb - 0.015),
            (wb * 0.62, y, zb),
            (wb, y, zb + (zm - zb) * 0.18),
            (wm, y, zm * 0.92 + zb * 0.08),
            (wm * 0.98, y, zm + (zt - zm) * 0.42),
            (wt, y, zt - 0.03),
            (wt * 0.56, y, zt + crown * 0.72),
            (0.0, y, zt + crown),
            (-wt * 0.56, y, zt + crown * 0.72),
            (-wt, y, zt - 0.03),
            (-wm * 0.98, y, zm + (zt - zm) * 0.42),
            (-wm, y, zm * 0.92 + zb * 0.08),
            (-wb, y, zb + (zm - zb) * 0.18),
            (-wb * 0.62, y, zb),
        ]
        ring = [bm.verts.new(p) for p in pts]
        rings.append(ring)

    n = len(rings[0])
    for i in range(len(rings) - 1):
        for j in range(n):
            jn = (j + 1) % n
            f = bm.faces.new((rings[i][j], rings[i][jn], rings[i + 1][jn], rings[i + 1][j]))
            f.smooth = smooth
            f.material_index = mat_idx
    if cap_ends:
        f0 = bm.faces.new(list(reversed(rings[0])))
        f0.smooth = False
        f0.material_index = mat_idx
        f1 = bm.faces.new(rings[-1])
        f1.smooth = False
        f1.material_index = mat_idx

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    for m in mats:
        obj.data.materials.append(m)
    bpy.context.collection.objects.link(obj)
    if subd > 0:
        mod = obj.modifiers.new("SubD", 'SUBSURF')
        mod.levels = subd
        mod.render_levels = subd
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj


def add_box_part(name, center, size, mat, rot=(0, 0, 0), bevel=0.02, segs=2, smooth=True):
    bm = bmesh.new()
    m = Matrix.Translation(center) @ Matrix.Rotation(rot[0], 4, 'X') @ Matrix.Rotation(rot[1], 4, 'Y') @ Matrix.Rotation(rot[2], 4, 'Z') @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    ret = bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=segs, affect='EDGES', clamp_overlap=True)
    for f in bm.faces:
        f.smooth = smooth
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(mat)
    bpy.context.collection.objects.link(obj)
    return obj


def add_wheel(name, pos, side, radius, width, P, spokes=5):
    """Sculpted realistic tire (rounded sidewall profile) + concave multi-spoke alloy + rotor + red caliper!"""
    bm_t = bmesh.new()
    bm_a = bmesh.new()
    bm_r = bmesh.new()
    bm_c = bmesh.new()
    segs = 24
    # Rounded torus-like tire profile rotated around X axis (car axle!)
    hw = width * 0.5
    rin = radius * 0.66
    # Cross section of tire: inner bead -> outer curved sidewall -> tread shoulder -> tread center -> back
    prof = [
        (-hw * 0.90, rin),
        (-hw * 1.02, rin + (radius - rin) * 0.35),
        (-hw * 0.96, radius * 0.96),
        (-hw * 0.72, radius),
        (0.0, radius * 1.005),
        (hw * 0.72, radius),
        (hw * 0.96, radius * 0.96),
        (hw * 1.02, rin + (radius - rin) * 0.35),
        (hw * 0.90, rin),
        (hw * 0.82, rin - 0.02),
        (-hw * 0.82, rin - 0.02),
    ]
    rings = []
    for i in range(segs):
        ang = i * math.tau / segs
        ca, sa = math.cos(ang), math.sin(ang)
        rings.append([bm_t.verts.new((px, ca * pr, sa * pr)) for (px, pr) in prof])
    np_ = len(prof)
    for i in range(segs):
        in_ = (i + 1) % segs
        for j in range(np_):
            jn = (j + 1) % np_
            f = bm_t.faces.new((rings[i][j], rings[in_][j], rings[in_][jn], rings[i][jn]))
            f.smooth = True

    # Outer rim lip + concave barrel + sculpted beveled spokes
    sx = float(side)
    # Lip ring
    lip_prof = [
        (sx * (hw * 0.86), rin + 0.015),
        (sx * (hw * 0.96), rin + 0.006),
        (sx * (hw * 0.92), rin - 0.032),
        (sx * (hw * 0.38), rin - 0.055),
        (-sx * (hw * 0.65), rin - 0.055),
    ]
    lrings = []
    for i in range(segs):
        ang = i * math.tau / segs
        ca, sa = math.cos(ang), math.sin(ang)
        lrings.append([bm_a.verts.new((px, ca * pr, sa * pr)) for (px, pr) in lip_prof])
    for i in range(segs):
        in_ = (i + 1) % segs
        for j in range(len(lip_prof) - 1):
            f = bm_a.faces.new((lrings[i][j], lrings[in_][j], lrings[in_][j + 1], lrings[i][j + 1]))
            f.smooth = True

    # Center hub cap
    bmesh.ops.create_cone(
        bm_a, cap_ends=True, cap_tris=False, segments=14,
        radius1=radius * 0.19, radius2=radius * 0.16, depth=width * 0.24,
        matrix=Matrix.Translation((sx * hw * 0.68, 0, 0)) @ Matrix.Rotation(math.pi * 0.5, 4, 'Y')
    )
    # Twin/multi sculpted spokes from hub out to rim lip
    for k in range(spokes):
        ang = k * math.tau / spokes
        for twin_off in ((-0.10, 0.10) if spokes <= 5 else (0.0,)):
            a2 = ang + twin_off
            rm = (radius * 0.16 + rin) * 0.5
            cy, cz = math.cos(a2) * rm, math.sin(a2) * rm
            m_sp = (
                Matrix.Translation((sx * hw * 0.72, cy, cz))
                @ Matrix.Rotation(a2, 4, 'X')
                @ Matrix.Rotation(sx * -0.14, 4, 'Z')
                @ Matrix.Diagonal((0.036, rin - radius * 0.12, 0.048, 1.0))
            )
            bmesh.ops.create_cube(bm_a, size=1.0, matrix=m_sp)
    for f in bm_a.faces:
        f.smooth = True

    # Brake rotor disc recessed behind spokes
    bmesh.ops.create_cone(
        bm_r, cap_ends=True, cap_tris=False, segments=18,
        radius1=rin * 0.78, radius2=rin * 0.78, depth=0.04,
        matrix=Matrix.Translation((sx * hw * 0.30, 0, 0)) @ Matrix.Rotation(math.pi * 0.5, 4, 'Y')
    )
    # Painted performance brake caliper
    m_cal = Matrix.Translation((sx * hw * 0.42, -rin * 0.48, rin * 0.28)) @ Matrix.Diagonal((0.08, 0.14, 0.18, 1.0))
    bmesh.ops.create_cube(bm_c, size=1.0, matrix=m_cal)

    parts = []
    for bm, mat, sfx in ((bm_t, P["rubber"], "t"), (bm_a, P["alloy"], "a"), (bm_r, P["rotor"], "r"), (bm_c, P["caliper"], "c")):
        mesh = bpy.data.meshes.new(f"{name}_{sfx}")
        bm.to_mesh(mesh)
        bm.free()
        o = bpy.data.objects.new(f"{name}_{sfx}", mesh)
        o.data.materials.append(mat)
        bpy.context.collection.objects.link(o)
        parts.append(o)

    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    wo = bpy.context.view_layer.objects.active
    wo.name = name
    wo.location = pos
    return wo


def join_body(objs, name="CarBody"):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    res = bpy.context.view_layer.objects.active
    res.name = name
    return res


def export_car(filename):
    path = os.path.join(OUT, filename)
    tris = sum(max(0, len(p.vertices) - 2) for o in bpy.data.objects if o.type == 'MESH' for p in o.data.polygons)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format='GLB',
        export_yup=True,
        export_apply=False,  # preserve wheel local pivot origins!
        export_texcoords=True,
        export_normals=True,
        export_materials='EXPORT',
    )
    print(f"  [car] {filename}: {tris} tris ({os.path.getsize(path):,} B)")


def build_passenger_car(filename, cfg, P, is_police=False):
    clear()
    P = make_palette()
    hw = cfg["hw"]
    hl = cfg["hl"]
    zf = cfg["zf"]   # +Y front axle in Blender
    zr = cfg["zr"]   # -Y rear axle in Blender
    wr = cfg["wr"]
    tw = cfg["tw"]
    z_rocker = cfg["z_rocker"]
    z_hood = cfg["z_hood"]
    z_belt = cfg["z_belt"]
    z_roof = cfg["z_roof"]

    # 1. Smooth curved lower body shell (nose -> bumper -> fenders -> rear deck -> rear bumper)
    body_st = cfg["body_stations"]
    body_objs = [add_lofted_shell("Hull", body_st, [P["paint"]], subd=1)]

    # 2. Smooth curved greenhouse / cabin shell (recessed smoked glass core + painted roof cap!)
    cab_st = cfg["cabin_stations"]
    body_objs.append(add_lofted_shell("GlassCore", cab_st, [P["glass"]], subd=1))
    # Painted roof skin sitting cleanly over cabin crown so cars have crisp roof highlights!
    roof_st = cfg["roof_stations"]
    body_objs.append(add_lofted_shell("RoofCap", roof_st, [P["paint2"] if is_police else P["paint"]], subd=1))

    # 3. Sculpted dark lower rocker skirts, front splitter, intake grille, rear diffuser & twin/quad exhausts
    body_objs.append(add_box_part("Rocker", (0, (zf + zr) * 0.5, z_rocker - 0.02), (hw * 1.94, hl * 1.82, 0.14), P["trim"], bevel=0.03))
    body_objs.append(add_box_part("Splitter", (0, hl - 0.04, z_rocker - 0.03), (hw * 1.82, 0.24, 0.08), P["trim"], bevel=0.02))
    body_objs.append(add_box_part("Grille", (0, hl - 0.02, z_rocker + 0.22), (hw * 1.18, 0.10, 0.26), P["trim"], bevel=0.02))
    for gy in (z_rocker + 0.16, z_rocker + 0.26):
        body_objs.append(add_box_part("GrilleBar", (0, hl + 0.025, gy), (hw * 1.10, 0.04, 0.025), P["chrome"], bevel=0.008))
    body_objs.append(add_box_part("Diffuser", (0, -hl + 0.04, z_rocker + 0.06), (hw * 1.66, 0.18, 0.22), P["trim"], bevel=0.025))
    for sx in (-1, 1):
        # Twin/quad chrome exhaust tips
        body_objs.append(add_box_part("Exhaust", (sx * hw * 0.54, -hl - 0.01, z_rocker + 0.04), (0.13, 0.16, 0.08), P["chrome"], bevel=0.025))
        # Wheel well dark recessed liners behind every wheel!
        for wy in (zf, zr):
            body_objs.append(add_box_part("WheelWell", (sx * (hw - 0.26), wy, wr + 0.05), (0.34, wr * 2.02, wr * 1.75), P["rubber"], bevel=0.04))
        # Side mirrors on sculpted stalks
        my = cfg["mirror_y"]
        body_objs.append(add_box_part("MirrorStalk", (sx * (hw - 0.02), my, z_belt + 0.06), (0.20, 0.06, 0.04), P["trim"], bevel=0.01))
        body_objs.append(add_box_part("MirrorCap", (sx * (hw + 0.12), my - 0.03, z_belt + 0.09), (0.20, 0.13, 0.11), P["paint"], bevel=0.03))
        # Flush door handles
        body_objs.append(add_box_part("Handle", (sx * (hw + 0.005), 0.10, z_belt - 0.12), (0.04, 0.18, 0.04), P["trim"], bevel=0.01))

        # Sculpted LED headlights + DRL brow + amber corner signal
        hz = z_hood - 0.07
        body_objs.append(add_box_part("HLHousing", (sx * hw * 0.66, hl - 0.14, hz), (0.42, 0.26, 0.13), P["trim"], bevel=0.025))
        body_objs.append(add_box_part("HLLens", (sx * hw * 0.66, hl - 0.04, hz), (0.36, 0.09, 0.085), P["head"], bevel=0.02))
        body_objs.append(add_box_part("HL_Sig", (sx * hw * 0.86, hl - 0.12, hz - 0.01), (0.11, 0.12, 0.07), P["sig_l"] if sx < 0 else P["sig_r"], bevel=0.015))

        # Sculpted rear LED tail clusters + amber turn signal
        tz = cfg["tail_z"]
        body_objs.append(add_box_part("TLHousing", (sx * hw * 0.66, -hl + 0.10, tz), (0.50, 0.16, 0.14), P["trim"], bevel=0.02))
        body_objs.append(add_box_part("TLLens", (sx * hw * 0.66, -hl + 0.02, tz + 0.01), (0.44, 0.07, 0.085), P["tail"], bevel=0.015))
        body_objs.append(add_box_part("TL_Sig", (sx * hw * 0.82, -hl + 0.03, tz - 0.05), (0.16, 0.07, 0.048), P["sig_l"] if sx < 0 else P["sig_r"], bevel=0.01))

    # Full-width connecting rear LED lightbar accent on coupe/suv/sedan
    if cfg.get("tail_bar", False):
        body_objs.append(add_box_part("TailBar", (0, -hl + 0.02, cfg["tail_z"] + 0.03), (hw * 1.32, 0.05, 0.035), P["tail"], bevel=0.01))

    # License plate recess & crisp plate
    body_objs.append(add_box_part("PlateMount", (0, -hl - 0.015, z_rocker + 0.28), (0.58, 0.05, 0.18), P["trim"], bevel=0.01))
    body_objs.append(add_box_part("Plate", (0, -hl - 0.032, z_rocker + 0.28), (0.52, 0.02, 0.13), P["plate"], bevel=0.005))

    # Rear spoiler wing if sporty
    if cfg.get("spoiler", False):
        sy = -hl + 0.24
        sz = cfg["spoiler_z"]
        body_objs.append(add_box_part("SpoilerBlade", (0, sy, sz), (hw * 1.72, 0.28, 0.05), P["trim"], bevel=0.015))
        for sx in (-1, 1):
            body_objs.append(add_box_part("SpoilerLeg", (sx * hw * 0.56, sy + 0.02, sz - 0.09), (0.06, 0.16, 0.16), P["trim"], bevel=0.01))

    # SUV roof rails
    if cfg.get("roof_rails", False):
        for sx in (-1, 1):
            body_objs.append(add_box_part("RoofRail", (sx * hw * 0.60, -0.35, z_roof + 0.08), (0.06, 2.0, 0.06), P["chrome"], bevel=0.015))

    # Police Interceptor push-bar + twin LED lightbar + antenna
    if is_police:
        body_objs.append(add_box_part("PushBar", (0, hl + 0.09, z_rocker + 0.30), (1.16, 0.14, 0.44), P["trim"], bevel=0.02))
        for sx in (-1, 1):
            body_objs.append(add_box_part("PushPost", (sx * 0.38, hl + 0.13, z_rocker + 0.30), (0.09, 0.16, 0.52), P["rubber"], bevel=0.015))
        body_objs.append(add_box_part("LightBarBase", (0, -0.05, z_roof + 0.06), (1.28, 0.32, 0.08), P["trim"], bevel=0.02))
        body_objs.append(add_box_part("BeaconL", (-0.36, -0.05, z_roof + 0.14), (0.54, 0.26, 0.12), P["bar_b"], bevel=0.03))
        body_objs.append(add_box_part("BeaconR", (0.36, -0.05, z_roof + 0.14), (0.54, 0.26, 0.12), P["bar_r"], bevel=0.03))
        body_objs.append(add_box_part("BeaconMid", (0, -0.05, z_roof + 0.14), (0.18, 0.27, 0.12), P["chrome"], bevel=0.02))
        body_objs.append(add_box_part("Whip", (-0.58, -hl + 0.35, cfg["tail_z"] + 0.55), (0.02, 0.02, 0.90), P["trim"], bevel=0.0))

    join_body(body_objs, "CarBody")

    # 4 separate sculpted multi-spoke wheels pivoted cleanly at axles!
    for wname, wx, wy, sd in (
        ("Wheel_FL", -hw + 0.08, zf, -1),
        ("Wheel_FR",  hw - 0.08, zf,  1),
        ("Wheel_RL", -hw + 0.08, zr, -1),
        ("Wheel_RR",  hw - 0.08, zr,  1),
    ):
        add_wheel(wname, (wx, wy, wr), sd, wr, tw, P, spokes=cfg.get("spokes", 5))

    export_car(filename)


def build_van():
    clear()
    P = make_palette()
    hw, hl = 1.02, 2.52
    body_st = [
        (-hl,       0.92, 1.00, 0.92, 0.32, 0.95, 2.02, 0.08),
        (-hl + 0.2, 0.98, 1.02, 0.94, 0.28, 1.00, 2.06, 0.10),
        (1.05,      0.98, 1.02, 0.94, 0.28, 1.00, 2.06, 0.10),
        (1.75,      0.96, 0.99, 0.86, 0.28, 0.96, 1.56, 0.07),
        (hl - 0.2,  0.90, 0.95, 0.84, 0.30, 0.72, 1.02, 0.05),
        (hl,        0.78, 0.82, 0.72, 0.34, 0.62, 0.88, 0.04),
    ]
    cab_st = [
        (0.75, 0.86, 0.92, 0.82, 1.12, 1.48, 1.88, 0.06),
        (1.30, 0.88, 0.93, 0.80, 1.12, 1.45, 1.76, 0.05),
        (1.72, 0.86, 0.89, 0.76, 1.06, 1.24, 1.42, 0.04),
    ]
    objs = [
        add_lofted_shell("VanHull", body_st, [P["paint"]], subd=1),
        add_lofted_shell("VanGlass", cab_st, [P["glass"]], subd=1),
        add_box_part("Rocker", (0, 0, 0.30), (hw * 1.98, hl * 1.92, 0.22), P["trim"], bevel=0.04),
        add_box_part("RoofUnit", (0, -0.35, 2.16), (1.16, 1.45, 0.18), P["cargo"], bevel=0.04),
        add_box_part("Grille", (0, hl - 0.03, 0.68), (1.28, 0.10, 0.28), P["trim"], bevel=0.02),
        add_box_part("Plate", (0, -hl - 0.02, 0.56), (0.52, 0.03, 0.14), P["plate"], bevel=0.005),
    ]
    for sx in (-1, 1):
        objs.append(add_box_part("RearGlass", (sx * 0.44, -hl - 0.01, 1.52), (0.64, 0.04, 0.56), P["glass"], bevel=0.015))
        objs.append(add_box_part("TL", (sx * 0.88, -hl - 0.01, 0.98), (0.16, 0.06, 0.46), P["tail"], bevel=0.015))
        objs.append(add_box_part("HL", (sx * 0.74, hl - 0.08, 0.74), (0.34, 0.12, 0.14), P["head"], bevel=0.02))
        objs.append(add_box_part("Mir", (sx * (hw + 0.12), 1.35, 1.42), (0.16, 0.12, 0.30), P["trim"], bevel=0.02))
    join_body(objs, "CarBody")
    for wname, wx, wy, sd in (("Wheel_FL", -0.94, 1.62, -1), ("Wheel_FR", 0.94, 1.62, 1), ("Wheel_RL", -0.94, -1.62, -1), ("Wheel_RR", 0.94, -1.62, 1)):
        add_wheel(wname, (wx, wy, 0.37), sd, 0.37, 0.28, P, spokes=6)
    export_car("van.glb")


def build_truck():
    clear()
    P = make_palette()
    # Aerodynamic cab-over + beveled corrugated cargo box + chrome exhaust stacks + twin fuel tanks!
    cab_st = [
        (1.25, 1.06, 1.12, 1.06, 0.58, 1.45, 2.52, 0.10),
        (2.45, 1.06, 1.12, 1.04, 0.58, 1.45, 2.48, 0.10),
        (3.05, 1.04, 1.08, 0.98, 0.56, 1.25, 2.28, 0.08),
        (3.22, 0.96, 1.00, 0.90, 0.56, 0.98, 1.42, 0.05),
    ]
    objs = [
        add_lofted_shell("TruckCab", cab_st, [P["paint"]], subd=1),
        add_box_part("Windshield", (0, 3.12, 1.98), (1.92, 0.10, 0.88), P["glass"], rot=(-0.18, 0, 0), bevel=0.02),
        add_box_part("Fairing", (0, 1.88, 2.86), (2.10, 1.32, 0.58), P["paint"], rot=(-0.22, 0, 0), bevel=0.08),
        add_box_part("CargoBox", (0, -1.02, 2.24), (2.38, 4.46, 2.86), P["cargo"], bevel=0.08),
        add_box_part("Chassis", (0, -0.05, 0.62), (1.92, 6.20, 0.36), P["trim"], bevel=0.04),
        add_box_part("FrontBumper", (0, 3.24, 0.62), (2.28, 0.24, 0.38), P["trim"], bevel=0.04),
        add_box_part("Grille", (0, 3.28, 1.10), (1.58, 0.08, 0.52), P["chrome"], bevel=0.02),
        add_box_part("RearBumper", (0, -3.28, 0.54), (2.34, 0.16, 0.24), P["trim"], bevel=0.03),
        add_box_part("Plate", (0, -3.36, 0.54), (0.56, 0.03, 0.16), P["plate"], bevel=0.005),
    ]
    for sx in (-1, 1):
        objs.append(add_box_part("FuelTank", (sx * 1.00, 0.62, 0.66), (0.34, 1.15, 0.42), P["chrome"], bevel=0.06))
        objs.append(add_box_part("Stack", (sx * 1.24, 1.26, 2.38), (0.12, 0.12, 2.55), P["chrome"], bevel=0.04))
        objs.append(add_box_part("Mirror", (sx * 1.38, 2.86, 2.02), (0.14, 0.22, 0.54), P["trim"], bevel=0.02))
        objs.append(add_box_part("HL", (sx * 0.86, 3.29, 0.72), (0.36, 0.08, 0.16), P["head"], bevel=0.02))
        objs.append(add_box_part("TL", (sx * 0.82, -3.34, 0.56), (0.44, 0.08, 0.18), P["tail"], bevel=0.02))
        objs.append(add_box_part("TopMarker", (sx * 0.96, -3.26, 3.56), (0.24, 0.08, 0.10), P["tail"], bevel=0.015))
    join_body(objs, "CarBody")
    for wname, wx, wy, sd in (("Wheel_FL", -1.04, 2.18, -1), ("Wheel_FR", 1.04, 2.18, 1), ("Wheel_RL", -1.04, -1.96, -1), ("Wheel_RR", 1.04, -1.96, 1)):
        add_wheel(wname, (wx, wy, 0.48), sd, 0.48, 0.34, P, spokes=6)
    export_car("truck.glb")


def build_bus():
    clear()
    P = make_palette()
    bus_st = [
        (-3.52, 1.14, 1.20, 1.12, 0.34, 1.48, 2.78, 0.12),
        (-3.20, 1.18, 1.22, 1.14, 0.32, 1.50, 2.84, 0.14),
        (3.15,  1.18, 1.22, 1.14, 0.32, 1.50, 2.84, 0.14),
        (3.52,  1.12, 1.16, 1.08, 0.34, 1.38, 2.66, 0.10),
    ]
    objs = [
        add_lofted_shell("BusHull", bus_st, [P["cargo"]], subd=1),
        add_box_part("LowerBand", (0, 0, 0.82), (2.46, 6.96, 0.84), P["paint"], bevel=0.05),
        add_box_part("WindowBand", (0, 0.08, 1.92), (2.47, 6.42, 0.88), P["glass"], bevel=0.04),
        add_box_part("Windshield", (0, 3.52, 1.78), (2.22, 0.10, 1.50), P["glass"], bevel=0.03),
        add_box_part("RoofAC", (0, -0.25, 3.04), (1.46, 2.55, 0.28), P["cargo"], bevel=0.06),
        add_box_part("RouteBox", (0, 3.50, 2.66), (1.44, 0.12, 0.22), P["trim"], bevel=0.02),
        add_box_part("RouteGlow", (0, 3.56, 2.66), (1.20, 0.03, 0.12), P["sig_l"], bevel=0.008),
        add_box_part("Skirt", (0, 0, 0.36), (2.44, 7.00, 0.24), P["trim"], bevel=0.03),
        add_box_part("Plate", (0, -3.56, 0.54), (0.56, 0.03, 0.16), P["plate"], bevel=0.005),
    ]
    for py in (-2.1, -0.7, 0.7, 2.1):
        objs.append(add_box_part("Pillar", (0, py, 1.92), (2.50, 0.14, 0.90), P["trim"], bevel=0.015))
    for sx in (-1, 1):
        objs.append(add_box_part("TL", (sx * 0.96, -3.54, 0.96), (0.24, 0.08, 0.60), P["tail"], bevel=0.02))
        objs.append(add_box_part("HL", (sx * 0.88, 3.54, 0.74), (0.34, 0.08, 0.16), P["head"], bevel=0.02))
    join_body(objs, "CarBody")
    for wname, wx, wy, sd in (("Wheel_FL", -1.08, 2.22, -1), ("Wheel_FR", 1.08, 2.22, 1), ("Wheel_RL", -1.08, -2.22, -1), ("Wheel_RR", 1.08, -2.22, 1)):
        add_wheel(wname, (wx, wy, 0.45), sd, 0.45, 0.32, P, spokes=6)
    export_car("bus.glb")


def main():
    P = {}
    # Hatch (VW Golf GTI / hot-hatch silhouette)
    build_passenger_car("hatch.glb", {
        "hw": 0.90, "hl": 2.02, "zf": 1.24, "zr": -1.24, "wr": 0.33, "tw": 0.25,
        "z_rocker": 0.22, "z_hood": 0.84, "z_belt": 0.96, "z_roof": 1.44, "tail_z": 0.82,
        "mirror_y": 0.62, "spoiler": True, "spoiler_z": 1.42, "spokes": 5, "tail_bar": False,
        "body_stations": [
            (-2.02, 0.74, 0.82, 0.72, 0.28, 0.62, 0.88, 0.04),
            (-1.82, 0.86, 0.91, 0.84, 0.22, 0.66, 0.94, 0.05),
            (-1.15, 0.88, 0.93, 0.85, 0.21, 0.68, 0.96, 0.05),
            (0.65,  0.88, 0.92, 0.84, 0.21, 0.68, 0.96, 0.05),
            (1.30,  0.87, 0.91, 0.82, 0.21, 0.64, 0.89, 0.05),
            (1.88,  0.80, 0.84, 0.72, 0.22, 0.56, 0.74, 0.04),
            (2.04,  0.66, 0.70, 0.58, 0.26, 0.48, 0.62, 0.03),
        ],
        "cabin_stations": [
            (-1.68, 0.78, 0.79, 0.62, 0.92, 1.18, 1.38, 0.04),
            (-0.92, 0.82, 0.81, 0.66, 0.94, 1.24, 1.44, 0.05),
            (0.32,  0.82, 0.80, 0.65, 0.94, 1.22, 1.41, 0.05),
            (1.06,  0.79, 0.76, 0.66, 0.90, 1.00, 1.04, 0.02),
        ],
        "roof_stations": [
            (-1.60, 0.60, 0.62, 0.58, 1.38, 1.41, 1.42, 0.04),
            (-0.88, 0.66, 0.67, 0.62, 1.42, 1.45, 1.47, 0.05),
            (0.28,  0.65, 0.66, 0.60, 1.39, 1.42, 1.44, 0.05),
        ],
    }, P)

    # Sedan (executive sport sedan silhouette)
    build_passenger_car("sedan.glb", {
        "hw": 0.95, "hl": 2.34, "zf": 1.44, "zr": -1.44, "wr": 0.35, "tw": 0.26,
        "z_rocker": 0.22, "z_hood": 0.84, "z_belt": 0.94, "z_roof": 1.42, "tail_z": 0.82,
        "mirror_y": 0.66, "spoiler": False, "spokes": 10, "tail_bar": True,
        "body_stations": [
            (-2.34, 0.78, 0.86, 0.76, 0.27, 0.60, 0.86, 0.04),
            (-2.05, 0.90, 0.96, 0.88, 0.22, 0.66, 0.92, 0.05),
            (-1.35, 0.92, 0.98, 0.90, 0.21, 0.68, 0.94, 0.05),
            (0.75,  0.92, 0.97, 0.89, 0.21, 0.68, 0.94, 0.05),
            (1.48,  0.92, 0.97, 0.86, 0.21, 0.66, 0.88, 0.05),
            (2.14,  0.84, 0.88, 0.76, 0.22, 0.56, 0.74, 0.04),
            (2.34,  0.68, 0.72, 0.60, 0.26, 0.48, 0.62, 0.03),
        ],
        "cabin_stations": [
            (-1.46, 0.82, 0.82, 0.68, 0.92, 1.00, 1.02, 0.02),
            (-0.78, 0.85, 0.83, 0.68, 0.93, 1.22, 1.40, 0.05),
            (0.32,  0.85, 0.83, 0.68, 0.93, 1.22, 1.40, 0.05),
            (1.08,  0.82, 0.80, 0.68, 0.90, 0.99, 1.01, 0.02),
        ],
        "roof_stations": [
            (-0.82, 0.66, 0.68, 0.62, 1.38, 1.42, 1.44, 0.05),
            (0.30,  0.66, 0.68, 0.62, 1.38, 1.42, 1.44, 0.05),
        ],
    }, P)

    # Police Interceptor (black-and-white sport sedan + pushbar + twin LED lightbar!)
    build_passenger_car("police.glb", {
        "hw": 0.96, "hl": 2.34, "zf": 1.44, "zr": -1.44, "wr": 0.35, "tw": 0.27,
        "z_rocker": 0.22, "z_hood": 0.84, "z_belt": 0.94, "z_roof": 1.42, "tail_z": 0.82,
        "mirror_y": 0.66, "spoiler": True, "spoiler_z": 1.00, "spokes": 5, "tail_bar": True,
        "body_stations": [
            (-2.34, 0.78, 0.86, 0.76, 0.27, 0.60, 0.86, 0.04),
            (-2.05, 0.91, 0.97, 0.89, 0.22, 0.66, 0.92, 0.05),
            (-1.35, 0.93, 0.99, 0.91, 0.21, 0.68, 0.94, 0.05),
            (0.75,  0.93, 0.98, 0.90, 0.21, 0.68, 0.94, 0.05),
            (1.48,  0.93, 0.98, 0.87, 0.21, 0.66, 0.88, 0.05),
            (2.14,  0.85, 0.89, 0.76, 0.22, 0.56, 0.74, 0.04),
            (2.34,  0.68, 0.72, 0.60, 0.26, 0.48, 0.62, 0.03),
        ],
        "cabin_stations": [
            (-1.46, 0.82, 0.82, 0.68, 0.92, 1.00, 1.02, 0.02),
            (-0.78, 0.85, 0.83, 0.68, 0.93, 1.22, 1.40, 0.05),
            (0.32,  0.85, 0.83, 0.68, 0.93, 1.22, 1.40, 0.05),
            (1.08,  0.82, 0.80, 0.68, 0.90, 0.99, 1.01, 0.02),
        ],
        "roof_stations": [
            (-0.82, 0.66, 0.68, 0.62, 1.38, 1.42, 1.44, 0.05),
            (0.30,  0.66, 0.68, 0.62, 1.38, 1.42, 1.44, 0.05),
        ],
    }, P, is_police=True)

    # GT Coupe (wide-haunch fastback!)
    build_passenger_car("coupe.glb", {
        "hw": 0.99, "hl": 2.30, "zf": 1.44, "zr": -1.42, "wr": 0.35, "tw": 0.29,
        "z_rocker": 0.18, "z_hood": 0.78, "z_belt": 0.90, "z_roof": 1.29, "tail_z": 0.78,
        "mirror_y": 0.56, "spoiler": True, "spoiler_z": 0.96, "spokes": 5, "tail_bar": True,
        "body_stations": [
            (-2.30, 0.80, 0.90, 0.78, 0.23, 0.58, 0.82, 0.04),
            (-1.95, 0.94, 1.03, 0.92, 0.18, 0.64, 0.92, 0.05),
            (-1.25, 0.96, 1.05, 0.94, 0.17, 0.66, 0.94, 0.05),
            (0.60,  0.94, 1.00, 0.90, 0.17, 0.64, 0.89, 0.05),
            (1.42,  0.95, 1.02, 0.88, 0.17, 0.62, 0.84, 0.05),
            (2.08,  0.86, 0.91, 0.76, 0.18, 0.50, 0.66, 0.04),
            (2.30,  0.66, 0.72, 0.58, 0.21, 0.40, 0.52, 0.03),
        ],
        "cabin_stations": [
            (-1.58, 0.82, 0.80, 0.66, 0.90, 0.94, 0.96, 0.02),
            (-0.78, 0.84, 0.80, 0.65, 0.90, 1.14, 1.28, 0.05),
            (0.18,  0.84, 0.80, 0.64, 0.88, 1.12, 1.26, 0.05),
            (0.96,  0.82, 0.78, 0.64, 0.84, 0.90, 0.92, 0.02),
        ],
        "roof_stations": [
            (-0.80, 0.64, 0.65, 0.60, 1.25, 1.28, 1.30, 0.05),
            (0.16,  0.63, 0.65, 0.58, 1.23, 1.26, 1.28, 0.05),
        ],
    }, P)

    # Luxury Crossover SUV
    build_passenger_car("suv.glb", {
        "hw": 1.03, "hl": 2.40, "zf": 1.50, "zr": -1.48, "wr": 0.42, "tw": 0.29,
        "z_rocker": 0.30, "z_hood": 1.06, "z_belt": 1.16, "z_roof": 1.74, "tail_z": 1.02,
        "mirror_y": 0.72, "spoiler": True, "spoiler_z": 1.72, "roof_rails": True, "spokes": 5, "tail_bar": True,
        "body_stations": [
            (-2.40, 0.88, 0.96, 0.88, 0.36, 0.78, 1.08, 0.04),
            (-2.12, 0.99, 1.05, 0.98, 0.30, 0.82, 1.16, 0.05),
            (-1.38, 1.01, 1.07, 1.00, 0.29, 0.84, 1.16, 0.05),
            (0.78,  1.01, 1.06, 0.99, 0.29, 0.84, 1.16, 0.05),
            (1.52,  1.00, 1.06, 0.96, 0.29, 0.82, 1.12, 0.05),
            (2.18,  0.92, 0.96, 0.86, 0.30, 0.74, 0.98, 0.04),
            (2.40,  0.76, 0.80, 0.70, 0.34, 0.64, 0.86, 0.03),
        ],
        "cabin_stations": [
            (-2.06, 0.90, 0.88, 0.76, 1.12, 1.44, 1.70, 0.05),
            (-1.12, 0.92, 0.90, 0.78, 1.14, 1.48, 1.74, 0.06),
            (0.46,  0.92, 0.90, 0.78, 1.14, 1.46, 1.72, 0.06),
            (1.26,  0.88, 0.86, 0.74, 1.10, 1.18, 1.22, 0.02),
        ],
        "roof_stations": [
            (-1.98, 0.74, 0.76, 0.70, 1.68, 1.72, 1.74, 0.05),
            (-1.08, 0.78, 0.79, 0.72, 1.72, 1.75, 1.77, 0.06),
            (0.42,  0.76, 0.78, 0.72, 1.70, 1.73, 1.75, 0.05),
        ],
    }, P)

    build_van()
    build_truck()
    build_bus()
    print("\nALL 8 VEHICLES DONE")


if __name__ == "__main__":
    main()
