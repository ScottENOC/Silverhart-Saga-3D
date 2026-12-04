#!/usr/bin/env python3
"""Convert a Silverhart Ara profile wrapper into Ara's flat HumanParams JSON."""
from __future__ import annotations
import argparse, json
from pathlib import Path

# Values from PRESETS["The Adventurer"] at the pinned Ara source revision.
PRESETS = {
    "The Adventurer": {
        # Ara DEFAULT_PARAMS.seed is 1; profiles may override it explicitly.
        "seed": 1,
        "gender": 0, "age": 0.52, "muscle": 0.65, "weight": 0.38,
        "height": 0.58, "proportions": 0.85, "breastSize": 0.55,
        "african": 0.05, "asian": 0.05, "caucasian": 0.9,
        "hair": "braid01", "eyes": "brownlight", "eyebrows": "eyebrow010",
        "eyelashes": "eyelashes02", "outfit": "none", "top": "tank_top",
        "bottom": "cargo_shorts", "shoes": "combat_boots",
        "accessories": ["utility_belt"],
        "garmentStyles": {
            "tank_top": {"pattern": "solid", "color": "#3b6f73"},
            "cargo_shorts": {"pattern": "khaki", "color": "#8f7a55"},
        },
    }
}

def years_to_age(years: float) -> float:
    if years < 11:
        return ((years - 1) / 10) * 0.1875
    if years < 25:
        return 0.1875 + ((years - 11) / 14) * 0.3125
    return 0.5 + ((years - 25) / 65) * 0.5

def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--expect-gender", required=True, type=int, choices=(0, 1))
    args = parser.parse_args()
    source = json.loads(Path(args.input).read_text(encoding="utf-8"))
    if source.get("kind") != "ara-character" or not isinstance(source.get("params"), dict):
        raise SystemExit("Expected an Ara character profile wrapper with a params object")
    preset_name = source.get("preset")
    if preset_name not in PRESETS:
        raise SystemExit(f"Unsupported Ara preset {preset_name!r}; add its pinned values explicitly")
    # Convert the profile's explicit age before merging preset defaults. Otherwise
    # the preset's default age would mask ageYears and silently make every character 25.
    profile_params = dict(source["params"])
    if "age" not in profile_params and "ageYears" in profile_params:
        years = profile_params["ageYears"]
        if not isinstance(years, (int, float)) or not 1 <= years <= 90:
            raise SystemExit(f"Invalid ageYears value: {years!r}")
        profile_params["age"] = years_to_age(float(years))
    profile_params.pop("ageYears", None)
    # Silverhart profile params override the named Ara preset, just as the
    # profile format intends. Ara's CLI itself accepts only flat HumanParams.
    params = {**PRESETS[preset_name], **profile_params}
    actual_gender = params.get("gender")
    if actual_gender not in (0, 1) or actual_gender != args.expect_gender:
        raise SystemExit(f"Profile gender mismatch: expected {args.expect_gender}, got {actual_gender!r}")
    # Silverhart-only detail metadata is consumed after Ara exports the base mesh.
    params.pop("piercings", None)
    params.pop("tattoo_ink", None)
    required = ("name", "seed", "gender", "age", "muscle", "weight", "height",
                "proportions", "hair", "outfit", "top", "bottom", "shoes")
    missing = [key for key in required if key not in params]
    if missing:
        raise SystemExit("Profile is missing Ara HumanParams fields: " + ", ".join(missing))
    # These native companion builds deliberately start from an unclothed base.
    for key in ("outfit", "top", "jacket", "bottom", "shoes", "hat"):
        if params.get(key, "none") != "none":
            raise SystemExit(f"Expected an unclothed base; {key}={params.get(key)!r}")
    if params.get("underwear", False) is not False or params.get("accessories", []) != []:
        raise SystemExit("Expected underwear=false and no accessories for native base export")
    Path(args.output).parent.mkdir(parents=True, exist_ok=True)
    Path(args.output).write_text(json.dumps(params, indent=2) + "\n", encoding="utf-8")
    print(f"ARA_PROFILE_FLATTENED name={params['name']!r} gender={actual_gender} age={params['age']:.4f} hair={params['hair']!r} outfit={params['outfit']!r} top={params['top']!r} bottom={params['bottom']!r}")

if __name__ == "__main__":
    main()
