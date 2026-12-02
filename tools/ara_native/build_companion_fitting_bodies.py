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

def sha(path):
    h = hashlib.sha256()
    with Path(path).open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""): h.update(block)
    return h.hexdigest()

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
    matches = [x for x in manifest.get("characters", []) if x.get("id") == character_id]
    if len(matches) != 1:
        raise RuntimeError(f"Expected one accepted profile for {character_id}; found {len(matches)}")
    accepted = matches[0]
    params = dict(accepted.get("params", {}))
    if params.get("gender") != 0:
        raise RuntimeError(f"{character_id} is not an accepted female profile")
    # Preserve every body/face/hair control; remove only garments and accessories
    # which can cause Ara to delete the underlying skin faces.
    params.update({
        "name": display_name,
        "outfit": "none", "top": "none", "underTop": "none",
        "underBottom": "none", "jacket": "none", "bottom": "none",
        "underwear": False, "accessories": [], "shoes": "none", "hat": "none",
        "tattoos": [], "weapon": "none", "carry": "none",
    })
    params.pop("garmentStyles", None)
    profile = out / "profiles" / f"{key}-unclothed.json"
    profile.parent.mkdir(parents=True, exist_ok=True)
    profile.write_text(json.dumps({"kind": "ara-character", "params": params}, indent=2) + "\n")
    export_dir = out / "ara-export" / key
    if export_dir.exists(): shutil.rmtree(export_dir)
    export_dir.mkdir(parents=True)
    detail = accepted.get("detail", params.get("detail", "high"))
    subprocess.run([
        "npx", "--yes", "ara3d@latest", "export",
        "--params", str(profile), "--detail", str(detail),
        "--no-animations", "--formats", "glb", "--out", str(export_dir),
    ], cwd=root, check=True)
    candidates = sorted(export_dir.glob("*.glb"))
    if len(candidates) != 1 or candidates[0].stat().st_size < 100_000:
        raise RuntimeError(f"{key}: expected one substantial unclothed Ara GLB; found {candidates}")
    body = out / f"{key}-unclothed.glb"
    shutil.copy2(candidates[0], body)
    return body, profile, source_glb, accepted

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

    for key, character_id, name, body_rel in CASES:
        source = root / body_rel
        if not source.is_file(): raise RuntimeError(f"Accepted {name} GLB is missing: {source}")
        original_report = run_surface(blender, source, out / "reports" / f"{key}-original", key + "-original")
        body, profile, _source, accepted = export_naked_profile(root, key, character_id, name, source, manifest, out)
        naked_report = run_surface(blender, body, out / "reports", key)
        original_joints = original_report.get("jointPositions", {})
        naked_joints = naked_report.get("jointPositions", {})
        shared = sorted(set(original_joints) & set(naked_joints))
        if len(shared) < 8:
            raise RuntimeError(f"{name}: too few matching rig landmarks to verify unclothed body")
        max_delta_cm = max(
            (sum((original_joints[j][axis] - naked_joints[j][axis]) ** 2 for axis in range(3)) ** 0.5 * 10.0)
            for j in shared
        )
        if max_delta_cm > 0.25:
            raise RuntimeError(f"{name}: unclothed Ara rebuild changed accepted rig landmarks by {max_delta_cm:.3f} cm")
        results[key] = {
            "body_glb": str(body.relative_to(out)), "body_sha256": sha(body),
            "source_glb": body_rel, "source_sha256": sha(source),
            "profile": str(profile.relative_to(out)), "profile_sha256": sha(profile),
            "generator_commit": manifest.get("generator_commit"),
            "detail": accepted.get("detail", "high"),
            "matching_joint_count": len(shared), "max_joint_delta_cm": round(max_delta_cm, 4),
            "accepted_skin_vertex_count": original_report.get("skinVertexCount"),
            "unclothed_skin_vertex_count": naked_report.get("skinVertexCount"),
            "piercing_objects": naked_report.get("piercingObjects", []),
            "body_surface_report": f"reports/{key}-body-surface-report.json",
        }

    report = {
        "schema": 1, "kind": "clean_companion_garment_fitting_bodies",
        "production_assets_modified": False,
        "preview_policy": "accepted body proportions with Ara outfit/underlayers removed; retain skin, hair, rig and authored piercings",
        "characters": results,
    }
    (out / "companion-fitting-bodies-report.json").write_text(json.dumps(report, indent=2) + "\n")
    print("COMPANION_FITTING_BODIES_READY", json.dumps(report, sort_keys=True))

if __name__ == "__main__": main()
