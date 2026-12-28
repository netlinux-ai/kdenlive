#!/bin/bash
# Nightly regression run on the dev server. Reports only: it never edits, commits or pushes anything.
#   1. our release: the version in build.sh plus patches/
#   2. upstream: the latest Kdenlive and MLT without our patches, built in ../kdenlive-upstream.
#      Failures there are news, not faults of ours: a new upstream bug, or one we fix and they do not (yet).
# Usage: ./nightly.sh [release|upstream]     Exit status is that of the release run.
set -uxo pipefail
ROOT=$(cd "$(dirname "$0")" && pwd)
UP=${ROOT%/*}/kdenlive-upstream
LOG=$ROOT/build/nightly; mkdir -p "$LOG"
cd "$ROOT"

run() {  # run DIR LABEL [ENV...]
  local dir=$1 label=$2 rc=0; shift 2
  echo "=== $label  $(date '+%F %T')"
  # everything goes to our output, with a copy of each part in its own file
  if ! (cd "$dir" && env "$@" ./build.sh) 2>&1 | tee "$LOG/$label-build.log"; then
    echo "BUILD FAILED: $label"; return 1
  fi
  for part in test ui; do
    (cd "$dir" && ./$part.sh) 2>&1 | tee "$LOG/$label-$part.log" || rc=1
  done
  for r in kdenlive mlt; do echo "$r $(git -C "$dir/src/$r" describe --tags --always)"; done
  return $rc
}

rc=0
if [ "${1:-release}" = release ]; then
  run "$ROOT" release || rc=1
  [ -d src/kdenlive ] || exit 1   # not even the sources: nothing more to try
  git -C src/kdenlive fetch --tags origin; git -C src/mlt fetch --tags origin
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
      git clone --no-checkout "src/$r" "$UP/src/$r" && git -C "$UP/src/$r" remote set-url origin "$url"
      git -C "$UP/src/$r" config --replace-all remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
    fi
    # Fetch first: the default branch can only be chosen once it is here. --prune drops our local branches.
    git -C "$UP/src/$r" fetch --prune origin && git -C "$UP/src/$r" remote set-head origin -a ||
      { echo "FAIL: cannot fetch upstream $r"; return 2>/dev/null || exit 1; }
  done
  run "$UP" upstream UPSTREAM=1 || true
fi
echo "=== done $(date '+%F %T')"
exit $rc
