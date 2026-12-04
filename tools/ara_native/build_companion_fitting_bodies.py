#!/usr/bin/env python3
"""Prepare clean, wearer-matched body GLBs for garment fitting previews.

Wren's accepted companion GLB is retained, with her already-approved left
nipple piercing baked from the accepted Ara character-details profile.
Dagna's accepted body is used unchanged. Reyna and Mirabel are regenerated
from their exact accepted Ara profiles with outfit/underlayers disabled, so
Ara's clothing hide masks cannot leave missing skin beneath the preview garment.
No production character asset is overwritten.
"""
import hashlib, json, shutil, subprocess
from pathlib import Path

CASES = [
    ("reyna-fletcher", "reyna_fletcher", "Reyna Fletcher", "art/characters/hollowmere/reyna_fletcher.glb"),
    ("mirabel-quill", "mirabel_quill", "Mirabel Quill", "art/characters/hollowmere/mirabel_quill.glb"),
]

ARA_SOURCE_REPOSITORY = "https://github.com/olatunde85/3d-gen.git"
ARA_SOURCE_COMMIT = "b60b5bece6d383d2cbb7067fd50e7c8e68b5a395"
_PINNED_GENERATOR = None


def pinned_ara_generator():
    """Rebuild with the exact Ara source revision recorded by the accepted runtime manifest."""
    global _PINNED_GENERATOR
    if _PINNED_GENERATOR is not None:
        return _PINNED_GENERATOR
    generator = Path("/tmp") / f"silverhart-ara3dgen-{ARA_SOURCE_COMMIT}"
    if not (generator / ".git").is_dir():
        if generator.exists():
            shutil.rmtree(generator)
        subprocess.run([
            "git", "clone", "--filter=blob:none", "--no-checkout",
            ARA_SOURCE_REPOSITORY, str(generator),
        ], check=True)
    subprocess.run([
        "git", "-C", str(generator), "fetch", "--depth", "1", "origin", ARA_SOURCE_COMMIT,
    ], check=True)
    subprocess.run([
        "git", "-C", str(generator), "checkout", "--detach", ARA_SOURCE_COMMIT,
    ], check=True)
    if not (generator / "node_modules").is_dir():
        subprocess.run(["npm", "install", "--no-audit", "--no-fund"], cwd=generator, check=True)
    if not all((generator / "public" / "assets" / name).is_file() for name in ("catalog.json", "base.pack", "targets.pack")):
        setup_script = generator / "scripts" / "setup-assets.ts"
        setup_source = setup_script.read_text(encoding="utf-8")
        # Static fitting bodies do not need CMU motion-capture source downloads.
        setup_source = setup_source.replace(
            "await fetchMocap();",
            "log('Skipping optional motion-capture downloads for static fitting-body exports.');",
        )
        setup_script.write_text(setup_source, encoding="utf-8")
        subprocess.run(["npm", "run", "setup-assets"], cwd=generator, check=True)
    _PINNED_GENERATOR = generator
    return generator

def sha(path):
    h = hashlib.sha256()
    with Path(path).open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""): h.update(block)
    return h.hexdigest()

def glb_material_names(path):
    import struct
    data = Path(path).read_bytes()
    if data[:4] != b"glTF":
        raise RuntimeError(f"Not a GLB file: {path}")
    offset = 12
    while offset + 8 <= len(data):
        length, kind = struct.unpack_from("<II", data, offset)
        offset += 8
        chunk = data[offset:offset + length]
        offset += length
        if kind == 0x4E4F534A:
            document = json.loads(chunk.decode("utf-8").rstrip("\0 "))
            return [str(item.get("name", "")) for item in document.get("materials", [])]
    raise RuntimeError(f"GLB has no JSON chunk: {path}")

def run_surface(blender, body, out_dir, key):
    out_dir.mkdir(parents=True, exist_ok=True)
    surface = out_dir / f"{key}-body-surface.json.gz"
    report = out_dir / f"{key}-body-surface-report.json"
    subprocess.run([
        blender, "--background", "--python-exit-code", "1",
        "--python", "tools/blender/export_ara_character_body_surface.py", "--",
        "--input-glb", str(body), "--character-name", key,
        "--output", str(surface), "--report", str(report),
    ], check=True)
    return json.loads(report.read_text(encoding="utf-8"))

def export_naked_profile(root, key, character_id, display_name, source_glb, manifest, out):
    if manifest.get("generator_commit") != ARA_SOURCE_COMMIT:
        raise RuntimeError(
            f"Accepted profile generator commit {manifest.get('generator_commit')} does not match "
            f"the pinned Ara source {ARA_SOURCE_COMMIT}"
        )
    matches = [x for x in manifest.get("characters", []) if x.get("id") == character_id]
    if len(matches) != 1:
        raise RuntimeError(f"Expected one accepted profile for {character_id}; found {len(matches)}")
    accepted = matches[0]
    params = dict(accepted.get("params", {}))
    if params.get("gender") != 0:
        raise RuntimeError(f"{character_id} is not an accepted female profile")
    # The current Ara profile's age slider maps to years. Do not override
    # the under-18 underwear safeguard for a swimwear/underwear preview.
    age_value = float(params.get("age", 0.5))
    age_years = (
        1 + (age_value / 0.1875) * 10 if age_value < 0.1875
        else 11 + ((age_value - 0.1875) / 0.3125) * 14 if age_value < 0.5
        else 25 + ((age_value - 0.5) / 0.5) * 65
    )
    adult_confirmed = accepted.get("adult_status") == "adult"
    if age_years < 18 and not adult_confirmed:
        raise RuntimeError(
            f"{display_name}: accepted profile age maps to {age_years:.1f} years (<18) "
            "and has no authoritative adult_status metadata; no swimwear preview generated"
        )
    # Preserve every body/face/hair control; remove only garments and accessories
    # which can cause Ara to delete the underlying skin faces.
    # Map the legacy Hollowmere profile fields into the current Ara HumanParams
    # schema. Clothing-only legacy underTop/underBottom fields are removed;
    # breasts maps directly to breastSize. The old standalone legs slider has
    # no current equivalent, so record and drop it rather than guessing a morph.
    legacy_dropped = {}
    if "breasts" in params:
        params["breastSize"] = params.pop("breasts")
    if "legs" in params:
        legacy_dropped["legs"] = params.pop("legs")
    for legacy_key in ("underTop", "underBottom"):
        if legacy_key in params:
            legacy_dropped[legacy_key] = params.pop(legacy_key)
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
    # Do not shadow the character key: it names the generated profile and GLB.
    for param_key in list(params):
        if param_key not in allowed:
            legacy_dropped[param_key] = params.pop(param_key)
    params.update({
        "name": display_name,
        "outfit": "none", "top": "none", "jacket": "none", "bottom": "none",
        "underwear": False, "accessories": [], "shoes": "none", "hat": "none",
        "tattoos": [], "weapon": "none", "carry": "none",
    })
    params.pop("garmentStyles", None)
    detail = accepted.get("detail")
    if detail not in {"low", "medium", "high"}:
        detail = "high"
    params["detail"] = detail
    params["animations"] = False
    # Preserve the accepted 32-bit seed exactly; the pinned source export CLI
    # accepts HumanParams directly rather than the newer hosted wrapper schema.
    params["seed"] = int(params.get("seed", 1))
    profile = out / "profiles" / f"{key}-unclothed.json"
    profile.parent.mkdir(parents=True, exist_ok=True)
    profile.write_text(json.dumps({
        "$schema": "https://ara3dgen.com/schemas/character.v1.json",
        "kind": "ara-character", "version": 1, "preset": "The Adventurer",
        "params": params,
    }, indent=2) + "\n")
    direct_profile = out / "profiles" / f"{key}-unclothed-humanparams.json"
    direct_profile.write_text(json.dumps(params, indent=2) + "\n")
    generator = pinned_ara_generator()
    export_dir = out / "ara-export" / key
    if export_dir.exists(): shutil.rmtree(export_dir)
    export_dir.mkdir(parents=True)
    subprocess.run([
        "npm", "run", "export", "--",
        "--params", str(direct_profile), "--detail", str(detail),
        "--formats", "glb", "--out", str(export_dir),
    ], cwd=generator, check=True)
    candidates = sorted(export_dir.glob("*.glb"))
    if len(candidates) != 1 or candidates[0].stat().st_size < 100_000:
        raise RuntimeError(f"{key}: expected one substantial unclothed Ara GLB; found {candidates}")
    body = out / f"{key}-unclothed-raw.glb"
    shutil.copy2(candidates[0], body)
    return body, profile, source_glb, accepted, legacy_dropped

def main():
    import argparse
    p = argparse.ArgumentParser()
    p.add_argument("--output-dir", default="build/companion-fitting-bodies")
    opt = p.parse_args()
    root = Path.cwd()
    out = (root / opt.output_dir).resolve()
    out.mkdir(parents=True, exist_ok=True)
    blender = "blender"
    manifest = json.loads((root / "art/characters/hollowmere/profiles.json").read_text(encoding="utf-8"))
    results = {}
    failures = {}
    skipped = {}

    try:
        # Recreate Wren's approved piercing mesh on the accepted companion body.
        wren_source = root / "art/characters/companions/wren.glb"
        wren_profile = root / "character-preview/wren-ara.json"
        wren_body = out / "wren-with-approved-piercing.glb"
        subprocess.run([
            blender, "--background", "--python-exit-code", "1",
            "--python", "tools/blender/add_character_details.py", "--",
            "--input", str(wren_source), "--profile", str(wren_profile),
            "--output", str(wren_body),
        ], check=True)
        wren_report = run_surface(blender, wren_body, out / "reports", "wren")
        piercing_objects = wren_report.get("piercingObjects", [])
        if not any("Nipple_L" in name for name in piercing_objects):
            raise RuntimeError(f"Wren's approved left nipple barbell was not preserved: {piercing_objects}")
        results["wren"] = {
            "body_glb": str(wren_body.relative_to(out)), "body_sha256": sha(wren_body),
            "source_glb": str(wren_source.relative_to(root)), "source_sha256": sha(wren_source),
            "piercing_objects": piercing_objects, "body_surface_report": "reports/wren-body-surface-report.json",
        }
    except Exception as exc:
        failures["wren"] = str(exc)
        print("FITTING_BODY_FAILED wren", str(exc), flush=True)

    try:
        dagna = root / "art/characters/companions/dagna.glb"
        if not dagna.is_file(): raise RuntimeError("Accepted Dagna GLB is missing")
        shutil.copy2(dagna, out / "dagna-accepted.glb")
        dagna_report = run_surface(blender, out / "dagna-accepted.glb", out / "reports", "dagna")
        results["dagna"] = {
            "body_glb": "dagna-accepted.glb", "body_sha256": sha(out / "dagna-accepted.glb"),
            "source_glb": str(dagna.relative_to(root)), "source_sha256": sha(dagna),
            "piercing_objects": dagna_report.get("piercingObjects", []),
            "body_surface_report": "reports/dagna-body-surface-report.json",
        }
    except Exception as exc:
        failures["dagna"] = str(exc)
        print("FITTING_BODY_FAILED dagna", str(exc), flush=True)

    for key, character_id, name, body_rel in CASES:
        body = None
        joint_comparison_path = None
        try:
            source = root / body_rel
            if not source.is_file(): raise RuntimeError(f"Accepted {name} GLB is missing: {source}")
            original_report = run_surface(blender, source, out / "reports" / f"{key}-original", key + "-original")
            body, profile, _source, accepted, legacy_dropped = export_naked_profile(root, key, character_id, name, source, manifest, out)
            # Ara's direct GLB exporter can place the regenerated rig at a slightly
            # different scene origin. Align only a proven uniform translation from
            # corresponding armature landmarks; reject any non-rigid residual.
            alignment_report = out / "diagnostics" / f"{key}-origin-alignment.json"
            alignment_report.parent.mkdir(parents=True, exist_ok=True)
            aligned_body = out / f"{key}-unclothed.glb"
            subprocess.run([
                blender, "--background", "--python-exit-code", "1",
                "--python", "tools/blender/align_ara_character_body_origin.py", "--",
                "--reference", str(source), "--input", str(body),
                "--output", str(aligned_body), "--report", str(alignment_report),
            ], check=True)
            body = aligned_body
            naked_report = run_surface(blender, body, out / "reports", key)
            original_joints = original_report.get("jointPositions", {})
            naked_joints = naked_report.get("jointPositions", {})
            # Compare true armature landmarks only. The two chest-tail anchors
            # are surface-derived nipple estimates and are expected to improve
            # when Ara restores skin triangles previously hidden by clothing.
            shared = sorted(
                j for j in (set(original_joints) & set(naked_joints))
                if j not in {"chest.L____tail", "chest.R____tail"}
            )
            if len(shared) < 8:
                raise RuntimeError(f"{name}: too few matching rig landmarks to verify unclothed body")
            joint_delta_vectors = {
                j: [round((original_joints[j][axis] - naked_joints[j][axis]) * 10.0, 4) for axis in range(3)]
                for j in shared
            }
            joint_deltas = {j: sum(v * v for v in vector) ** 0.5 for j, vector in joint_delta_vectors.items()}
            max_joint = max(joint_deltas, key=joint_deltas.get)
            max_delta_cm = joint_deltas[max_joint]
            joint_comparison_path = out / "diagnostics" / f"{key}-joint-comparison.json"
            joint_comparison_path.parent.mkdir(parents=True, exist_ok=True)
            joint_comparison_path.write_text(json.dumps({
                "character": name,
                "accepted_source_glb": body_rel,
                "accepted_joint_positions_dm": original_joints,
                "regenerated_joint_positions_dm": naked_joints,
                "joint_delta_vectors_cm": joint_delta_vectors,
                "joint_delta_distances_cm": joint_deltas,
                "max_joint": max_joint,
                "max_joint_delta_cm": max_delta_cm,
                "accepted_surface_report": f"reports/{key}-original/body-surface-report.json",
                "regenerated_surface_report": f"reports/{key}-body-surface-report.json",
            }, indent=2) + "\\n")
            if max_delta_cm > 0.25:
                largest = sorted(joint_deltas.items(), key=lambda item: item[1], reverse=True)[:5]
                largest_detail = {
                    joint: {"distance_cm": round(delta, 4), "vector_cm": joint_delta_vectors[joint]}
                    for joint, delta in largest
                }
                raise RuntimeError(
                    f"{name}: unclothed Ara rebuild changed accepted rig landmarks by {max_delta_cm:.3f} cm "
                    f"at {max_joint}; largest_deltas={json.dumps(largest_detail, sort_keys=True)}"
                )
            original_skin = int(original_report.get("skinVertexCount", 0))
            unclothed_skin = int(naked_report.get("skinVertexCount", 0))
            if unclothed_skin <= original_skin:
                raise RuntimeError(
                    f"{name}: unclothed rebuild did not restore additional skin surface "
                    f"(accepted={original_skin}, unclothed={unclothed_skin})"
                )
            material_names = glb_material_names(body)
            forbidden = ("tunic", "trousers", "briefs", "pants", "shirt", "fatigue", "sandal", "jacket", "skirt", "wrapper", "dress")
            remaining_clothing = [
                material for material in material_names
                if material.lower() in {"bra", "ara_bra", "underwear_bra"}
                or any(token in material.lower() for token in forbidden)
            ]
            if remaining_clothing:
                raise RuntimeError(f"{name}: Ara unclothed GLB still contains clothing materials: {remaining_clothing}")
            results[key] = {
                "body_glb": str(body.relative_to(out)), "body_sha256": sha(body),
                "source_glb": body_rel, "source_sha256": sha(source),
                "profile": str(profile.relative_to(out)), "profile_sha256": sha(profile),
                "accepted_ara_seed": json.loads(profile.read_text())["params"]["seed"],
                "accepted_profile_generator_commit": manifest.get("generator_commit"),
                "unclothed_body_generator": f"olatunde85/3d-gen@{ARA_SOURCE_COMMIT}",
                "detail": json.loads(profile.read_text())["params"]["detail"],
            "unsupported_legacy_params_dropped": legacy_dropped,
                "matching_joint_count": len(shared),
            "excluded_surface_derived_landmarks": ["chest.L____tail", "chest.R____tail"],
            "max_joint_delta_cm": round(max_delta_cm, 4),
                "accepted_skin_vertex_count": original_skin,
                "unclothed_skin_vertex_count": unclothed_skin,
                "skin_surface_vertex_gain": unclothed_skin - original_skin,
                "remaining_clothing_materials": remaining_clothing,
                "piercing_objects": naked_report.get("piercingObjects", []),
                "body_surface_report": f"reports/{key}-body-surface-report.json",
            }
        except Exception as exc:
            # Never leave a rejected body at the accepted output path. Preserve
            # it separately with the full joint comparison so we can diagnose
            # the rig delta without allowing garment fitting to consume it.
            rejected_body = out / f"{key}-unclothed.glb"
            diagnostic_body = None
            raw_body = out / f"{key}-unclothed-raw.glb"
            if rejected_body.exists() or raw_body.exists():
                diagnostic_dir = out / "diagnostics"
                diagnostic_dir.mkdir(parents=True, exist_ok=True)
                rejected_source = rejected_body if rejected_body.exists() else raw_body
                diagnostic_body = diagnostic_dir / f"{key}-unclothed-rejected.glb"
                shutil.move(str(rejected_source), str(diagnostic_body))
                if raw_body.exists():
                    raw_body.unlink()
            if "no bikini/underwear preview generated" in str(exc):
                skipped[key] = str(exc)
                print("FITTING_BODY_SKIPPED", key, str(exc), flush=True)
            else:
                failure = {"error": str(exc)}
                if diagnostic_body is not None:
                    failure["diagnostic_body_glb"] = str(diagnostic_body.relative_to(out))
                if joint_comparison_path is not None and joint_comparison_path.is_file():
                    failure["joint_comparison_report"] = str(joint_comparison_path.relative_to(out))
                failures[key] = failure
                print("FITTING_BODY_FAILED", key, str(exc), flush=True)

    report = {
        "schema": 1, "kind": "clean_companion_garment_fitting_bodies",
        "production_assets_modified": False,
        "preview_policy": "accepted body proportions with Ara outfit/underlayers removed; retain skin, hair, rig and authored piercings",
        "characters": results,
        "failures": failures,
        "skipped": skipped,
    }
    (out / "companion-fitting-bodies-report.json").write_text(json.dumps(report, indent=2) + "\n")
    print("COMPANION_FITTING_BODIES_SUMMARY", json.dumps({"successes": sorted(results), "failures": failures, "skipped": skipped}, sort_keys=True))

if __name__ == "__main__": main()
