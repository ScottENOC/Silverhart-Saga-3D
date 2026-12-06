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
skirt_top=""
skirt_hem_width=""
skirt_hem_depth=""
skirt_flare_start=""
skirt_flare_curve=""
skirt_ease=""
skirt_looseness=""
skirt_over="briefs"
skirt_slit_width=""
skirt_slit_left=""
skirt_slit_right=""
skirt_slit_front=""
skirt_slit_back=""
skirt_profile=""
skirt_opacity=""
under_garment_obj=""
rise=""
front_coverage=""
back_coverage=""
leg_cut=""
fabric_tension=""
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
    --skirt-top) skirt_top="$2"; shift 2 ;;
    --skirt-hem-width-cm) skirt_hem_width="$2"; shift 2 ;;
    --skirt-hem-depth-ratio) skirt_hem_depth="$2"; shift 2 ;;
    --skirt-flare-start) skirt_flare_start="$2"; shift 2 ;;
    --skirt-flare-curve) skirt_flare_curve="$2"; shift 2 ;;
    --skirt-ease-cm) skirt_ease="$2"; shift 2 ;;
    --skirt-looseness) skirt_looseness="$2"; shift 2 ;;
    --skirt-over) skirt_over="$2"; shift 2 ;;
    --skirt-slit-width-cm) skirt_slit_width="$2"; shift 2 ;;
    --skirt-slit-left) skirt_slit_left="$2"; shift 2 ;;
    --skirt-slit-right) skirt_slit_right="$2"; shift 2 ;;
    --skirt-slit-front) skirt_slit_front="$2"; shift 2 ;;
    --skirt-slit-back) skirt_slit_back="$2"; shift 2 ;;
    --skirt-profile) skirt_profile="$2"; shift 2 ;;
    --opacity) skirt_opacity="$2"; shift 2 ;;
    --under-garment-obj) under_garment_obj="$2"; shift 2 ;;
    --rise) rise="$2"; shift 2 ;;
    --front-coverage) front_coverage="$2"; shift 2 ;;
    --back-coverage) back_coverage="$2"; shift 2 ;;
    --leg-cut) leg_cut="$2"; shift 2 ;;
    --fabric-tension) fabric_tension="$2"; shift 2 ;;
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
  if [[ "$garment" == "skirt" ]]; then
    [[ -z "$skirt_top" ]] || generator_args+=(--skirt-top "$skirt_top")
    [[ -z "$skirt_hem_width" ]] || generator_args+=(--skirt-hem-width-cm "$skirt_hem_width")
    [[ -z "$skirt_hem_depth" ]] || generator_args+=(--skirt-hem-depth-ratio "$skirt_hem_depth")
    [[ -z "$skirt_flare_start" ]] || generator_args+=(--skirt-flare-start "$skirt_flare_start")
    [[ -z "$skirt_flare_curve" ]] || generator_args+=(--skirt-flare-curve "$skirt_flare_curve")
    [[ -z "$skirt_ease" ]] || generator_args+=(--skirt-ease-cm "$skirt_ease")
    [[ -z "$skirt_looseness" ]] || generator_args+=(--skirt-looseness "$skirt_looseness")
    [[ "$skirt_over" == "briefs" ]] || generator_args+=(--skirt-over "$skirt_over")
    [[ -z "$skirt_slit_width" ]] || generator_args+=(--skirt-slit-width-cm "$skirt_slit_width")
    [[ -z "$skirt_slit_left" ]] || generator_args+=(--skirt-slit-left "$skirt_slit_left")
    [[ -z "$skirt_slit_right" ]] || generator_args+=(--skirt-slit-right "$skirt_slit_right")
    [[ -z "$skirt_slit_front" ]] || generator_args+=(--skirt-slit-front "$skirt_slit_front")
    [[ -z "$skirt_slit_back" ]] || generator_args+=(--skirt-slit-back "$skirt_slit_back")
    [[ -z "$skirt_profile" ]] || generator_args+=(--skirt-profile "$skirt_profile")
    [[ -z "$skirt_opacity" ]] || generator_args+=(--opacity "$skirt_opacity")
  fi
  if [[ "$garment" == "bikini_bottom" ]]; then
    [[ -z "$rise" ]] || generator_args+=(--rise "$rise")
    [[ -z "$front_coverage" ]] || generator_args+=(--front-coverage "$front_coverage")
    [[ -z "$back_coverage" ]] || generator_args+=(--back-coverage "$back_coverage")
    [[ -z "$leg_cut" ]] || generator_args+=(--leg-cut "$leg_cut")
    [[ -z "$fabric_tension" ]] || generator_args+=(--fabric-tension "$fabric_tension")
  fi
  (
    cd tools/ara_native
    npx tsx generate-ara-garment.ts "${generator_args[@]}"
  )
  test -s "$obj"

  # A failed fit is still useful review material. Preserve the raw generated
  # pattern, run every clearance diagnostic without aborting, then export and
  # render the candidate. The final exit code remains non-zero so it can never
  # be mistaken for a production-ready garment.
  diagnostics_dir="$output_dir/diagnostics"
  mkdir -p "$diagnostics_dir"
  cp "$obj" "$diagnostics_dir/$character_key-$garment-pre-clearance.obj"
  checks_log="$diagnostics_dir/$character_key-$garment-fit-checks.log"
  : > "$checks_log"
  fit_failed=0
  clearance_tension="0.7"
  if [[ "$garment" == "bikini_bottom" && -n "$fabric_tension" ]]; then clearance_tension="$fabric_tension"; fi
  if [[ "$garment" == "skirt" && -n "$skirt_looseness" ]]; then clearance_tension="$skirt_looseness"; fi
  if "${GARMENT_PYTHON:-python3}" tools/garment_poc/clearance.py "$obj" "$surface" 0.0015 "$clearance_tension" >> "$checks_log" 2>&1; then
    echo "BODY_CLEARANCE=PASS" >> "$checks_log"
  else
    echo "BODY_CLEARANCE=FAIL (candidate retained for review)" >> "$checks_log"
    fit_failed=1
  fi
  if [[ "$garment" == "skirt" && "$skirt_over" == "briefs" ]]; then
    if [[ -n "$under_garment_obj" && -s "$under_garment_obj" ]]; then
      under_garment_obj="$(realpath "$under_garment_obj")"
      if "${GARMENT_PYTHON:-python3}" tools/garment_poc/clear_over.py "$obj" "$under_garment_obj" "$surface" >> "$checks_log" 2>&1; then
        echo "UNDER_GARMENT_CLEARANCE_PASS_1=PASS" >> "$checks_log"
      else
        echo "UNDER_GARMENT_CLEARANCE_PASS_1=FAIL" >> "$checks_log"
        fit_failed=1
      fi
      if "${GARMENT_PYTHON:-python3}" tools/garment_poc/clear_over.py "$obj" "$under_garment_obj" "$surface" >> "$checks_log" 2>&1; then
        echo "UNDER_GARMENT_CLEARANCE_PASS_2=PASS" >> "$checks_log"
      else
        echo "UNDER_GARMENT_CLEARANCE_PASS_2=FAIL" >> "$checks_log"
        fit_failed=1
      fi
      if "${GARMENT_PYTHON:-python3}" tools/garment_poc/check_pair.py "$obj" "$under_garment_obj" "$surface" "$character_key" >> "$checks_log" 2>&1; then
        echo "PAIR_CLEARANCE=PASS" >> "$checks_log"
      else
        echo "PAIR_CLEARANCE=FAIL (candidate retained for review)" >> "$checks_log"
        fit_failed=1
      fi
    else
      echo "PAIR_CLEARANCE=FAIL (missing under-garment OBJ)" >> "$checks_log"
      fit_failed=1
    fi
  fi
  cp "$obj" "$diagnostics_dir/$character_key-$garment-post-clearance.obj"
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
  cat "$checks_log"
  if [[ "$fit_failed" -ne 0 ]]; then
    echo "GARMENT_REVIEW_CANDIDATE_ONLY $character_key $garment: fit checks failed; preview and diagnostics were still exported."
    exit 1
  fi
done
