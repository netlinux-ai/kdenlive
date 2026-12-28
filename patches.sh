#!/bin/bash
# Keep our changes to Kdenlive and MLT in this repository.
#   ./patches.sh save         Write the commits on src/*'s netlinux branches to patches/
#   ./patches.sh apply NAME DIR VERSION   Create the netlinux branch in a fresh clone (used by build.sh)
# patches/<name>/from-upstream.txt lists upstream fixes taken unchanged; *.patch are our own changes
# and upstream fixes that had to be adapted. The list is applied first, then the patches in order.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")" && pwd)
version() { sed -n "s/^$1_VERSION=\([^ ]*\).*/\1/p" "$ROOT/build.sh"; }

save() {
  local name=$1 base=$2 src=$ROOT/src/$1 out=$ROOT/patches/$1 n=0 c up
  [ -z "$(git -C "$src" status --porcelain --untracked-files=no)" ] || { echo "src/$name has uncommitted changes" >&2; exit 1; }
  mkdir -p "$out"; rm -f "$out"/*.patch "$out/from-upstream.txt"
  pid() { git -C "$src" show "$1" | git patch-id --stable | cut -d' ' -f1; }
  for c in $(git -C "$src" rev-list --reverse "$base..netlinux"); do
    up=$(git -C "$src" show -s --format=%B "$c" | sed -n 's/^(cherry picked from commit \([0-9a-f]*\))/\1/p' | tail -1)
    if [ -n "$up" ] && [ "$(pid "$c")" = "$(pid "$up")" ]; then
      git -C "$src" show -s --format='%H %s' "$up" >>"$out/from-upstream.txt"
    else
      n=$((n + 1))
      # No e-mail addresses: these files are public
      { git -C "$src" show -s --format='%B' "$c" | sed 's/ *<[^<>]*@[^<>]*>//'
        [ -z "$up" ] || git -C "$src" show -s --format='Original author: %an%n' "$c"
        git -C "$src" diff --binary "$c^" "$c"; } >"$out/$(printf %04d $n)-$(git -C "$src" show -s --format=%f "$c" | cut -c1-60).patch"
    fi
  done
  echo "$name: $(cat "$out/from-upstream.txt" 2>/dev/null | wc -l) upstream fixes, $n patches"
}

apply() {
  local name=$1 src=$2 base=$3 p
  git -C "$src" switch -q -c netlinux "$base"
  # A fresh machine has no git identity, and applying patches makes commits
  git -C "$src" config user.email >/dev/null || { git -C "$src" config user.name build; git -C "$src" config user.email build@localhost; }
  if [ -f "$ROOT/patches/$name/from-upstream.txt" ]; then
    cut -d' ' -f1 "$ROOT/patches/$name/from-upstream.txt" | xargs git -C "$src" cherry-pick -x >/dev/null
  fi
  for p in "$ROOT/patches/$name"/*.patch; do
    [ -f "$p" ] || continue
    git -C "$src" apply --index "$p"
    sed '/^diff --git /,$d' "$p" | git -C "$src" commit -q -F -
  done
}

case ${1:-} in
  save) save kdenlive "$(version KDENLIVE)"; save mlt "$(version MLT)" ;;
  apply) apply "$2" "$3" "$4" ;;
  *) sed -n '2,6p' "$0" >&2; exit 2 ;;
esac
