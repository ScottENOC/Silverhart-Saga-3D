#!/usr/bin/env python3
"""Validate the generated Ara character pack before Godot imports/exports it."""
import json
import struct
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "data/characters/hollowmere_npcs.json"
ASSETS = ROOT / "art/characters/hollowmere"


def fail(message: str) -> None:
    raise SystemExit(f"Hollowmere Ara asset validation failed: {message}")


def _model_file(character_id: str, profile: dict, source_profile: dict) -> tuple[Path, bool]:
    """Resolve generated-pack models and explicitly authored external models."""
    external_model = str(source_profile.get("external_model", "")).strip()
    model_name = str(profile.get("model", "")).strip()

    if external_model:
        expected = external_model if external_model.startswith("res://") else f"res://{external_model}"
        if model_name != expected:
            fail(f"{character_id}: external model mismatch; expected {expected!r}, found {model_name!r}")
        relative = expected.removeprefix("res://")
        relative_path = PurePosixPath(relative)
        if relative_path.is_absolute() or ".." in relative_path.parts or "\\" in relative:
            fail(f"{character_id}: unsafe external model path {external_model!r}")
        return ROOT.joinpath(*relative_path.parts), True

    expected = f"{character_id}.glb"
    if model_name != expected:
        fail(f"{character_id}: unexpected generated model path {model_name!r}; expected {expected!r}")
    return ASSETS / expected, False


def main() -> None:
    source = json.loads(SOURCE.read_text(encoding="utf-8"))
    generated_path = ASSETS / "profiles.json"
    if not generated_path.is_file():
        fail("generated profiles.json is missing")
    generated = json.loads(generated_path.read_text(encoding="utf-8"))
    source_items = source.get("characters", [])
    expected = {item["id"] for item in source_items}
    source_by_id = {item["id"]: item for item in source_items}
    actual_items = generated.get("characters", [])
    actual = {item.get("id") for item in actual_items}
    if not expected:
        fail("source cast is empty")
    if len(expected) != len(source_items):
        fail("source cast contains duplicate character IDs")
    if len(actual) != len(actual_items):
        fail("generated profiles contain duplicate character IDs")
    if not any(item.get("id") == "player_avatar" and item.get("role") == "player avatar" for item in source_items):
        fail("generic Ara player avatar profile is missing")
    if len(actual_items) != len(expected) or actual != expected:
        fail(f"profile mismatch; missing={sorted(expected - actual)}, extra={sorted(actual - expected)}")

    for item in actual_items:
        character_id = item["id"]
        model, is_external = _model_file(character_id, item, source_by_id[character_id])
        if not model.is_file():
            fail(f"{character_id}: model file is missing at {model.relative_to(ROOT)}")
        data = model.read_bytes()
        if len(data) < 100_000:
            fail(f"{character_id}: model is suspiciously small ({len(data):,} bytes)")
        if len(data) < 12 or data[:4] != b"glTF":
            fail(f"{character_id}: file is not a GLB")
        version, declared_length = struct.unpack_from("<II", data, 4)
        if version != 2 or declared_length != len(data):
            fail(f"{character_id}: invalid GLB header (version={version}, declared={declared_length}, actual={len(data)})")
        if not is_external:
            params = ASSETS / f"{character_id}.params.json"
            if not params.is_file():
                fail(f"{character_id}: Ara parameter file is missing")

    print(f"Validated {len(actual_items)} Ara character GLBs and required parameter files for the complete Hollowmere cast.")


if __name__ == "__main__":
    main()
