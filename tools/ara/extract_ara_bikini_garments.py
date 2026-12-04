#!/usr/bin/env python3
"""Extract Ara's original triangle bikini and string-bottom meshes unchanged.

The source GLB contains the complete Ara character plus multiple clothing
options. This tool keeps only the named bikini material primitives, retaining
their original vertex positions, UVs, normals, skin weights, skeleton and
existing facial morph targets. It does not generate or reshape garment panels.
"""
import argparse
import hashlib
import json
import sys
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))

import assemble_modular_glb as assembler
import extract_garment_glb as extractor

SOURCE_MATERIALS = {
    "bikini_top": ("Triangle bikini top", "Triangle bikini strings"),
    "bikini_bottom": ("String bikini bottom", "String bikini strings"),
}


def sha256(path):
    digest = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def material_name(doc, primitive):
    index = primitive.get("material")
    if index is None or index >= len(doc.get("materials", [])):
        raise ValueError("Bikini primitive has no valid material")
    return str(doc["materials"][index].get("name", ""))


def extract(source, output, garment):
    expected = SOURCE_MATERIALS[garment]
    doc, binary = assembler.read(source)
    if not doc.get("skins"):
        raise ValueError("Ara source has no skinned armature")
    candidates = [
        node for node in doc.get("nodes", [])
        if "mesh" in node and "skin" in node
    ]
    if len(candidates) != 1:
        raise ValueError(f"Expected one skinned source mesh, found {len(candidates)}")
    source_mesh = doc["meshes"][candidates[0]["mesh"]]
    available = [material_name(doc, primitive) for primitive in source_mesh.get("primitives", [])]
    missing = [name for name in expected if name not in available]
    if missing:
        raise ValueError(f"Ara source is missing {garment} materials {missing}; available={available}")

    body_node = extractor.strip_body_mesh(doc, expected)
    compact_doc, compact_binary = extractor.compact(doc, binary, body_node)
    assembler.validate_morph_targets(compact_doc)
    kept = [
        material_name(compact_doc, primitive)
        for primitive in compact_doc["meshes"][0]["primitives"]
    ]
    if set(kept) != set(expected):
        raise ValueError(f"Extraction did not preserve exactly the requested materials: {kept}")
    if len(compact_doc["meshes"]) != 1 or not compact_doc["meshes"][0]["primitives"]:
        raise ValueError("Extracted garment must contain one non-empty skinned mesh")

    output = Path(output)
    output.parent.mkdir(parents=True, exist_ok=True)
    assembler.write(output, compact_doc, compact_binary)
    check, _ = assembler.read(output)
    assembler.validate_morph_targets(check)
    mesh = check["meshes"][0]
    vertex_counts = [
        check["accessors"][primitive["attributes"]["POSITION"]]["count"]
        for primitive in mesh["primitives"]
    ]
    return {
        "garment": garment,
        "source": str(source),
        "source_sha256": sha256(source),
        "output": str(output),
        "output_sha256": sha256(output),
        "materials": kept,
        "primitive_count": len(mesh["primitives"]),
        "vertex_counts": vertex_counts,
        "morph_target_count": len(mesh.get("weights", mesh.get("extras", {}).get("targetNames", []))),
        "morph_target_names": mesh.get("extras", {}).get("targetNames", []),
        "skin_joint_count": len(check["skins"][0]["joints"]),
        "source_geometry_copied_without_regeneration": True,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--source",
        default="art/characters/ara_runtime/ara_person_modular_underwear.glb",
    )
    parser.add_argument("--output-dir", default="build/ara-original-bikini")
    parser.add_argument("--only", nargs="*", choices=sorted(SOURCE_MATERIALS))
    args = parser.parse_args()

    source = Path(args.source)
    if not source.is_file():
        parser.error(f"Ara modular-underwear source GLB does not exist: {source}")
    output_dir = Path(args.output_dir)
    selected = args.only or list(SOURCE_MATERIALS)
    report = {
        "schema": 1,
        "source": str(source),
        "source_sha256": sha256(source),
        "method": "exact Ara material-primitive extraction; no procedural garment construction",
        "garments": {},
    }
    for garment in selected:
        report["garments"][garment] = extract(
            source, output_dir / f"ara_{garment}.glb", garment
        )
    report_path = output_dir / "extraction-report.json"
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
