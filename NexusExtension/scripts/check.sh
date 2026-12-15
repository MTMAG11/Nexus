#!/bin/bash
# Static checks for Nexus Extension that need no browser: JavaScript syntax, permissions, unsafe APIs.
set -uo pipefail
cd "$(dirname "$0")/.."
failed=0
fail() { echo "FAIL: $*"; failed=1; }

for f in scripts/*.sh; do bash -n "$f" || fail "syntax error in $f"; done

JSC=/System/Library/Frameworks/JavaScriptCore.framework/Versions/Current/Helpers/jsc
if [ -x "$JSC" ]; then
  for f in src/*.js; do "$JSC" -e "checkSyntax('$f')" >/dev/null 2>&1 || fail "syntax error in $f"; done
else
  echo "NOT RUN: JavaScript syntax check (jsc not found)"; failed=2
fi

python3 -I - <<'PY' || fail "extension manifest"
import json, sys
m = json.load(open('manifest.json'))
if (set(m.get('permissions', [])) != {'storage', 'nativeMessaging', 'offscreen', 'alarms'}
        or m.get('host_permissions') != ['https://*.schoology.com/*'] or m.get('externally_connectable')):
    sys.exit("the extension asks for more than it needs")
if any(x != 'https://*.schoology.com/*' for c in m['content_scripts'] for x in c['matches']):
    sys.exit("content scripts must only run on Schoology")
if m.get('manifest_version') != 3 or not m.get('version') or not m.get('key'):
    sys.exit("manifest needs manifest_version 3, a version and the key that fixes the extension ID")
PY

grep -nE '\.(innerHTML|outerHTML)\s*=|insertAdjacentHTML|document\.write|\beval\(|new Function' src/*.js && fail "unsafe DOM or code API in the extension"

[ $failed = 0 ] && echo "Extension static checks passed."
exit $failed
