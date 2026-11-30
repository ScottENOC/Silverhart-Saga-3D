#!/usr/bin/env python3
"""Render review views of an accepted character with one attached Silverhart garment."""
import argparse
import os
import sys

import bpy
from mathutils import Vector


def args():
    raw = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--input-glb", required=True)
    p.add_argument("--output-dir", required=True)
    return p.parse_args(raw)


def aim(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


def bounds(obj):
    pts = [obj.matrix_world @ v.co for v in obj.data.vertices]
    return Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts))), Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))


def main():
    opt = args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(opt.input_glb))
    scene = bpy.context.scene
    meshes = [o for o in scene.objects if o.type == "MESH"]
    garment = [o for o in meshes if "garment" in o.name.lower() or "skirt" in o.name.lower() or "bikini" in o.name.lower() or "brief" in o.name.lower()]
    if not garment:
        raise RuntimeError("Review GLB contains no named garment mesh")
    for obj in garment:
        armature_modifiers = [m for m in obj.modifiers if m.type == "ARMATURE" and m.object is not None]
        if not armature_modifiers or not obj.vertex_groups:
            raise RuntimeError("Exported garment did not retain its armature skinning: " + obj.name)

    skin = [o for o in meshes if any(m and any(k in m.name.lower() for k in ("skin", "anatomy")) for m in o.data.materials)]
    if not skin:
        skin = [o for o in meshes if o not in garment]
    if not skin:
        raise RuntimeError("Review GLB contains no body mesh")
    body = max(skin, key=lambda o: len(o.data.polygons))
    lo, hi = bounds(body)
    height = hi.z - lo.z
    if height <= 0:
        raise RuntimeError("Body mesh has invalid height")
    centre = (lo + hi) * 0.5
    pelvis = Vector((centre.x, centre.y, lo.z + height * 0.51))
    os.makedirs(opt.output_dir, exist_ok=True)

    world = bpy.data.worlds.new("Silverhart garment review world")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.12, 0.14, 0.17, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.7
    scene.world = world
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items.keys() else "BLENDER_EEVEE"
    scene.render.resolution_x = 900
    scene.render.resolution_y = 1100
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "Standard"

    for name, location, energy, size in [
        ("Key", (3.0, -4.0, 4.5), 850, 4.0),
        ("Fill", (-3.0, -2.0, 2.8), 500, 3.5),
        ("Rim", (0.5, 3.0, 3.5), 700, 3.0),
    ]:
        data = bpy.data.lights.new(name, "AREA")
        data.energy = energy
        data.shape = "DISK"
        data.size = size
        light = bpy.data.objects.new(name, data)
        scene.collection.objects.link(light)
        light.location = location
        aim(light, centre)

    camera_data = bpy.data.cameras.new("Review Camera")
    camera = bpy.data.objects.new("Review Camera", camera_data)
    scene.collection.objects.link(camera)
    scene.camera = camera
    camera_data.type = "ORTHO"
    distance = max(3.0, height * 2.5)
    views = {
        "front": (centre + Vector((0, -distance, 0)), centre, height * 1.12),
        "side": (centre + Vector((distance, 0, 0)), centre, height * 1.12),
        "back": (centre + Vector((0, distance, 0)), centre, height * 1.12),
        "lower_front": (pelvis + Vector((0, -distance * 0.48, 0)), pelvis, height * 0.48),
        "lower_side": (pelvis + Vector((distance * 0.48, 0, 0)), pelvis, height * 0.48),
        "lower_back": (pelvis + Vector((0, distance * 0.48, 0)), pelvis, height * 0.48),
        "underside": (pelvis + Vector((0, -0.35, -distance * 0.22)), pelvis, height * 0.48),
    }
    for name, (position, target, scale) in views.items():
        camera.location = position
        aim(camera, target)
        camera_data.ortho_scale = scale
        scene.render.filepath = os.path.join(opt.output_dir, name + ".png")
        bpy.ops.render.render(write_still=True)
        if not os.path.isfile(scene.render.filepath) or os.path.getsize(scene.render.filepath) < 1000:
            raise RuntimeError("Missing or empty review render: " + name)
        print("ARA_CHARACTER_SKINNED_GARMENT_REVIEW_RENDER_OK", name)


if __name__ == "__main__":
    main()
