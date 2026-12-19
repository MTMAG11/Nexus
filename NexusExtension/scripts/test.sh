#!/bin/bash
# Runs the Nexus Extension checks and says exactly what ran.
# Exit: 0 everything passed, 1 something failed, 2 nothing failed but something could not run.
# Chrome is found in /Applications or on the PATH, or set CHROME to its executable. CHROME_FLAGS adds browser flags
# (CI on Linux needs --no-sandbox). Every test page is limited to 5 minutes of real time, so a hung browser is reported as a failure.
set -uo pipefail
cd "$(dirname "$0")/.."
if [ -z "${CHROME-}" ]; then
  CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
  if [ ! -x "$CHROME" ]; then for c in google-chrome google-chrome-stable chromium chromium-browser; do if command -v "$c" >/dev/null 2>&1; then CHROME="$(command -v "$c")"; break; fi; done; fi
fi
summary=()
result=0
record() { # name, status (PASSED | FAILED | NOT RUN), detail
  summary+=("$(printf '%-18s %-8s %s' "$1" "$2" "$3")")
  case "$2" in
    FAILED) result=1 ;;
    "NOT RUN") [ $result = 1 ] || result=2 ;;
  esac
}

./scripts/check.sh
case $? in
  0) record "Static checks" PASSED "" ;;
  2) record "Static checks" "NOT RUN" "some checks had no tool" ;;
  *) record "Static checks" FAILED "" ;;
esac

if [ -x "$CHROME" ]; then
  for page in parser sync schedule cal look core ui page; do
    PROFILE="$(mktemp -d)"
    # shellcheck disable=SC2086
    OUT="$(perl -e 'alarm 300; exec @ARGV' "$CHROME" --headless=new --disable-gpu --no-first-run --allow-file-access-from-files ${CHROME_FLAGS:-} --virtual-time-budget=600000 --user-data-dir="$PROFILE" \
          --dump-dom "file://$PWD/tests/$page.test.html" 2>/dev/null)"
    rm -rf "$PROFILE"
    echo "$OUT" | sed -n '/<pre id="out">/,/<\/pre>/p' | sed 's/<[^>]*>//g'
    line="$(echo "$OUT" | grep -oE 'RESULT: [0-9]+ checks, [0-9]+ failures' | head -1)"
    if [[ "$line" == *" 0 failures" ]]; then record "Extension $page" PASSED "${line#RESULT: }"
    else record "Extension $page" FAILED "${line:-the test page did not finish}"; fi
  done
else
  record "Extension tests" "NOT RUN" "Google Chrome not found"
fi

if ./scripts/package.sh; then record "Packaging" PASSED ""; else record "Packaging" FAILED ""; fi

echo
echo "==================== Summary ===================="
printf '%s\n' "${summary[@]}"
printf '%-18s %-8s %s\n' "Real Chrome + sync" "NOT RUN" "manual: see ../NexusDesk/docs/verification.md"
case $result in
  0) echo "All automated checks passed." ;;
  1) echo "FAILED." ;;
  2) echo "INCOMPLETE: nothing failed, but not everything ran." ;;
esac
exit $result
