#!/usr/bin/env python3
"""Render chest and pelvis views of a body+garment preview GLB."""
import argparse
import math
import os
import sys

import bpy
from mathutils import Vector

raw = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
parser = argparse.ArgumentParser()
parser.add_argument("--input-glb", required=True)
parser.add_argument("--output-dir", required=True)
parser.add_argument("--extra-glb", nargs="*", default=[], help="additional garment GLBs, such as briefs under a skirt")
options = parser.parse_args(raw)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.abspath(options.input_glb))
for extra in options.extra_glb:
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(extra))
scene = bpy.context.scene
meshes = [obj for obj in scene.objects if obj.type == "MESH"]
body = max(meshes, key=lambda obj: len(obj.data.polygons))
points = [body.matrix_world @ Vector(corner) for corner in body.bound_box]
low = Vector((min(p.x for p in points), min(p.y for p in points), min(p.z for p in points)))
high = Vector((max(p.x for p in points), max(p.y for p in points), max(p.z for p in points)))
height = high.z - low.z
cx, cy = (low.x + high.x) / 2, (low.y + high.y) / 2


def aim(obj, target):
    obj.rotation_euler = (target - obj.location).to_track_quat("-Z", "Y").to_euler()


world = bpy.data.worlds.new("garment-review-world")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.12, 0.14, 0.17, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
scene.world = world
scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items.keys() else "BLENDER_EEVEE"
scene.render.resolution_x = scene.render.resolution_y = 720
scene.view_settings.view_transform = "Standard"
for name, location, energy in (
    ("Key", (3, -4, 4.5), 850),
    ("Fill", (-3, -2, 2.8), 500),
    ("Rim", (0.5, 3, 3.5), 700),
):
    light_data = bpy.data.lights.new(name, "AREA")
    light_data.energy = energy
    light_data.shape = "DISK"
    light_data.size = 4
    light = bpy.data.objects.new(name, light_data)
    scene.collection.objects.link(light)
    light.location = location
    aim(light, Vector((cx, cy, low.z + height * 0.6)))
camera_data = bpy.data.cameras.new("garment-review-camera")
camera = bpy.data.objects.new("garment-review-camera", camera_data)
scene.collection.objects.link(camera)
scene.camera = camera
camera_data.type = "ORTHO"
distance = max(3.0, height * 2.5)
chest = Vector((cx, cy, low.z + height * 0.71))
pelvis = Vector((cx, cy, low.z + height * 0.51))
views = {
    "chest_front": (chest + Vector((0, -distance * 0.4, 0)), chest, height * 0.36),
    "chest_side": (chest + Vector((distance * 0.4, 0, 0)), chest, height * 0.36),
    "pelvis_front": (pelvis + Vector((0, -distance * 0.4, 0)), pelvis, height * 0.40),
    "pelvis_back": (pelvis + Vector((0, distance * 0.4, 0)), pelvis, height * 0.40),
    "pelvis_side": (pelvis + Vector((distance * 0.4, 0, 0)), pelvis, height * 0.40),
    "pelvis_under": (pelvis + Vector((0, -0.35, -distance * 0.22)), pelvis, height * 0.40),
}
legs = Vector((cx, cy, low.z + height * 0.40))
views.update({
    "skirt_front": (legs + Vector((0, -distance * 0.4, 0)), legs, height * 0.62),
    "skirt_side": (legs + Vector((distance * 0.4, 0, 0)), legs, height * 0.62),
    "skirt_back": (legs + Vector((0, distance * 0.4, 0)), legs, height * 0.62),
    "skirt_front_left": (legs + Vector((distance * 0.3, -distance * 0.3, 0)), legs, height * 0.62),
})
selected = os.environ.get("VIEWS")
os.makedirs(options.output_dir, exist_ok=True)
for name, (position, target, scale) in views.items():
    if selected and name not in selected.split(","):
        continue
    camera.location = position
    aim(camera, target)
    camera_data.ortho_scale = scale
    scene.render.filepath = os.path.join(options.output_dir, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("DEBUG_VIEW_OK", name)
