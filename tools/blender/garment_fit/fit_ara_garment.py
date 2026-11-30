#!/usr/bin/env python3
"""Fit a skinned Ara garment to an Ara body and transfer body morphs.

This is an offline prototype, not a claim of production fit. It:
- validates the body's and garment's armature/rest-pose compatibility;
- binds garment vertices to the closest skin-surface triangle;
- corrects neutral-body penetration to a small positive clearance;
- transfers skin weights from the same bound triangle;
- transfers supported Ara body shape-key deltas to matching garment keys;
- exports a separate GLB plus a hash-addressed fit report.

Run with Blender:
  blender --background --python-exit-code 1 --python tools/blender/garment_fit/fit_ara_garment.py -- \
    --body art/characters/ara_runtime/ara_player_female_body.glb \
    --garment art/characters/ara_runtime/garments/female_bikini_bottom.glb \
    --output build/garment-fit/female_bikini_bottom_fitted.glb \
    --manifest build/garment-fit/female_bikini_bottom_fit.json
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import sys
from pathlib import Path

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fit_math import (  # noqa: E402
    barycentric_coordinates,
    blend_vertex_weights,
    body_parameter_for_shape_key,
    correct_surface_clearance,
    skeleton_signature,
)

TOOL_VERSION = "ara-garment-fit-prototype-0.1.0"
DEFAULT_CLEARANCE_MM = 2.5
DEFAULT_MAX_BIND_DISTANCE_MM = 120.0
DEFAULT_MAX_CORRECTION_MM = 30.0


def parse_args():
    raw = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--body", required=True, type=Path)
    parser.add_argument("--garment", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--manifest", required=True, type=Path)
    parser.add_argument("--body-mesh", action="append", default=[],
                        help="Exact body mesh object name; repeat for multiple meshes. Default: skin-material skinned meshes.")
    parser.add_argument("--garment-mesh", action="append", default=[],
                        help="Exact garment mesh object name; repeat for multiple meshes. Default: all skinned meshes in garment GLB.")
    parser.add_argument("--body-skin-material", action="append", default=[],
                        help="Exact body surface material name; repeat for multiple skin materials. Defaults to Skin and Skin_Anatomy.")
    parser.add_argument("--allowed-bone", action="append", default=[],
                        help="Restrict candidate body triangles to vertices influenced by these exact bones. Repeat per bone.")
    parser.add_argument("--minimum-region-weight", type=float, default=0.20,
                        help="Minimum average allowed-bone influence for a candidate body triangle.")
    parser.add_argument("--clearance-mm", type=float, default=DEFAULT_CLEARANCE_MM)
    parser.add_argument("--max-bind-distance-mm", type=float, default=DEFAULT_MAX_BIND_DISTANCE_MM)
    parser.add_argument("--max-correction-mm", type=float, default=DEFAULT_MAX_CORRECTION_MM)
    parser.add_argument("--minimum-morph-count", type=int, default=1)
    return parser.parse_args(raw)


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def import_glb(path: Path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path.resolve()))
    return [obj for obj in bpy.data.objects if obj not in before]


def armature_for(objects, label: str):
    armatures = [obj for obj in objects if obj.type == "ARMATURE"]
    if len(armatures) != 1:
        raise RuntimeError(f"{label} GLB must contain exactly one armature; found {len(armatures)}")
    return armatures[0]


def bone_records(armature):
    records = []
    for bone in armature.data.bones:
        matrix = [value for row in bone.matrix_local for value in row]
        records.append((bone.name, bone.parent.name if bone.parent else "", matrix))
    return records


def validate_skeletons(body_armature, garment_armature):
    """Validate semantic rig compatibility and make the body rig authoritative.

    The source garment's rest matrices are diagnostic only: separate GLB exports
    can contain different rest transforms even when they share the same Ara
    hierarchy. We transfer weights by exact bone name and bind the output mesh
    to the actual wearer's body armature, rather than pretending those rest poses
    are identical.
    """
    body = {bone.name: bone for bone in body_armature.data.bones}
    garment = {bone.name: bone for bone in garment_armature.data.bones}
    if set(body) != set(garment):
        missing = sorted(set(body) - set(garment))
        extra = sorted(set(garment) - set(body))
        raise RuntimeError(f"Ara skeleton bone sets differ; missing={missing[:8]}, extra={extra[:8]}")
    differences = []
    for name, body_bone in body.items():
        garment_bone = garment[name]
        body_parent = body_bone.parent.name if body_bone.parent else ""
        garment_parent = garment_bone.parent.name if garment_bone.parent else ""
        if body_parent != garment_parent:
            raise RuntimeError(f"Skeleton parent mismatch at {name}: {body_parent} != {garment_parent}")
        max_matrix_delta = max(
            abs(float(body_bone.matrix_local[row][column]) -
                float(garment_bone.matrix_local[row][column]))
            for row in range(4) for column in range(4)
        )
        translation_delta = (
            body_bone.matrix_local.translation -
            garment_bone.matrix_local.translation
        ).length * 1000.0
        if max_matrix_delta > 1e-4:
            differences.append({
                "bone": name,
                "max_abs_rest_matrix_delta": max_matrix_delta,
                "rest_translation_delta_mm": translation_delta,
            })
    return {
        "body_skeleton_signature": skeleton_signature(bone_records(body_armature)),
        "source_garment_skeleton_signature": skeleton_signature(bone_records(garment_armature)),
        "rest_pose_differences": differences,
        "binding_policy": "exact_bone_names_and_parent_hierarchy; output_uses_body_armature_rest_pose",
    }

def is_skinned_mesh(obj):
    return obj.type == "MESH" and any(mod.type == "ARMATURE" and mod.object for mod in obj.modifiers)


def select_body_meshes(objects, requested):
    candidates = [obj for obj in objects if is_skinned_mesh(obj)]
    if requested:
        selected = [obj for obj in candidates if obj.name in requested]
        missing = sorted(set(requested) - {obj.name for obj in selected})
        if missing:
            raise RuntimeError(f"Requested body mesh objects not found or not skinned: {missing}")
    else:
        selected = [
            obj for obj in candidates
            if any(slot.material and "skin" in slot.material.name.lower()
                   for slot in obj.material_slots)
        ]
    if not selected:
        raise RuntimeError("No skinned Ara body mesh with a skin material was found; use --body-mesh to select explicitly")
    return sorted(selected, key=lambda obj: obj.name)


def select_garment_meshes(objects, requested):
    candidates = [obj for obj in objects if is_skinned_mesh(obj)]
    if requested:
        selected = [obj for obj in candidates if obj.name in requested]
        missing = sorted(set(requested) - {obj.name for obj in selected})
        if missing:
            raise RuntimeError(f"Requested garment mesh objects not found or not skinned: {missing}")
    else:
        selected = candidates
    if not selected:
        raise RuntimeError("Garment GLB contains no skinned mesh objects")
    return sorted(selected, key=lambda obj: obj.name)


def build_body_surface(body_meshes, skin_material_names, allowed_bones, minimum_region_weight):
    world_points = []
    triangles = []
    records = []
    material_face_counts = {}
    allowed_materials = set(skin_material_names)
    region_triangle_count = 0
    region_weight_cache = {
        obj.name: body_vertex_weight_maps(obj, allowed_bones)
        for obj in body_meshes
    }
    for obj in body_meshes:
        mesh = obj.data
        mesh.calc_loop_triangles()
        offset = len(world_points)
        world_points.extend(obj.matrix_world @ vertex.co for vertex in mesh.vertices)
        for triangle in mesh.loop_triangles:
            polygon = mesh.polygons[triangle.polygon_index]
            material = (
                obj.material_slots[polygon.material_index].material
                if polygon.material_index < len(obj.material_slots) else None
            )
            material_name = material.name if material else ""
            if material_name not in allowed_materials:
                continue
            indices = tuple(int(index) for index in triangle.vertices)
            if allowed_bones:
                vertex_region_weights = [
                    sum(region_weight_cache[obj.name][index].values())
                    for index in indices
                ]
                average_region_weight = sum(vertex_region_weights) / 3.0
                if average_region_weight < minimum_region_weight or min(vertex_region_weights) < minimum_region_weight * 0.25:
                    continue
            triangles.append([offset + index for index in indices])
            records.append((obj, indices))
            region_triangle_count += 1
            material_face_counts[material_name] = material_face_counts.get(material_name, 0) + 1
    if not triangles:
        found = sorted({
            slot.material.name for obj in body_meshes for slot in obj.material_slots
            if slot.material is not None
        })
        raise RuntimeError(
            f"No body triangles use exact skin materials {sorted(allowed_materials)}; "
            f"found materials={found}"
        )
    tree = BVHTree.FromPolygons(world_points, triangles, all_triangles=True)
    if tree is None:
        raise RuntimeError("Could not build a BVH over the selected Ara skin-material surfaces")
    return tree, records, material_face_counts, region_triangle_count


def body_vertex_weight_maps(body_obj, supported_bones):
    group_names = {group.index: group.name for group in body_obj.vertex_groups}
    maps = []
    for vertex in body_obj.data.vertices:
        weights = {}
        for assignment in vertex.groups:
            name = group_names.get(assignment.group, "")
            if name in supported_bones and assignment.weight > 0.0:
                weights[name] = assignment.weight
        maps.append(weights)
    return maps


def body_morph_keys(body_meshes):
    result = {}
    for obj in body_meshes:
        if obj.data.shape_keys is None:
            continue
        for key in obj.data.shape_keys.key_blocks:
            if key.name == "Basis" or body_parameter_for_shape_key(key.name) is None:
                continue
            result.setdefault(key.name, {})[obj.name] = key
    # Some shipped Ara female body GLBs expose facial keys only and have no
    # supported body-shape morphs. An empty result is valid for an exact-body
    # fit; the manifest must make the absence explicit and the garment must not
    # claim compatibility with untested body-shape variants.
    return result


def clear_vertex_groups(obj):
    for group in list(obj.vertex_groups):
        obj.vertex_groups.remove(group)


def set_transferred_weights(garment_obj, vertex_weights, bone_names):
    clear_vertex_groups(garment_obj)
    groups = {name: garment_obj.vertex_groups.new(name=name) for name in bone_names}
    used = set()
    for vertex_index, weights in enumerate(vertex_weights):
        for bone_name, weight in weights.items():
            if weight > 0.0:
                groups[bone_name].add([vertex_index], float(weight), "REPLACE")
                used.add(bone_name)
    for name in bone_names:
        if name not in used:
            garment_obj.vertex_groups.remove(groups[name])
    if not used:
        raise RuntimeError(f"No skin weights could be transferred to {garment_obj.name}")


def remove_existing_morphs(obj):
    if obj.data.shape_keys is None:
        return
    names = [key.name for key in obj.data.shape_keys.key_blocks if key.name != "Basis"]
    if names:
        raise RuntimeError(
            f"Garment mesh {obj.name} already has shape keys {names}; "
            "merge them deliberately before running this prototype."
        )


def transfer_mesh(garment_obj, body_meshes, tree, triangle_records,
                  morph_keys, supported_bones, clearance, max_bind, max_correction):
    remove_existing_morphs(garment_obj)
    garment_world_to_local = garment_obj.matrix_world.inverted()
    garment_world_to_local_3x3 = garment_obj.matrix_world.to_3x3().inverted()
    bindings = []
    pre_clearances = []
    corrections = []
    bind_distances = []
    post_clearances = []
    weight_rows = []
    body_weight_cache = {obj.name: body_vertex_weight_maps(obj, supported_bones)
                         for obj in body_meshes}
    body_morph_cache = {}
    for morph_name, per_mesh in morph_keys.items():
        body_morph_cache[morph_name] = per_mesh

    # Bind, correct neutral fit, and cache the source triangle for both morphs and weights.
    for vertex in garment_obj.data.vertices:
        original_world = garment_obj.matrix_world @ vertex.co
        hit = tree.find_nearest(original_world)
        if hit is None or hit[0] is None or hit[2] is None or hit[2] < 0:
            raise RuntimeError(f"Could not bind {garment_obj.name} vertex {vertex.index}")
        closest, _face_normal, triangle_index, distance = hit
        if distance > max_bind:
            raise RuntimeError(
                f"{garment_obj.name} vertex {vertex.index} is {distance * 1000:.1f}mm "
                f"from the body (limit {max_bind * 1000:.1f}mm)"
            )
        body_obj, tri_indices = triangle_records[int(triangle_index)]
        bary = barycentric_coordinates(
            closest,
            *(body_obj.matrix_world @ body_obj.data.vertices[index].co for index in tri_indices)
        )
        normal_matrix = body_obj.matrix_world.to_3x3().inverted().transposed()
        body_normals = [
            (normal_matrix @ body_obj.data.vertices[index].normal).normalized()
            for index in tri_indices
        ]
        normal = sum((body_normals[i] * bary[i] for i in range(3)), Vector((0, 0, 0)))
        if normal.length < 1e-8:
            raise RuntimeError(f"Degenerate interpolated body normal at {body_obj.name}:{vertex.index}")
        normal.normalize()
        fitted_world, signed, correction = correct_surface_clearance(
            tuple(original_world), tuple(closest), tuple(normal), clearance
        )
        if correction > max_correction:
            point_mm = tuple(round(float(value) * 1000.0, 2) for value in original_world)
            closest_mm = tuple(round(float(value) * 1000.0, 2) for value in closest)
            normal_value = tuple(round(float(value), 5) for value in normal)
            raise RuntimeError(
                f"{garment_obj.name} vertex {vertex.index} needs {correction * 1000:.1f}mm "
                f"neutral correction (limit {max_correction * 1000:.1f}mm); source garment is not a safe fit. "
                f"body_surface={body_obj.name}, triangle={tri_indices}, "
                f"bind_distance_mm={distance * 1000.0:.1f}, signed_clearance_mm={signed * 1000.0:.1f}, "
                f"barycentric={tuple(round(float(value), 5) for value in bary)}, "
                f"garment_world_mm={point_mm}, closest_body_point_mm={closest_mm}, "
                f"outward_normal={normal_value}"
            )
        fitted_world_vector = Vector(fitted_world)
        vertex.co = garment_world_to_local @ fitted_world_vector
        post_signed = max(signed, clearance)
        pre_clearances.append(signed)
        post_clearances.append(post_signed)
        bind_distances.append(float(distance))
        corrections.append(correction)
        bindings.append((body_obj, tri_indices, bary))

        vertex_weights = [
            body_weight_cache[body_obj.name][index] for index in tri_indices
        ]
        weight_rows.append(blend_vertex_weights(vertex_weights, bary, supported_bones))

    # Rebuild weights from the same surface bindings used by the morph transfer.
    set_transferred_weights(garment_obj, weight_rows, sorted(supported_bones))

    # Add matching body shape keys; each key carries the body's barycentric displacement.
    if garment_obj.data.shape_keys is None:
        garment_obj.shape_key_add(name="Basis", from_mix=False)
    generated = []
    for morph_name in sorted(morph_keys):
        key = garment_obj.shape_key_add(name=morph_name, from_mix=False)
        for vertex_index, (body_obj, tri_indices, bary) in enumerate(bindings):
            source_key = morph_keys[morph_name].get(body_obj.name)
            if source_key is None:
                continue
            source_deltas = []
            for source_index in tri_indices:
                delta_local = source_key.data[source_index].co - body_obj.data.vertices[source_index].co
                source_deltas.append(body_obj.matrix_world.to_3x3() @ delta_local)
            delta_world = sum((source_deltas[i] * bary[i] for i in range(3)), Vector((0, 0, 0)))
            delta_garment_local = garment_world_to_local_3x3 @ delta_world
            key.data[vertex_index].co = garment_obj.data.vertices[vertex_index].co + delta_garment_local
        source_examples = [per_mesh for per_mesh in morph_keys[morph_name].values()]
        if source_examples:
            key.slider_min = min(source.slider_min for source in source_examples)
            key.slider_max = max(source.slider_max for source in source_examples)
        generated.append(morph_name)

    # Report the weights' normalisation range as an invariant, not a visual-fit claim.
    weight_sums = [sum(row.values()) for row in weight_rows]
    return {
        "mesh": garment_obj.name,
        "vertices": len(garment_obj.data.vertices),
        "surface_bind_distance_mm": {
            "min": min(bind_distances) * 1000.0,
            "mean": sum(bind_distances) / len(bind_distances) * 1000.0,
            "max": max(bind_distances) * 1000.0,
        },
        "neutral_signed_clearance_mm": {
            "before_min": min(pre_clearances) * 1000.0,
            "before_mean": sum(pre_clearances) / len(pre_clearances) * 1000.0,
            "after_min": min(post_clearances) * 1000.0,
            "after_mean": sum(post_clearances) / len(post_clearances) * 1000.0,
        },
        "neutral_correction_mm": {
            "max": max(corrections) * 1000.0,
            "corrected_vertices": sum(1 for value in corrections if value > 1e-8),
        },
        "skin_weight_sum": {
            "min": min(weight_sums),
            "max": max(weight_sums),
        },
        "morph_keys": generated,
    }


def main():
    args = parse_args()
    for path in (args.body, args.garment):
        if not path.is_file():
            raise FileNotFoundError(path)
    if args.clearance_mm <= 0 or args.max_bind_distance_mm <= 0 or args.max_correction_mm < 0:
        raise ValueError("Clearance and bind distance must be positive; max correction cannot be negative")

    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    body_objects = import_glb(args.body)
    garment_objects = import_glb(args.garment)
    body_armature = armature_for(body_objects, "Body")
    garment_armature = armature_for(garment_objects, "Garment")
    skeleton_validation = validate_skeletons(body_armature, garment_armature)
    body_meshes = select_body_meshes(body_objects, args.body_mesh)
    garment_meshes = select_garment_meshes(garment_objects, args.garment_mesh)
    morph_keys = body_morph_keys(body_meshes)
    if len(morph_keys) < args.minimum_morph_count:
        raise RuntimeError(
            f"Body exposes {len(morph_keys)} supported body morphs; "
            f"minimum required is {args.minimum_morph_count}"
        )
    supported_bones = {bone.name for bone in body_armature.data.bones}
    skin_material_names = args.body_skin_material or ["Skin", "Skin_Anatomy"]
    supported_bones = {bone.name for bone in body_armature.data.bones}
    allowed_bones = set(args.allowed_bone)
    missing_region_bones = sorted(allowed_bones - supported_bones)
    if missing_region_bones:
        raise RuntimeError(f"Requested surface-region bones are absent from the target rig: {missing_region_bones}")
    if not 0.0 <= args.minimum_region_weight <= 1.0:
        raise ValueError("--minimum-region-weight must be between 0 and 1")
    tree, triangle_records, body_surface_material_counts, region_triangle_count = build_body_surface(
        body_meshes, skin_material_names, allowed_bones, args.minimum_region_weight
    )

    body_asset_hash = sha256_file(args.body)
    garment_asset_hash = sha256_file(args.garment)
    reports = []
    for garment_obj in garment_meshes:
        modifiers = [mod for mod in garment_obj.modifiers if mod.type == "ARMATURE"]
        if not modifiers:
            raise RuntimeError(f"Garment mesh {garment_obj.name} has no armature modifier")
        modifiers[0].object = body_armature
        report = transfer_mesh(
            garment_obj, body_meshes, tree, triangle_records, morph_keys,
            supported_bones, args.clearance_mm / 1000.0,
            args.max_bind_distance_mm / 1000.0,
            args.max_correction_mm / 1000.0,
        )
        reports.append(report)

    # Keep the wearer's body armature as the authoritative output skeleton.
    # The source garment armature is discarded after exact name/hierarchy
    # compatibility has been established and all meshes target the body rig.
    for obj in body_objects:
        if obj != body_armature and obj.name in bpy.data.objects:
            bpy.data.objects.remove(obj, do_unlink=True)
    if garment_armature.name in bpy.data.objects:
        bpy.data.objects.remove(garment_armature, do_unlink=True)
    bpy.ops.object.select_all(action="DESELECT")
    body_armature.select_set(True)
    for obj in garment_meshes:
        if obj.name in bpy.data.objects:
            obj.select_set(True)
    bpy.context.view_layer.objects.active = body_armature
    args.output.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(args.output.resolve()),
        export_format="GLB",
        export_skins=True,
        export_morph=True,
        export_animations=False,
        export_apply=False,
        use_selection=True,
    )
    if not args.output.is_file() or args.output.stat().st_size < 1024:
        raise RuntimeError("Blender did not produce a valid fitted garment GLB")

    manifest = {
        "status": "PROTOTYPE_GENERATED_REQUIRES_VISUAL_AND_POSE_REVIEW",
        "tool_version": TOOL_VERSION,
        "body": {"path": str(args.body), "sha256": body_asset_hash},
        "garment_source": {"path": str(args.garment), "sha256": garment_asset_hash},
        "garment_output": {"path": str(args.output), "bytes": args.output.stat().st_size,
                           "sha256": sha256_file(args.output)},
        "skeleton_validation": skeleton_validation,
        "body_morph_support": (
            "transferred_supported_morphs" if morph_keys else "none_exact_body_only"
        ),
        "body_surface_material_face_counts": body_surface_material_counts,
        "body_surface_triangle_count": len(triangle_records),
        "body_surface_region": {
            "allowed_bones": sorted(allowed_bones),
            "minimum_average_weight": args.minimum_region_weight,
            "candidate_triangle_count": region_triangle_count,
            "method": "broad_skinning_influence_filter_not_fine_authored_anatomical_mask",
        },
        "body_morph_keys": sorted(morph_keys),
        "body_morph_parameters": sorted({
            body_parameter_for_shape_key(name) for name in morph_keys
        }),
        "clearance_mm": args.clearance_mm,
        "max_bind_distance_mm": args.max_bind_distance_mm,
        "max_correction_mm": args.max_correction_mm,
        "meshes": reports,
        "limitations": [
            "Neutral-body surface clearance is corrected only within the configured maximum displacement.",
            "Morph deltas and skin weights are transferred from the nearest body triangle.",
            "This prototype does not simulate cloth dynamics or validate animated poses.",
            "The generated GLB is not production-approved until front, side, rear and three-quarter review plus pose tests pass.",
            "The current Ara height fallback is model-root scaling; runtime must attach the garment beneath the same scaled character root.",
            *([] if morph_keys else ["This female Ara body exposes no supported body-shape morphs; this output is exact-body-only and does not cover other body proportions."]),
        ],
    }
    args.manifest.parent.mkdir(parents=True, exist_ok=True)
    args.manifest.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print("ARA_GARMENT_FIT_REPORT " + json.dumps(manifest, sort_keys=True))
    print(f"ARA_GARMENT_FIT_OUTPUT {args.output} ({args.output.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()
