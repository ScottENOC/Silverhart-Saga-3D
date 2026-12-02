#!/usr/bin/env python3
"""Build wearer-specific previews of the canonical Ara bikini-top design.

The shared pattern definition is regenerated against each accepted companion
body surface. This is deliberately not a guessed scale/offset operation: cup
anchors, body projection, strings and skin weights are derived from each
character's actual accepted GLB. The report also records each wearer's measured
landmark differences from the canonical female body.

Outputs are staged under build/ only. No runtime assets are overwritten.
"""
import argparse
import hashlib
import json
import math
import subprocess
from pathlib import Path

CASES = [
    ("wren", "Wren Talbot", "art/characters/companions/wren.glb", "character-preview/wren-ara.json"),
    ("reyna-fletcher", "Reyna Fletcher", "art/characters/hollowmere/reyna_fletcher.glb", "character-preview/reyna-ara.json"),
    ("dagna", "Dagna Stoneward", "art/characters/companions/dagna.glb", "character-preview/dagna-ara.json"),
    ("mirabel-quill", "Mirabel Quill", "art/characters/hollowmere/mirabel_quill.glb", "character-preview/mirabel-ara.json"),
]
MACROS = ("muscle", "weight", "height", "proportions", "breastSize", "breastFirmness")


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def read_json(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))


def write_json(path: Path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output-dir", default="build/companion-bikini-top-adaptations")
    opt = parser.parse_args()
    root = Path.cwd()
    out = (root / opt.output_dir).resolve()
    out.mkdir(parents=True, exist_ok=True)
    blender = "blender"

    canonical_body = root / "art/characters/ara_runtime/ara_player_female_body.glb"
    canonical_report = out / "canonical-body-surface-report.json"
    canonical_surface = out / "canonical-body-surface.json.gz"
    if not canonical_body.is_file():
        raise SystemExit(f"Canonical female body missing: {canonical_body}")
    subprocess.run([
        blender, "--background", "--python-exit-code", "1",
        "--python", "tools/blender/export_ara_character_body_surface.py", "--",
        "--input-glb", str(canonical_body), "--character-name", "Silverhart Canonical Female",
        "--output", str(canonical_surface), "--report", str(canonical_report),
    ], cwd=root, check=True)
    canonical = read_json(canonical_report)

    results = {}
    for key, display_name, body_rel, profile_rel in CASES:
        body = root / body_rel
        profile_path = root / profile_rel
        if not body.is_file():
            raise SystemExit(f"Accepted body missing for {display_name}: {body}")
        profile = read_json(profile_path)
        params = profile.get("params")
        if not isinstance(params, dict) or int(params.get("gender", 1)) != 0:
            raise SystemExit(f"Expected accepted female Ara profile for {display_name}: {profile_path}")
        params = dict(params)
        params["name"] = display_name
        profile_for_build = out / "profiles" / f"{key}.json"
        write_json(profile_for_build, {"kind": "ara-character", "params": params})

        wearer_dir = out / key
        command = [
            "bash", "tools/ara_native/build-character-garments.sh",
            "--body-glb", str(body),
            "--profile", str(profile_for_build),
            "--character-key", key,
            "--display-name", display_name,
            "--output-dir", str(wearer_dir),
            "--bikini-top",
            "--skip-review",
        ]
        print("BUILD_COMPANION_CANONICAL_TOP", key, "body_sha256", sha256(body), flush=True)
        subprocess.run(command, cwd=root, check=True)

        garment_dir = wearer_dir / "bikini_top"
        preview = garment_dir / f"{key}-bikini_top-preview.glb"
        runtime = garment_dir / f"{key}-bikini_top-runtime.glb"
        generation_path = garment_dir / "generation-report.json"
        attachment_path = garment_dir / "attachment-report.json"
        body_report_path = wearer_dir / "body-surface-report.json"
        for required in (preview, runtime, generation_path, attachment_path, body_report_path):
            if not required.is_file() or required.stat().st_size < 100:
                raise SystemExit(f"Incomplete companion top output for {display_name}: {required}")

        wearer_surface = read_json(body_report_path)
        wearer_joints = wearer_surface.get("jointPositions", {})
        canonical_joints = canonical.get("jointPositions", {})
        joint_deltas_cm = {}
        for joint, point in wearer_joints.items():
            base = canonical_joints.get(joint)
            if isinstance(point, list) and isinstance(base, list) and len(point) == len(base) == 3:
                # Ara body-surface coordinates are decimetres.
                joint_deltas_cm[joint] = [round((point[i] - base[i]) * 10.0, 2) for i in range(3)]
        wearer_landmarks = wearer_surface.get("fittingLandmarks", {})
        canonical_landmarks = canonical.get("fittingLandmarks", {})
        landmark_deltas_cm = {}
        for landmark in ("leftChest", "rightChest"):
            point, base = wearer_landmarks.get(landmark), canonical_landmarks.get(landmark)
            if isinstance(point, list) and isinstance(base, list) and len(point) == len(base) == 3:
                landmark_deltas_cm[landmark] = [round((point[i] - base[i]) * 10.0, 2) for i in range(3)]

        generation = read_json(generation_path)
        attachment = read_json(attachment_path)
        if generation.get("outputKind") != "bikini_top_only":
            raise SystemExit(f"{display_name}: unexpected generator output kind {generation.get('outputKind')}")
        if attachment.get("garment_vertex_count", 0) <= 0 or attachment.get("skinning", {}).get("unweighted_vertex_count", 0) != 0:
            raise SystemExit(f"{display_name}: garment is empty or has unweighted vertices")
        if generation.get("bodySurfaceSha256") != wearer_surface.get("source_sha256"):
            raise SystemExit(f"{display_name}: generated top does not match the measured accepted body surface")

        results[key] = {
            "display_name": display_name,
            "accepted_body": body_rel,
            "body_sha256": sha256(body),
            "profile": profile_rel,
            "profile_sha256": sha256(profile_path),
            "profile_macro_delta_from_neutral_0_5": {
                name: round(float(params.get(name, 0.5)) - 0.5, 4) for name in MACROS if name in params
            },
            "profile_modifiers": params.get("modifiers", {}),
            "body_landmark_delta_from_canonical_cm": landmark_deltas_cm,
            "joint_position_delta_from_canonical_cm": joint_deltas_cm,
            "preview_character_with_top_glb": str(preview.relative_to(out)),
            "preview_sha256": sha256(preview),
            "garment_only_runtime_glb": str(runtime.relative_to(out)),
            "runtime_sha256": sha256(runtime),
            "generation_report": str(generation_path.relative_to(out)),
            "attachment_report": str(attachment_path.relative_to(out)),
            "body_surface_report": str(body_report_path.relative_to(out)),
            "garment_vertex_count": attachment["garment_vertex_count"],
            "garment_face_count": attachment["garment_face_count"],
            "skinning": attachment["skinning"],
            "fit_method": "canonical Ara bikini-top pattern regenerated against accepted wearer body surface; barycentric skin weights from that body's rig",
        }
        print("COMPANION_TOP_GLBS_READY", key, str(preview), str(runtime), flush=True)

    manifest = {
        "schema": 1,
        "kind": "canonical_bikini_top_companion_adaptation_batch",
        "canonical_body": str(canonical_body),
        "canonical_body_sha256": sha256(canonical_body),
        "canonical_body_surface_report": str(canonical_report.relative_to(out)),
        "canonical_pattern": "vendored Ara bikini_top generator",
        "adaptation_method": "per-wearer body-surface projection and rig skinning; not a guessed uniform scale",
        "runtime_assets_published": False,
        "characters": results,
    }
    write_json(out / "companion-bikini-top-adaptation-report.json", manifest)
    print("COMPANION_BIKINI_TOP_BATCH_OK", json.dumps({k: v["preview_character_with_top_glb"] for k, v in results.items()}, sort_keys=True))


if __name__ == "__main__":
    main()
