#!/usr/bin/env python3
"""Verify the repository-vendored Kenney Nature Kit models without networking."""
from __future__ import annotations
import hashlib
from pathlib import Path

ROOT = Path("art/environment/kenney_nature")
ASSETS = {
    "tree_oak.glb": "b136723ada4b5574b71f727120ab21fa579bf2fb",
    "tree_oak_fall.glb": "9ee679dd4dc02224a474eefd8a0f8f31cf937de3",
    "tree_default.glb": "13247443438a210c252d3324c511aba3cb3b392a",
    "tree_default_fall.glb": "8a514472fe5a76bb2fe3111b07d8cc8aabc4b747",
    "tree_pine_tall_a.glb": "b064580b04a93cea7cbb76f83dd880a55f530fed",
    "rock_large_a.glb": "40e1365a43b706bd78c2658b48b189c9a35f8923",
    "rock_large_d.glb": "0137c12d9b027702ec4a3c4ab089ce36e80d30cd",
    "plant_bush_detailed.glb": "e5279fa53adb3037ae93bbed23a0716322cae79a",
    "stump_round_detailed.glb": "df986a36c6d4423d9f8741424cf36f9f4140090a",
    "log_large.glb": "52e362e62522cc0b14d7102b5bdd4216935f5d3b",
    "flower_purple_a.glb": "9a102fdd587ba2c4c345e20ae1721e4753b556eb",
    "mushroom_red_group.glb": "2fe18326f55a4ba1f191e1a717518ef67647244b",
}
LICENSE_SHA = "87fde4aced091c6e191fc86388dc59d570e2562d"

def git_blob_sha(data: bytes) -> str:
    header = b"blob " + str(len(data)).encode("ascii") + b"\0"
    return hashlib.sha1(header + data).hexdigest()

def verify_file(name: str, expected_sha: str, *, glb: bool = True) -> None:
    path = ROOT / name
    if not path.is_file():
        raise SystemExit(f"Missing vendored Kenney asset: {path}")
    data = path.read_bytes()
    actual_sha = git_blob_sha(data)
    if actual_sha != expected_sha:
        raise SystemExit(f"Kenney asset checksum mismatch for {path}: expected {expected_sha}, got {actual_sha}")
    if glb and not data.startswith(b"glTF"):
        raise SystemExit(f"Invalid GLB header: {path}")

def main() -> None:
    for name, expected_sha in ASSETS.items():
        verify_file(name, expected_sha)
    verify_file("LICENSE.txt", LICENSE_SHA, glb=False)
    if not (ROOT / "ASSET_SOURCE.md").is_file():
        raise SystemExit(f"Missing asset provenance manifest: {ROOT / 'ASSET_SOURCE.md'}")
    print(f"Verified {len(ASSETS)} vendored Kenney Nature Kit GLB models and licence.")

if __name__ == "__main__":
    main()
