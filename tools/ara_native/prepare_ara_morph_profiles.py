#!/usr/bin/env python3
"""Prepare neutral and single-parameter Ara exports for reusable body morphs.

The exported Ara profiles are the source of truth. Each variant changes exactly
one supported body parameter from a neutral female profile, so the Blender
stage can derive verified relative shape keys without guessing vertex identity.
"""
import argparse
import copy
import json
import re
from pathlib import Path

SCALAR_PARAMETERS = (
    ("age", "age", 0.5, 0.5, 1.0),
    ("muscle", "muscle", 0.0, 0.5, 1.0),
    ("weight", "weight", 0.0, 0.5, 1.0),
    ("height", "height", 0.0, 0.5, 1.0),
    ("proportions", "proportions", 0.0, 0.5, 1.0),
    ("breast_size", "breastSize", 0.0, 0.5, 1.0),
    ("breast_firmness", "breastFirmness", 0.0, 0.55, 1.0),
)

# These are body-shape modifiers actually used by the approved companion
# profiles. Face/head/ear modifiers are intentionally excluded from clothing.
BODY_MODIFIERS = (
    "stomach/stomach-tone",
    "buttocks/buttocks-volume",
    "hip/hip-scale-horiz",
    "hip/hip-scale-depth",
    "armslegs/upperarm-shoulder-muscle:decr|incr",
)


def slug(value):
    value = re.sub(r"[^a-z0-9]+", "_", value.lower()).strip("_")
    return re.sub(r"_+", "_", value)


def neutral_profile(source):
    profile = copy.deepcopy(source)
    params = profile.setdefault("params", {})
    if int(params.get("gender", 0)) != 0:
        raise ValueError("This first morph set must be generated from a female Ara profile")
    params.update({
        "name": "AraFemale_MorphNeutral",
        "seed": int(params.get("seed", 1)),
        "gender": 0,
        "age": 0.5,
        "muscle": 0.5,
        "weight": 0.5,
        "height": 0.5,
        "proportions": 0.5,
        "breastSize": 0.5,
        "breastFirmness": 0.55,
        "hair": "none",
        "eyebrows": "none",
        "eyelashes": "none",
        "outfit": "none",
        "top": "none",
        "jacket": "none",
        "bottom": "none",
        "underwear": False,
        "shoes": "none",
        "hat": "none",
        "accessories": [],
        "tattoos": [],
        "earrings": "none",
        "rig": "game",
        "faceBones": True,
        "animations": False,
        "faceShapes": False,
        "speechShapes": False,
        "teeth": "none",
        "tongue": False,
        "modifiers": {key: 0.0 for key in BODY_MODIFIERS},
    })
    profile.pop("character_details", None)
    return profile


def modifier_ranges(schema_path):
    schema = json.loads(Path(schema_path).read_text(encoding="utf-8"))
    try:
        catalogue = schema["properties"]["params"]["properties"]["modifiers"]["properties"]
    except KeyError as exc:
        raise ValueError(f"Ara schema has no modifier range catalogue: {exc}") from exc
    result = {}
    for modifier_id in BODY_MODIFIERS:
        spec = catalogue.get(modifier_id)
        if not isinstance(spec, dict):
            raise ValueError(f"Ara schema does not define required body modifier: {modifier_id}")
        minimum = float(spec["minimum"])
        maximum = float(spec["maximum"])
        if not minimum <= 0.0 <= maximum or minimum == maximum:
            raise ValueError(f"Modifier {modifier_id} does not support neutral value 0: [{minimum}, {maximum}]")
        result[modifier_id] = {"minimum": minimum, "maximum": maximum, "neutral": 0.0}
    return result


def prepare_profiles(source_path, output_dir, schema_path):
    source_path = Path(source_path)
    output_dir = Path(output_dir)
    ranges = modifier_ranges(schema_path)
    source = json.loads(source_path.read_text(encoding="utf-8"))
    base = neutral_profile(source)
    base_dir = output_dir / "base"
    base_dir.mkdir(parents=True, exist_ok=True)
    (base_dir / "profile.json").write_text(json.dumps(base, indent=2) + "\n", encoding="utf-8")

    variants = []
    specs = []
    for name, key, low, neutral, high in SCALAR_PARAMETERS:
        specs.append((f"ara_{name}_low", "scalar", key, low, neutral, low))
        specs.append((f"ara_{name}_high", "scalar", key, high, neutral, high))
    for key in BODY_MODIFIERS:
        name = "ara_mod_" + slug(key)
        limits = ranges[key]
        specs.append((name + "_low", "modifier", key, limits["minimum"], 0.0, limits["minimum"]))
        specs.append((name + "_high", "modifier", key, limits["maximum"], 0.0, limits["maximum"]))

    for morph_name, kind, parameter, value, neutral, _unused in specs:
        profile = copy.deepcopy(base)
        params = profile["params"]
        if kind == "scalar":
            params[parameter] = value
        else:
            params["modifiers"][parameter] = value
        params["name"] = "AraFemale_" + morph_name
        variant_dir = output_dir / "variants" / morph_name
        variant_dir.mkdir(parents=True, exist_ok=True)
        profile_path = variant_dir / "profile.json"
        profile_path.write_text(json.dumps(profile, indent=2) + "\n", encoding="utf-8")
        variants.append({
            "name": morph_name,
            "kind": kind,
            "parameter": parameter,
            "value": value,
            "neutral": neutral,
            "minimum": ranges[parameter]["minimum"] if kind == "modifier" else low,
            "maximum": ranges[parameter]["maximum"] if kind == "modifier" else high,
            "profile_path": str(profile_path),
            "anatomy_glb_path": str(variant_dir / "anatomy.glb"),
        })

    manifest = {
        "schema": 1,
        "source_profile": str(source_path),
        "base_profile": str(base_dir / "profile.json"),
        "base_anatomy_glb": str(base_dir / "anatomy.glb"),
        "coordinate_source": "Ara 3D Gen exports; same seed, gender, detail and anatomy pass",
        "variants": variants,
    }
    output_dir.mkdir(parents=True, exist_ok=True)
    manifest_path = output_dir / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    return manifest


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source-profile", required=True)
    parser.add_argument("--output-dir", required=True)
    parser.add_argument("--schema", required=True)
    options = parser.parse_args()
    manifest = prepare_profiles(options.source_profile, options.output_dir, options.schema)
    print(json.dumps({
        "base_profile": manifest["base_profile"],
        "base_anatomy_glb": manifest["base_anatomy_glb"],
        "variant_count": len(manifest["variants"]),
        "morph_names": [entry["name"] for entry in manifest["variants"]],
    }, indent=2))


if __name__ == "__main__":
    main()
