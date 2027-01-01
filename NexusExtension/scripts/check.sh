#!/bin/bash
# Static checks for Nexus Extension that need no browser: JavaScript syntax, permissions, unsafe APIs.
set -uo pipefail
cd "$(dirname "$0")/.."
failed=0
fail() { echo "FAIL: $*"; failed=1; }

for f in scripts/*.sh; do bash -n "$f" || fail "syntax error in $f"; done

JSC=/System/Library/Frameworks/JavaScriptCore.framework/Versions/Current/Helpers/jsc
if [ -x "$JSC" ]; then
  while IFS= read -r f; do "$JSC" -e "checkSyntax('$f')" >/dev/null 2>&1 || fail "syntax error in $f"; done < <(find src -name '*.js' | sort)
elif command -v node >/dev/null 2>&1; then
  while IFS= read -r f; do node --check "$f" >/dev/null 2>&1 || fail "syntax error in $f"; done < <(find src -name '*.js' | sort)
else
  echo "NOT RUN: JavaScript syntax check (neither jsc nor node found)"; failed=2
fi

python3 -I - <<'PY' || fail "extension manifest"
import json, os, re, sys
m = json.load(open('manifest.json'))
if (set(m.get('permissions', [])) != {'storage', 'offscreen', 'alarms', 'scripting'}      # scripting: the extension's own files, where a page first needs them
        or sorted(m.get('optional_permissions', [])) != ['identity', 'nativeMessaging', 'notifications']      # identity: Google's own sign-in page, asked for when the student picks Google Drive. Not in the store's copy.
        or m.get('host_permissions') != ['https://*.schoology.com/*'] or m.get('externally_connectable')):
    sys.exit("the extension asks for more than it needs")
if m.get('optional_host_permissions'):
    sys.exit("no extra host access is expected")
# Only the packaged pictures and the one frame that shows nothing without a ticket (src/guard.js), and only to Schoology pages.
if m.get('web_accessible_resources') != [{'resources': ['src/media/pixel/*', 'src/media/art/*', 'src/media/type/*', 'own/*'], 'matches': ['https://*.schoology.com/*']}, {'resources': ['src/app/frame.html'], 'matches': ['https://*.schoology.com/*']}]:
    sys.exit("web-accessible resources must be exactly the packaged pictures and the frame, for Schoology only")
if any(not f.endswith(('.gif', '.png')) for f in os.listdir('src/media/pixel')):
    sys.exit("src/media/pixel is web-accessible and may hold pictures only")
if any(not f.endswith('.avif') for f in os.listdir('src/media/art')):
    sys.exit("src/media/art is web-accessible and may hold pictures only")
arts = json.loads('[' + open('src/core/art-list.js').read().split('art: [')[1].rsplit(']', 1)[0].rstrip().rstrip(',') + ']') if 'art: [' in open('src/core/art-list.js').read() else []
for a in arts:
    for end in ('', '-still', '-wide') + (() if a.get('pixel') else ('-card',)):
        if not os.path.exists('src/media/art/%s%s.avif' % (a['name'], end)): sys.exit('no picture %s%s (Artwork/pack.py)' % (a['name'], end))
if len(arts) < 50: sys.exit('the list of artwork could not be read')
if any(not f.endswith('.woff2') and f != 'OFL.txt' for f in os.listdir('src/media/type')):
    sys.exit("src/media/type is web-accessible and may hold typefaces and their licence only")
# The one custom policy: the extension's own requests can only reach itself, Schoology, the Nexus service and the student's own Google Drive (and test
# addresses on this computer while they are not public; docs/cloudflare.md, docs/device-ring.md), so a redirect cannot leave.
if m.get('content_security_policy') != {'extension_pages': "script-src 'self'; object-src 'self'; connect-src 'self' https://*.schoology.com:* https://*.nexusdesk-dev.workers.dev http://localhost:8787 https://www.googleapis.com http://localhost:8899"}:
    sys.exit("the content security policy changed")
if any(not x.startswith('https://*.schoology.com/') for c in m['content_scripts'] for x in c['matches']):
    sys.exit("content scripts must only run on Schoology")
if m.get('manifest_version') != 3 or not m.get('version') or not m.get('key'):
    sys.exit("manifest needs manifest_version 3, a version and the key that fixes the extension ID")
if not re.fullmatch(r'\d+(\.\d+){1,3}', m['version']) or not m.get('version_name'):
    sys.exit("version must be numeric and version_name set")
if 'schoology' in m['name'].lower() or 'powerschool' in m['name'].lower():
    sys.exit("the name must not suggest the extension is made by Schoology or PowerSchool")
if not os.path.exists('icons/icon128.png'):
    sys.exit("icons missing")
# In Schoology's page Nexus lives in a shadow root, where an event forgets its field once it is handled. The schedule's changes wait for storage first.
for n, line in enumerate(open('src/ui/views-schedule.js'), 1):
    if re.search(r"edit\(\([^)]*\) => (\{(?:[^{}]|\{[^{}]*\})*|[^{}]*)\be\.(target|currentTarget)", line): sys.exit('views-schedule.js:%d reads the field after waiting; take its value first' % n)
# every script a page or content script loads must exist, and nothing may load from the network
files = [i for c in m['content_scripts'] for i in c.get('js', [])]
for f in files:
    if not os.path.exists(f): sys.exit("content script missing: " + f)
if len(files) != len(set(files)): sys.exit('a content script is loaded twice')
# whatever puts files into a page may only put the extension's own there
if len(re.findall(r'executeScript\(', open('src/background.js').read())) != 1 or 'frameIds: [sender.frameId || 0] }, files });' not in open('src/background.js').read(): sys.exit('only named files of the extension may be put into a page')
parts = re.search(r"const PARTS = \{(.*)\};", open('src/background.js').read()).group(1)
for f in re.findall(r"'([^']+)'", parts):
    if not os.path.exists(f): sys.exit('a part is missing: ' + f)
# the screens are the extension's own frame, never scripts beside the page's; the dashboard there works out the defaults the app shows too
if any(f.startswith(('src/ui/views-', 'src/ui/app-core')) for f in files): sys.exit('the screens belong in the frame, not in the page')
if 'ui/deskfacts.js' not in open('src/app/frame.html').read(): sys.exit("the dashboard on Schoology's page must load src/ui/deskfacts.js")
for root, _, names in os.walk('src'):
    for n in names:
        if not n.endswith('.html'): continue
        path = os.path.join(root, n); text = open(path).read()
        if re.search(r'<script(?![^>]*\ssrc=)[^>]*>', text): sys.exit("inline script in " + path)
        if re.search(r'(src|href)="https?://', text) or re.search(r'on(click|load|error)=', text): sys.exit("remote or inline handler in " + path)
        for ref in re.findall(r'<script[^>]*src="([^"]+)"', text):
            if not os.path.exists(os.path.normpath(os.path.join(root, ref))): sys.exit("missing script %s in %s" % (ref, path))
PY

# replaceChildren(null) writes the word "null" into the page: every interface file uses NexusUtil.setChildren instead
if grep -rnE '\.replaceChildren\(' src/ui src/page src/popup.js src/app; then fail "use NexusUtil.setChildren instead of replaceChildren"; fi
grep -rnE '\.(innerHTML|outerHTML)\s*=|insertAdjacentHTML|document\.write|\beval\(|new Function|importScripts\(.https?:' src --include=*.js && fail "unsafe DOM or code API in the extension"
# The interface layers make no network requests of their own: no calls out, no analytics, no remote code. The one place that asks the Nexus service is
# core/service.js, and only the background worker uses it; a screen sends it a message. The list of covers in the extension's own folder (own/) is a file, not a call out.
grep -rnE '\bfetch\(|XMLHttpRequest|WebSocket|sendBeacon|EventSource' src/core src/ui src/page src/app src/popup.js | grep -v '^src/core/service.js:' | grep -vF "fetch(ownBase() + 'covers.json')" && fail "network access in the interface layers"
[ "$(grep -cE '\bfetch\(' src/core/service.js)" = 1 ] || fail "core/service.js has one place that asks"
# Once the service has an address of its own, the agreement has to say so first (docs/accounts.md).
if ! grep -q "const BASE = ''," src/core/service.js && grep -q 'const TERMS = 1;' src/core/util.js; then fail "a built-in service address needs new terms"; fi
grep -rnE 'NexusService\.call|NexusAccount\.call|NexusDrive\.|NexusRing\.|nxAccount.*PAGE|core/(account|sealed|devices|ring|drive)\.js' src/ui src/page src/app src/popup.js src/content.js manifest.json && fail "the account belongs to the background worker" 

# The line between Nexus and the page (docs/security.md): no script on a page opens the extension's storage, no root is open to the page, no frame listens to
# messages any window can send, and what proves the account is never beside the settings.
grep -nE 'storage\.(local|session|sync|onChanged)' src/page/*.js src/content.js && fail "a script on the page may not use the extension's storage"
grep -rnE "mode: *'open'" src --include='*.js' && fail "a shadow root the page can open"
grep -rnE "postMessage\([^)]*'\*'|addEventListener\('message'" src --include='*.js' && fail "messages between windows are not used"
grep -q "TRUSTED_CONTEXTS" src/guard.js || fail "the storage must be closed to scripts on pages"
grep -nE 'area\.set\(\{ \[(ACCOUNT|FEEDBACK)\]' src/cloud.js && fail "keys and receipts belong in core/vault.js"
[ $failed = 0 ] && echo "Extension static checks passed."
exit $failed
