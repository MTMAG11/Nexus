#!/bin/bash
# Looks after the disk (AGENTS.md, "Disk space and simulators"). Removes only what builds and tests can make again.
#   scripts/storage.sh check       how much is free. Below 50 GB it cleans first; below 25 GB after that it ends with 3, and heavy work must not start
#   scripts/storage.sh clean       leftovers of tests that no longer run, results, and the shut-down simulator's snapshots
#   scripts/storage.sh deep        clean, and every build folder too: the next builds take minutes longer
#   scripts/storage.sh simulator   the simulator every script uses; ends with 4 if it is missing. Nothing here ever makes one
# Build and test scripts call "check" themselves. NEXUS_LOW_DISK_OK=1 goes on anyway, for a small run.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; TMP="$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null || echo /tmp/)"
PRIMARY="${NEXUS_SIMULATOR:-iPhone 18 Pro}"
free() { local v=/System/Volumes/Data; [ -d $v ] || v=/; df -k $v | awk 'NR==2{print int($4*1024/1000000000)}'; }
clean() {
  # A run's own folder is /tmp/nx<process>-…; it goes when that process is gone. The others are older names, or written by a program that was cut off.
  local d p
  for d in /tmp/nx[0-9]*-*; do [ -d "$d" ] || continue; p="${d#/tmp/nx}"; p="${p%%-*}"; kill -0 "$p" 2>/dev/null || rm -rf "$d"; done
  find "$TMP" -maxdepth 1 -user "$(id -un)" -mmin +180 \( -name 'nexus-e2e-*' -o -name 'nexus-installed-*' -o -name 'nexus-clean-*' -o -name 'nexus-page-*' -o -name 'nexus-perf-*' -o -name 'nexus-route-*' \) -exec rm -rf {} + 2>/dev/null
  if ! pgrep -f "xcodebuild.*NexusMobile" > /dev/null; then
    [ -d "$ROOT/NexusMobile/out" ] && find "$ROOT/NexusMobile/out" -maxdepth 1 -type d \( -name '*.xcresult' -o -name 'shots-*' -o -name 'unrest-*' -o -name 'upgrade-*' \) -exec rm -rf {} +
  fi
  for d in "$ROOT/Shared" "$ROOT/NexusDesk"; do [ -d "$d/.build/test-logs" ] && find "$d/.build/test-logs" -name '*.log' -mtime +7 -delete; done
  snapshots
}
snapshots() {
  # iOS keeps a picture of the Home Screen for every app that comes or goes, and never lets one go: 45 GB in ten days of tests (2026-12-28).
  command -v xcrun > /dev/null || return 0
  local on d p; on="$(xcrun simctl list devices booted 2>/dev/null)"
  for d in "$HOME"/Library/Developer/CoreSimulator/Devices/*/data/Library/"Application Support"/PRBPosterExtensionDataStore; do
    [ -d "$d" ] || continue; p="${d#*/Devices/}"; p="${p%%/*}"; case "$on" in *"$p"*) continue;; esac
    find "$d" -type f \( -name 'RuntimeSnapshot*' -o -path '*SnapshotCache.cachedb*' \) -delete
  done
  return 0
}
case "${1:-check}" in
simulator-snapshots) snapshots;;
check)
  [ -z "${CI:-}" ] || exit 0
  f=$(free); [ "$f" -ge 50 ] && { echo "disk: $f GB free"; exit 0; }
  echo "disk: only $f GB free, cleaning up after old tests"; clean; f=$(free); echo "disk: $f GB free now"
  [ "$f" -ge 25 ] && { [ "$f" -ge 50 ] || echo "disk: below 50 GB. Look for more to remove before going on: scripts/storage.sh deep, docs/workspace.md"; exit 0; }
  [ "${NEXUS_LOW_DISK_OK:-0}" = 1 ] && exit 0
  echo "disk: BELOW 25 GB. No heavy build or test until there is room (scripts/storage.sh deep)."; exit 3;;
clean|deep)
  a=$(free); clean
  if [ "$1" = deep ]; then
    if pgrep -f "xcodebuild|swift-build|swift-test" > /dev/null; then echo "Something is building: build folders stay."; else rm -rf "$ROOT"/NexusMobile/DD* "$ROOT/NexusDesk/build/DerivedData" "$ROOT/NexusDesk/.build" "$ROOT/Shared/.build"; fi
  fi
  echo "disk: $a GB free before, $(free) GB now";;
simulator)
  n=$(xcrun simctl list devices available -j | python3 -I -c "import json,sys;print(next((d['udid'] for l in json.load(sys.stdin)['devices'].values() for d in l if d['name']==sys.argv[1]),''))" "$PRIMARY")
  [ -n "$n" ] || { echo "The simulator \"$PRIMARY\" is missing. Ask the owner before making or downloading one." >&2; exit 4; }; echo "$n";;
*) sed -n '2,8p' "$0"; exit 2;;
esac
