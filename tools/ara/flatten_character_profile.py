#!/usr/bin/env python3
"""Validate and normalise a Silverhart Ara profile for the pinned Ara CLI."""
from __future__ import annotations
import argparse
import json
from pathlib import Path

def years_to_age(years: float) -> float:
    if years < 11:
        return ((years - 1.0) / 10.0) * 0.1875
    if years < 25:
        return 0.1875 + ((years - 11.0) / 14.0) * 0.3125
    return 0.5 + ((years - 25.0) / 65.0) * 0.5

def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--expect-gender", required=True, type=int, choices=(0, 1))
    args = parser.parse_args()
    source = json.loads(Path(args.input).read_text(encoding="utf-8"))
    if source.get("kind") != "ara-character" or not isinstance(source.get("params"), dict):
        raise SystemExit("Expected an Ara character profile wrapper with a params object")
    params = dict(source["params"])
    actual_gender = params.get("gender")
    if actual_gender not in (0, 1) or actual_gender != args.expect_gender:
        raise SystemExit(f"Profile gender mismatch: expected {args.expect_gender}, got {actual_gender!r}")
    if "age" not in params and "ageYears" in params:
        years = params.pop("ageYears")
        if not isinstance(years, (int, float)) or not 1 <= years <= 90:
            raise SystemExit(f"Invalid ageYears value: {years!r}")
        params["age"] = years_to_age(float(years))
    else:
        params.pop("ageYears", None)
    params.pop("piercings", None)
    params.pop("tattoo_ink", None)
    required = ("name", "seed", "gender", "age", "muscle", "weight", "height",
                "proportions", "hair", "outfit", "top", "bottom", "shoes")
    missing = [key for key in required if key not in params]
    if missing:
        raise SystemExit("Profile is missing Ara HumanParams fields: " + ", ".join(missing))
    for key in ("outfit", "top", "jacket", "bottom", "shoes", "hat"):
        if params.get(key, "none") != "none":
            raise SystemExit(f"Expected an unclothed base; {key}={params.get(key)!r}")
    if params.get("underwear", False) is not False or params.get("accessories", []) != []:
        raise SystemExit("Expected underwear=false and no accessories for native base export")
    export_profile = {"kind": "silverhart-ara-export", "preset": source.get("preset"), "params": params}
    target = Path(args.output)
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(json.dumps(export_profile, indent=2) + "\n", encoding="utf-8")
    print(f"ARA_PROFILE_VALIDATED name={params['name']!r} gender={actual_gender} age={params['age']:.5f} hair={params['hair']!r} outfit={params['outfit']!r} top={params['top']!r} bottom={params['bottom']!r}")

if __name__ == "__main__":
    main()
