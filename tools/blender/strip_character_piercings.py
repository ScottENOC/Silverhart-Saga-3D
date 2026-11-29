"""Remove only Wren's baked piercing meshes so runtime uses shared fitting code."""
import argparse
import os
import sys

import bpy
from mathutils import Vector


def arguments():
    raw = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True)
    parser.add_argument("--output", required=True)
    return parser.parse_args(raw)


def find_skin():
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    skin = max(
        (obj for obj in meshes if any(slot.material and "skin" in slot.material.name.lower() for slot in obj.material_slots)),
        key=lambda obj: len(obj.data.polygons),
        default=None,
    )
    if skin is None:
        raise RuntimeError("Could not identify Wren's skin mesh")
    return skin


def signature():
    skin = find_skin()
    armature = next((obj for obj in bpy.context.scene.objects if obj.type == "ARMATURE"), None)
    if armature is None:
        raise RuntimeError("Wren GLB has no armature")
    bounds = [skin.matrix_world @ Vector(corner) for corner in skin.bound_box]
    minimum = [min(point[i] for point in bounds) for i in range(3)]
    maximum = [max(point[i] for point in bounds) for i in range(3)]
    shape_keys = skin.data.shape_keys
    blend_shapes = len(shape_keys.key_blocks) - 1 if shape_keys else 0
    unique_vertices = set()
    skin_weights = set()
    group_names = {group.index: group.name for group in skin.vertex_groups}
    for vertex in skin.data.vertices:
        position = tuple(round(float(value), 5) for value in vertex.co)
        unique_vertices.add(position)
        for assignment in vertex.groups:
            group_name = group_names.get(assignment.group, "")
            if group_name:
                skin_weights.add((position, group_name, round(float(assignment.weight), 4)))
    return {
        "vertices": len(skin.data.vertices),
        "unique_vertices": sorted(unique_vertices),
        "skin_weights": sorted(skin_weights),
        "polygons": len(skin.data.polygons),
        "bones": sorted(bone.name for bone in armature.data.bones),
        "blend_shapes": blend_shapes,
        "bounds": minimum + maximum,
    }


def main():
    args = arguments()
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(args.input))
    before = signature()

    piercing_objects = [
        obj for obj in bpy.context.scene.objects
        if obj.name.startswith("Piercing_") or obj.get("character_detail_type") == "piercing"
    ]
    if len(piercing_objects) < 3:
        raise RuntimeError(
            "Expected Wren's baked left nipple barbell (shaft + two beads); "
            f"found only {len(piercing_objects)} piercing objects"
        )
    for obj in piercing_objects:
        bpy.data.objects.remove(obj, do_unlink=True)

    remaining = [
        obj.name for obj in bpy.context.scene.objects
        if obj.name.startswith("Piercing_") or obj.get("character_detail_type") == "piercing"
    ]
    if remaining:
        raise RuntimeError(f"Piercing objects remain after removal: {remaining}")

    bpy.ops.object.select_all(action="DESELECT")
    for obj in bpy.context.scene.objects:
        if obj.type in {"MESH", "ARMATURE", "EMPTY"}:
            obj.select_set(True)
    armature = next((obj for obj in bpy.context.scene.objects if obj.type == "ARMATURE"), None)
    if armature:
        bpy.context.view_layer.objects.active = armature
    os.makedirs(os.path.dirname(os.path.abspath(args.output)), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=os.path.abspath(args.output),
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_animations=True,
    )

    # Re-import the output and prove the accepted skin, rig and facial shapes
    # survived unchanged; only the separate piercing objects were removed.
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(args.output))
    after = signature()
    for key in ("unique_vertices", "skin_weights", "polygons", "bones", "blend_shapes"):
        if before[key] != after[key]:
            raise RuntimeError(f"Wren body changed while stripping piercings: {key} differs after export/import")
    if any(abs(a - b) > 0.0001 for a, b in zip(before["bounds"], after["bounds"])):
        raise RuntimeError("Wren body bounds changed while stripping piercings")
    print(
        "WREN_RUNTIME_PIERCING_STRIP_PASS "
        f"removed={len(piercing_objects)} vertices={before['vertices']}->{after['vertices']} "
        f"unique={len(after['unique_vertices'])} polygons={after['polygons']} bones={len(after['bones'])} "
        f"blend_shapes={after['blend_shapes']}"
    )


if __name__ == "__main__":
    main()
