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
skirt_length_cm="45"
while (($#)); do
  case "$1" in
    --body-glb) body_glb="$2"; shift 2 ;;
    --profile) profile="$2"; shift 2 ;;
    --character-key) character_key="$2"; shift 2 ;;
    --display-name) display_name="$2"; shift 2 ;;
    --output-dir) output_dir="$2"; shift 2 ;;
    --bikini) include_bikini=1; shift ;;
    --skirt-length-cm) skirt_length_cm="$2"; shift 2 ;;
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
surface="$output_dir/body-surface.json.gz"

blender --background --python-exit-code 1 \
  --python tools/blender/export_ara_character_body_surface.py -- \
  --input-glb "$body_glb" --character-name "$display_name" \
  --output "$surface" --report "$output_dir/body-surface-report.json"

garments=(skirt)
if [[ "$include_bikini" -eq 1 ]]; then garments=(bikini skirt); fi
for garment in "${garments[@]}"; do
  garment_dir="$output_dir/$garment"
  mkdir -p "$garment_dir"
  (
    cd tools/ara_native
    npx tsx generate-ara-garment.ts \
      --profile "$profile" --body-surface "$surface" \
      --out "$garment_dir" --character-key "$character_key" \
      --garment "$garment" --skirt-length-cm "$skirt_length_cm" --material jersey --color "#09090B" --accent "#17171C"
  )
  if [[ "$garment" == "bikini" ]]; then
    obj="$garment_dir/${character_key}_Ara_Bikini.obj"
    kind="bikini_set"
  else
    obj="$garment_dir/${character_key}_Silverhart_Skirt_${skirt_length_cm//./p}cm.obj"
    kind="silverhart_skirt"
  fi
  test -s "$obj"
  blender --background --python-exit-code 1 \
    --python tools/blender/attach_ara_character_garment.py -- \
    --input-glb "$body_glb" --garment-obj "$obj" \
    --generation-report "$garment_dir/generation-report.json" \
    --fit-data "$garment_dir/fit-data.json" \
    --output-glb "$garment_dir/${character_key}-${garment}-preview.glb" \
    --garment-only-glb "$garment_dir/${character_key}-${garment}-runtime.glb" \
    --report "$garment_dir/attachment-report.json" \
    --garment-name "${character_key}_${garment}_Garment" \
    --expected-kind "$kind"
  blender --background --python-exit-code 1 \
    --python tools/blender/render_ara_character_garment_review.py -- \
    --input-glb "$garment_dir/${character_key}-${garment}-preview.glb" \
    --garment-only-glb "$garment_dir/${character_key}-${garment}-runtime.glb" \
    --output-dir "$garment_dir/review"
done
