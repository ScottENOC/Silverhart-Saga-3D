#!/usr/bin/env python3
"""Align a regenerated Ara GLB to an accepted body's armature origin.

Only a uniform translation supported by corresponding armature landmarks is
applied. Any rotation, scale, or local rig/body change remains visible as a
residual and fails rather than being hidden by a loose tolerance.
"""
import argparse
import json
import statistics
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector


def parse_args():
    raw = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference", required=True)
    parser.add_argument("--input", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--report", required=True)
    parser.add_argument("--max-residual-cm", type=float, default=0.25)
    return parser.parse_args(raw)


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)


def import_armature(path):
    bpy.ops.import_scene.gltf(filepath=str(Path(path).resolve()))
    armatures = [obj for obj in bpy.context.scene.objects if obj.type == "ARMATURE"]
    if len(armatures) != 1:
        raise RuntimeError(f"{path}: expected exactly one armature, found {len(armatures)}")
    armature = armatures[0]
    points = {}
    for bone in armature.data.bones:
        points[f"{bone.name}:head"] = armature.matrix_world @ bone.head_local
        points[f"{bone.name}:tail"] = armature.matrix_world @ bone.tail_local
    return armature, points, list(bpy.context.scene.objects)


def main():
    opt = parse_args()
    clear_scene()
    _reference_armature, reference_points, reference_objects = import_armature(opt.reference)
    for obj in list(bpy.context.scene.objects):
        bpy.data.objects.remove(obj, do_unlink=True)

    _body_armature, body_points, body_objects = import_armature(opt.input)
    shared = sorted(set(reference_points) & set(body_points))
    if len(shared) < 16:
        raise RuntimeError(f"Too few matching armature head/tail landmarks: {len(shared)}")

    vectors = [
        reference_points[name] - body_points[name]
        for name in shared
    ]
    offset = Vector((
        statistics.median(v.x for v in vectors),
        statistics.median(v.y for v in vectors),
        statistics.median(v.z for v in vectors),
    ))
    residuals = [(vector - offset).length * 100.0 for vector in vectors]
    max_residual_cm = max(residuals, default=0.0)
    p95_residual_cm = sorted(residuals)[min(len(residuals) - 1, int((len(residuals) - 1) * 0.95))]
    if max_residual_cm > opt.max_residual_cm:
        raise RuntimeError(
            f"Regenerated body is not a pure origin translation: max residual "
            f"{max_residual_cm:.4f} cm exceeds {opt.max_residual_cm:.4f} cm"
        )

    translation = Matrix.Translation(offset)
    for obj in body_objects:
        obj.matrix_world = translation @ obj.matrix_world

    output = Path(opt.output).resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in body_objects:
        if obj.name in bpy.context.scene.objects:
            obj.select_set(True)
    bpy.context.view_layer.objects.active = next(
        (obj for obj in body_objects if obj.type == "ARMATURE"), None
    )
    bpy.ops.export_scene.gltf(
        filepath=str(output),
        export_format="GLB",
        export_skins=True,
        export_morph=True,
        export_animations=False,
        export_apply=False,
        use_selection=True,
    )
    if not output.is_file() or output.stat().st_size < 100_000:
        raise RuntimeError(f"Aligned GLB export failed or is undersized: {output}")

    report = {
        "method": "median translation from matching armature head/tail landmarks",
        "reference": str(Path(opt.reference)),
        "input": str(Path(opt.input)),
        "output": str(output),
        "matching_landmark_count": len(shared),
        "translation_blender_metres": [round(float(v), 8) for v in offset],
        "translation_centimetres": [round(float(v) * 100.0, 5) for v in offset],
        "max_translation_residual_cm": round(max_residual_cm, 5),
        "p95_translation_residual_cm": round(p95_residual_cm, 5),
        "max_allowed_residual_cm": opt.max_residual_cm,
        "validation": "passed_uniform_translation_only",
    }
    report_path = Path(opt.report).resolve()
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print("ARA_BODY_ORIGIN_ALIGNMENT_OK", json.dumps(report, sort_keys=True))


if __name__ == "__main__":
    main()
