#!/usr/bin/env python3
"""Render compact review views of an accepted Wren GLB with one fitted garment."""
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


def main():
    opt = args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(opt.input_glb))
    scene = bpy.context.scene
    meshes = [o for o in scene.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError("Review GLB contains no meshes")
    garment = [o for o in meshes if "brief" in o.name.lower() or "garment" in o.name.lower()]
    if not garment:
        raise RuntimeError("Review GLB contains no named briefs/garment mesh")
    os.makedirs(opt.output_dir, exist_ok=True)

    world = bpy.data.worlds.new("Wren garment review world")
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
        aim(light, (0.0, 0.0, 0.9))

    camera_data = bpy.data.cameras.new("Review Camera")
    camera = bpy.data.objects.new("Review Camera", camera_data)
    scene.collection.objects.link(camera)
    scene.camera = camera
    camera_data.type = "ORTHO"

    views = {
        "front": ((0.0, -4.0, 0.95), (0.0, 0.0, 0.95), 2.05),
        "side": ((4.0, 0.0, 0.95), (0.0, 0.0, 0.95), 2.05),
        "back": ((0.0, 4.0, 0.95), (0.0, 0.0, 0.95), 2.05),
        "briefs_front": ((0.0, -1.8, 0.82), (0.0, 0.0, 0.82), 0.72),
        "briefs_side": ((1.8, 0.0, 0.82), (0.0, 0.0, 0.82), 0.72),
        "briefs_back": ((0.0, 1.8, 0.82), (0.0, 0.0, 0.82), 0.72),
    }
    for name, (position, target, scale) in views.items():
        camera.location = position
        aim(camera, target)
        camera_data.ortho_scale = scale
        scene.render.filepath = os.path.join(opt.output_dir, name + ".png")
        bpy.ops.render.render(write_still=True)
        if not os.path.isfile(scene.render.filepath) or os.path.getsize(scene.render.filepath) < 1000:
            raise RuntimeError("Missing or empty review render: " + name)
        print("WREN_GARMENT_REVIEW_RENDER_OK", name)


if __name__ == "__main__":
    main()
