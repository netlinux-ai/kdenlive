#!/bin/bash
# Run a command inside a private desktop: Xvnc + openbox + D-Bus + accessibility bus,
# with throwaway Kdenlive settings. Used by the GUI tests on the dev server.
# Usage: ui-tests/session.sh OUTDIR COMMAND [ARGS]
# To watch it, see ui-tests/watch.sh (run on the desktop).
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT=$(mkdir -p "$1" && cd "$1" && pwd); shift
SIZE=${UI_SIZE:-1920x1080}
mkdir -p "$ROOT/build/tmp"          # on disk, not /tmp
T=$(mktemp -d "$ROOT/build/tmp/ui.XXXXXX")   # keep it short: Unix sockets are limited to 107 characters
mkdir -p "$T"/{run,config,data,cache,state,home,tmp}; chmod 700 "$T" "$T/run"; echo $$ >"$T/pid"
pids=()
TAIL=
cleanup() {
  for p in "${pids[@]}"; do kill "$p" 2>/dev/null || true; done
  sleep 1; kill $TAIL 2>/dev/null || true      # after the others, so their last words are copied
  wait 2>/dev/null || true
  [ -L "$ROOT/build/ui-vnc.sock" ] && [ "$(readlink "$ROOT/build/ui-vnc.sock")" = "$T/vnc.sock" ] && rm -f "$ROOT/build/ui-vnc.sock"
  # The desktop portal and gvfs mount themselves inside the runtime directory
  for m in "$T/run/doc" "$T/run/gvfs"; do ! mountpoint -q "$m" || fusermount3 -uz "$m" || true; done
  rm -rf --one-file-system "$T"
}
# Remove what a killed session may have left behind
for old in "$ROOT"/build/tmp/ui.*; do
  [ -d "$old" ] && [ -O "$old" ] && [ -f "$old/pid" ] && ! kill -0 "$(cat "$old/pid")" 2>/dev/null || continue
  for m in "$old/run/doc" "$old/run/gvfs"; do ! mountpoint -q "$m" || fusermount3 -uz "$m" || true; done
  rm -rf --one-file-system "$old"
done
trap cleanup EXIT
trap 'exit 130' INT TERM

# -displayfd picks a free display. No TCP port is opened: VNC listens on a socket only we can use.
Xvnc -displayfd 3 -geometry "$SIZE" -depth 24 -rfbport -1 -rfbunixpath "$T/vnc.sock" -rfbunixmode 0600 \
  -SecurityTypes None -AlwaysShared -nolisten tcp -desktop kdenlive-ui 3>"$T/display" >"$OUT/xvnc.log" 2>&1 &
pids+=($!)
for _ in $(seq 100); do [ -s "$T/display" ] && break; sleep 0.1; done
[ -s "$T/display" ] || { echo "Xvnc did not start:" >&2; tail -5 "$OUT/xvnc.log" >&2; exit 1; }
DISPLAY=:$(cat "$T/display"); export DISPLAY
ln -sfn "$T/vnc.sock" "$ROOT/build/ui-vnc.sock" 2>/dev/null || true   # tests starting together race here

unset WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS SESSION_MANAGER XAUTHORITY
export TMPDIR=$T/tmp
export HOME=$T/home   # so that nothing can touch real files such as ~/Videos
export XDG_RUNTIME_DIR=$T/run XDG_CONFIG_HOME=$T/config XDG_DATA_HOME=$T/data XDG_CACHE_HOME=$T/cache XDG_STATE_HOME=$T/state
export XDG_SESSION_TYPE=x11 XDG_CURRENT_DESKTOP=KDE QT_QPA_PLATFORM=xcb LANG=C.UTF-8 LC_ALL=C.UTF-8 LANGUAGE=en
export QT_ACCESSIBILITY=1 QT_LINUX_ACCESSIBILITY_ALWAYS_ON=1 LIBGL_ALWAYS_SOFTWARE=1 KIO_DISABLE_CACHE_CLEANER=1
. "$ROOT/test-env.sh"
export UI_OUT=$OUT KDL_KEEP_XDG=1
openbox >"$OUT/openbox.log" 2>&1 & pids+=($!)
# Everything the programs write also goes to our own output, so the top-level log has it all
( cd "$OUT"; touch app.log driver.log; exec tail -n +1 -F app.log driver.log openbox.log xvnc.log ) &
TAIL=$!
rc=0
"$ROOT/run-local.sh" --exec dbus-run-session -- "$@" || rc=$?
exit $rc
