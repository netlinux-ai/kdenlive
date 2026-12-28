#!/bin/bash
# Run Kdenlive's test programs in parallel, each with its own profile, no display needed.
# Usage: ./test.sh [name-regex]     Logs: build/test-logs/<test>/log     Optional: JOBS=n
set -euo pipefail
ROOT=$(cd "$(dirname "$0")" && pwd)
export ROOT BD=$ROOT/build/kdenlive-build LOGS=$ROOT/build/test-logs
exec 9>"$ROOT/build/.lock"; flock -n 9 || { echo "Another build or test run is active" >&2; exit 1; }
rm -rf "$LOGS"; mkdir -p "$LOGS"

one() {
  local n=$1 d=$LOGS/$1 r=0 s=$SECONDS
  mkdir -p "$d"/{config,data,cache,run}; chmod 700 "$d/run"
  # ctest supplies the right command and working directory; run-local.sh supplies the environment
  "$ROOT/run-local.sh" --exec env XDG_CONFIG_HOME="$d/config" XDG_DATA_HOME="$d/data" \
    XDG_CACHE_HOME="$d/cache" XDG_RUNTIME_DIR="$d/run" QT_QPA_PLATFORM=offscreen \
    dbus-run-session -- ctest --test-dir "$BD" -R "^$n\$" --timeout 400 --output-on-failure \
    > "$d/log" 2>&1 9>&- || r=$?
  [ $r = 0 ] && echo "PASS $n" || echo "FAIL $n"
}
export -f one

ctest --test-dir "$BD" -N -R "${1:-.}" | sed -n 's/^ *Test *#[0-9]*: //p' > "$LOGS/list"
[ -s "$LOGS/list" ] || { echo "No tests match" >&2; exit 1; }
xargs -P "${JOBS:-6}" -I{} bash -c 'one "$1"' _ {} < "$LOGS/list" | tee "$LOGS/results"
pass=$(grep -c ^PASS "$LOGS/results" || true); total=$(wc -l < "$LOGS/list")
echo "== $pass of $total passed"
for n in $(sed -n 's/^FAIL //p' "$LOGS/results"); do
  echo "--- $n"; grep -aE -A8 'FAILED:|SIGSEGV|Timeout' "$LOGS/$n/log" | head -20 || true
done
[ "$pass" = "$total" ]
