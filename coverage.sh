#!/bin/bash
# Measure which of Kdenlive's C++ the tests run. Run on the dev server. QML and MLT are not measured.
# Builds an instrumented copy in build/coverage from the same src/, so it leaves the normal build alone.
# Usage: ./coverage.sh            Reports in build/coverage/report: {unit,gui,all}.txt, all.html, functions.txt,
#                                  and for usage (menu actions, effects, compositions) usage.tsv, unused.txt
set -uo pipefail
ROOT=$(cd "$(dirname "$0")" && pwd)
C=$ROOT/build/coverage R=$ROOT/build/coverage/report
mkdir -p "$C"
rsync -a --delete --exclude=/build --exclude=/src --exclude=/.git "$ROOT/" "$C/"
ln -sfn "$ROOT/src" "$C/src"
rm -rf "$R"; mkdir -p "$R"
COVERAGE=1 "$C/build.sh" || exit 1

SRC=$(realpath "$ROOT/src/kdenlive")
collect() { # NAME: counters so far -> NAME.json and NAME.txt
  gcovr --root "$SRC" --filter "$SRC/src/" --object-directory "$C/build/kdenlive-build" \
    --gcov-ignore-parse-errors --exclude-throw-branches -j "$(nproc)" \
    --json "$R/$1.json" --txt "$R/$1.txt" --print-summary "$C/build/kdenlive-build"
}
rc=0
for part in unit:test.sh gui:ui.sh; do
  # usage is what a person could do, so only the GUI tests count towards it
  if [ $part = gui:ui.sh ]; then export KDENLIVE_USAGE_LOG=$R/usage.tsv; fi
  find "$C/build/kdenlive-build" -name '*.gcda' -delete
  "$C/${part#*:}" || rc=1   # a failing test still leaves coverage worth reporting
  collect "${part%:*}" || exit 1
done
gcovr --root "$SRC" --add-tracefile "$R/unit.json" --add-tracefile "$R/gui.json" \
  --json "$R/all.json" --txt "$R/all.txt" --html-details "$R/all.html" --print-summary || exit 1
"$ROOT/coverage-summary.py" "$R"
"$ROOT/usage-summary.py" "$R"
exit $rc
