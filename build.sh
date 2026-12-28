#!/bin/bash
# Build MLT + Kdenlive from ./src into ./build/prefix. Normally run on the dev server.
# Sources are cloned once, given the changes in patches/, and then built exactly as they stand, so edit, commit
# and switch branches in src/kdenlive freely; re-running does an incremental build.
# Nothing is installed system-wide. Optional: JOBS=n
# COVERAGE=1 instruments Kdenlive for gcov; coverage.sh does that in a tree of its own.
# UPSTREAM=1 builds the latest upstream code without our patches; nightly.sh does that in a separate copy.
set -euxo pipefail

KDENLIVE_VERSION=v26.12.0
MLT_VERSION=v7.42.0   # Kdenlive 26.12 requires >= 7.42.0

ROOT=$(cd "$(dirname "$0")" && pwd)
S=$(realpath -m "$ROOT/src")   # coverage.sh links src/ to the main tree's
B=$ROOT/build
P=$B/prefix
RPATH=$P/lib/x86_64-linux-gnu:$P/lib
mkdir -p "$S" "$B/tmp"
export TMPDIR=$B/tmp
exec 9>"$B/.lock"; flock -n 9 || { echo "Another build or test run is active" >&2; exit 1; }

# One job per 1.3 GB of available memory, leaving a core free
mem=$(awk '/^MemAvailable/{print int($2/1300000)}' /proc/meminfo)
cpu=$(( $(nproc) - 1 ))
j=$(( mem < cpu ? mem : cpu ))
JOBS=${JOBS:-$(( j > 1 ? j : 1 ))}
CC=(); command -v ccache >/dev/null && CC=(-DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache)

# Clone to a temporary name first, so an interrupted clone is never mistaken for a full one
if [ ! -d "$S/mlt" ]; then
  rm -rf "$S/mlt.partial"
  git clone --branch "$MLT_VERSION" --recurse-submodules --shallow-submodules \
    https://github.com/mltframework/mlt.git "$S/mlt.partial"
  "$ROOT/patches.sh" apply mlt "$S/mlt.partial" "$MLT_VERSION"
  mv "$S/mlt.partial" "$S/mlt"
fi
if [ ! -d "$S/kdenlive" ]; then
  rm -rf "$S/kdenlive.partial"
  git clone https://invent.kde.org/multimedia/kdenlive.git "$S/kdenlive.partial"
  "$ROOT/patches.sh" apply kdenlive "$S/kdenlive.partial" "$KDENLIVE_VERSION"
  mv "$S/kdenlive.partial" "$S/kdenlive"
fi

if [ "${UPSTREAM:-0}" = 1 ]; then
  for r in mlt kdenlive; do
    git -C "$S/$r" fetch --tags origin
    git -C "$S/$r" checkout --detach origin/HEAD
    git -C "$S/$r" submodule update --init --recursive
  done
fi

echo "== MLT $(git -C "$S/mlt" describe --tags --always --dirty) (-j$JOBS)"
cmake -S "$S/mlt" -B "$B/mlt-build" -GNinja "${CC[@]}" \
  -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_INSTALL_PREFIX="$P" -DCMAKE_INSTALL_RPATH="$RPATH" \
  -DMOD_XINE=OFF -DMOD_RNNOISE=OFF -DMOD_OPENCV=ON -DMOD_GLAXNIMATE_QT6=ON -DCLANG_FORMAT=OFF \
  -DBUILD_TESTING=ON
nice ninja -v -C "$B/mlt-build" -j"$JOBS"
ninja -v -C "$B/mlt-build" install

# Same build type either way, so assertions and behaviour match; only optimisation and instrumentation differ
OPT="-O2 -g1 -DNDEBUG"; COV=()
if [ "${COVERAGE:-0}" = 1 ]; then
  OPT="-O0 -g1 -DNDEBUG --coverage -fprofile-update=atomic"
  COV=(-DCMAKE_EXE_LINKER_FLAGS=--coverage -DCMAKE_SHARED_LINKER_FLAGS=--coverage -DCMAKE_MODULE_LINKER_FLAGS=--coverage)
fi

echo "== Kdenlive $(git -C "$S/kdenlive" describe --tags --always --dirty) (-j$JOBS)"
cmake -S "$S/kdenlive" -B "$B/kdenlive-build" -GNinja "${CC[@]}" \
  -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_CXX_FLAGS_RELWITHDEBINFO="$OPT" "${COV[@]}" \
  -DCMAKE_INSTALL_PREFIX="$P" -DCMAKE_PREFIX_PATH="$P" -DCMAKE_INSTALL_RPATH="$RPATH" \
  -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF -DRELEASE_BUILD=OFF -DBUILD_TESTING=ON
nice ninja -v -C "$B/kdenlive-build" -j"$JOBS"
ninja -v -C "$B/kdenlive-build" install
git -C "$S/kdenlive" describe --tags --always --dirty > "$P/BUILD"
echo "== Done: $(cat "$P/BUILD")"
