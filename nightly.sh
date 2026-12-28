#!/bin/bash
# Nightly regression run on the dev server. Reports only: it never edits, commits or pushes anything.
#   1. our release: the version in build.sh plus patches/
#   2. upstream: the latest Kdenlive and MLT without our patches, built in ../kdenlive-upstream.
#      Failures there are news, not faults of ours: a new upstream bug, or one we fix and they do not (yet).
# Usage: ./nightly.sh [release|upstream]     Exit status is that of the release run.
set -uo pipefail
ROOT=$(cd "$(dirname "$0")" && pwd)
UP=${ROOT%/*}/kdenlive-upstream
LOG=$ROOT/build/nightly; mkdir -p "$LOG"
cd "$ROOT"

run() {  # run DIR LABEL [ENV...]
  local dir=$1 label=$2 rc=0; shift 2
  echo "=== $label  $(date '+%F %T')"
  if ! (cd "$dir" && env "$@" ./build.sh) >"$LOG/$label-build.log" 2>&1; then
    echo "BUILD FAILED:"; grep -E 'error:|FAILED|Another build|fatal:' "$LOG/$label-build.log" | head -20; return 1
  fi
  for part in test ui; do
    (cd "$dir" && ./$part.sh) >"$LOG/$label-$part.log" 2>&1 || rc=1
    grep -E '^(FAIL|KNOWN|==|PASS .*remove it)' "$LOG/$label-$part.log"
  done
  for r in kdenlive mlt; do echo "$r $(git -C "$dir/src/$r" describe --tags --always)"; done
  return $rc
}

rc=0
if [ "${1:-release}" = release ]; then
  run "$ROOT" release || rc=1
  [ -d src/kdenlive ] || exit 1   # not even the sources: nothing more to try
  git -C src/kdenlive fetch -q --tags origin; git -C src/mlt fetch -q --tags origin
  for r in kdenlive mlt; do
    used=$(sed -n "s/^${r^^}_VERSION=\([^ ]*\).*/\1/p" build.sh)
    new=$(git -C "src/$r" tag --sort=-v:refname | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | head -1)
    [ "$used" = "$new" ] || echo "NEW RELEASE: $r $new (we use $used)"
  done
fi
if [ "${1:-upstream}" = upstream ]; then
  mkdir -p "$UP/src"
  rsync -a --delete --exclude=/build --exclude=/src --exclude=/.git "$ROOT/" "$UP/"
  for r in kdenlive mlt; do   # a local clone saves most of the download
    if [ ! -d "$UP/src/$r" ]; then
      url=$(git -C "src/$r" remote get-url origin)
      git clone -q --no-checkout "src/$r" "$UP/src/$r" && git -C "$UP/src/$r" remote set-url origin "$url"
      git -C "$UP/src/$r" config --replace-all remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
    fi
    # Fetch first: the default branch can only be chosen once it is here. --prune drops our local branches.
    git -C "$UP/src/$r" fetch -q --prune origin && git -C "$UP/src/$r" remote set-head origin -a >/dev/null ||
      { echo "FAIL: cannot fetch upstream $r"; return 2>/dev/null || exit 1; }
  done
  run "$UP" upstream UPSTREAM=1 || true
fi
echo "=== done $(date '+%F %T')"
exit $rc
