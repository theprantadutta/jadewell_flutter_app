#!/usr/bin/env bash
# Cold-starts the installed app [runs] times and prints the native splash's
# frame timings (SplashPerf.kt). Works on any build type, release included.
#
#   tool/perf/splash.sh <adb-serial> [runs=5]
#
# Ends with the app force-stopped, the device on its home screen and the
# logging property cleared.
set -euo pipefail

SERIAL="${1:?usage: tool/perf/splash.sh <adb-serial> [runs]}"
RUNS="${2:-5}"
PKG=com.pranta.jadewell
sh() { adb -s "$SERIAL" shell "$@"; }

cleanup() {
  sh setprop log.tag.JWPERF '""'
  sh am force-stop "$PKG"
  sh input keyevent 3
}
trap cleanup EXIT

sh setprop log.tag.JWPERF DEBUG
for _ in $(seq "$RUNS"); do
  sh am force-stop "$PKG"
  adb -s "$SERIAL" logcat -c
  sleep 1
  sh am start -W -n "$PKG/.MainActivity" | grep TotalTime | tr '\r\n' '  '
  sleep 4
  adb -s "$SERIAL" logcat -d -v raw -s JWPERF:D flutter:I | grep -E 'seg=splash|seg=splash_native' || echo "no splash frames logged"
done
