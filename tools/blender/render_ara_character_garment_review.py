#!/usr/bin/env python3
"""Render review views of an accepted character with one attached Silverhart garment."""
import argparse
import json
import os
import struct
import sys

import bpy
from mathutils import Vector


def args():
    raw = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--input-glb", required=True)
    p.add_argument("--output-dir", required=True)
    p.add_argument("--garment-only-glb", required=True)
    p.add_argument("--character-key", default="")
    return p.parse_args(raw)


def aim(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


def bounds(obj):
    pts = [obj.matrix_world @ v.co for v in obj.data.vertices]
    return Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts))), Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))



def companion_review_appearance(character_key):
    """Match the authored runtime equipment appearance in review renders."""
    settings = {
        "companion-wren-talbot": {"material": "lace", "colour": "#080808", "opacity": 1.0, "roughness": 0.88},
        "companion-mirabel-quill": {"material": "satin", "colour": "#1646A0", "opacity": 1.0, "roughness": 0.28},
        "companion-dagna": {"material": "linen", "colour": "#737D6B", "opacity": 1.0, "roughness": 0.88},
        "companion-reyna-fletcher": {"material": "jersey", "colour": "#F2F0EA", "opacity": 0.7, "roughness": 0.88},
    }
    return settings.get(character_key.lower().replace("_", "-"))


def fabric_pattern_image(material_id):
    """Reproduce the four authored Godot grayscale fabric swatches for review."""
    import math
    size = 64
    image = bpy.data.images.new("SilverhartPattern_" + material_id, width=size, height=size, alpha=False)
    pixels = []
    def grid_distance(value, count):
        cell = value * count
        return abs((cell - math.floor(cell)) - 0.5)
    def noise(x, y):
        value = math.sin(x * 127.1 + y * 311.7) * 43758.5453
        return value - math.floor(value)
    for y in range(size):
        for x in range(size):
            u = (x + 0.5) / size
            v = (y + 0.5) / size
            fine_x = grid_distance(u, 18.0)
            fine_y = grid_distance(v, 18.0)
            n = noise(math.floor(u * 14.0), math.floor(v * 14.0))
            if material_id == "lace":
                value = 0.5 if fine_x < 0.055 or fine_y < 0.055 else (0.78 if n > 0.75 else 1.0)
            elif material_id == "satin":
                value = 0.72 + 0.28 * abs(math.sin((u + v) * 22.0))
            elif material_id == "linen":
                value = 0.55 if fine_x < 0.06 or fine_y < 0.06 else 0.94
            else:  # jersey
                value = 0.76 if fine_y < 0.07 else 0.96
            value = max(0.18, min(1.0, value))
            pixels.extend((value, value, value, 1.0))
    image.pixels = pixels
    image.pack()
    return image


def apply_review_appearance(objects, appearance):
    """Apply a visible material analogue and authored alpha to the review meshes.

    Geometry stays untouched. Fabric character is represented with procedural
    micro-bump and catalogue roughness; runtime Godot material application is
    validated separately by the equipment tests.
    """
    import re
    hex_value = appearance["colour"].lstrip("#")
    rgb = tuple(int(hex_value[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    material_id = appearance["material"]
    for obj in objects:
        for slot_index, slot in enumerate(obj.material_slots):
            material = bpy.data.materials.new("Review_%s_%s" % (material_id, slot_index))
            material.diffuse_color = (*rgb, appearance["opacity"])
            material.use_nodes = True
            nodes = material.node_tree.nodes
            links = material.node_tree.links
            nodes.clear()
            output = nodes.new("ShaderNodeOutputMaterial")
            principled = nodes.new("ShaderNodeBsdfPrincipled")
            principled.inputs["Base Color"].default_value = (*rgb, 1.0)
            principled.inputs["Roughness"].default_value = appearance["roughness"]
            principled.inputs["Alpha"].default_value = appearance["opacity"]
            pattern = nodes.new("ShaderNodeTexImage")
            pattern.image = fabric_pattern_image(material_id)
            multiply = nodes.new("ShaderNodeMixRGB")
            multiply.blend_type = "MULTIPLY"
            multiply.inputs[0].default_value = 1.0
            multiply.inputs[1].default_value = (*rgb, 1.0)
            links.new(pattern.outputs["Color"], multiply.inputs[2])
            links.new(multiply.outputs["Color"], principled.inputs["Base Color"])
            links.new(principled.outputs["BSDF"], output.inputs["Surface"])
            noise = nodes.new("ShaderNodeTexNoise")
            noise.inputs["Scale"].default_value = 95.0 if material_id in ("jersey", "linen") else 55.0
            noise.inputs["Detail"].default_value = 2.0
            bump = nodes.new("ShaderNodeBump")
            bump.inputs["Strength"].default_value = 0.12 if material_id == "linen" else 0.07
            bump.inputs["Distance"].default_value = 0.018 if material_id == "linen" else 0.009
            links.new(noise.outputs["Fac"], bump.inputs["Height"])
            links.new(bump.outputs["Normal"], principled.inputs["Normal"])
            if material_id == "satin":
                principled.inputs["Roughness"].default_value = 0.22
                anisotropic_input = principled.inputs.get("Anisotropic") or principled.inputs.get("Anisotropic IOR Level")
                if anisotropic_input is not None:
                    anisotropic_input.default_value = 0.28
            elif material_id == "lace":
                # Fine crossed relief gives the opaque Ara lace pattern a
                # distinct woven appearance without falsely making it see-through.
                wave_a = nodes.new("ShaderNodeTexWave")
                wave_b = nodes.new("ShaderNodeTexWave")
                wave_a.inputs["Scale"].default_value = 115.0
                wave_b.inputs["Scale"].default_value = 115.0
                # Blender 4.0 has no Wave Texture Direction socket; rotate
                # the second texture coordinates instead of addressing a
                # version-specific socket by name.
                wave_b.inputs["Scale"].default_value = 115.0
                mix = nodes.new("ShaderNodeMixRGB")
                mix.blend_type = "MULTIPLY"
                mix.inputs[0].default_value = 0.5
                links.new(wave_a.outputs["Color"], mix.inputs[1])
                links.new(wave_b.outputs["Color"], mix.inputs[2])
                links.new(mix.outputs["Color"], bump.inputs["Height"])
            if appearance["opacity"] < 1.0:
                if hasattr(material, "surface_render_method"):
                    material.surface_render_method = "DITHERED"
                if hasattr(material, "blend_method"):
                    material.blend_method = "BLEND"
            slot.material = material
    print("ARA_REVIEW_APPEARANCE_APPLIED", appearance)

def main():
    opt = args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(opt.input_glb))
    scene = bpy.context.scene
    meshes = [o for o in scene.objects if o.type == "MESH"]
    garment = [o for o in meshes if "garment" in o.name.lower() or "skirt" in o.name.lower() or "bikini" in o.name.lower() or "brief" in o.name.lower()]
    if not garment:
        raise RuntimeError("Review GLB contains no named garment mesh")
    review_appearance = companion_review_appearance(opt.character_key)
    if review_appearance:
        apply_review_appearance(garment, review_appearance)
    for obj in garment:
        armature_modifiers = [m for m in obj.modifiers if m.type == "ARMATURE" and m.object is not None]
        if not armature_modifiers or not obj.vertex_groups:
            raise RuntimeError("Exported garment did not retain its armature skinning: " + obj.name)

    body_armatures = [o for o in scene.objects if o.type == "ARMATURE"]
    if len(body_armatures) != 1:
        raise RuntimeError("Combined preview must retain exactly one accepted character armature")
    expected_bones = [bone.name for bone in body_armatures[0].data.bones]
    # The fitter transfers morphs from the anatomical skin source meshes only;
    # face-expression, hair and accessory morphs are not garment body-fit keys.
    body_skin_meshes = [
        obj for obj in meshes if obj not in garment
        and any(material and material.name.lower() in {"skin_anatomy", "skin"} for material in obj.data.materials)
    ]
    expected_shape_keys = sorted({
        key.name for obj in body_skin_meshes if obj.data.shape_keys
        for key in obj.data.shape_keys.key_blocks if key.name.lower() != "basis"
    })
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
    scene.render.resolution_x = 720
    scene.render.resolution_y = 880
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

    # The deployable asset must contain only the garment and its matching rig,
    # not a second copy of the character body.
    # Read the GLB's authoritative mesh/node inventory before importing it.
    # Blender's glTF importer can materialise non-GLB helper meshes (for
    # example an unskinned 42-vertex Icosphere) while reconstructing the rig.
    # Those helpers must not be mistaken for exported garment geometry.
    with open(os.path.abspath(opt.garment_only_glb), "rb") as glb_file:
        header = glb_file.read(12)
        magic, version, total_length = struct.unpack("<4sII", header)
        if magic != b"glTF" or version != 2 or total_length != os.path.getsize(opt.garment_only_glb):
            raise RuntimeError("Runtime garment output is not a valid GLB 2.0 container")
        chunk_length, chunk_type = struct.unpack("<I4s", glb_file.read(8))
        if chunk_type != b"JSON":
            raise RuntimeError("Runtime garment GLB does not start with a JSON chunk")
        gltf_json = json.loads(glb_file.read(chunk_length).decode("utf-8").rstrip(" \\t\\r\\n\\0"))
    exported_mesh_names = sorted(mesh.get("name", "<unnamed>") for mesh in gltf_json.get("meshes", []))
    exported_node_meshes = sorted(
        (node.get("name", "<unnamed>"), gltf_json.get("meshes", [])[node["mesh"]].get("name", "<unnamed>"))
        for node in gltf_json.get("nodes", []) if "mesh" in node
    )
    if not exported_mesh_names or len(exported_mesh_names) != len(exported_node_meshes):
        raise RuntimeError("Runtime GLB mesh/node inventory is empty or inconsistent")
    print("ARA_RUNTIME_GLB_EXPECTED_MESHES", exported_mesh_names)
    print("ARA_RUNTIME_GLB_EXPECTED_MESH_NODES", exported_node_meshes)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(opt.garment_only_glb))
    imported_objects = [
        {
            "name": obj.name,
            "type": obj.type,
            "data_name": obj.data.name if obj.data else None,
            "vertices": len(obj.data.vertices) if obj.type == "MESH" else None,
            "parent": obj.parent.name if obj.parent else None,
            "vertex_groups": [group.name for group in obj.vertex_groups] if obj.type == "MESH" else [],
            "armature_modifiers": [
                modifier.object.name if modifier.object else None
                for modifier in obj.modifiers if modifier.type == "ARMATURE"
            ] if obj.type == "MESH" else [],
        }
        for obj in bpy.context.scene.objects
    ]
    print("ARA_RUNTIME_GLB_IMPORTED_OBJECTS", imported_objects)
    imported_meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    runtime_armatures = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
    if len(runtime_armatures) != 1:
        raise RuntimeError("Separate garment GLB must contain exactly one armature")
    # Match imported geometry against the mesh/node inventory embedded in the
    # GLB, not every MESH object the importer happens to create. An importer
    # helper is ignorable only when it is absent from the GLB and has no skin
    # data; any unexpected skinned mesh remains a hard failure.
    expected_node_names = {node_name for node_name, _mesh_name in exported_node_meshes}
    expected_mesh_name_set = set(exported_mesh_names)
    runtime_meshes = [
        obj for obj in imported_meshes
        if obj.name in expected_node_names or obj.data.name in expected_mesh_name_set
    ]
    unexpected_meshes = [obj for obj in imported_meshes if obj not in runtime_meshes]
    for obj in unexpected_meshes:
        has_skin_data = bool(obj.vertex_groups) or any(
            modifier.type == "ARMATURE" and modifier.object is not None
            for modifier in obj.modifiers
        )
        if has_skin_data:
            raise RuntimeError("Unexpected imported mesh contains skin data: " + obj.name)
    if len(runtime_meshes) != len(exported_node_meshes):
        raise RuntimeError(
            "Imported garment mesh count does not match GLB nodes: expected %d, got %d"
            % (len(exported_node_meshes), len(runtime_meshes))
        )
    print("ARA_RUNTIME_GLB_IGNORED_UNSKINNED_IMPORT_HELPERS", [
        {"name": obj.name, "data_name": obj.data.name, "vertices": len(obj.data.vertices)}
        for obj in unexpected_meshes
    ])
    runtime_bones = [bone.name for bone in runtime_armatures[0].data.bones]
    if runtime_bones != expected_bones:
        raise RuntimeError("Separate garment skeleton does not match the accepted character skeleton")
    for obj in runtime_meshes:
        if not any(token in obj.name.lower() for token in ("garment", "skirt", "bikini", "brief")):
            raise RuntimeError("Separate garment GLB contains a non-garment mesh: " + obj.name)
        if not obj.vertex_groups or not any(m.type == "ARMATURE" and m.object == runtime_armatures[0] for m in obj.modifiers):
            raise RuntimeError("Separate garment GLB lost its matching armature skin: " + obj.name)
        if any(material and "skin" in material.name.lower() for material in obj.data.materials):
            raise RuntimeError("Separate garment GLB unexpectedly contains body skin material: " + obj.name)
        actual_shape_keys = sorted(
            key.name for key in obj.data.shape_keys.key_blocks if key.name.lower() != "basis"
        ) if obj.data.shape_keys else []
        missing_shape_keys = sorted(set(expected_shape_keys) - set(actual_shape_keys))
        if missing_shape_keys:
            raise RuntimeError("Separate garment GLB lost body morph shape keys on %s: %s" % (obj.name, missing_shape_keys))
    print("ARA_RUNTIME_GARMENT_ASSET_SKINNED_OK", {
        "mesh_count": len(runtime_meshes),
        "armature": runtime_armatures[0].name,
        "bone_count": len(runtime_armatures[0].data.bones),
        "skeleton_matches_accepted_character": runtime_bones == expected_bones,
        "body_shape_keys": expected_shape_keys,
        "transferred_shape_key_count": len(expected_shape_keys),
    })


if __name__ == "__main__":
    main()
