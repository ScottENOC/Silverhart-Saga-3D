#!/usr/bin/env bash
set -euo pipefail

mkdir -p artifacts/fresh-process-save-restore
LOG_DIR="artifacts/fresh-process-save-restore"
GODOT_BIN="${GODOT_BIN:-godot}"
SUMMARY="$LOG_DIR/process-summary.tsv"
: > "$SUMMARY"

run_phase() {
  local cycle="$1"
  local role="$2"
  local log="$LOG_DIR/cycle-${cycle}-${role}.log"
  echo "=== Fresh-process save/restore: cycle ${cycle}, ${role} ==="
  set +e
  timeout 900s "$GODOT_BIN" --headless --path . --script res://tests/fresh_process_save_restore_driver.gd -- --mode="${role}" --cycle="${cycle}" 2>&1 | tee "$log"
  local status=${PIPESTATUS[0]}
  set -e

  local pid
  pid=$(sed -nE "s/.*cycle=${cycle} role=${role} pid=([0-9]+).*/\\1/p" "$log" | head -n 1)
  if [[ -z "$pid" ]]; then
    echo "Could not establish ${role} process identity from ${log}" >&2
    return 1
  fi
  printf "%s\t%s\t%s\t%s\n" "$cycle" "$role" "$pid" "$status" >> "$SUMMARY"

  if [[ "$status" -ne 0 ]]; then
    echo "Godot ${role} process failed with exit code ${status}" >&2
    return "$status"
  fi
  if [[ "$role" == "writer" ]] && ! grep -q "\[FreshProcessSave\] cycle=${cycle} writer_saved" "$log"; then
    echo "Writer did not complete its production save assertions" >&2
    return 1
  fi
  if [[ "$role" == "reader" ]] && ! grep -q "\[FreshProcessSave\] cycle=${cycle} reader_restored" "$log"; then
    echo "Reader did not complete its fresh-process restore assertions" >&2
    return 1
  fi
  classify_diagnostics "$log" "$cycle" "$role"
}

BASELINE_BLOCKERS="$LOG_DIR/baseline-blockers.txt"
UNCLASSIFIED="$LOG_DIR/unclassified-diagnostics.txt"
CLASSIFICATIONS="$LOG_DIR/diagnostic-classifications.tsv"
: > "$BASELINE_BLOCKERS"
: > "$UNCLASSIFIED"
: > "$CLASSIFICATIONS"

classify_diagnostics() {
  local log="$1"
  local cycle="$2"
  local role="$3"
  local line
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    case "$line" in
      *"String formatting error: not all arguments converted during string formatting."*)
        printf "%s\t%s\tKNOWN_BASELINE\t#1061\t%s\n" "$cycle" "$role" "$line" >> "$CLASSIFICATIONS"
        ;;
      *"UVs are required to generate tangents."*)
        # Exact signature was observed on the clean dev baseline (run 51929185288).
        printf "%s\t%s\tKNOWN_BASELINE\tdev-baseline-51929185288\t%s\n" "$cycle" "$role" "$line" >> "$CLASSIFICATIONS"
        ;;
      *"Missing wearer-fitted Ara garment: character=companion_wren_talbot garment=combat_boots"*)
        printf "%s\t%s\tKNOWN_BLOCKER\t#1057\t%s\n" "$cycle" "$role" "$line" >> "$CLASSIFICATIONS"
        printf "Wren fitted combat_boots is still missing (#1057); real footwear acceptance remains blocked. Seen in cycle %s %s.\n" "$cycle" "$role" >> "$BASELINE_BLOCKERS"
        ;;
      *"ObjectDB instances were leaked at exit."*)
        printf "%s\t%s\tKNOWN_BASELINE\t#1056\t%s\n" "$cycle" "$role" "$line" >> "$CLASSIFICATIONS"
        ;;
      *"resources still in use at exit"*)
        printf "%s\t%s\tKNOWN_BASELINE\t#1056\t%s\n" "$cycle" "$role" "$line" >> "$CLASSIFICATIONS"
        ;;
      *"RID allocations of type"*"DummyTexture"*"were leaked at exit."*)
        printf "%s\t%s\tKNOWN_BASELINE\t#1056\t%s\n" "$cycle" "$role" "$line" >> "$CLASSIFICATIONS"
        ;;
      *)
        printf "%s\t%s\tUNCLASSIFIED\t%s\n" "$cycle" "$role" "$line" >> "$UNCLASSIFIED"
        ;;
    esac
  done < <(grep -E "SCRIPT ERROR:|Parse Error:|Failed to load script|Failed loading resource|ERROR:|WARNING: [0-9]+ ObjectDB instances were leaked at exit|ObjectDB instances were leaked|resources still in use|RID allocations" "$log" || true)

  if [[ -s "$UNCLASSIFIED" ]]; then
    echo "Unclassified engine diagnostics detected; see $UNCLASSIFIED" >&2
    return 1
  fi
}

for cycle in 1 2; do
  run_phase "$cycle" writer
  run_phase "$cycle" reader
  writer_pid=$(awk -F '\t' -v c="$cycle" '$1 == c && $2 == "writer" {print $3}' "$SUMMARY")
  reader_pid=$(awk -F '\t' -v c="$cycle" '$1 == c && $2 == "reader" {print $3}' "$SUMMARY")
  if [[ -z "$writer_pid" || -z "$reader_pid" || "$writer_pid" == "$reader_pid" ]]; then
    echo "Cycle ${cycle} did not prove distinct writer and reader processes." >&2
    exit 1
  fi
  echo "Cycle ${cycle}: writer PID ${writer_pid} exited before reader PID ${reader_pid} started."
done

echo "Two complete fresh-process campaign save/restore cycles passed."
if [[ -s "$BASELINE_BLOCKERS" ]]; then
  echo "Fresh-process roundtrip completed, but acceptance remains blocked by known unresolved integration dependencies:"
  cat "$BASELINE_BLOCKERS"
  exit 1
fi
echo "No known baseline blockers remain."
