#!/bin/bash
# Runs every real-Chrome check in turn with live progress, a timestamp and duration per script, and a time limit per script
# (NEXUS_TEST_DEADLINE seconds, default 600; cdp.py enforces it and kills the browser it started). Nothing is hidden: each check
# line is shown as it happens, so a slow step is visible while it runs.
# Usage: tests/e2e/all.sh <screenshot-folder> [update-from-zip-folder]
# The Desk checks need a Release build of Nexus Desk (see NexusDesk/docs/verification.md).
cd "$(dirname "$0")/../.."
OUT="${1:?screenshot folder}"; BETAS="${2:-}"; mkdir -p "$OUT"
export NEXUS_TEST_DEADLINE="${NEXUS_TEST_DEADLINE:-600}"
fail=0
for t in run first_run grades history links backup calendar_drag calendar_sync desk_sync appearance_sync; do
  echo "=== $t  $(date +%H:%M:%S)"; start=$SECONDS
  python3 -I tests/e2e/$t.py . "$OUT" 2>&1 | while IFS= read -r line; do echo "  $line"; done
  rc=${PIPESTATUS[0]}; pkill -f "Build/Products/Release/Nexus Desk.app/Contents/MacOS" 2>/dev/null   # a timed-out script cannot quit its test copy
  echo "=== $t finished in $((SECONDS-start))s, exit $rc"; [ "$rc" = 0 ] || fail=1
done
if [ -n "$BETAS" ]; then
  NEW="build/nexus-extension-$(python3 -I -c "import json;print(json.load(open('../version.json'))['extension']['public'])").zip"   # the package of the current version, never a stale one
  [ -f "$NEW" ] || { echo "no package $NEW: run scripts/test.sh first"; exit 1; }
  for Z in "$BETAS"/Nexus-Extension-*-beta.zip; do
    MV="$(python3 -I -c "import zipfile,json,sys;print(json.load(zipfile.ZipFile(sys.argv[1]).open('manifest.json'))['version'])" "$Z")"
    echo "=== update from $(basename "$Z") (manifest $MV)  $(date +%H:%M:%S)"; start=$SECONDS
    python3 -I tests/e2e/update.py "$Z" "$NEW" "$OUT" "$MV" 2>&1 | grep -E "FAIL|RESULT|Traceback|TIMEOUT" | sed 's/^/  /'
    rc=${PIPESTATUS[0]}; echo "=== finished in $((SECONDS-start))s, exit $rc"; [ "$rc" = 0 ] || fail=1
  done
fi
echo "=== ALL DONE, $([ $fail = 0 ] && echo passed || echo FAILED)"; exit $fail
