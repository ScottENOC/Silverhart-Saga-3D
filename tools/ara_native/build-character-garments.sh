#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "Usage: $0 --body-glb FILE --profile FILE --character-key KEY --display-name NAME --output-dir DIR [--bikini]" >&2
  exit 2
}

body_glb=""
profile=""
character_key=""
display_name=""
output_dir=""
include_bikini=0
include_bikini_top=0
include_bikini_bottom=0
skirt_length_cm="45"
rise=""
front_coverage=""
back_coverage=""
leg_cut=""
while (($#)); do
  case "$1" in
    --body-glb) body_glb="$2"; shift 2 ;;
    --profile) profile="$2"; shift 2 ;;
    --character-key) character_key="$2"; shift 2 ;;
    --display-name) display_name="$2"; shift 2 ;;
    --output-dir) output_dir="$2"; shift 2 ;;
    --bikini) include_bikini=1; shift ;;
    --bikini-top) include_bikini_top=1; shift ;;
    --bikini-bottom) include_bikini_bottom=1; shift ;;
    --skirt-length-cm) skirt_length_cm="$2"; shift 2 ;;
    --rise) rise="$2"; shift 2 ;;
    --front-coverage) front_coverage="$2"; shift 2 ;;
    --back-coverage) back_coverage="$2"; shift 2 ;;
    --leg-cut) leg_cut="$2"; shift 2 ;;
    *) usage ;;
  esac
done
[[ -n "$body_glb" && -n "$profile" && -n "$character_key" && -n "$display_name" && -n "$output_dir" ]] || usage
[[ "$skirt_length_cm" =~ ^([1-9][0-9]?|1[01][0-9]|120)(\.[0-9]+)?$ ]] || { echo "Invalid skirt length in cm: $skirt_length_cm" >&2; exit 2; }
[[ "$character_key" =~ ^[a-z0-9][a-z0-9-]*$ ]] || { echo "Invalid character key: $character_key" >&2; exit 2; }
body_glb="$(realpath "$body_glb")"
profile="$(realpath "$profile")"
mkdir -p "$output_dir"
output_dir="$(realpath "$output_dir")"
surface_raw="$output_dir/body-surface-raw.json.gz"
surface="$output_dir/body-surface.json.gz"

PYTHONPATH="/usr/lib/python3/dist-packages:${PYTHONPATH:-}" blender --background --python-exit-code 1 \
  --python tools/blender/export_ara_character_body_surface.py -- \
  --input-glb "$body_glb" --character-name "$display_name" \
  --output "$surface_raw" --report "$output_dir/body-surface-report.json"
"${GARMENT_PYTHON:-python3}" tools/garment_poc/patch_surface_holes.py "$surface_raw" "$surface"

# Each batch invocation builds exactly the requested garment family. The NPC
# cache runner invokes this script once per garment, so never prepend a skirt
# to a bikini-top request (a skirt failure must not mask the cup diagnostics).
garments=()
if [[ "$include_bikini" -eq 1 ]]; then
  garments+=(bikini skirt)
elif [[ "$include_bikini_top" -eq 1 ]]; then
  garments+=(bikini_top)
elif [[ "$include_bikini_bottom" -eq 1 ]]; then
  garments+=(bikini_bottom)
else
  garments+=(skirt)
fi
for garment in "${garments[@]}"; do
  garment_dir="$output_dir/$garment"
  mkdir -p "$garment_dir"
  generator_args=(--profile "$profile" --body-surface "$surface" --out "$garment_dir" --character-key "$character_key" --garment "$([[ "$garment" == "skirt" ]] && echo skirt || echo bikini)" --skirt-length-cm "$skirt_length_cm" --material jersey --color "#09090B" --accent "#17171C")
  case "$garment" in
    bikini_top) generator_args+=(--only-top); obj="$garment_dir/${character_key}_Ara_Bikini_Top.obj"; kind="bikini_top_only" ;;
    bikini_bottom) generator_args+=(--only-bottom --bottom-cut brief); obj="$garment_dir/${character_key}_Ara_Traditional_Briefs.obj"; kind="traditional_briefs_only" ;;
    bikini) obj="$garment_dir/${character_key}_Ara_Bikini.obj"; kind="bikini_set" ;;
    skirt) obj="$garment_dir/${character_key}_Silverhart_Skirt_${skirt_length_cm//./p}cm.obj"; kind="silverhart_skirt" ;;
  esac
  if [[ "$garment" == "bikini_bottom" ]]; then
    [[ -z "$rise" ]] || generator_args+=(--rise "$rise")
    [[ -z "$front_coverage" ]] || generator_args+=(--front-coverage "$front_coverage")
    [[ -z "$back_coverage" ]] || generator_args+=(--back-coverage "$back_coverage")
    [[ -z "$leg_cut" ]] || generator_args+=(--leg-cut "$leg_cut")
  fi
  (
    cd tools/ara_native
    npx tsx generate-ara-garment.ts "${generator_args[@]}"
  )
  test -s "$obj"
  "${GARMENT_PYTHON:-python3}" tools/garment_poc/clearance.py "$obj" "$surface"
  PYTHONPATH="/usr/lib/python3/dist-packages:${PYTHONPATH:-}" blender --background --python-exit-code 1 \
    --python tools/blender/attach_ara_character_garment.py -- \
    --input-glb "$body_glb" --garment-obj "$obj" \
    --generation-report "$garment_dir/generation-report.json" \
    --fit-data "$garment_dir/fit-data.json" \
    --output-glb "$garment_dir/${character_key}-${garment}-preview.glb" \
    --garment-only-glb "$garment_dir/${character_key}-${garment}-runtime.glb" \
    --report "$garment_dir/attachment-report.json" \
    --garment-name "${character_key}_${garment}_Garment" \
    --expected-kind "$kind"
  PYTHONPATH="/usr/lib/python3/dist-packages:${PYTHONPATH:-}" blender --background --python-exit-code 1 \
    --python tools/blender/render_ara_character_garment_review.py -- \
    --input-glb "$garment_dir/${character_key}-${garment}-preview.glb" \
    --garment-only-glb "$garment_dir/${character_key}-${garment}-runtime.glb" \
    --output-dir "$garment_dir/review" --character-key "$character_key"
done
