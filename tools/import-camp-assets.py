#!/usr/bin/env python3
"""Fetch/import the CC0 camp props used by Silverhart Saga.

The Tevy backpack source uses Meshopt compression and quantized attributes.
It is converted to an uncompressed GLB for Godot 4.7.2 compatibility.
Cookware: Innerscene cast-iron skillet (direct CC0 GLB download).
Optional: Polytus Cookware pack (download its GLB ZIP from itch.io and pass
with --cookware-zip).
"""
from __future__ import annotations

import argparse
import subprocess
import sys
import urllib.request
import zipfile
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]
CAMP_DIR = ROOT / "art" / "environment" / "camp"
COOKWARE_DIR = CAMP_DIR / "cookware"
BACKPACK_URL = "https://tevy.dev/models/canvas-backpack-bedroll/v1/lod0.glb"
SKILLET_URL = "https://www.innerscene.com/api/library/cast-iron-skillet-dd43d836/download"
BACKPACK_PATH = CAMP_DIR / "canvas_backpack_bedroll.glb"
SKILLET_PATH = COOKWARE_DIR / "cast-iron-skillet.glb"
CONVERTER_PATH = ROOT / "tools" / "convert-camp-glb.mjs"
GLTF_PACKAGES = [
    "@gltf-transform/core@4.5.1",
    "@gltf-transform/extensions@4.5.1",
    "@gltf-transform/functions@4.5.1",
    "meshoptimizer@0.23.0",
]


def valid_glb(data: bytes) -> bool:
    return len(data) > 1024 and data[:4] == b"glTF"


def download_glb(url: str, destination: Path, label: str) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    request = urllib.request.Request(
        url,
        headers={"User-Agent": "SilverhartSagaCampAssetImporter/1.0"},
    )
    with urllib.request.urlopen(request, timeout=60) as response:
        data = response.read()
    if not valid_glb(data):
        raise RuntimeError(f"{label} download did not return a valid GLB file.")
    destination.write_bytes(data)
    print(f"Downloaded {label}: {len(data):,} bytes")


def convert_backpack() -> None:
    source_path = CAMP_DIR / "canvas_backpack_bedroll_source.glb"
    download_glb(BACKPACK_URL, source_path, "Tevy backpack source")
    try:
        subprocess.run(
            [
                "npm", "install", "--no-save", "--package-lock=false",
                "--no-audit", "--no-fund", *GLTF_PACKAGES,
            ],
            cwd=ROOT,
            check=True,
        )
        subprocess.run(
            ["node", str(CONVERTER_PATH), str(source_path), str(BACKPACK_PATH)],
            cwd=ROOT,
            check=True,
        )
    finally:
        source_path.unlink(missing_ok=True)
    if not valid_glb(BACKPACK_PATH.read_bytes()):
        raise RuntimeError("Converted Tevy backpack is not a valid GLB.")


def import_cookware(zip_path: Path) -> None:
    if not zip_path.is_file():
        raise FileNotFoundError(f"Cookware ZIP not found: {zip_path}")
    COOKWARE_DIR.mkdir(parents=True, exist_ok=True)
    imported: list[Path] = []
    with zipfile.ZipFile(zip_path) as archive:
        for info in archive.infolist():
            if info.is_dir() or not info.filename.lower().endswith(".glb"):
                continue
            # Flatten archive paths; never trust paths embedded in the ZIP.
            filename = PurePosixPath(info.filename.replace("\\", "/")).name
            if not filename:
                continue
            data = archive.read(info)
            if not valid_glb(data):
                raise RuntimeError(f"Invalid GLB in cookware ZIP: {info.filename}")
            destination = COOKWARE_DIR / filename
            if destination.exists():
                destination = destination.with_name(f"{destination.stem}_imported{destination.suffix}")
            destination.write_bytes(data)
            imported.append(destination)
    if not imported:
        raise RuntimeError("No .glb files were found in the supplied cookware ZIP.")
    print("Imported optional Polytus cookware models:")
    for path in imported:
        print(f"  {path.relative_to(ROOT)}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--cookware-zip",
        type=Path,
        help="Optional Polytus Cookware-glb.zip downloaded from https://polytus.itch.io/cookware",
    )
    parser.add_argument("--skip-backpack", action="store_true", help="Do not fetch the Tevy backpack.")
    parser.add_argument("--skip-skillet", action="store_true", help="Do not fetch the Innerscene skillet.")
    args = parser.parse_args()
    try:
        if not args.skip_backpack:
            convert_backpack()
        if not args.skip_skillet:
            download_glb(SKILLET_URL, SKILLET_PATH, "Innerscene cast-iron skillet")
        if args.cookware_zip:
            import_cookware(args.cookware_zip.expanduser().resolve())
    except Exception as exc:  # Keep a useful message for local setup failures.
        print(f"Camp asset import failed: {exc}", file=sys.stderr)
        return 1
    print("Done. Open the Godot project once so the GLBs are imported by the editor.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
