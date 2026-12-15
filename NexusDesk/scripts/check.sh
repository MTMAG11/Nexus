#!/bin/bash
# Static checks for Nexus Desk that need no build: script syntax.
# Repository-wide checks (private data, credentials, nested repositories) are in ../../scripts/check-repo.sh.
set -uo pipefail
cd "$(dirname "$0")/.."
failed=0
fail() { echo "FAIL: $*"; failed=1; }

for f in scripts/*.sh; do bash -n "$f" || fail "syntax error in $f"; done
../scripts/check-repo.sh || failed=1

[ $failed = 0 ] && echo "Static checks passed."
exit $failed
