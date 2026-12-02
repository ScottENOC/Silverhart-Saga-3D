#!/usr/bin/env python3
"""Build a reusable Ara body GLB with named, topology-verified shape keys.

Each --variant supplies a body generated from the same Ara base profile with
one control changed. The resulting relative key is transferred from the
variant's actual geometry; this tool never guesses vertex correspondence.

For detailed Ara modifiers, use:
  --modifier-variant "cheek/cheek-bones:decr|incr:positive=path/to/body.glb"

The modifier key is named ara_modifier__<normalised-slider-id>__positive.
Negative and positive variants are separate keys so bipolar Ara sliders retain
their signed semantics. The garment attach tool automatically transfers every
key produced here onto garments.
"""
import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

import bpy

from build_ara_body_morphs import (
    clear_scene,
    import_glb,
    skin_meshes,
    add_relative_key,
)


def parse_options():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", required=True, help="Neutral Ara body GLB")
    parser.add_argument(
        "--variant", action="append", default=[], metavar="KEY=GLB",
        help="Named variant GLB; repeat for each macro/detail shape",
    )
    parser.add_argument(
        "--modifier-variant", action="append", default=[], metavar="SLIDER:DIRECTION=GLB",
        help="Ara detail slider variant; DIRECTION is negative or positive",
    )
    parser.add_argument("--output", required=True)
    parser.add_argument("--report", required=True)
    return parser.parse_args(sys.argv[sys.argv.index("--") + 1:])


def digest(path):
    h = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def normalise_modifier_id(value):
    return re.sub(r"[^a-z0-9]+", "__", value.lower()).strip("_")


def parse_variant(value, label):
    if "=" not in value:
        raise ValueError(f"{label} must be KEY=GLB: {value}")
    key, path = value.split("=", 1)
    key = key.strip()
    path = Path(path.strip()).resolve()
    if not key or not path.is_file():
        raise ValueError(f"Invalid {label}: key={key!r}, path={path}")
    return key, path


def main():
    opt = parse_options()
    variants = [parse_variant(value, "--variant") for value in opt.variant]
    for value in opt.modifier_variant:
        if "=" not in value:
            raise ValueError("--modifier-variant must be SLIDER:DIRECTION=GLB")
        spec, path_text = value.split("=", 1)
        if ":" not in spec:
            raise ValueError("--modifier-variant must include :negative or :positive")
        slider_id, direction = spec.rsplit(":", 1)
        direction = direction.lower().strip()
        if direction not in {"negative", "positive"}:
            raise ValueError("Modifier direction must be negative or positive")
        path = Path(path_text.strip()).resolve()
        if not slider_id.strip() or not path.is_file():
            raise ValueError(f"Invalid modifier variant: {value}")
        key = "ara_modifier__" + normalise_modifier_id(slider_id) + "__" + direction
        variants.append((key, path))

    if not variants:
        raise ValueError("Supply at least one --variant or --modifier-variant")
    keys = [key for key, _ in variants]
    if len(keys) != len(set(keys)):
        raise ValueError("Variant shape-key names must be unique")
    for key in keys:
        if key.lower() == "basis" or len(key) > 63 or not re.fullmatch(r"[A-Za-z0-9_]+", key):
            raise ValueError(f"Invalid shape-key name {key!r}; use <=63 letters, digits and underscores")

    base_path = Path(opt.base).resolve()
    if not base_path.is_file():
        raise FileNotFoundError(base_path)

    clear_scene()
    base_objects = import_glb(base_path)
    base_skin = skin_meshes(base_objects)
    if not base_skin:
        raise RuntimeError("Base GLB contains no identifiable Ara skin mesh")
    base_by_name = {obj.name: obj for obj in base_skin}
    if len(base_by_name) != len(base_skin):
        raise RuntimeError("Base GLB has duplicate skin mesh names")

    report = {
        "schema": 1,
        "base": str(base_path),
        "base_sha256": digest(base_path),
        "variant_count": len(variants),
        "variants": [],
        "skin_meshes": [],
        "correspondence": "verified topology or Ara CorrespondenceID; no unconstrained spatial guessing",
    }

    for key, variant_path in variants:
        variant_objects = import_glb(variant_path)
        variant_skin = skin_meshes(variant_objects)
        variant_by_name = {obj.name: obj for obj in variant_skin}
        if len(variant_by_name) != len(variant_skin) or set(variant_by_name) != set(base_by_name):
            raise RuntimeError(
                f"Skin mesh names differ for {key}: "
                f"base={sorted(base_by_name)}, variant={sorted(variant_by_name)}"
            )
        per_mesh = []
        for mesh_name in sorted(base_by_name):
            base_obj = base_by_name[mesh_name]
            variant_obj = variant_by_name[mesh_name]
            existing = base_obj.data.shape_keys
            if existing and key in existing.key_blocks:
                raise RuntimeError(f"Shape key {key!r} already exists on {mesh_name}")
            result = add_relative_key(base_obj, variant_obj, key)
            result["mesh"] = mesh_name
            per_mesh.append(result)
        report["variants"].append({
            "key": key,
            "source": str(variant_path),
            "source_sha256": digest(variant_path),
            "meshes": per_mesh,
        })
        for obj in variant_objects:
            bpy.data.objects.remove(obj, do_unlink=True)

    for obj in base_skin:
        report["skin_meshes"].append({
            "name": obj.name,
            "vertices": len(obj.data.vertices),
            "shape_keys": list(obj.data.shape_keys.key_blocks.keys()) if obj.data.shape_keys else [],
        })

    output = Path(opt.output).resolve()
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
    if not output.is_file() or output.stat().st_size < 1000:
        raise RuntimeError("Shape-key GLB export failed or was unexpectedly small")
    report["output"] = str(output)
    report["output_sha256"] = digest(output)
    report["output_bytes"] = output.stat().st_size
    report_path = Path(opt.report).resolve()
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    print(f"Wrote Ara shape-key library: {output} ({output.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()
