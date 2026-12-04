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
import shutil
from pathlib import Path

CASES = [
    ("wren", "Wren Talbot", "build/companion-fitting-bodies/wren-with-approved-piercing.glb", "character-preview/wren-ara.json", None),
    ("reyna-fletcher", "Reyna Fletcher", "build/companion-fitting-bodies/reyna-fletcher-unclothed.glb", "art/characters/hollowmere/profiles.json", "reyna_fletcher"),
    ("dagna", "Dagna Stoneward", "build/companion-fitting-bodies/dagna-accepted.glb", "character-preview/dagna-ara.json", None),
    ("mirabel-quill", "Mirabel Quill", "build/companion-fitting-bodies/mirabel-quill-unclothed.glb", "art/characters/hollowmere/profiles.json", "mirabel_quill"),
]
NORMALISED_CONTROLS = ("muscle", "weight", "height", "proportions", "breastSize", "breastFirmness", "breasts", "legs", "age")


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



def normalise_garment_profile(params: dict, display_name: str) -> dict:
    """Convert legacy companion profiles to the current Ara HumanParams schema."""
    params = dict(params)
    if "breasts" in params:
        params["breastSize"] = params.pop("breasts")
    for legacy_key in ("legs", "underTop", "underBottom"):
        params.pop(legacy_key, None)
    allowed = {
        "name", "seed", "gender", "age", "muscle", "weight", "height", "proportions",
        "african", "asian", "caucasian", "breastSize", "breastFirmness", "modifiers",
        "skin", "skinTint", "eyes", "eyebrows", "eyelashes", "hair", "hairTint",
        "hairColor", "facialHair", "beardColor", "tattoos", "tattooInk", "earrings",
        "earringMetal", "outfit", "top", "jacket", "bottom", "underwear", "accessories",
        "garmentStyles", "shoes", "hat", "outfitTint", "detail", "rig", "faceBones",
        "restPose", "animations", "weapon", "carry", "vehicle", "expression",
        "faceShapes", "speechShapes", "teeth", "tongue",
    }
    for key in list(params):
        if key not in allowed:
            params.pop(key)
    params.update({
        "name": display_name, "outfit": "none", "top": "none", "jacket": "none",
        "bottom": "none", "underwear": False, "accessories": [], "shoes": "none",
        "hat": "none", "tattoos": [], "weapon": "none", "carry": "none",
        "animations": False,
    })
    params.pop("garmentStyles", None)
    if params.get("detail") not in {"low", "medium", "high"}:
        params["detail"] = "high"
    return params

def accepted_adult_status(path: Path, character_id: str | None) -> str | None:
    source = read_json(path)
    if character_id is None:
        return source.get("adult_status")
    matches = [item for item in source.get("characters", []) if isinstance(item, dict) and item.get("id") == character_id]
    if len(matches) != 1:
        raise RuntimeError(f"Expected exactly one accepted profile {character_id!r} in {path}; found {len(matches)}")
    return matches[0].get("adult_status")


def load_accepted_params(path: Path, character_id: str | None) -> dict:
    source = read_json(path)
    if character_id is None:
        params = source.get("params")
    else:
        matches = [
            item for item in source.get("characters", [])
            if isinstance(item, dict) and item.get("id") == character_id
        ]
        if len(matches) != 1:
            raise RuntimeError(f"Expected exactly one accepted profile {character_id!r} in {path}; found {len(matches)}")
        params = matches[0].get("params")
    if not isinstance(params, dict):
        raise RuntimeError(f"Accepted profile has no params object: {path}")
    return dict(params)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output-dir", default="build/companion-bikini-top-adaptations")
    opt = parser.parse_args()
    root = Path.cwd()
    out = (root / opt.output_dir).resolve()
    out.mkdir(parents=True, exist_ok=True)
    fitting_body_report = root / "build/companion-fitting-bodies/companion-fitting-bodies-report.json"
    if fitting_body_report.is_file():
        shutil.copy2(fitting_body_report, out / "companion-fitting-bodies-report.json")
    blender = "blender"

    canonical_body = root / "art/characters/ara_runtime/ara_player_female_body.glb"
    canonical_report = out / "canonical-body-surface-report.json"
    canonical_surface = out / "canonical-body-surface.json.gz"
    if not canonical_body.is_file():
        raise RuntimeError(f"Canonical female body missing: {canonical_body}")
    subprocess.run([
        blender, "--background", "--python-exit-code", "1",
        "--python", "tools/blender/export_ara_character_body_surface.py", "--",
        "--input-glb", str(canonical_body), "--character-name", "Silverhart Canonical Female",
        "--output", str(canonical_surface), "--report", str(canonical_report),
    ], cwd=root, check=True)
    canonical = read_json(canonical_report)

    results = {}
    failures = {}
    skipped = {}
    for key, display_name, body_rel, profile_rel, profile_id in CASES:
        try:
            body = root / body_rel
            profile_path = root / profile_rel
            params = load_accepted_params(profile_path, profile_id)
            if int(params.get("gender", 1)) != 0:
                raise RuntimeError(f"Expected accepted female profile for {display_name}: {profile_path}")
            age = float(params.get("age", 0.5))
            age_years = 1 + (age / 0.1875) * 10 if age < 0.1875 else 11 + ((age - 0.1875) / 0.3125) * 14 if age < 0.5 else 25 + ((age - 0.5) / 0.5) * 65
            adult_status = accepted_adult_status(profile_path, profile_id)
            if age_years < 18 and adult_status != "adult":
                reason = f"accepted profile age maps to {age_years:.1f} years (<18); bikini preview not generated and age was not changed"
                skipped[key] = {"display_name": display_name, "reason": reason}
                print("COMPANION_TOP_SKIPPED", key, reason, flush=True)
                continue
            if not body.is_file():
                raise RuntimeError(f"Accepted body missing for {display_name}: {body}")
            params = normalise_garment_profile(params, display_name)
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
                    raise RuntimeError(f"Incomplete companion top output for {display_name}: {required}")
    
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
                raise RuntimeError(f"{display_name}: unexpected generator output kind {generation.get('outputKind')}")
            if attachment.get("garment_vertex_count", 0) <= 0 or attachment.get("skinning", {}).get("unweighted_vertex_count", 0) != 0:
                raise RuntimeError(f"{display_name}: garment is empty or has unweighted vertices")
            lookup_by_part = attachment.get("skinning", {}).get("lookup_distance_by_part", {})
            for cup_part in ("bikini_top_part_0", "bikini_top_part_1"):
                cup_lookup = lookup_by_part.get(cup_part)
                if not cup_lookup or cup_lookup.get("max_distance_m", 1.0) > 0.025:
                    raise RuntimeError(f"{display_name}: {cup_part} skin weights are more than 2.5 cm from the accepted body")
            string_lookup = lookup_by_part.get("bikini_top_part_2")
            if not string_lookup or string_lookup.get("max_distance_m", 1.0) > 0.15 or string_lookup.get("p95_distance_m", 1.0) > 0.10:
                raise RuntimeError(f"{display_name}: bikini strings have an excessive skin-weight lookup distance")
            if generation.get("bodySurfaceSha256") != wearer_surface.get("source_sha256"):
                raise RuntimeError(f"{display_name}: generated top does not match the measured accepted body surface")
    
            # A successful GLB export is not proof of a fitted garment. Require the cup
            # grid to land on the actual chest surface; reject distant nearest-triangle
            # substitutions that can produce a structurally valid but visibly misplaced cup.
            cup_trace = generation.get("diagnostics", {}).get("cupProjectionTrace", {})
            nearest_count = int(cup_trace.get("nearestFallbacks", 0))
            rejected_count = int(cup_trace.get("rejectedNearestFallbacks", 0))
            max_nearest_cm = float(cup_trace.get("maxNearestFallbackCm", 0.0))
            trimmed_rows = int(cup_trace.get("trimmedRows", 0))
            min_retained_columns = int(cup_trace.get("minRetainedColumns", 0))
            if nearest_count > 700 or max_nearest_cm > 2.0 or trimmed_rows > 32 or min_retained_columns < 9:
                raise RuntimeError(
                    f"{display_name}: cup fit exceeds bounded surface limits "
                    f"(nearest recoveries={nearest_count}, max={max_nearest_cm:.2f} cm, "
                    f"trimmed rows={trimmed_rows}, narrowest retained row={min_retained_columns}); "
                    f"require <=700 recoveries, <=2.0 cm, <=32 trimmed rows and >=9 retained columns"
                )
    
            results[key] = {
                "display_name": display_name,
                "accepted_body": body_rel,
                "body_sha256": sha256(body),
                "profile": profile_rel,
                "profile_sha256": sha256(profile_path),
                "profile_control_delta_from_neutral_0_5": {
                    name: round(float(params[name]) - 0.5, 4)
                    for name in NORMALISED_CONTROLS if name in params
                },
                "profile_controls": {
                    name: params[name] for name in (
                        "ageYears", "age", "muscle", "weight", "height", "proportions",
                        "breastSize", "breastFirmness", "breasts", "legs",
                    ) if name in params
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
                "fit_method": "same shared Ara bikini-top pattern fitted by body-surface projection to the accepted wearer; no independent redesign or uniform scale",
            }
            print("COMPANION_TOP_GLBS_READY", key, str(preview), str(runtime), flush=True)
    
        except Exception as exc:
            failures[key] = {"display_name": display_name, "error": str(exc)}
            print("COMPANION_TOP_FAILED", key, str(exc), flush=True)

    manifest = {
        "schema": 1,
        "kind": "canonical_bikini_top_companion_adaptation_batch",
        "canonical_body": str(canonical_body),
        "canonical_body_sha256": sha256(canonical_body),
        "canonical_body_surface_report": str(canonical_report.relative_to(out)),
        "canonical_pattern": "vendored Ara bikini_top generator",
        "adaptation_method": "same shared Ara bikini-top construction fitted to each accepted body surface; measured chest/joint deltas are reported against the canonical body; not a guessed uniform scale",
        "runtime_assets_published": False,
        "characters": results,
        "failures": failures,
        "skipped": skipped,
    }
    write_json(out / "companion-bikini-top-adaptation-report.json", manifest)
    print("COMPANION_BIKINI_TOP_BATCH_SUMMARY", json.dumps({"successes": list(results), "failures": failures, "skipped": skipped}, sort_keys=True))
    (out / "COMPANION_TOP_BATCH_HAS_FAILURES").write_text("yes\\n" if failures else "no\\n")


if __name__ == "__main__":
    main()
