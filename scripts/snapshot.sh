#!/bin/zsh
# Usage: [SNAP_DELAY=s] scripts/snapshot.sh <out.png> <light|dark> <vault> [file]
# Launches a separate mdbk instance on <vault> (without touching the saved default
# vault or any running instance), writes a PNG of its window, then quits only it.
set -euo pipefail
cd "$(dirname "$0")/.."
out=$1 appearance=$2 vault=$3 file=${4:-}
rm -f "$out"
before=$(pgrep -f "build/mdbk.app/Contents/MacOS/mdbk" || true)
open -n -a "$PWD/build/mdbk.app" --env MDBK_SNAPSHOT="$out" --env MDBK_APPEARANCE="$appearance" \
  --env MDBK_VAULT="$vault" --env MDBK_SNAPSHOT_DELAY="${SNAP_DELAY:-1.5}" ${file:+"$file"}
for _ in {1..200}; do [[ -f $out ]] && break; sleep 0.1; done
sleep 0.3
for pid in $(pgrep -f "build/mdbk.app/Contents/MacOS/mdbk" || true); do
  [[ " ${before//$'\n'/ } " == *" $pid "* ]] || kill "$pid"
done
[[ -f $out ]] && echo "$out" || { echo "snapshot failed" >&2; exit 1; }
