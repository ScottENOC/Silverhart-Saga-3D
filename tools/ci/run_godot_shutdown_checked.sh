#!/usr/bin/env bash
set -euo pipefail

if [[ $# -eq 0 ]]; then
  echo "Usage: run_godot_shutdown_checked.sh <godot command and arguments...>" >&2
  exit 2
fi

log_file="$(mktemp)"
trap 'rm -f "$log_file"' EXIT

"$@" 2>&1 | tee "$log_file"

if grep -Eq 'ObjectDB instances (were )?leaked at exit|resources still in use at exit|Leaked instance:|Resource still in use:' "$log_file"; then
  echo "::error::Godot reported retained ObjectDB instances or resources at shutdown." >&2
  exit 1
fi
