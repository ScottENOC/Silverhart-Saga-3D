#!/usr/bin/env python3
"""Build reusable Ara body shape keys from single-parameter Ara profile exports.

All correspondence is verified by the existing topology/CorrespondenceID
checks in build_ara_body_morphs.py. No nearest-neighbour vertex guessing is used.
"""
import argparse
import json
import os
import sys
from pathlib import Path

import bpy

from build_ara_body_morphs import clear_scene, import_glb, skin_meshes, add_relative_key


def main():
    raw = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--base", required=True)
    parser.add_argument("--variants-manifest", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--report", required=True)
    options = parser.parse_args(raw)

    manifest = json.loads(Path(options.variants_manifest).read_text(encoding="utf-8"))
    variants = manifest.get("variants", [])
    if manifest.get("schema") != 1 or not variants:
        raise RuntimeError("Ara morph manifest is missing supported variants")
    names = [str(item.get("name", "")) for item in variants]
    if any(not name.startswith("ara_") for name in names) or len(set(names)) != len(names):
        raise RuntimeError("Ara morph names must be unique and start with 'ara_'")

    clear_scene()
    base_objects = import_glb(options.base)
    base_skin = skin_meshes(base_objects)
    if not base_skin:
        raise RuntimeError("Neutral Ara base GLB contains no identifiable skin meshes")
    base_signature = [(obj.name, len(obj.data.vertices), len(obj.data.polygons)) for obj in base_skin]
    report = {"schema": 1, "base": options.base, "morphs": [], "skin_meshes": []}

    for entry in variants:
        variant_path = str(entry.get("anatomy_glb_path", ""))
        if not variant_path or not Path(variant_path).is_file():
            raise RuntimeError("Missing anatomy GLB for morph " + str(entry.get("name", "")) + ": " + variant_path)
        variant_objects = import_glb(variant_path)
        variant_skin = skin_meshes(variant_objects)
        signature = [(obj.name, len(obj.data.vertices), len(obj.data.polygons)) for obj in variant_skin]
        if signature != base_signature:
            raise RuntimeError(
                "Ara profile changed skin mesh inventory/topology before morph transfer for "
                + str(entry["name"]) + ": base=" + repr(base_signature) + " variant=" + repr(signature)
            )
        for mesh_index, (base_obj, variant_obj) in enumerate(zip(base_skin, variant_skin)):
            result = add_relative_key(base_obj, variant_obj, str(entry["name"]))
            result.update({
                "variant": entry["name"],
                "parameter_kind": entry.get("kind"),
                "parameter": entry.get("parameter"),
                "parameter_value": entry.get("value"),
                "mesh_index": mesh_index,
                "base_mesh": base_obj.name,
                "variant_mesh": variant_obj.name,
            })
            report["morphs"].append(result)
        for obj in variant_objects:
            bpy.data.objects.remove(obj, do_unlink=True)

    for obj in base_skin:
        report["skin_meshes"].append({
            "name": obj.name,
            "vertices": len(obj.data.vertices),
            "shape_keys": list(obj.data.shape_keys.key_blocks.keys()) if obj.data.shape_keys else [],
        })

    output = Path(options.output)
    output.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in list(bpy.context.scene.objects):
        if obj.type in {"MESH", "ARMATURE", "EMPTY"}:
            obj.select_set(True)
    armature = next((obj for obj in bpy.context.scene.objects if obj.type == "ARMATURE"), None)
    if armature:
        bpy.context.view_layer.objects.active = armature
    bpy.ops.export_scene.gltf(
        filepath=str(output),
        export_format="GLB",
        export_skins=True,
        export_morph=True,
        export_animations=False,
        export_apply=False,
        use_selection=True,
    )
    report["output"] = str(output)
    report["output_bytes"] = output.stat().st_size
    report_path = Path(options.report)
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    print(f"Wrote reusable Ara body morph GLB: {output} ({output.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()
