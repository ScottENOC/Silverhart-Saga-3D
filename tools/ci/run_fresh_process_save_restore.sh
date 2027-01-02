#!/usr/bin/env bash
set -euo pipefail

GODOT_BIN="${GODOT_BIN:-godot}"
BASE_SHA="${BASE_SHA:-}"
if [[ -z "$BASE_SHA" ]]; then
  echo "BASE_SHA must identify the exact dev commit used for diagnostic comparison." >&2
  exit 2
fi

LOG_DIR="artifacts/fresh-process-save-restore"
mkdir -p "$LOG_DIR"
rm -rf "$BASELINE_DIR"
SUMMARY="$LOG_DIR/process-summary.tsv"
BASELINE_DIR="${RUNNER_TEMP:-/tmp}/silverhart-w5-dev-baseline-${GITHUB_RUN_ID:-local}"
: > "$SUMMARY"

cleanup() {
  set +e
  timeout 60s "$GODOT_BIN" --headless --path . --script res://tests/fresh_process_save_restore_driver.gd -- --mode=cleanup --cycle=2 >/dev/null 2>&1
  git worktree remove --force "$BASELINE_DIR" >/dev/null 2>&1
}
trap cleanup EXIT

git fetch origin "$BASE_SHA" --depth=1
git worktree add --detach "$BASELINE_DIR" "$BASE_SHA"
cp tests/fresh_process_save_restore_driver.gd "$BASELINE_DIR/tests/fresh_process_save_restore_driver.gd"

echo "Preparing exact-dev baseline at $BASE_SHA"
python "$BASELINE_DIR/tools/ci/fetch_kenney_nature_assets.py"
timeout 600s "$GODOT_BIN" --headless --editor --path "$BASELINE_DIR" --quit 2>&1 | tee "$LOG_DIR/baseline-import.log"
timeout 600s "$GODOT_BIN" --headless --editor --path . --quit 2>&1 | tee "$LOG_DIR/candidate-import.log"

run_phase() {
  local project_dir="$1"
  local label="$2"
  local cycle="$3"
  local role="$4"
  local log="$LOG_DIR/${label}-cycle-${cycle}-${role}.log"

  echo "=== Fresh-process save/restore: ${label}, cycle ${cycle}, ${role} ==="
  set +e
  timeout 3600s "$GODOT_BIN" --headless --path "$project_dir" --script res://tests/fresh_process_save_restore_driver.gd -- --mode="$role" --cycle="$cycle" 2>&1 | tee "$log"
  local status=${PIPESTATUS[0]}
  set -e

  local pid
  pid=$(sed -nE "s/.*cycle=${cycle} role=${role} pid=([0-9]+).*/\\1/p" "$log" | head -n 1)
  if [[ -z "$pid" ]]; then
    echo "Could not establish ${label} ${role} process identity from $log" >&2
    return 1
  fi
  printf "%s\t%s\t%s\t%s\t%s\n" "$label" "$cycle" "$role" "$pid" "$status" >> "$SUMMARY"
  if [[ "$status" -ne 0 ]]; then
    echo "Godot ${label} ${role} process failed with exit code $status" >&2
    return "$status"
  fi
  if [[ "$role" == "writer" ]] && ! grep -q "\\[FreshProcessSave\\] cycle=${cycle} writer_saved" "$log"; then
    echo "Writer did not complete its production save assertions." >&2
    return 1
  fi
  if [[ "$role" == "reader" ]] && ! grep -q "\\[FreshProcessSave\\] cycle=${cycle} reader_restored" "$log"; then
    echo "Reader did not complete its fresh-process restore assertions." >&2
    return 1
  fi
}

run_pair_set() {
  local project_dir="$1"
  local label="$2"
  for cycle in 1 2; do
    run_phase "$project_dir" "$label" "$cycle" writer
    run_phase "$project_dir" "$label" "$cycle" reader
    local writer_pid reader_pid
    writer_pid=$(grep -F "$label"$'\t'"$cycle"$'\twriter'$'\t' "$SUMMARY" | cut -f4)
    reader_pid=$(grep -F "$label"$'\t'"$cycle"$'\treader'$'\t' "$SUMMARY" | cut -f4)
    if [[ -z "$writer_pid" || -z "$reader_pid" || "$writer_pid" == "$reader_pid" ]]; then
      echo "${label} cycle ${cycle} did not prove distinct writer and reader processes." >&2
      return 1
    fi
    echo "${label} cycle ${cycle}: writer PID $writer_pid exited before reader PID $reader_pid started."
  done
}

# First establish what the exact dev baseline emits with the same acceptance
# driver. Candidate diagnostics are allowed only when the identical signature
# is present in these baseline logs; no historical hard-coded leak exemptions.
run_pair_set "$BASELINE_DIR" baseline
run_pair_set "." candidate

diagnostic_signatures() {
  { grep -hE "SCRIPT ERROR:|Parse Error:|Failed to load script|Failed loading resource|ERROR:|ObjectDB instances were leaked|resources still in use|RID allocations" "$@" 2>/dev/null || true; } \
    | sed -E 's/[0-9]+/<N>/g; s/^[[:space:]]+//; s/[[:space:]]+$//' \
    | sort -u
}

mapfile -t baseline_logs < <(find "$LOG_DIR" -maxdepth 1 -type f -name 'baseline-cycle-*.log' | sort)
mapfile -t candidate_logs < <(find "$LOG_DIR" -maxdepth 1 -type f -name 'candidate-cycle-*.log' | sort)
baseline_logs=("$LOG_DIR/baseline-import.log" "${baseline_logs[@]}")
candidate_logs=("$LOG_DIR/candidate-import.log" "${candidate_logs[@]}")
diagnostic_signatures "${baseline_logs[@]}" > "$LOG_DIR/baseline-diagnostic-signatures.txt"
diagnostic_signatures "${candidate_logs[@]}" > "$LOG_DIR/candidate-diagnostic-signatures.txt"

new_diagnostics="$LOG_DIR/new-diagnostics.txt"
: > "$new_diagnostics"
while IFS= read -r signature; do
  [[ -z "$signature" ]] && continue
  if ! grep -Fqx "$signature" "$LOG_DIR/baseline-diagnostic-signatures.txt"; then
    printf '%s\n' "$signature" >> "$new_diagnostics"
  fi
done < "$LOG_DIR/candidate-diagnostic-signatures.txt"

if [[ -s "$new_diagnostics" ]]; then
  echo "New engine/resource/leak diagnostics appeared relative to exact dev baseline $BASE_SHA:" >&2
  cat "$new_diagnostics" >&2
  exit 1
fi

echo "Two fresh-process writer/reader cycles passed on the exact-dev baseline and candidate."
echo "Candidate diagnostics match the exact-dev baseline; no new script/resource/material errors or leak signatures."
