#!/usr/bin/env python3
"""Fetch/import the CC0 camp props used by Silverhart Saga.

Backpack: Tevy Canvas Backpack with Bedroll (pinned v1 GLB).
Cookware: Polytus Cookware (download the GLB ZIP from itch.io, then pass it
with --cookware-zip; itch.io's no-payment download flow is browser-mediated).
"""
from __future__ import annotations

import argparse
import shutil
import sys
import urllib.request
import zipfile
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]
CAMP_DIR = ROOT / "art" / "environment" / "camp"
COOKWARE_DIR = CAMP_DIR / "cookware"
BACKPACK_URL = "https://tevy.dev/models/canvas-backpack-bedroll/v1/lod0.glb"
BACKPACK_PATH = CAMP_DIR / "canvas_backpack_bedroll.glb"


def valid_glb(data: bytes) -> bool:
    return len(data) > 1024 and data[:4] == b"glTF"


def fetch_backpack() -> None:
    CAMP_DIR.mkdir(parents=True, exist_ok=True)
    if BACKPACK_PATH.exists() and valid_glb(BACKPACK_PATH.read_bytes()):
        print(f"Backpack already present: {BACKPACK_PATH.relative_to(ROOT)}")
        return
    request = urllib.request.Request(
        BACKPACK_URL,
        headers={"User-Agent": "SilverhartSagaCampAssetImporter/1.0"},
    )
    with urllib.request.urlopen(request, timeout=60) as response:
        data = response.read()
    if not valid_glb(data):
        raise RuntimeError("Tevy backpack download did not return a valid GLB file.")
    BACKPACK_PATH.write_bytes(data)
    print(f"Imported backpack: {BACKPACK_PATH.relative_to(ROOT)} ({len(data):,} bytes)")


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
            filename = PurePosixPath(info.filename.replace("\\\\", "/")).name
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
    print("Imported cookware models:")
    for path in imported:
        print(f"  {path.relative_to(ROOT)}")
    preferred = [p for p in imported if "skillet" in p.name.lower() or "frying" in p.name.lower()]
    if preferred:
        print(f"Runtime will select: {preferred[0].name}")
    else:
        print("No skillet/frying filename found; runtime will keep the temporary pan until a matching GLB is added.")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--cookware-zip",
        type=Path,
        help="Polytus Cookware-glb.zip downloaded from https://polytus.itch.io/cookware",
    )
    parser.add_argument("--skip-backpack", action="store_true", help="Do not fetch the Tevy backpack.")
    args = parser.parse_args()
    try:
        if not args.skip_backpack:
            fetch_backpack()
        if args.cookware_zip:
            import_cookware(args.cookware_zip.expanduser().resolve())
        else:
            print(
                "Cookware not imported yet. Download Cookware-glb.zip from "
                "https://polytus.itch.io/cookware (choose 'No thanks, just take me "
                "to the downloads'), then rerun with --cookware-zip <path>."
            )
    except Exception as exc:  # Keep a useful message for local setup failures.
        print(f"Camp asset import failed: {exc}", file=sys.stderr)
        return 1
    print("Done. Open the Godot project once so the GLBs are imported by the editor.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
