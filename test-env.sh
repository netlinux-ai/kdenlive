# Sourced by the test scripts.
# Leave out LV2/LADSPA/VST plugins installed on this machine: MLT scans them on every start
# (5 s on dev) and they would make results depend on the machine.
export LV2_PATH=/nonexistent LADSPA_PATH=/nonexistent VST_PATH=/nonexistent
free_cores() { # MAX: cores not already in use by other work, between 1 and MAX
  awk -v n="$(nproc)" -v max="$1" '{f = int(n - $1); if (f < 1) f = 1; if (f > max) f = max; print f}' /proc/loadavg
}
export -f free_cores
wait_for_memory() { # GB: hold back while other work needs the memory (dev has no swap); give up after 30 minutes
  local i
  for ((i = 0; i < 360; i++)); do
    awk -v need="$1" '/^MemAvailable/{exit !($2 / 1048576 >= need)}' /proc/meminfo && return 0
    [ $i != 0 ] || echo "(waiting for $1 GB of free memory)" >&2
    sleep 5
  done
  echo "Gave up waiting for memory" >&2; return 1
}
export -f wait_for_memory
# Temporary files go on disk beside the build, not in /tmp
export TMPDIR=$ROOT/build/tmp; mkdir -p "$TMPDIR"
