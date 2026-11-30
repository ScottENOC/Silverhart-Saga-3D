#!/usr/bin/env python3
"""Build standalone medieval shield and helmet props with Blender.

Shields are separate blockout assets with a forearm-strapped back: two raised
leather loops are modelled on the reverse. The prop origin is the centre of the
forearm mounting area, not a hand-held grip. Dimensions still require visual
fit review against the pinned male/female Ara exports.
"""
import argparse
import sys
from pathlib import Path
import bpy

STEEL = (0.34, 0.37, 0.40, 1.0)
DARK_STEEL = (0.16, 0.18, 0.20, 1.0)
WOOD = (0.25, 0.13, 0.065, 1.0)
BRASS = (0.55, 0.36, 0.12, 1.0)
LEATHER = (0.12, 0.065, 0.035, 1.0)


def material(name, colour, metallic=0.0, roughness=0.55):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = colour
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = colour
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    return mat


MATS = {
    "steel": material("Steel", STEEL, 0.78, 0.32),
    "dark": material("Darkened steel", DARK_STEEL, 0.72, 0.38),
    "wood": material("Oak", WOOD, 0.0, 0.78),
    "brass": material("Brass", BRASS, 0.82, 0.3),
    "leather": material("Leather", LEATHER, 0.0, 0.8),
}


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)


def finish_object(obj, name, mat):
    obj.name = name
    obj.data.materials.clear()
    obj.data.materials.append(MATS[mat])
    bevel = obj.modifiers.new("Soft forged edges", "BEVEL")
    bevel.width = 0.008
    bevel.segments = 2
    obj.modifiers.new("Weighted corner normals", "WEIGHTED_NORMAL")
    return obj


def shield_mesh(name, outline, thickness=0.035, mat="wood"):
    verts = [(x, y, z) for z in (-thickness / 2, thickness / 2) for x, y in outline]
    n = len(outline)
    faces = [tuple(range(n - 1, -1, -1)), tuple(range(n, 2 * n))]
    faces += [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(MATS[mat])
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bevel = obj.modifiers.new("Bound rim", "BEVEL")
    bevel.width = 0.012
    bevel.segments = 3
    obj.modifiers.new("Weighted normals", "WEIGHTED_NORMAL")
    return obj


def shield_arm_strap(name, y, span=0.22, rise=0.055, band_width=0.028):
    """Raised leather loop on the shield reverse for the forearm to pass through."""
    back_z = -0.025
    profile = [
        (-span / 2, back_z),
        (-span * 0.25, back_z - rise * 0.78),
        (0.0, back_z - rise),
        (span * 0.25, back_z - rise * 0.78),
        (span / 2, back_z),
    ]
    verts = []
    for y_offset in (-band_width / 2, band_width / 2):
        verts.extend((x, y + y_offset, z) for x, z in profile)
    count = len(profile)
    faces = [
        (i, i + 1, count + i + 1, count + i)
        for i in range(count - 1)
    ]
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(MATS["leather"])
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    solidify = obj.modifiers.new("Leather strap thickness", "SOLIDIFY")
    solidify.thickness = 0.006
    bevel = obj.modifiers.new("Soft leather edges", "BEVEL")
    bevel.width = 0.004
    bevel.segments = 2
    obj.modifiers.new("Weighted normals", "WEIGHTED_NORMAL")
    return obj


def uv_sphere(name, loc, scale, mat="steel", segments=24, rings=12):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, location=loc)
    obj = bpy.context.object
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish_object(obj, name, mat)


def cylinder(name, loc, radius, depth, mat="steel", vertices=24, rotation=None):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=vertices, radius=radius, depth=depth,
        mat=mat,  # ignored by Blender operator; material is assigned below
        location=loc, rotation=rotation or (0, 0, 0)
    )
    return finish_object(bpy.context.object, name, mat)


def join_and_export(name, objects, output):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bpy.ops.export_scene.gltf(filepath=str(output), export_format="GLB", use_selection=True)
    bpy.data.objects.remove(obj, do_unlink=True)


def build_shield(kind, out):
    clear_scene()
    if kind == "round":
        import math
        outline = [
            (0.16 * math.cos(i * math.tau / 48), 0.16 * math.sin(i * math.tau / 48))
            for i in range(48)
        ]
    elif kind == "kite":
        outline = [(-0.15, 0.16), (0.15, 0.16), (0.13, -0.03), (0, -0.29), (-0.13, -0.03)]
    else:
        outline = [(-0.15, 0.17), (0.15, 0.17), (0.14, -0.10), (0, -0.27), (-0.14, -0.10)]
    shield = shield_mesh(kind + "_shield", outline)
    boss = uv_sphere("Shield boss", (0, 0, 0.025), (0.055, 0.055, 0.025), "steel")
    rim = cylinder("Boss ring", (0, 0, 0.005), 0.073, 0.012, "brass", 32)
    upper_strap = shield_arm_strap("Forearm strap upper", 0.065, span=0.22)
    lower_strap = shield_arm_strap("Forearm strap lower", -0.065, span=0.20)
    join_and_export(kind + "_shield", [shield, boss, rim, upper_strap, lower_strap], out)


def build_helmet(kind, out):
    clear_scene()
    parts = []
    if kind == "nasal_helm":
        parts.append(uv_sphere("Nasal helm crown", (0, 0, 0.055), (0.115, 0.13, 0.135)))
        parts.append(cylinder("Nasal guard", (0, -0.125, 0.015), 0.012, 0.13, "steel", 12, (1.5708, 0, 0)))
    elif kind == "kettle_hat":
        parts.append(uv_sphere("Kettle crown", (0, 0, 0.075), (0.11, 0.12, 0.105)))
        parts.append(cylinder("Kettle brim", (0, 0, 0.015), 0.19, 0.018, "steel", 48))
    elif kind == "great_helm":
        parts.append(cylinder("Great helm shell", (0, 0, 0.015), 0.125, 0.23, "steel", 32))
        parts.append(uv_sphere("Great helm top", (0, 0, 0.13), (0.125, 0.125, 0.07)))
        for z in (-0.025, 0.005, 0.035):
            parts.append(cylinder("Breathing slit", (0, -0.127, z), 0.004, 0.018, "dark", 8, (1.5708, 0, 0)))
    else:
        parts.append(uv_sphere("Bascinet bowl", (0, 0, 0.055), (0.12, 0.13, 0.14)))
        parts.append(uv_sphere("Bascinet visor", (0, -0.105, 0.005), (0.105, 0.035, 0.085), "dark"))
        for z in (-0.02, 0.0, 0.02):
            parts.append(cylinder("Visor breathing hole", (0, -0.14, z), 0.0035, 0.01, "steel", 8, (1.5708, 0, 0)))
    join_and_export(kind, parts, out)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", required=True, type=Path)
    raw = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[-2:]
    args = parser.parse_args(raw)
    args.output.mkdir(parents=True, exist_ok=True)
    for kind in ("round", "kite", "heater"):
        build_shield(kind, args.output / f"{kind}_shield.glb")
    for kind in ("nasal_helm", "kettle_hat", "great_helm", "bascinet"):
        build_helmet(kind, args.output / f"{kind}.glb")
    print("Built 3 strapped shields and 4 helmets; fit still requires visual review.")


if __name__ == "__main__":
    main()
