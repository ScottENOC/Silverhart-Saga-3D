#!/usr/bin/env bash
set -euo pipefail

# Build the first shared garment library against the accepted canonical female
# player body. The source body is never modified; all outputs are staged under
# build/ and are not copied into runtime assets by this script.

ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"

body_glb="art/characters/ara_runtime/ara_player_female_body.glb"
source_profile="character-preview/wren-ara.json"
output_dir="build/canonical-female-garments"
character_key="canonical-female"
display_name="Silverhart Canonical Female"
skirt_length_cm="${SKIRT_LENGTH_CM:-45}"

while (($#)); do
  case "$1" in
    --body-glb) body_glb="$2"; shift 2 ;;
    --profile) source_profile="$2"; shift 2 ;;
    --output-dir) output_dir="$2"; shift 2 ;;
    --character-key) character_key="$2"; shift 2 ;;
    --display-name) display_name="$2"; shift 2 ;;
    --skirt-length-cm) skirt_length_cm="$2"; shift 2 ;;
    *) echo "Unknown argument: $1" >&2; exit 2 ;;
  esac
done

[[ -s "$body_glb" ]] || { echo "Canonical body GLB not found: $body_glb" >&2; exit 1; }
[[ -s "$source_profile" ]] || { echo "Ara source profile not found: $source_profile" >&2; exit 1; }
[[ "$character_key" =~ ^[a-z0-9][a-z0-9-]*$ ]] || { echo "Invalid character key: $character_key" >&2; exit 2; }
[[ "$skirt_length_cm" =~ ^([1-9][0-9]?|1[01][0-9]|120)(\.[0-9]+)?$ ]] || { echo "Invalid skirt length in cm: $skirt_length_cm" >&2; exit 2; }

mkdir -p "$output_dir"
body_glb="$(realpath "$body_glb")"
source_profile="$(realpath "$source_profile")"
output_dir="$(realpath "$output_dir")"
neutral_profile="$output_dir/canonical-female-profile.json"

# Derive the neutral garment-generation profile from the existing Ara schema.
# The fitted surface always comes from ara_player_female_body.glb; this profile
# only selects the female pattern family and neutral generator options.
python3 - "$source_profile" "$neutral_profile" "$display_name" <<'PY'
import copy, json, sys
from pathlib import Path
source = json.loads(Path(sys.argv[1]).read_text())
if source.get("kind") != "ara-character" or not isinstance(source.get("params"), dict):
    raise SystemExit("Expected an Ara character profile with params")
profile = copy.deepcopy(source)
p = profile["params"]
p.update({
    "name": sys.argv[3],
    "gender": 0,
    "ageYears": 30,
    "muscle": 0.5,
    "weight": 0.5,
    "height": 0.5,
    "proportions": 0.5,
    "breastSize": 0.5,
    "breastFirmness": 0.5,
    "hair": "none", "facialHair": "none",
    "outfit": "none", "top": "none", "jacket": "none",
    "bottom": "none", "underwear": False,
    "accessories": [], "shoes": "none", "hat": "none",
    "tattoos": [], "earrings": "none",
    "modifiers": {},
})
profile.pop("character_details", None)
Path(sys.argv[2]).write_text(json.dumps(profile, indent=2) + "\n")
PY

build_one() {
  local name="$1"
  shift
  bash tools/ara_native/build-character-garments.sh \
    --body-glb "$body_glb" \
    --profile "$neutral_profile" \
    --character-key "$character_key" \
    --display-name "$display_name" \
    --output-dir "$output_dir/$name" --skip-review "$@"
}

# Generate each garment independently so a failure in one does not obscure
# diagnostics from another. Use the intended cheeky bikini cut with side ties, not traditional briefs.
build_one bikini-top --bikini-top
build_one bikini-bottom --bikini-bottom --bottom-cut string
build_one skirt --skirt-length-cm "$skirt_length_cm"

python3 - "$body_glb" "$neutral_profile" "$output_dir" "$character_key" <<'PY'
import hashlib, json, sys
from pathlib import Path
body = Path(sys.argv[1])
profile = Path(sys.argv[2])
out = Path(sys.argv[3])
key = sys.argv[4]
def sha(path):
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()
garments = {}
for name, file_kind, folder in (("bikini_top", "bikini_top", out / "bikini-top" / "bikini_top"),
                                ("bikini_bottom", "bikini_bottom", out / "bikini-bottom" / "bikini_bottom"),
                                ("skirt", "skirt", out / "skirt" / "skirt")):
    report = folder / "attachment-report.json"
    generation_report = folder / "generation-report.json"
    runtime_path = folder / f"{key}-{file_kind}-runtime.glb"
    if not report.is_file() or not generation_report.is_file() or not runtime_path.is_file():
        raise SystemExit(f"Missing generated garment output for {name}: {folder}")
    if name == "bikini_bottom":
        generation = json.loads(generation_report.read_text())
        if generation.get("bottomCut") != "string":
            raise SystemExit("Canonical bikini bottom must use the string cut, not traditional briefs")
    garments[name] = {
        "runtime_glb": str(runtime_path.relative_to(out)),
        "runtime_sha256": sha(runtime_path),
        "attachment_report": str(report.relative_to(out)),
        "attachment": json.loads(report.read_text()),
    }
manifest = {
    "schema": 1,
    "kind": "canonical_shared_garment_build",
    "character_key": key,
    "body_glb": str(body),
    "body_sha256": sha(body),
    "neutral_profile": str(profile.relative_to(out)),
    "neutral_profile_sha256": sha(profile),
    "garments": garments,
    "runtime_assets_published": False,
}
(out / "shared-garment-build-report.json").write_text(json.dumps(manifest, indent=2) + chr(10))
print(json.dumps(manifest, indent=2))
PY
