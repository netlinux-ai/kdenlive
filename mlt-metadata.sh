#!/bin/bash
# Check the description MLT gives for every filter, transition, etc. against MLT's own schema.
# Usage: mlt-metadata.sh filters|transitions|producers|links|consumers WORKDIR
set -euo pipefail
ROOT=$(cd "$(dirname "$0")" && pwd)
type=$1; one=${1%s}; W=$2/yml; mkdir -p "$W"
export QT_QPA_PLATFORM=offscreen W one
cd "$ROOT"
query() { ./run-local.sh --exec melt-7 -query "$1" 2>/dev/null; }
q1() { query "$one=$1" >"$W/$1.yml" && grep -q '[^[:space:]]' "$W/$1.yml" || echo "$1: query failed or empty"; }
export -f query q1
query "$type" | sed -n 's/^  - //p' | sort -u >"$W/list"
[ -s "$W/list" ] || { echo "Error: no $type listed"; exit 1; }
xargs -P4 -I{} bash -c 'q1 "$1"' _ {} <"$W/list" | tee "$W/bad"
(cd "$W" && find . -name '*.yml' -size +0 -print0 | xargs -0 kwalify -f "$ROOT/src/mlt/src/framework/metaschema.yaml") >"$W/kwalify.out" 2>&1 || true
total=$(wc -l <"$W/list")
sed -n 's#^\./\(.*\)\.yml.*: valid\.$#\1#p' "$W/kwalify.out" | sort -u >"$W/valid"
sed -n 's/^metadata:\([^\t]*\)\t.*/\1/p' known-failures.txt | sort -u >"$W/known"
comm -23 "$W/list" "$W/valid" >"$W/invalid"
echo "$type: $(wc -l <"$W/valid") of $total valid; known problems: $(comm -12 "$W/invalid" "$W/known" | paste -sd' ')"
new=$(comm -23 "$W/invalid" "$W/known")
[ -z "$new" ] || { for n in $new; do echo "Error: metadata of $n"; grep -A6 "^\./$n\.yml.*INVALID" "$W/kwalify.out" || true; done; exit 1; }
