#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
log=$(mktemp)
pid=
cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; fi
  rm -f "$log"
}
trap cleanup EXIT
dist/Brewlane.app/Contents/MacOS/Brewlane --launch-smoke-test >"$log" 2>&1 &
pid=$!
for ((i=0;i<180;i++)); do
  if ! kill -0 "$pid" 2>/dev/null; then
    result=0
    wait "$pid" || result=$?
    pid=
    cat "$log"
    [[ "$result" == 0 ]]
    grep -Fx 'BREWLANE_LAUNCH_OK' "$log"
    exit 0
  fi
  sleep 1
done
cat "$log"
echo 'Brewlane launch smoke test timed out.' >&2
exit 1
