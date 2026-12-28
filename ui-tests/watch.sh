#!/bin/bash
# On the desktop: watch the GUI tests running on the dev server (view only).
# Usage: ui-tests/watch.sh [test-regex]   With a regex, also starts those tests, one at a time.
set -euo pipefail
DEV=${DEV:-dev}; R=/Data/kdenlive
command -v vncviewer >/dev/null || { echo "Install a viewer first: sudo apt install tigervnc-viewer" >&2; exit 1; }
PORT=${PORT:-5987}   # on this machine's loopback address only
trap 'kill $(jobs -p) 2>/dev/null' EXIT
ssh -N -o ExitOnForwardFailure=yes -L "127.0.0.1:$PORT:$R/build/ui-vnc.sock" "$DEV" 2>/dev/null &
run=
if [ $# -gt 0 ]; then ssh "$DEV" "JOBS=1 $R/ui.sh '$1'" & run=$!; fi
sleep 2
while :; do   # each test has its own screen, so reconnect as they come and go
  ssh "$DEV" test -S "$R/build/ui-vnc.sock" && vncviewer -viewonly -shared "127.0.0.1::$PORT" >/dev/null 2>&1 || true
  [ -z "$run" ] || kill -0 "$run" 2>/dev/null || break
  sleep 1
done
