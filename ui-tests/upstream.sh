#!/bin/bash
# Run one of KDE's own GUI tests (src/kdenlive/appiumtests/*.py) with KDE's AT-SPI WebDriver server.
# Call through session.sh. KDE's launcher needs a nested Wayland KWin; these tests do not.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
PY=$ROOT/build/ui-venv/bin/python
cd "$ROOT/src/selenium-webdriver-at-spi"
"$PY" -m flask --app selenium-webdriver-at-spi.py run --port 4723 --no-reload >"$UI_OUT/driver.log" 2>&1 &
trap 'kill $! 2>/dev/null || true' EXIT
for _ in $(seq 60); do curl -sf http://127.0.0.1:4723/status >/dev/null && break; sleep 0.25; done
curl -sf http://127.0.0.1:4723/status >/dev/null || { echo "KDE's test driver did not start:" >&2; tail -5 "$UI_OUT/driver.log" >&2; exit 1; }
rc=0
timeout "${UI_TIMEOUT:-240}" "$PY" "$ROOT/src/kdenlive/appiumtests/$1.py" || rc=$?
import -window root "$UI_OUT/end.png" || true
exit $rc
