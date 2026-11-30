#!/usr/bin/env python3
"""Build wearer-specific runtime garment assets for every authored NPC body.

Each garment is generated against that NPC's accepted GLB, not a gender proxy.
Female NPCs receive separate bikini-top and bikini-bottom assets; all NPCs
receive the configurable Silverhart skirt. The game resolves these assets by
the body model's filename stem.
"""
import argparse
import json
import shutil
import subprocess
import tempfile
from pathlib import Path


def load_json(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))


def write_profile(path: Path, params: dict):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps({"kind": "ara-character", "params": params}, indent=2) + "\n", encoding="utf-8")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--profiles", default="art/characters/hollowmere/profiles.json")
    parser.add_argument("--hollowmere-dir", default="art/characters/hollowmere")
    parser.add_argument("--companions-dir", default="art/characters/companions")
    parser.add_argument("--companion-profiles-dir", default="character-preview")
    parser.add_argument("--asset-root", default="art/characters/ara_runtime/garments/characters")
    parser.add_argument("--work-dir", default="build/all-npc-garments")
    parser.add_argument("--skirt-length-cm", default="45")
    parser.add_argument("--skip-existing", action="store_true")
    opt = parser.parse_args()

    root = Path.cwd()
    profiles_path = root / opt.profiles
    hollowmere_dir = root / opt.hollowmere_dir
    companions_dir = root / opt.companions_dir
    companion_profiles = root / opt.companion_profiles_dir
    asset_root = root / opt.asset_root
    work_dir = root / opt.work_dir
    builder = root / "tools/ara_native/build-character-garments.sh"

    entries = []
    # Generic runtime NPCs share these two Ara bases and vary through body
    # blend shapes. Their fitted garments receive the same morph targets, so
    # every procedural body slider moves the clothing with the body.
    for body_name, gender, label in [
        ("ara_player_female_body.glb", 0, "Generic female NPC base"),
        ("ara_player_male_body.glb", 1, "Generic male NPC base"),
    ]:
        entries.append({
            "key": Path(body_name).stem,
            "body": root / "art/characters/ara_runtime" / body_name,
            "params": {"name": label, "gender": gender, "muscle": 0.5, "weight": 0.5, "height": 0.5, "proportions": 0.5, "breasts": 0.5, "legs": 0.5},
            "name": label,
        })

    profile_data = load_json(profiles_path)
    for entry in profile_data.get("characters", []):
        if not isinstance(entry, dict) or not isinstance(entry.get("params"), dict):
            continue
        if entry.get("id") == "player_avatar" or entry.get("role") == "player":
            continue
        if entry.get("id") in {"wren_talbot", "ser_aldric_thorne"}:
            continue
        model_name = str(entry.get("model", "")).strip()
        if not model_name:
            raise RuntimeError("NPC profile has no model filename: " + str(entry.get("id")))
        garment_fit = entry.get("garment_fit", {})
        skirt_length = garment_fit.get("skirt_length_cm", entry.get("skirt_length_cm", entry["params"].get("skirt_length_cm", opt.skirt_length_cm)))
        entries.append({
            "key": Path(model_name).stem,
            "body": hollowmere_dir / model_name,
            "params": entry["params"],
            "name": str(entry.get("name", entry["params"].get("name", entry.get("id", model_name)))),
            "skirt_length_cm": str(skirt_length),
        })

    # Approved companion GLBs are the runtime bodies for these three identities.
    for profile_name, body_name, key in [
        ("wren-ara.json", "wren.glb", "wren"),
        ("aldric-ara.json", "aldric.glb", "aldric"),
        ("dagna-ara.json", "dagna.glb", "dagna"),
    ]:
        profile_path = companion_profiles / profile_name
        if not profile_path.is_file():
            raise FileNotFoundError("Missing approved companion profile: " + str(profile_path))
        profile = load_json(profile_path)
        entries.append({
            "key": key,
            "body": companions_dir / body_name,
            "params": profile.get("params", {}),
            "name": str(profile.get("params", {}).get("name", key)),
            "skirt_length_cm": {"wren": "45", "aldric": "70", "dagna": "55"}[key],
        })

    seen = set()
    for entry in entries:
        key = entry["key"].lower().replace("_", "-")
        if key in seen:
            raise RuntimeError("Duplicate runtime garment character key: " + key)
        seen.add(key)
        body = entry["body"]
        if not body.is_file():
            raise FileNotFoundError("Accepted NPC body GLB is missing: " + str(body))
        params = dict(entry["params"])
        params.setdefault("name", entry["name"])
        params.setdefault("gender", 0)
        profile_file = work_dir / "profiles" / (key + ".json")
        write_profile(profile_file, params)
        output_dir = work_dir / key
        target_dir = asset_root / key.replace("-", "_")
        target_dir.mkdir(parents=True, exist_ok=True)
        wanted = ["skirt.glb"]
        is_female = int(params.get("gender", 0)) != 1
        if is_female:
            wanted.extend(["bikini_top.glb", "bikini_bottom.glb"])
        if opt.skip_existing and all((target_dir / name).is_file() for name in wanted):
            print("SKIP", key, "all wearer-specific garment assets already exist")
            continue

        command = [
            "bash", str(builder),
            "--body-glb", str(body),
            "--profile", str(profile_file),
            "--character-key", key,
            "--display-name", entry["name"],
            "--output-dir", str(output_dir),
            "--skirt-length-cm", str(entry.get("skirt_length_cm", opt.skirt_length_cm)),
        ]
        if is_female:
            command.extend(["--bikini-top", "--bikini-bottom"])
        print("BUILD", key, "body=", body, "garments=", ",".join(wanted), flush=True)
        subprocess.run(command, cwd=root, check=True)

        source_map = {
            "skirt.glb": output_dir / "skirt" / (key + "-skirt-runtime.glb"),
            "bikini_top.glb": output_dir / "bikini_top" / (key + "-bikini_top-runtime.glb"),
            "bikini_bottom.glb": output_dir / "bikini_bottom" / (key + "-bikini_bottom-runtime.glb"),
        }
        for filename in wanted:
            source = source_map[filename]
            if not source.is_file() or source.stat().st_size < 1000:
                raise RuntimeError("Missing fitted runtime garment output: " + str(source))
            shutil.copy2(source, target_dir / filename)
        print("NPC_GARMENT_FIT_COMPLETE", key, str(target_dir), flush=True)


if __name__ == "__main__":
    main()
