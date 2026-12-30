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

../scripts/storage.sh check || exit 2
./scripts/check.sh
case $? in
  0) record "Static checks" PASSED "" ;;
  2) record "Static checks" "NOT RUN" "some checks had no tool" ;;
  *) record "Static checks" FAILED "" ;;
esac

if [ -x "$CHROME" ]; then
  # Every page has a browser and a profile of its own, so several can run at once (JOBS=4). One after the other unless asked.
  WORK="$(mktemp -d "/tmp/nx$$-XXXXXX")"; trap 'rm -rf "$WORK"' EXIT; PAGES="parser sync schedule cal look core ui page"
  # Real time (tests/page.py) says for certain when a page is done. ui and page wait for minutes in all, so they try Chrome's fast
  # clock first; that one can run out while a page waits for another thread, and then they too are run in real time.
  # shellcheck disable=SC2016
  export CHROME CHROME_FLAGS="${CHROME_FLAGS:-}" WORK FAST="${FAST-ui page}"
  run_pages() { xargs -P "${JOBS:-1}" -n 1 bash -c '
    case " $FAST " in *" $0 "*)
      mkdir -p "$WORK/$0.profile"
      # shellcheck disable=SC2086
      perl -e "alarm 300; exec @ARGV" "$CHROME" --headless=new --disable-gpu --no-first-run --allow-file-access-from-files $CHROME_FLAGS --window-size=1280,900 --virtual-time-budget=600000 --user-data-dir="$WORK/$0.profile" --dump-dom "file://$PWD/tests/$0.test.html" > "$WORK/$0.html" 2>/dev/null
      rm -rf "$WORK/$0.profile"
      grep -qE "(^|<pre id=\"out\">)RESULT: [0-9]+ checks" "$WORK/$0.html" && exit 0
      echo "$0: the fast clock ran out first. In real time, about a minute and a half." ;;
    esac
    python3 -I -B tests/page.py "$0" "$WORK/$0.html" 240' || true; }
  # A result begins its line; the page's own source, which is in the file too, does not.
  result_of() { grep -oE '(^|<pre id="out">)RESULT: [0-9]+ checks, [0-9]+ failures' "$WORK/$1.html" | head -1 | sed 's/<[^>]*>//'; }
  printf '%s\n' $PAGES | run_pages
  for page in $PAGES; do
    sed -n '/<pre id="out">/,/<\/pre>/p' "$WORK/$page.html" | sed 's/<[^>]*>//g'
    line="$(result_of "$page")"
    if [[ "$line" == *" 0 failures" ]]; then record "Extension $page" PASSED "${line#RESULT: }"
    else record "Extension $page" FAILED "${line:-the test page did not finish}"; fi
  done
  rm -rf "$WORK"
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
