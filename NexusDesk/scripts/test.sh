#!/bin/bash
# Runs Nexus Desk's automated checks and says exactly what ran. The extension has its own: ../NexusExtension/scripts/test.sh.
# Exit: 0 everything passed, 1 something failed, 2 nothing failed but something could not run.
set -uo pipefail
cd "$(dirname "$0")/.."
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

source ../scripts/xcode-env.sh >/dev/null 2>&1 || true
LOG="$(mktemp)"; skipped=0
if command -v swift >/dev/null; then
  failedpkg=0; counts=""
  for pkg in ../Shared .; do
    : > "$LOG"
    (cd "$pkg" && swift test 2>&1) | tee "$LOG"
    [ "${PIPESTATUS[0]}" = 0 ] || failedpkg=1
    counts="$counts$(basename "$(cd "$pkg" && pwd)"): $(awk "/^Test Suite 'All tests' (passed|failed)/ {all=1; next} all && /Executed [0-9]+ test/ {n += \$2; all=0} END {print n+0}" "$LOG") tests; "
    skipped=$((skipped + $(grep -cE "^Test Case .* skipped " "$LOG")))
  done
  if [ "$failedpkg" != 0 ]; then record "Swift tests" FAILED "$counts"
  else
    record "Swift tests" PASSED "$counts"
    [ "$skipped" = 0 ] || record "Swift skipped" "NOT RUN" "$skipped test(s) skipped"
  fi
else
  record "Swift tests" "NOT RUN" "swift not found"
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
