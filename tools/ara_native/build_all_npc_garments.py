#!/usr/bin/env python3
"""Incrementally build cached wearer-specific runtime garments for NPC bodies.
# Keep batches bounded so fitted assets can be reviewed before continuing.

Each character/garment is an independent build unit. Successful assets and
manifest entries are saved immediately; failures do not discard other results.
"""
import argparse
import hashlib
import json
import shutil
import subprocess
from pathlib import Path


def load_json(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))


def write_json_atomic(path: Path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_suffix(path.suffix + ".tmp")
    temporary.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    temporary.replace(path)


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def sha256_value(value) -> str:
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":")).encode()).hexdigest()



COMPANION_FIT_OVERRIDES = {
    "companion_wren_talbot": 0.4,
    "companion_mirabel_quill": 0.1,
    "companion_dagna": 0.8,
    "companion_reyna_fletcher": 0.5,
}

# These identities are all the same four authored companions. Their fitted
# outputs must be emitted only under the canonical companion_* directory.
# The profile list may retain historical IDs/game_ids, so filter both fields
# before adding generic NPC build entries.
COMPANION_PROFILE_IDS = {
    "wren", "wren_talbot", "wren_talbot_companion", "companion_wren_talbot",
    "dagna", "dagna_stoneward", "companion_dagna", "companion_dagna_stoneward",
    "reyna", "reyna_fletcher", "companion_reyna_fletcher",
    "mirabel", "mirabel_quill", "companion_mirabel_quill",
}
CANONICAL_COMPANION_KEYS = {
    "companion_wren_talbot",
    "companion_dagna",
    "companion_reyna_fletcher",
    "companion_mirabel_quill",
}

# Mira Ashbrook needs a little extra skirt ease to clear the fitted briefs.
# Keep the 0.5 mm pair-clearance gate unchanged; this alters the pattern, not the test.
SKIRT_EASE_OVERRIDES = {"mira_ashbrook": 2.0}


def stable_slider(wearer_id: str, slider_id: str) -> float:
    """Return an authored companion fit or a stable generated NPC value."""
    canonical_id = wearer_id.lower().replace("-", "_")
    if canonical_id in COMPANION_FIT_OVERRIDES:
        return COMPANION_FIT_OVERRIDES[canonical_id]
    value = 2166136261
    for byte_value in (canonical_id + ":bikini_bottom:" + slider_id).encode("utf-8"):
        value = ((value ^ byte_value) * 16777619) & 0x7fffffff
    return 0.4 + 0.4 * value / 2147483647.0

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--profiles", default="art/characters/hollowmere/profiles.json")
    parser.add_argument("--hollowmere-dir", default="art/characters/hollowmere")
    parser.add_argument("--companions-dir", default="art/characters/companions")
    parser.add_argument("--companion-profiles-dir", default="character-preview")
    parser.add_argument("--asset-root", default="art/characters/ara_runtime/garments/characters")
    parser.add_argument("--work-dir", default="build/all-npc-garments")
    parser.add_argument("--skirt-length-cm", default="45")
    parser.add_argument("--max-builds", type=int, default=2, help="Maximum character/garment jobs in this batch; 0 means unlimited.")
    parser.add_argument("--skip-existing", action="store_true", help="Skip outputs whose manifest cache key and output hash still match.")
    parser.add_argument("--characters", default="all", help="Comma-separated canonical wearer keys to build, or all.")
    opt = parser.parse_args()
    if opt.max_builds < 0:
        parser.error("--max-builds must be zero or greater")

    root = Path.cwd()
    hollowmere_dir = root / opt.hollowmere_dir
    companions_dir = root / opt.companions_dir
    companion_profiles = root / opt.companion_profiles_dir
    asset_root = root / opt.asset_root
    work_dir = root / opt.work_dir
    builder = root / "tools/ara_native/build-character-garments.sh"
    generator_files = [
        builder,
        root / "tools/ara_native/generate-ara-garment.ts",
        root / "tools/ara_native/vendor/src/core/garments/skirt.ts",
        root / "tools/ara_native/vendor/src/core/garments/skirt_param.ts",
        root / "tools/ara_native/vendor/src/core/garments/kit.ts",
        root / "tools/ara_native/vendor/src/core/garments/swimwear.ts",
        root / "tools/garment_poc/patch_surface_holes.py",
        root / "tools/garment_poc/clearance.py",
        root / "tools/garment_poc/clear_over.py",
        root / "tools/garment_poc/check_pair.py",
        root / "tools/blender/export_ara_character_body_surface.py",
        root / "tools/blender/attach_ara_character_garment.py",
        root / "tools/blender/render_ara_character_garment_review.py",
    ]
    generator_hash = sha256_value({str(p.relative_to(root)): sha256_file(p) for p in generator_files})

    entries = []
    for body_name, gender, label in [
        ("ara_player_female_body.glb", 0, "Generic female player base"),
    ]:
        entries.append({
            "key": "player", "body": root / "art/characters/ara_runtime" / body_name,
            "params": {"name": label, "gender": gender, "muscle": 0.5, "weight": 0.5, "height": 0.5, "proportions": 0.5, "breasts": 0.5, "legs": 0.5},
            "name": label, "wearer_id": "player",
        })

    for entry in load_json(root / opt.profiles).get("characters", []):
        if not isinstance(entry, dict) or not isinstance(entry.get("params"), dict):
            continue
        if entry.get("id") == "player_avatar" or entry.get("role") == "player":
            continue
        if int(entry["params"].get("gender", 1)) != 0:
            continue
        profile_ids = {
            str(entry.get(field, "")).strip().lower().replace("-", "_")
            for field in ("id", "game_id")
            if str(entry.get(field, "")).strip()
        }
        if profile_ids & COMPANION_PROFILE_IDS:
            continue
        if "ser_aldric_thorne" in profile_ids:
            continue
        model_name = str(entry.get("model", "")).strip()
        if not model_name:
            raise RuntimeError("NPC profile has no model filename: " + str(entry.get("id")))
        params = entry["params"]
        fit = entry.get("garment_fit", {})
        entries.append({
            "key": str(entry.get("game_id") or entry.get("id") or Path(model_name).stem), "body": hollowmere_dir / model_name,
            "params": params, "name": str(entry.get("name", params.get("name", entry.get("id", model_name)))),
            "wearer_id": str(entry.get("game_id") or entry.get("id") or Path(model_name).stem),
            "skirt_length_cm": str(fit.get("skirt_length_cm", entry.get("skirt_length_cm", params.get("skirt_length_cm", opt.skirt_length_cm)))),
            "skirt_ease_cm": fit.get("skirt_ease_cm", SKIRT_EASE_OVERRIDES.get(str(entry.get("game_id") or entry.get("id") or Path(model_name).stem))),
        })

    for profile_name, body_name, key, skirt_length in [
        ("wren-ara.json", "wren.glb", "companion_wren_talbot", "45"),
        ("dagna-ara.json", "dagna.glb", "companion_dagna", "55"),
        ("reyna-ara.json", "reyna.glb", "companion_reyna_fletcher", "45"),
        ("mirabel-ara.json", "mirabel.glb", "companion_mirabel_quill", "45"),
    ]:
        profile = load_json(companion_profiles / profile_name)
        entries.append({
            "key": key, "body": companions_dir / body_name, "params": profile.get("params", {}),
            "wearer_id": key,
            "name": str(profile.get("params", {}).get("name", key)),
            "skirt_length_cm": skirt_length,
        })

    selected = {value.strip().lower().replace("-", "_") for value in opt.characters.split(",") if value.strip()}
    if selected and "all" not in selected:
        aliases = {"wren": "companion_wren_talbot", "main_character": "player", "main": "player"}
        selected = {aliases.get(value, value) for value in selected}
        entries = [entry for entry in entries if str(entry["key"]).lower().replace("-", "_") in selected]
        found = {str(entry["key"]).lower().replace("-", "_") for entry in entries}
        missing = selected - found
        if missing:
            raise RuntimeError("Requested garment wearer(s) not found: " + ", ".join(sorted(missing)))

    # Fail closed if a legacy companion alias ever leaks through profile
    # selection: never publish a second short-name directory again.
    for entry in entries:
        normalized_key = str(entry["key"]).lower().replace("-", "_")
        if normalized_key in COMPANION_PROFILE_IDS and normalized_key not in CANONICAL_COMPANION_KEYS:
            raise RuntimeError("Non-canonical authored companion garment key: " + normalized_key)

    seen, completed, skipped, failed, attempted = set(), [], [], [], 0
    for entry in entries:
        key = entry["key"].lower().replace("_", "-")
        if key in seen:
            raise RuntimeError("Duplicate runtime garment character key: " + key)
        seen.add(key)
        body = entry["body"]
        if not body.is_file():
            failed.append({"character": key, "garment": "*", "error": "Missing accepted body: " + str(body)})
            print("FAIL", key, "missing body", body, flush=True)
            continue

        params = dict(entry["params"])
        params.setdefault("name", entry["name"])
        params.setdefault("gender", 0)
        is_female = int(params.get("gender", 0)) != 1
        garment_specs = []
        under_garment_obj = work_dir / key / "bikini_bottom" / "bikini_bottom" / f"{key}_Ara_Traditional_Briefs.obj"
        if is_female:
            wearer_id = str(entry.get("wearer_id", key))
            slider_args = [
                "--rise", str(stable_slider(wearer_id, "rise")),
                "--front-coverage", str(stable_slider(wearer_id, "front_coverage")),
                "--back-coverage", str(stable_slider(wearer_id, "back_coverage")),
                "--leg-cut", str(stable_slider(wearer_id, "leg_cut")),
                "--fabric-tension", "0.6",
            ]
            # Build the briefs first: the skirt's pair-clearance pass needs the actual fitted OBJ.
            garment_specs.append(("bikini_bottom", ["--bikini-bottom", *slider_args]))
            skirt_args = [
                "--skirt-length-cm", str(entry.get("skirt_length_cm", opt.skirt_length_cm)),
                "--skirt-over", "briefs",
                "--under-garment-obj", str(under_garment_obj),
            ]
            if entry.get("skirt_ease_cm") is not None:
                skirt_args.extend(["--skirt-ease-cm", str(entry["skirt_ease_cm"])])
            garment_specs.append(("skirt", skirt_args))
            garment_specs.append(("bikini_top", ["--bikini-top"]))
        else:
            garment_specs.append(("skirt", [
                "--skirt-length-cm", str(entry.get("skirt_length_cm", opt.skirt_length_cm)),
                "--skirt-over", "none",
            ]))
        target_dir = asset_root / key.replace("-", "_")
        target_dir.mkdir(parents=True, exist_ok=True)
        manifest_path = target_dir / "fit-manifest.json"
        manifest = load_json(manifest_path) if manifest_path.is_file() else {"schema": 1, "character": key, "garments": {}}
        body_hash = sha256_file(body)
        for garment, garment_args in garment_specs:
            filename = garment + ".glb"
            output_path = target_dir / filename
            settings = {
                "params": params,
                "wearer_id": str(entry.get("wearer_id", key)),
                "skirt_length_cm": entry.get("skirt_length_cm", opt.skirt_length_cm) if garment == "skirt" else None,
                "fit_sliders": {name: stable_slider(str(entry.get("wearer_id", key)), name) for name in ("rise", "front_coverage", "back_coverage", "leg_cut")} if garment == "bikini_bottom" else None,
                "fabric_tension": 0.6 if garment == "bikini_bottom" else None,
                "under_garment_sha256": manifest.get("garments", {}).get("bikini_bottom", {}).get("output_sha256") if garment == "skirt" and is_female else None,
            }
            if garment == "skirt" and entry.get("skirt_ease_cm") is not None:
                settings["skirt_ease_cm"] = float(entry["skirt_ease_cm"])
            cache_key = sha256_value({
                "body_sha256": body_hash, "garment": garment, "settings": settings,
                "generator_sha256": generator_hash,
            })
            previous = manifest.get("garments", {}).get(garment, {})
            briefs_obj_path = work_dir / key / "bikini_bottom" / "bikini_bottom" / f"{key}_Ara_Traditional_Briefs.obj"
            briefs_obj_ready = garment != "bikini_bottom" or briefs_obj_path.is_file()
            if opt.skip_existing and briefs_obj_ready and output_path.is_file() and previous.get("cache_key") == cache_key and previous.get("output_sha256") == sha256_file(output_path):
                skipped.append(f"{key}/{garment}")
                print("CACHE_HIT", key, garment, flush=True)
                continue
            if opt.max_builds and attempted >= opt.max_builds:
                print("BATCH_LIMIT_REACHED", opt.max_builds, flush=True)
                break
            attempted += 1
            profile_file = work_dir / "profiles" / (key + ".json")
            write_json_atomic(profile_file, {"kind": "ara-character", "params": params})
            output_dir = work_dir / key / garment
            command = [
                "bash", str(builder), "--body-glb", str(body), "--profile", str(profile_file),
                "--character-key", key, "--display-name", entry["name"], "--output-dir", str(output_dir),
            ] + garment_args
            print("BUILD", key, garment, "body=", body, flush=True)
            try:
                subprocess.run(command, cwd=root, check=True)
                source = output_dir / garment / (key + "-" + garment + "-runtime.glb")
                if not source.is_file() or source.stat().st_size < 1000:
                    raise RuntimeError("Missing fitted runtime output: " + str(source))
                # Every wearer, including Wren, receives the fitted output produced
                # by this pipeline. The previous Wren exception preserved an
                # abandoned prototype as production and left her using the generic
                # Ara catalogue top at runtime.
                temporary = output_path.with_suffix(".glb.tmp")
                shutil.copy2(source, temporary)
                temporary.replace(output_path)
                manifest.setdefault("garments", {})[garment] = {
                    "cache_key": cache_key, "body_sha256": body_hash,
                    "generator_sha256": generator_hash, "output_sha256": sha256_file(output_path),
                    "settings": settings,
                    "review_dir": str((output_dir / "review").relative_to(root)),
                    "status": "built",
                }
                manifest.setdefault("review_candidates", {}).pop(garment, None)
                manifest["updated_by"] = "build_all_npc_garments.py"
                write_json_atomic(manifest_path, manifest)
                completed.append(f"{key}/{garment}")
                print("NPC_GARMENT_FIT_COMPLETE", key, garment, str(output_path), flush=True)
            except Exception as exc:
                failed.append({"character": key, "garment": garment, "error": str(exc)})
                manifest.setdefault("garments", {})[garment] = {
                    "cache_key": cache_key, "body_sha256": body_hash,
                    "generator_sha256": generator_hash, "status": "failed", "error": str(exc),
                }
                # Clearance failures still produce an explicitly non-deployable
                # review candidate. Record only files from this work directory;
                # never copy them into the runtime garment path.
                candidate_dir = output_dir / garment
                preview = candidate_dir / (key + "-" + garment + "-preview.glb")
                runtime = candidate_dir / (key + "-" + garment + "-runtime.glb")
                review_dir = candidate_dir / "review"
                diagnostic_dir = output_dir / "diagnostics"
                if preview.is_file() or any(review_dir.glob("*.png")):
                    candidate = {
                        "status": "failed_fit_review_only",
                        "error": str(exc),
                        "preview_glb": str(preview.relative_to(root)) if preview.is_file() else None,
                        "garment_only_glb": str(runtime.relative_to(root)) if runtime.is_file() else None,
                        "review_dir": str(review_dir.relative_to(root)) if review_dir.is_dir() else None,
                        "diagnostics_dir": str(diagnostic_dir.relative_to(root)) if diagnostic_dir.is_dir() else None,
                    }
                    if preview.is_file():
                        candidate["preview_sha256"] = sha256_file(preview)
                    if runtime.is_file():
                        candidate["garment_only_sha256"] = sha256_file(runtime)
                    manifest.setdefault("review_candidates", {})[garment] = candidate
                write_json_atomic(manifest_path, manifest)
                print("NPC_GARMENT_FIT_FAILED", key, garment, repr(exc), flush=True)
        if key == "player":
            # Generic NPCs without a dedicated authored body use the canonical female
            # base skeleton, so publish matching fallback top and brief meshes too.
            for generic_garment in ("bikini_top", "bikini_bottom"):
                generic_source = target_dir / (generic_garment + ".glb")
                if generic_source.is_file():
                    generic_target = asset_root.parent / ("female_" + generic_garment + ".glb")
                    generic_temporary = generic_target.with_suffix(".glb.tmp")
                    shutil.copy2(generic_source, generic_temporary)
                    generic_temporary.replace(generic_target)

        if opt.max_builds and attempted >= opt.max_builds:
            break

    summary = {"built": completed, "cached": skipped, "failed": failed, "attempted": attempted}
    write_json_atomic(work_dir / "batch-summary.json", summary)
    print("NPC_GARMENT_BATCH_SUMMARY", json.dumps(summary, sort_keys=True), flush=True)


if __name__ == "__main__":
    main()
