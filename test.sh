#!/bin/bash
# Run the non-GUI tests: Kdenlive's unit tests, MLT's tests and the XML/metadata validators.
# Each Kdenlive test gets its own profile; no display is needed.
# Usage: ./test.sh [name-regex]     Logs: build/test-logs/<test>/log     Optional: JOBS=n
set -euo pipefail
ROOT=$(cd "$(dirname "$0")" && pwd)
export ROOT LOGS=$ROOT/build/test-logs
exec 9>"$ROOT/build/.lock"; flock -n 9 || { echo "Another build or test run is active" >&2; exit 1; }
. "$ROOT/test-env.sh"
rm -rf "$LOGS"; mkdir -p "$LOGS"

one() { # "suite<TAB>test name as ctest knows it"
  local suite=${1%%$'\t'*} t=${1#*$'\t'} r=0 n d reason
  n=${t//[^A-Za-z0-9_.-]/_}; [ "$suite" = kdenlive ] || n=$suite-$n
  d=$LOGS/$n; mkdir -p "$d"/{config,data,cache,run}; chmod 700 "$d/run"
  if [ "$suite" = metadata ]; then
    "$ROOT/mlt-metadata.sh" "$t" "$d" 2>&1 | tee "$d/log" | sed -u "s/^/[$n] /"; r=${PIPESTATUS[0]}
  elif [ "$suite" = check ]; then
    (cd "$ROOT/src/kdenlive" && python3 validate-xml-files.py --verbose --check-all) 2>&1 | tee "$d/log" | sed -u "s/^/[$n] /"; r=${PIPESTATUS[0]}
  else
    # ctest supplies the right command and working directory; run-local.sh supplies the environment
    "$ROOT/run-local.sh" --exec env XDG_CONFIG_HOME="$d/config" XDG_DATA_HOME="$d/data" \
      XDG_CACHE_HOME="$d/cache" XDG_RUNTIME_DIR="$d/run" QT_QPA_PLATFORM=offscreen \
      dbus-run-session -- ctest --test-dir "$ROOT/build/$suite-build" -R "^${t//[.+]/.}\$" --no-tests=error \
      --timeout 400 -V 2>&1 9>&- | tee "$d/log" | sed -u "s/^/[$n] /"; r=${PIPESTATUS[0]}
  fi
  reason=$(awk -F'\t' -v n="$n" '$1==n{print $2}' "$ROOT/known-failures.txt")
  if [ $r = 0 ]; then echo "PASS $n${reason:+ (listed as a known failure: remove it)}"
  elif [ -n "$reason" ]; then echo "KNOWN $n ($reason)"; else echo "FAIL $n"; fi | tee -a "$LOGS/results"
}
export -f one

# mlt-metadata.sh does the same job as MLT's kwalify:runtime tests, in seconds instead of minutes
{ printf 'check\txml-validator\n'
  printf 'metadata\t%s\n' filters transitions producers links consumers
  for s in mlt kdenlive; do ctest --test-dir "$ROOT/build/$s-build" -N | sed -n "s/^ *Test *#[0-9]*: /$s\t/p"; done | grep -v 'kwalify:runtime:'
} | grep -E -- "${1:-.}" >"$LOGS/list" || { echo "No tests match" >&2; exit 1; }
tr '\n' '\0' <"$LOGS/list" | xargs -0 -P "${JOBS:-$(free_cores 6)}" -I{} bash -c 'one "$1"' _ {}
grep -v '^PASS [^ ]*$' "$LOGS/results" || true
pass=$(grep -c ^PASS "$LOGS/results" || true); known=$(grep -c ^KNOWN "$LOGS/results" || true); total=$(wc -l <"$LOGS/list")
fail=$((total - pass - known))
echo "== Unit: $pass passed, $fail failed, $known known failures, of $total"
for n in $(sed -n 's/^FAIL //p' "$LOGS/results"); do
  echo "--- $n"; grep -aE -A8 'FAILED:|FAIL!|SIGSEGV|Timeout|[Ee]rror' "$LOGS/$n/log" | head -20 || true
done
[ "$fail" = 0 ]
