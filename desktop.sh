#!/bin/bash
# On the desktop: fetch the latest build from the dev server and run it.
# Usage: ./desktop.sh [--build] [--test] [--no-run] [kdenlive args]
#   --build   build on the server first      --test   run all the tests there first
# Optional: DEV=hostname
set -euo pipefail
ROOT=$(cd "$(dirname "$0")" && pwd)
DEV=${DEV:-dev}
R=/Data/kdenlive   # same path on both machines: it is compiled into the build
[ "$ROOT" = "$R" ] || { echo "This must live in $R" >&2; exit 1; }
[ "$(hostname)" != "$(ssh "$DEV" hostname)" ] || { echo "Run this on the desktop, not on $DEV" >&2; exit 1; }
run=1
while [ $# -gt 0 ]; do
  case $1 in
    --build) ssh "$DEV" "$R/build.sh" ;;
    --test) ssh "$DEV" "$R/test-all.sh" || echo "== TESTS FAILED (see above); continuing with this build" >&2 ;;
    --no-run) run=0 ;;
    *) break ;;
  esac
  shift
done
if pgrep -f "^$R/build/prefix/bin/kdenlive" >/dev/null; then
  echo "The test build is still running; close it first" >&2; exit 1
fi
mkdir -p "$R/build/prefix"
rsync -a --delete "$DEV:$R/build/prefix/" "$R/build/prefix/"
echo "== Fetched $(cat "$R/build/prefix/BUILD")"
[ $run = 0 ] || exec "$R/run-local.sh" "$@"
