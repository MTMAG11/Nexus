#!/bin/bash
# Runs every automated check and says exactly what ran.
# Exit: 0 everything passed, 1 something failed, 2 nothing failed but something could not run.
# Chrome is found in /Applications, or set CHROME to its executable.
set -uo pipefail
cd "$(dirname "$0")/.."
CHROME="${CHROME-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
summary=()
result=0
record() { # name, status (PASSED | FAILED | NOT RUN), detail
  summary+=("$(printf '%-16s %-8s %s' "$1" "$2" "$3")")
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

LOG="$(mktemp)"
if command -v swift >/dev/null; then
  swift test 2>&1 | tee "$LOG"
  status=${PIPESTATUS[0]}
  counts="$(grep -E 'Executed [0-9]+ tests?' "$LOG" | tail -1 | sed -E 's/^[[:space:]]*//; s/ in .*//')"
  skipped="$(grep -cE "^Test Case .* skipped " "$LOG")"
  if [ "$status" != 0 ]; then record "Swift tests" FAILED "$counts"
  else
    record "Swift tests" PASSED "$counts"
    [ "$skipped" = 0 ] || record "Swift skipped" "NOT RUN" "$skipped test(s) skipped"
  fi
else
  record "Swift tests" "NOT RUN" "swift not found"
fi

if [ -x "$CHROME" ]; then
  for page in parser sync; do
    PROFILE="$(mktemp -d)"
    OUT="$("$CHROME" --headless=new --disable-gpu --no-first-run --virtual-time-budget=20000 --user-data-dir="$PROFILE" \
          --dump-dom "file://$PWD/extension/tests/$page.test.html" 2>/dev/null)"
    rm -rf "$PROFILE"
    echo "$OUT" | sed -n '/<pre id="out">/,/<\/pre>/p' | sed 's/<[^>]*>//g'
    line="$(echo "$OUT" | grep -oE 'RESULT: [0-9]+ checks, [0-9]+ failures' | head -1)"
    if [[ "$line" == *" 0 failures" ]]; then record "Extension $page" PASSED "${line#RESULT: }"
    else record "Extension $page" FAILED "${line:-the test page did not finish}"; fi
  done
else
  record "Extension tests" "NOT RUN" "Google Chrome not found"
fi
rm -f "$LOG"
echo
echo "==================== Summary ===================="
printf '%s\n' "${summary[@]}"
printf '%-16s %-8s %s\n' "Integration" "NOT RUN" "real Chrome + Schoology is manual: docs/verification.md"
case $result in
  0) echo "All automated checks passed." ;;
  1) echo "FAILED." ;;
  2) echo "INCOMPLETE: nothing failed, but not everything ran." ;;
esac
exit $result
