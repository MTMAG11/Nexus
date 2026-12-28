#!/bin/bash
# The one Android emulator, without a window. usage: scripts/android-emulator.sh start|stop. It starts nothing while two virtual devices run on this Mac, and stops only what it started.
set -euo pipefail; cd "$(dirname "$0")/.."; eval "$(scripts/android-tools.sh env)"; mark="${TMPDIR:-/tmp}/nexus-emulator.started"
case "${1:-start}" in
stop) [ -f "$mark" ] && { adb emu kill > /dev/null 2>&1 || true; rm -f "$mark"; }; exit 0;;
start)
  if adb devices | grep -qE "^emulator-.*device$"; then exit 0; fi; rm -f "$mark"
  n=$(( $(xcrun simctl list devices booted 2>/dev/null | grep -c Booted || true) + $( (pgrep -f "qemu-system-aarch64" || true) | wc -l || true) )); [ "$n" -lt 2 ] || { echo "Two virtual devices run already."; exit 1; }
  nohup emulator -avd Nexus_Test -no-window -no-audio -no-boot-anim -no-metrics -no-snapshot -memory 2048 -gpu swiftshader_indirect > "${TMPDIR:-/tmp}/nexus-emulator.log" 2>&1 &
  touch "$mark"; for _ in $(seq 1 100); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && exit 0; sleep 1; done
  echo "The emulator did not start."; tail -5 "${TMPDIR:-/tmp}/nexus-emulator.log"; exit 1;;
esac
