#!/bin/bash
# Packages the extension as a zip for loading or inspection and checks what went into it.
# Output: NexusExtension/build/nexus-extension-<public version>.zip. Nothing is published anywhere.
set -euo pipefail
cd "$(dirname "$0")/.."
# --store: the upload for the Chrome Web Store: the manifest as store/manifest.json says (no `key`: the store assigns its own ID), and nothing in it
# that only works for testers (src/core/util.js, STORE).
STORE=0; [ "${1:-}" = "--store" ] && STORE=1
python3 -I ../scripts/version.py check
VERSION="$(python3 -I ../scripts/version.py get extension)"
SUFFIX=""; if [ $STORE = 1 ]; then SUFFIX="-store"; fi
OUT="build/nexus-extension-$VERSION$SUFFIX.zip"
mkdir -p build
rm -f "$OUT"
STAGE="$(mktemp -d)"; trap 'rm -rf "$STAGE"' EXIT
cp -R src icons "$STAGE/"; rm -f "$STAGE/icons/source.svg"; find "$STAGE" -name '.DS_Store' -delete
if [ $STORE = 1 ]; then
  python3 -I -c "import json,sys;m=json.load(open('manifest.json'));m.update(json.load(open('store/manifest.json')));m.pop('_');json.dump({k:v for k,v in m.items() if v is not None},open(sys.argv[1],'w'),indent=2,ensure_ascii=False)" "$STAGE/manifest.json"
  sed -i.bak "s/^  const STORE = false;/  const STORE = true;/" "$STAGE/src/core/util.js"; rm "$STAGE/src/core/util.js.bak"
  grep -q "^  const STORE = true;" "$STAGE/src/core/util.js" || { echo "FAIL: the package does not know that it is the store's"; exit 1; }
  cp store/icon128.png "$STAGE/icons/icon128.png"      # the store wants the picture 96 wide with room around it
  rm "$STAGE"/src/desk.html "$STAGE"/src/desk.js "$STAGE"/src/manage.html "$STAGE"/src/manage.js      # the Nexus Desk link's own pages
else cp manifest.json "$STAGE/"; cp docs/beta-install.txt "$STAGE/INSTALL.txt"; fi      # testers get the steps with the files; the store upload does not need them
# Covers of one person on one computer (own/, docs/own-covers.md) are in no package, and a package does not look for them.
python3 -I -c "import sys;p=sys.argv[1];s=open(p,encoding='utf8').read();import re;open(p,'w',encoding='utf8').write(re.sub(r',\s*\"own/\*\"','',s))" "$STAGE/manifest.json"
# The number stays the same from build to build, so the package says which one it is: date and commit, with a + when the source had uncommitted changes.
BUILD="$(date +%F) $(git rev-parse --short=7 HEAD)$([ -z "$(git status --porcelain -- .)" ] || echo +)"
sed -i.bak "s/^  const BUILD = '';/  const BUILD = '$BUILD';/" "$STAGE/src/ui/views-settings.js"; rm "$STAGE/src/ui/views-settings.js.bak"
grep -q "const BUILD = '$BUILD'" "$STAGE/src/ui/views-settings.js" || { echo "FAIL: the build could not be written into the package"; exit 1; }
( cd "$STAGE" && zip -qr "$OLDPWD/$OUT" manifest.json src icons $([ $STORE = 1 ] || echo INSTALL.txt) )
LIST="$(unzip -Z1 "$OUT")"
for need in manifest.json src/background.js src/content.js src/parser.js src/page/page.js src/guard.js src/app/app.html src/app/frame.html icons/icon128.png; do
  echo "$LIST" | grep -qx "$need" || { echo "FAIL: $need is missing from the package"; exit 1; }
done
if echo "$LIST" | grep -qE '(^|/)(tests|scripts|build|docs|store)/|\.(md|sh|svg|map|test\.html)$|(^|/)\.'; then echo "FAIL: development files are in the package"; exit 1; fi
FLAG=""; if [ $STORE = 1 ]; then FLAG="--store"; fi
python3 -I - "$OUT" $FLAG <<'PY'
import json, re, sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
m = json.loads(z.read('manifest.json'))
names = set(z.namelist())
refs = [m['background']['service_worker'], *[i for c in m['content_scripts'] for i in c.get('js', []) + c.get('css', [])],
        *m.get('icons', {}).values(), m['action']['default_popup'], 'src/app/app.html', *([] if '--store' in sys.argv else ['src/desk.html', 'src/manage.html'])]
store = '--store' in sys.argv
if store:
    if 'key' in m: sys.exit('the store package must not contain a key')
    if m['name'] != 'Nexus for School' or len(m['name']) > 75 or len(m['description']) > 132: sys.exit('name or description')
    if sorted(m['permissions'] + m['optional_permissions']) != ['alarms', 'notifications', 'offscreen', 'scripting', 'storage', 'unlimitedStorage']: sys.exit('the store package asks for more than works in it')
    # One address besides the school's: where feedback goes. It stands in core/service.js and in the manifest, the same in both, and nowhere else.
    service = z.read('src/core/service.js').decode(); feedback = re.findall(r"const FEEDBACK = '(https://[a-z0-9.-]+)';", service)
    if len(feedback) != 1 or "const BASE = ''," not in service: sys.exit('only feedback may be open')
    policy = m['content_security_policy']['extension_pages']
    if policy != "script-src 'self'; object-src 'self'; connect-src 'self' https://*.schoology.com:* " + feedback[0]: sys.exit('the manifest allows other addresses than the school and ' + feedback[0])
    host = feedback[0].split('//')[1].encode()
    for n in names:
        rest = z.read(n).replace(host, b'') if n in ('manifest.json', 'src/core/service.js') else z.read(n)
        if host in rest or re.search(rb'workers\.dev|localhost:\d|127\.0\.0\.1:\d', rest): sys.exit('an address that does not belong into the store package: ' + n)
if not store and 'key' not in m: sys.exit('the development package keeps the key that fixes the extension ID')
if 'own/' in z.read('manifest.json').decode() or any(n.startswith('own/') or '/own/' in n for n in names): sys.exit('covers of one person must not be packaged')
missing = [r for r in refs if r not in names]
if missing: sys.exit("manifest points at files that are not packaged: %s" % missing)
PY
echo "Packaged: $OUT ($(echo "$LIST" | wc -l | tr -d ' ') files)"
