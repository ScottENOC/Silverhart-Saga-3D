#!/usr/bin/env bash
set -euo pipefail

mkdir -p artifacts/fresh-process-save-restore
LOG_DIR="artifacts/fresh-process-save-restore"
GODOT_BIN="${GODOT_BIN:-godot}"

run_phase() {
  local cycle="$1"
  local role="$2"
  local log="$LOG_DIR/cycle-${cycle}-${role}.log"
  echo "=== Fresh-process save/restore: cycle ${cycle}, ${role} ==="
  set +e
  timeout 900s "$GODOT_BIN" --headless --path . --script res://tests/fresh_process_save_restore_driver.gd -- --mode="${role}" --cycle="${cycle}" 2>&1 | tee "$log"
  local status=${PIPESTATUS[0]}
  set -e
  if [[ "$status" -ne 0 ]]; then
    echo "Godot ${role} process failed with exit code ${status}" >&2
    return "$status"
  fi
  if ! grep -q "\[FreshProcessSave\].*role=" "$log" && [[ "$role" == "writer" ]]; then
    echo "Writer did not emit its startup marker" >&2
    return 1
  fi
  if grep -E "SCRIPT ERROR:|Parse Error:|Failed to load script|Failed loading resource|ERROR:|ObjectDB instances leaked|resources still in use|RID allocations" "$log"; then
    echo "Engine diagnostics detected in ${log}" >&2
    return 1
  fi
}

for cycle in 1 2; do
  run_phase "$cycle" writer
  run_phase "$cycle" reader
done

echo "Two complete fresh-process campaign save/restore cycles passed."
