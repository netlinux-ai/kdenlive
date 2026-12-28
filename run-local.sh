#!/bin/bash
# Run the test build from ./build/prefix with its own settings, data and cache,
# so the installed Kdenlive and its profile are left alone.
# Usage: ./run-local.sh [kdenlive args]   or   ./run-local.sh --exec CMD [args]
set -eu
ROOT=$(cd "$(dirname "$0")" && pwd)
P=$ROOT/build/prefix
T=$ROOT/build/profile
L=$P/lib/x86_64-linux-gnu   # KDE install dir; MLT uses $P/lib
[ -x "$P/bin/kdenlive" ] || { echo "Not built yet: run ./desktop.sh here, or ./build.sh on the dev server" >&2; exit 1; }

export PATH="$P/bin:$PATH"
export LD_LIBRARY_PATH="$L:$P/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export MLT_PREFIX="$P" MLT_REPOSITORY="$P/lib/mlt-7" MLT_DATA="$P/share/mlt-7"
export QT_PLUGIN_PATH="$L/plugins:$L/qt6/plugins:$P/lib/plugins${QT_PLUGIN_PATH:+:$QT_PLUGIN_PATH}"
export QML_IMPORT_PATH="$L/qml:$L/qt6/qml:$P/lib/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
export XDG_DATA_DIRS="$P/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
if [ -z "${KDL_KEEP_XDG:-}" ]; then   # the GUI tests supply their own throwaway profile
  mkdir -p "$T/config" "$T/data" "$T/cache" "$T/state"
  export XDG_CONFIG_HOME="$T/config" XDG_DATA_HOME="$T/data" XDG_CACHE_HOME="$T/cache" XDG_STATE_HOME="$T/state"
fi

if [ "${1:-}" = "--exec" ]; then shift; exec "$@"; fi
exec "$P/bin/kdenlive" "$@"
