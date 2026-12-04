#!/usr/bin/env python3
"""Convert a Silverhart Ara profile wrapper into Ara's flat HumanParams JSON."""
from __future__ import annotations
import argparse, json
from pathlib import Path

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
    Path(args.output).write_text(json.dumps(params, indent=2) + "\\n", encoding="utf-8")
    print(f"ARA_PROFILE_FLATTENED name={params['name']!r} gender={actual_gender} hair={params['hair']!r} outfit={params['outfit']!r} top={params['top']!r} bottom={params['bottom']!r}")

if __name__ == "__main__":
    main()
