#!/bin/bash
# Static checks that need no build: script and manifest syntax, permissions, unsafe APIs, committed secrets.
set -uo pipefail
cd "$(dirname "$0")/.."
failed=0
fail() { echo "FAIL: $*"; failed=1; }

for f in scripts/*.sh; do bash -n "$f" || fail "syntax error in $f"; done

JSC=/System/Library/Frameworks/JavaScriptCore.framework/Versions/Current/Helpers/jsc
if [ -x "$JSC" ]; then
  for f in extension/src/*.js; do "$JSC" -e "checkSyntax('$f')" >/dev/null 2>&1 || fail "syntax error in $f"; done
else
  echo "NOT RUN: JavaScript syntax check (jsc not found)"; failed=2
fi

python3 -I - <<'PY' || fail "extension manifest"
import json, sys
m = json.load(open('extension/manifest.json'))
if (set(m.get('permissions', [])) != {'storage', 'nativeMessaging', 'offscreen', 'alarms'}
        or m.get('host_permissions') != ['https://*.schoology.com/*'] or m.get('externally_connectable')):
    sys.exit("the extension asks for more than it needs")
if any(x != 'https://*.schoology.com/*' for c in m['content_scripts'] for x in c['matches']):
    sys.exit("content scripts must only run on Schoology")
PY

grep -nE '\.(innerHTML|outerHTML)\s*=|insertAdjacentHTML|document\.write|\beval\(|new Function' extension/src/*.js && fail "unsafe DOM or code API in the extension"

git ls-files | grep -iE '\.(sqlite|sqlite-wal|sqlite-shm|db|nexusbackup|pem|key|ics)$|(^|/)\.env|nexus-import.*\.json|(^|/)(Inbox|Backups)/' && fail "private data is tracked by git"
# A real Schoology calendar address contains a long token; test addresses don't.
git grep -nIE '(webcal|https?)://[A-Za-z0-9.-]*schoology\.com/calendar/feed/[A-Za-z0-9_-]{10,}' -- . && fail "a calendar feed address is committed"
git grep -nIE -- '-----BEGIN [A-Z ]*PRIVATE KEY-----|ghp_[A-Za-z0-9]{30,}' -- . ':!scripts/check.sh' && fail "a credential is committed"

[ $failed = 0 ] && echo "Static checks passed."
exit $failed
