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

../scripts/storage.sh check || exit 2
./scripts/check.sh
case $? in
  0) record "Static checks" PASSED "" ;;
  2) record "Static checks" "NOT RUN" "some checks had no tool" ;;
  *) record "Static checks" FAILED "" ;;
esac

source ../scripts/xcode-env.sh >/dev/null 2>&1 || true
if command -v swift >/dev/null; then
  # Complete runs only: swift-tests.py compares the tests that exist with those that ended, and keeps log and exit code.
  for pkg in ../Shared .; do
    out="$(python3 -I ../scripts/swift-tests.py "$pkg")"; rc=$?; printf '%s\n' "$out"
    name="Swift $(basename "$(cd "$pkg" && pwd)")"; count="$(printf '%s\n' "$out" | grep -E '^[0-9]+ of [0-9]+ tests ended' | tail -1)"
    case $rc in
      0) record "$name" PASSED "$count" ;;
      2) record "$name" "NOT RUN" "some skipped: $count" ;;
      *) record "$name" FAILED "${count:-did not build or run}" ;;
    esac
  done
  # The same core against the real service, started for this and thrown away (Cloud/README.md: npm ci once).
  if command -v node >/dev/null && [ -d ../Cloud/node_modules ]; then out="$(node ../Cloud/test/apps.mjs 2>&1)" && record "Swift + service" PASSED "$(printf '%s' "$out" | tail -1)" || { printf '%s\n' "$out" | tail -40; record "Swift + service" FAILED ""; }
  else record "Swift + service" "NOT RUN" "needs Node and: cd Cloud && npm ci"; fi
  # And with a browser through one Google Drive, with a stand-in for Google on this computer.
  if command -v node >/dev/null; then out="$(node ../Cloud/test/drive.mjs 2>&1)" && record "Swift + Drive" PASSED "$(printf '%s' "$out" | tail -1)" || { printf '%s\n' "$out" | tail -40; record "Swift + Drive" FAILED ""; }
  else record "Swift + Drive" "NOT RUN" "needs Node"; fi
else
  record "Swift tests" "NOT RUN" "swift not found"
fi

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
