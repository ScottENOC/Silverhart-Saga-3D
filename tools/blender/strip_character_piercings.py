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
    group_names = {group.index: group.name for group in skin.vertex_groups}
    weight_totals = {name: 0.0 for name in group_names.values()}
    weight_counts = {name: 0 for name in group_names.values()}
    coordinates = []
    for vertex in skin.data.vertices:
        world_position = skin.matrix_world @ vertex.co
        coordinates.append(world_position)
        for assignment in vertex.groups:
            group_name = group_names.get(assignment.group, "")
            if group_name:
                weight_totals[group_name] += float(assignment.weight)
                weight_counts[group_name] += 1
    vertex_count = max(1, len(coordinates))
    centroid = [sum(position[i] for position in coordinates) / vertex_count for i in range(3)]
    mean_square_distance = sum(position.length_squared for position in coordinates) / vertex_count
    return {
        "vertices": len(skin.data.vertices),
        "weight_totals": weight_totals,
        "weight_counts": weight_counts,
        "polygons": len(skin.data.polygons),
        "bones": sorted(bone.name for bone in armature.data.bones),
        "blend_shape_names": list(shape_keys.key_blocks.keys())[1:] if shape_keys else [],
        "blend_shapes": blend_shapes,
        "centroid": centroid,
        "mean_square_distance": mean_square_distance,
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
    vertex_delta = abs(before["vertices"] - after["vertices"]) / max(1, before["vertices"])
    polygon_delta = abs(before["polygons"] - after["polygons"]) / max(1, before["polygons"])
    if vertex_delta > 0.001 or polygon_delta > 0.001:
        raise RuntimeError("Wren body topology changed beyond GLB vertex-splitting tolerance")
    if before["bones"] != after["bones"] or before["blend_shape_names"] != after["blend_shape_names"]:
        raise RuntimeError("Wren body rig or facial morph targets changed while stripping piercings")
    if set(before["weight_totals"]) != set(after["weight_totals"]):
        raise RuntimeError("Wren skin vertex-group names changed while stripping piercings")
    for group_name, total in before["weight_totals"].items():
        after_total = after["weight_totals"][group_name]
        if abs(total - after_total) > max(0.05, abs(total) * 0.005):
            raise RuntimeError(f"Wren skin weights changed for vertex group {group_name}")
        count = before["weight_counts"][group_name]
        after_count = after["weight_counts"][group_name]
        if abs(count - after_count) > max(4, count * 0.01):
            raise RuntimeError(f"Wren skin weight distribution changed for vertex group {group_name}")
    if any(abs(a - b) > 0.0001 for a, b in zip(before["bounds"], after["bounds"])):
        raise RuntimeError("Wren body bounds changed while stripping piercings")
    if any(abs(a - b) > 0.00001 for a, b in zip(before["centroid"], after["centroid"])):
        raise RuntimeError("Wren body vertex centroid changed while stripping piercings")
    if abs(before["mean_square_distance"] - after["mean_square_distance"]) > 0.00001:
        raise RuntimeError("Wren body vertex distribution changed while stripping piercings")
    print(
        "WREN_RUNTIME_PIERCING_STRIP_PASS "
        f"removed={len(piercing_objects)} vertices={before['vertices']}->{after['vertices']} "
        f"polygons={after['polygons']} bones={len(after['bones'])} "
        f"blend_shapes={after['blend_shapes']}"
    )


if __name__ == "__main__":
    main()
