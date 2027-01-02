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
git grep -nIE 'AKIA[0-9A-Z]{16}|gh[osu]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|xox[abp]-[0-9A-Za-z-]{20,}|CLOUDFLARE_API_TOKEN *[:=] *.?[A-Za-z0-9_-]{30,}' -- . ':!scripts/check-repo.sh' && fail "a key of some service is committed"
# Somebody else's code that CI runs is named by its exact content, not by a label that can be moved.
git grep -nE 'uses: ' -- .github/workflows | grep -vE 'uses: [A-Za-z0-9_./-]+@[0-9a-f]{40} # v' && fail "an action is not pinned to a commit"
# A school's own class codes say who goes there. Invented ones use the numbers 100 and 101.
git grep -hoIE '[A-Z]{4}[0-9]{3}-S[0-9]-[A-Z]{2}' -- . | grep -vE '^[A-Z]{4}10[01]-' && fail "a real class code is committed"
# One repository only: no product folder may carry its own .git.
git ls-files --stage | grep -E '^160000' && fail "a nested repository or submodule is tracked"
for d in NexusDesk NexusExtension NexusMobile; do [ -e "$d/.git" ] && fail "$d has its own .git"; done
for f in scripts/*.sh NexusMobile/scripts/*.sh; do bash -n "$f" || fail "syntax error in $f"; done
python3 -I NexusMobile/scripts/check-privacy.py > /dev/null || fail "Apple's privacy manifest does not say what the code uses: NexusMobile/scripts/check-privacy.py"
python3 -I Website/build.py > /dev/null || fail "the website does not build: Website/build.py"
python3 -I scripts/version.py check || fail "version numbers"
python3 -I scripts/gen-time-zones.py check || fail "the time zone tables differ from their script"
python3 -I scripts/test-swift-tests.py > /dev/null || fail "scripts/swift-tests.py lets an incomplete run pass"
python3 -I scripts/check-tests.py || fail "a list of tests that no other system can build: scripts/check-tests.py"
python3 -I scripts/test-storage.py > /dev/null || fail "a test leaves files behind: scripts/test-storage.py"
python3 -I scripts/test-version.py > /dev/null || fail "scripts/version.py lets a wrong number pass"
# NexusCore is platform-neutral: no UI, no EventKit, no Chrome transport (those belong to a product). NexusArt beside it is the one shared view, and only that.
git grep -nE '(^|[^1])DateFormatter\(\)' -- Shared/Sources/NexusCore Shared/Sources/NexusHost ':!Shared/Sources/NexusCore/Platform/ZonedFormatter.swift' && fail "a DateFormatter not made by DateFormatter.on ends Nexus on Windows in 115 time zones"
git grep -nE '^import (SwiftUI|AppKit|UIKit|EventKit|ServiceManagement|UserNotifications|Carbon|WidgetKit)' -- Shared/Sources ':!Shared/Sources/NexusArt' && fail "Shared/Sources imports a platform framework"
[ -d NexusDesk/NexusDesk.xcodeproj ] && [ -d Nexus.xcworkspace ] || fail "the Xcode project or workspace is missing"

[ $failed = 0 ] && echo "Repository checks passed."
exit $failed
