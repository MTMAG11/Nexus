#!/bin/bash
# Repository-wide checks that belong to no single product: private data, credentials, nested repositories.
# Run from anywhere.
set -uo pipefail
cd "$(dirname "$0")/.."
failed=0
fail() { echo "FAIL: $*"; failed=1; }

git ls-files | grep -iE '\.(sqlite|sqlite-wal|sqlite-shm|db|nexusbackup|pem|key|ics)$|(^|/)\.env|nexus-import.*\.json|(^|/)(Inbox|Backups)/' && fail "private data is tracked by git"
# A real Schoology calendar address contains a long token; test addresses don't.
git grep -nIE '(webcal|https?)://[A-Za-z0-9.-]*schoology\.com/calendar/feed/[A-Za-z0-9_-]{10,}' -- . && fail "a calendar feed address is committed"
git grep -nIE -- '-----BEGIN [A-Z ]*PRIVATE KEY-----|ghp_[A-Za-z0-9]{30,}' -- . ':!scripts/check-repo.sh' && fail "a credential is committed"
# One repository only: no product folder may carry its own .git.
git ls-files --stage | grep -E '^160000' && fail "a nested repository or submodule is tracked"
for d in NexusDesk NexusExtension; do [ -e "$d/.git" ] && fail "$d has its own .git"; done
for f in scripts/*.sh; do bash -n "$f" || fail "syntax error in $f"; done
python3 -I scripts/version.py check || fail "version numbers"

[ $failed = 0 ] && echo "Repository checks passed."
exit $failed
