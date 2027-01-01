"""Renders quick EEVEE verification shots of our Blender GLB assets before Godot import."""
import math
import os
import bpy
from mathutils import Vector

OUT = r"C:\Users\vishwa\.gemini\antigravity\brain\d12eb6b2-a24e-470e-8e33-2e792bd0ab96\scratch\blender_prev"
os.makedirs(OUT, exist_ok=True)

ITEMS = [
    ("super_hero", r"e:\Doctrate-In-Driving\assets\v5\cars\super_hero.glb", (4.8, -5.2, 2.2), (0, 0, 0.65)),
    ("coupe",      r"e:\Doctrate-In-Driving\assets\v5\cars\coupe.glb",      (4.5, -5.0, 2.0), (0, 0, 0.65)),
    ("suv",        r"e:\Doctrate-In-Driving\assets\v5\cars\suv.glb",        (4.8, -5.2, 2.2), (0, 0, 0.85)),
    ("police",     r"e:\Doctrate-In-Driving\assets\v5\cars\police.glb",     (4.8, -5.2, 2.1), (0, 0, 0.72)),
    ("truck",      r"e:\Doctrate-In-Driving\assets\v5\cars\truck.glb",      (7.4, -8.2, 3.6), (0, 0, 1.5)),
    ("tree_a",     r"e:\Doctrate-In-Driving\assets\v5\city\tree_urban_a.glb", (8.0, -9.0, 4.5), (0, 0, 3.8)),
    ("bldg_brick", r"e:\Doctrate-In-Driving\assets\v5\city\bldg_brick_mod.glb", (36.0, -40.0, 20.0), (0, 0, 13.0)),
]

for name, path, cam_pos, tgt in ITEMS:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_EEVEE_NEXT'
    sc.render.resolution_x = 640
    sc.render.resolution_y = 400
    sc.eevee.taa_render_samples = 8

    # World sky with Poly Haven sunset HDRI
    w = bpy.data.worlds.new("W")
    sc.world = w
    w.use_nodes = True
    nt = w.node_tree
    bg = nt.nodes.get("Background")
    env = nt.nodes.new("ShaderNodeTexEnvironment")
    env.image = bpy.data.images.load(r"e:\Doctrate-In-Driving\assets\v5\hdri\sky_day.hdr")
    nt.links.new(env.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 0.85

    sun_d = bpy.data.lights.new("Sun", 'SUN')
    sun_d.energy = 3.2
    sun = bpy.data.objects.new("Sun", sun_d)
    sc.collection.objects.link(sun)
    sun.rotation_euler = (0.85, 0.0, 0.65)

    # Ground plane
    bpy.ops.mesh.primitive_plane_add(size=120.0, location=(0, 0, 0))
    gp = bpy.context.active_object
    gm = bpy.data.materials.new("G")
    gm.use_nodes = True
    gm.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (0.14, 0.15, 0.17, 1.0)
    gm.node_tree.nodes.get("Principled BSDF").inputs["Roughness"].default_value = 0.72
    gp.data.materials.append(gm)

    cd = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cd)
    sc.collection.objects.link(cam)
    cam.location = Vector(cam_pos)
    direction = Vector(tgt) - cam.location
    cam.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam

    sc.render.filepath = os.path.join(OUT, f"{name}.png")
    bpy.ops.render.render(write_still=True)
    print(f"rendered {name}.png")
