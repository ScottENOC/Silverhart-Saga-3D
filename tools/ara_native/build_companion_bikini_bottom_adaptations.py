#!/usr/bin/env python3
"""Fit the canonical string-cut Ara bikini bottom independently to each accepted companion.

Each wearer is attempted even if a previous wearer fails. Successful previews,
garment-only GLBs and reports are retained in the uploaded artifact.
"""
import hashlib, json, shutil, subprocess
from pathlib import Path

CASES = [
    ("wren", "Wren Talbot", "build/companion-fitting-bodies/wren-with-approved-piercing.glb", "character-preview/wren-ara.json", None),
    ("reyna-fletcher", "Reyna Fletcher", "build/companion-fitting-bodies/reyna-fletcher-unclothed.glb", "art/characters/hollowmere/profiles.json", "reyna_fletcher"),
    ("dagna", "Dagna Stoneward", "build/companion-fitting-bodies/dagna-accepted.glb", "character-preview/dagna-ara.json", None),
    ("mirabel-quill", "Mirabel Quill", "build/companion-fitting-bodies/mirabel-quill-unclothed.glb", "art/characters/hollowmere/profiles.json", "mirabel_quill"),
]

def sha(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""): h.update(chunk)
    return h.hexdigest()

def read(path): return json.loads(path.read_text(encoding="utf-8"))
def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n", encoding="utf-8")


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

def accepted_adult_status(path, character_id):
    source = read(path)
    if character_id is None: return source.get("adult_status")
    matches = [x for x in source.get("characters", []) if isinstance(x, dict) and x.get("id") == character_id]
    if len(matches) != 1: raise RuntimeError(f"Expected one accepted profile {character_id}; found {len(matches)}")
    return matches[0].get("adult_status")

def accepted_params(path, character_id):
    source = read(path)
    if character_id is None: params = source.get("params")
    else:
        matches = [x for x in source.get("characters", []) if isinstance(x, dict) and x.get("id") == character_id]
        if len(matches) != 1: raise RuntimeError(f"Expected one accepted profile {character_id}; found {len(matches)}")
        params = matches[0].get("params")
    if not isinstance(params, dict): raise RuntimeError(f"Accepted profile missing params: {path}")
    return dict(params)

def main():
    import argparse
    p = argparse.ArgumentParser()
    p.add_argument("--output-dir", default="build/companion-bikini-bottom-adaptations")
    opt = p.parse_args()
    root = Path.cwd()
    out = (root / opt.output_dir).resolve()
    out.mkdir(parents=True, exist_ok=True)
    fitting_body_report = root / "build/companion-fitting-bodies/companion-fitting-bodies-report.json"
    if fitting_body_report.is_file():
        shutil.copy2(fitting_body_report, out / "companion-fitting-bodies-report.json")
    results, failures, skipped = {}, {}, {}
    for key, name, body_rel, profile_rel, profile_id in CASES:
        try:
            body, profile_source = root / body_rel, root / profile_rel
            params = accepted_params(profile_source, profile_id)
            if int(params.get("gender", 1)) != 0: raise RuntimeError("Expected accepted female character profile")
            age = float(params.get("age", 0.5))
            age_years = 1 + (age / 0.1875) * 10 if age < 0.1875 else 11 + ((age - 0.1875) / 0.3125) * 14 if age < 0.5 else 25 + ((age - 0.5) / 0.5) * 65
            adult_status = accepted_adult_status(profile_source, profile_id)
            if age_years < 18 and adult_status != "adult":
                reason = f"accepted profile age maps to {age_years:.1f} years (<18); bikini preview not generated and age was not changed"
                skipped[key] = {"display_name": name, "reason": reason}
                print("COMPANION_STRING_BOTTOM_SKIPPED", key, reason, flush=True)
                continue
            if not body.is_file(): raise RuntimeError(f"Accepted body missing: {body}")
            params = normalise_garment_profile(params, name)
            profile = out / "profiles" / f"{key}.json"
            write(profile, {"kind": "ara-character", "params": params})
            wearer_dir = out / key
            command = [
                "bash", "tools/ara_native/build-character-garments.sh",
                "--body-glb", str(body), "--profile", str(profile),
                "--character-key", key, "--display-name", name,
                "--output-dir", str(wearer_dir), "--bikini-bottom",
                "--bottom-cut", "string",
            ]
            print("BUILD_COMPANION_STRING_BOTTOM", key, "body_sha256", sha(body), flush=True)
            subprocess.run(command, cwd=root, check=True)
            garment_dir = wearer_dir / "bikini_bottom"
            preview = garment_dir / f"{key}-bikini_bottom-preview.glb"
            runtime = garment_dir / f"{key}-bikini_bottom-runtime.glb"
            generation_path = garment_dir / "generation-report.json"
            attachment_path = garment_dir / "attachment-report.json"
            body_report_path = wearer_dir / "body-surface-report.json"
            for required in (preview, runtime, generation_path, attachment_path, body_report_path):
                if not required.is_file() or required.stat().st_size < 100:
                    raise RuntimeError(f"Missing/undersized output: {required}")
            generation, attachment = read(generation_path), read(attachment_path)
            skin = attachment.get("skinning", {})
            if attachment.get("garment_vertex_count", 0) <= 0 or skin.get("unweighted_vertex_count", -1) != 0:
                raise RuntimeError("Garment has no geometry or has unweighted vertices")
            if not attachment.get("garment_is_skinned"):
                raise RuntimeError("Garment is not independently skinned")
            if attachment.get("runtime_asset_contains_body_meshes") or attachment.get("body_meshes_modified"):
                raise RuntimeError("Garment output bundled or modified the accepted body")
            projection = generation.get("diagnostics", {}).get("bikiniBottomProjection", {})
            gusset = generation.get("diagnostics", {}).get("gussetProjection", {})
            side_ties = generation.get("diagnostics", {}).get("stringSideTies", {})
            if (
                side_ties.get("count") != 2
                or side_ties.get("panelCut") != "continuous vertex grid with open hip cells and central gusset"
                or side_ties.get("hipGapFacesRemoved") is not True
                or side_ties.get("gussetColumnRange") != [3, 21]
                or side_ties.get("minHipCornerGapCm", 0) < 2.0
            ):
                raise RuntimeError("String-cut bottom did not generate open hip gaps, a central gusset and both independent ties")
            if projection.get("bottomCut") != "string" or not projection.get("frontPanelBuilt") or not projection.get("backPanelBuilt"):
                raise RuntimeError("String bottom is missing a panel or has the wrong cut")
            if gusset.get("rayMisses", 0) != 0 or gusset.get("maxVerticalDeviationCm", 99) > 4 or gusset.get("maxRecoveryCm", 99) > 2.4:
                raise RuntimeError("Gusset underside projection exceeds canonical limits")
            results[key] = {
                "display_name": name, "accepted_body": body_rel, "body_sha256": sha(body),
                "accepted_adult_status": adult_status or "unspecified",
                "profile": profile_rel, "profile_sha256": sha(profile_source),
                "preview_glb": str(preview.relative_to(out)), "preview_sha256": sha(preview),
                "garment_only_runtime_glb": str(runtime.relative_to(out)), "runtime_sha256": sha(runtime),
                "generation_report": str(generation_path.relative_to(out)),
                "attachment_report": str(attachment_path.relative_to(out)),
                "body_surface_report": str(body_report_path.relative_to(out)),
                "garment_vertex_count": attachment["garment_vertex_count"],
                "garment_face_count": attachment["garment_face_count"],
                "skinning": skin, "projection": projection, "gusset_projection": gusset,
            }
            print("COMPANION_STRING_BOTTOM_READY", key, str(preview), str(runtime), flush=True)
        except Exception as exc:
            failures[key] = {"display_name": name, "error": str(exc)}
            print("COMPANION_STRING_BOTTOM_FAILED", key, str(exc), flush=True)
    manifest = {
        "schema": 1, "kind": "canonical_string_bikini_bottom_companion_adaptation_batch",
        "bottom_cut": "string", "runtime_assets_published": False,
        "characters": results, "failures": failures, "skipped": skipped,
    }
    write(out / "companion-bikini-bottom-adaptation-report.json", manifest)
    print("COMPANION_STRING_BOTTOM_BATCH_SUMMARY", json.dumps({"successes": list(results), "failures": failures, "skipped": skipped}, sort_keys=True))
    # A nonzero exit is deliberately deferred until after Actions uploads partial successes.
    (out / "COMPANION_BOTTOM_BATCH_HAS_FAILURES").write_text("yes\n" if failures else "no\n")
    return 0

if __name__ == "__main__": raise SystemExit(main())
