#!/bin/bash
# Run the GUI tests on the dev server, each in its own private Xvnc desktop.
# Usage: ./ui.sh [name-regex]     Optional: JOBS=n (default 1-3 depending on load; use 1 when watching)
# Results: build/ui/<test>/ holds output.txt, app.log and, on failure, failure.png
set -euo pipefail
ROOT=$(cd "$(dirname "$0")" && pwd); export ROOT
export OUT=$ROOT/build/ui PYTHONDONTWRITEBYTECODE=1
cd "$ROOT"
[ -x build/prefix/bin/kdenlive ] || { echo "Build first: ./build.sh" >&2; exit 1; }
exec 9>build/.lock; flock -n 9 || { echo "Another build or test run is active" >&2; exit 1; }
if [ ! -d build/ui-venv ]; then
  /usr/bin/python3 -m venv --system-site-packages build/ui-venv
  build/ui-venv/bin/pip install "Appium-Python-Client==4.5.1" "selenium==4.29.0"
fi
# KDE's test driver, at the version these tests were last run with
if [ ! -d src/selenium-webdriver-at-spi ]; then
  git clone https://invent.kde.org/sdk/selenium-webdriver-at-spi.git src/selenium-webdriver-at-spi
  git -C src/selenium-webdriver-at-spi checkout -q 7048cac5621190d4e6aae3f68d71f87caccd8b5a
fi
. "$ROOT/test-env.sh"
rm -rf "$OUT"; mkdir -p "$OUT"

one() {
  local id=$1 name rc=0 start reason verdict cmd
  name=${id##*::}; local d=$OUT/$name; mkdir -p "$d"
  start=$SECONDS
  if ! wait_for_memory 3; then rc=1
  elif [[ $id == upstream-* ]]; then
    UI_TIMEOUT=550 timeout 600 "$ROOT/ui-tests/session.sh" "$d" "$ROOT/ui-tests/upstream.sh" "${id#upstream-}" 2>&1 9>&- | tee "$d/output.txt" | sed -u "s/^/[$name] /"; rc=${PIPESTATUS[0]}
  else
    timeout 600 "$ROOT/ui-tests/session.sh" "$d" /usr/bin/python3 -m pytest -v -s -p no:cacheprovider --tb=long "$ROOT/ui-tests/$id" 2>&1 9>&- | tee "$d/output.txt" | sed -u "s/^/[$name] /"; rc=${PIPESTATUS[0]}
  fi
  reason=$(awk -F'\t' -v n="$name" '$1==n{print $2}' "$ROOT/known-failures.txt")
  if [ $rc = 0 ]; then verdict=PASS; [ -z "$reason" ] || verdict="PASS (listed as a known failure: remove it)"
  elif [ -n "$reason" ]; then verdict="KNOWN ($reason)"; else verdict=FAIL; fi
  echo "${verdict%% *} $name $((SECONDS - start))s ${verdict#* }" | sed 's/ \(PASS\|FAIL\)$//' | tee -a "$OUT/results"
}
export -f one

{ for t in src/kdenlive/appiumtests/*.py; do t=${t##*/}; echo "upstream-${t%.py}"; done
  (cd ui-tests && DISPLAY= /usr/bin/python3 -m pytest --collect-only -q -p no:cacheprovider | grep '::'); } |
  grep -E "${1:-.}" >"$OUT/list" || { echo "No GUI tests match" >&2; exit 1; }
# KDE's own tests share one fixed port, so they form a queue of their own beside ours
{ { grep '^upstream-' "$OUT/list" || true; } | xargs -r -P1 -I{} bash -c 'one "$1"' _ {} &
  { grep -v '^upstream-' "$OUT/list" || true; } | xargs -r -P "${JOBS:-$(free_cores 3)}" -I{} bash -c 'one "$1"' _ {}
  wait; }
fail=$(grep -c '^FAIL' "$OUT/results" || true); total=$(wc -l <"$OUT/list"); done=$(wc -l <"$OUT/results")
echo "== GUI: $(grep -c '^PASS' "$OUT/results" || true) passed, $fail failed, $(grep -c '^KNOWN' "$OUT/results" || true) known failures, of $total"
for n in $(sed -n 's/^FAIL \([^ ]*\).*/\1/p' "$OUT/results"); do echo "--- $n"; grep -aE '^E  |^[A-Za-z]*Error' "$OUT/$n/output.txt" | head -6 || true; done
[ "$fail" = 0 ] && [ "$done" = "$total" ]
