#!/bin/bash
# Runs every real-Chrome check in turn with live progress, a timestamp and duration per script, and a time limit per script
# (NEXUS_TEST_DEADLINE seconds, default 600; cdp.py enforces it and kills the browser it started). Nothing is hidden: each check
# line is shown as it happens, so a slow step is visible while it runs.
# Usage: tests/e2e/all.sh <screenshot-folder> [update-from-zip-folder]
# ONLY="run grades" runs just those; ONLY=" " with a betas folder runs the upgrades alone.
# The Desk checks need a Release build of Nexus Desk (see NexusDesk/docs/verification.md).
cd "$(dirname "$0")/../.."
../scripts/storage.sh check || exit 3
OUT="${1:?screenshot folder}"; BETAS="${2:-}"; mkdir -p "$OUT"
export NEXUS_TEST_DEADLINE="${NEXUS_TEST_DEADLINE:-600}"
fail=0
for t in ${ONLY:-run parts marks gallery first_run grades history links backup schedule_edit calendar_drag calendar_sync desk_sync appearance_sync}; do
  echo "=== $t  $(date +%H:%M:%S)"; start=$SECONDS
  limit=$NEXUS_TEST_DEADLINE; [ $t = appearance_sync ] && [ $limit -lt 1200 ] && limit=1200      # about 510 s on a quiet Mac: it opens and closes Desk many times
  NEXUS_TEST_DEADLINE=$limit python3 -I tests/e2e/$t.py . "$OUT" 2>&1 | while IFS= read -r line; do echo "  $line"; done
  rc=${PIPESTATUS[0]}; case $t in *_sync) pkill -f "Build/Products/Release/Nexus Desk.app/Contents/MacOS" 2>/dev/null;; esac   # only those that start one: a timed-out script cannot quit its test copy
  echo "=== $t finished in $((SECONDS-start))s, exit $rc"; [ "$rc" = 0 ] || fail=1
done
if [ -n "$BETAS" ]; then
  NEW="build/nexus-extension-$(python3 -I -c "import json;print(json.load(open('../version.json'))['extension']['public'])").zip"   # the package of the current version, never a stale one
  [ -f "$NEW" ] || { echo "no package $NEW: run scripts/test.sh first"; exit 1; }
  # Each upgrade has a browser, a profile and a folder of its own, so several can run at once (UPGRADES=4); one after the other unless asked. Whole logs stay in <folder>/upgrades.
  export NEW LOGS="$OUT/upgrades"; rm -rf "$LOGS"; mkdir -p "$LOGS"
  THIS="Nexus-Extension-$(python3 -I ../scripts/version.py get extension)-beta.zip"      # packages since the numbers began again lie in wider-beta, because one name is used twice
  one() { n="$(basename "$1" .zip)"; case "$1" in */wider-beta/*) n="$n-wider";; esac; mkdir -p "$LOGS/$n"
    MV="$(python3 -I -c "import zipfile,json,sys;print(json.load(zipfile.ZipFile(sys.argv[1]).open('manifest.json'))['version'])" "$1")"
    python3 -I tests/e2e/update.py "$1" "$NEW" "$LOGS/$n" "$MV" > "$LOGS/$n.log" 2>&1; rc=$?
    grep -q "RESULT" "$LOGS/$n.log" || { echo "NEVER REACHED ITS RESULT" >> "$LOGS/$n.log"; [ $rc != 0 ] || rc=9; }
    echo "$rc" > "$LOGS/$n.rc"; echo "=== update from $n (manifest $MV): exit $rc  $(grep -E 'FAIL|RESULT|Traceback|TIMEOUT|NEVER' "$LOGS/$n.log" | tr '\n' ' ' | cut -c1-600)"; }
  export -f one
  ls "$BETAS"/Nexus-Extension-*-beta*.zip "$BETAS"/wider-beta/Nexus-Extension-*-beta.zip 2>/dev/null | grep -v "/wider-beta/$THIS" | tr '\n' '\0' | xargs -0 -n1 -P "${UPGRADES:-1}" bash -c 'one "$0"'
  want=$(ls "$BETAS"/Nexus-Extension-*-beta*.zip "$BETAS"/wider-beta/Nexus-Extension-*-beta.zip 2>/dev/null | grep -v "/wider-beta/$THIS" | wc -l | tr -d ' '); good=$(cat "$LOGS"/*.rc 2>/dev/null | grep -c '^0$'); echo "=== upgrades: $good of $want passed"; [ "$good" = "$want" ] || fail=1
fi
echo "=== ALL DONE, $([ $fail = 0 ] && echo passed || echo FAILED)"; exit $fail
