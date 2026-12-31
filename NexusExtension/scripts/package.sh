#!/bin/bash
# Packages the extension as a zip for loading or inspection and checks what went into it.
# Output: NexusExtension/build/nexus-extension-<public version>.zip. Nothing is published anywhere.
set -euo pipefail
cd "$(dirname "$0")/.."
# --store: the upload for the Chrome Web Store. It leaves out the `key` field (the store assigns its own ID).
STORE=0; [ "${1:-}" = "--store" ] && STORE=1
python3 -I ../scripts/version.py check
VERSION="$(python3 -I ../scripts/version.py get extension)"
SUFFIX=""; if [ $STORE = 1 ]; then SUFFIX="-store"; fi
OUT="build/nexus-extension-$VERSION$SUFFIX.zip"
mkdir -p build
rm -f "$OUT"
STAGE="$(mktemp -d)"; trap 'rm -rf "$STAGE"' EXIT
cp -R src icons "$STAGE/"; rm -f "$STAGE/icons/source.svg"; find "$STAGE" -name '.DS_Store' -delete
if [ $STORE = 1 ]; then python3 -I -c "import json;m=json.load(open('manifest.json'));m.pop('key',None);json.dump(m,open('$STAGE/manifest.json','w'),indent=2)"; else cp manifest.json "$STAGE/"; cp docs/beta-install.txt "$STAGE/INSTALL.txt"; fi      # testers get the steps with the files; the store upload does not need them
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
import json, sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
m = json.loads(z.read('manifest.json'))
names = set(z.namelist())
refs = [m['background']['service_worker'], *[i for c in m['content_scripts'] for i in c.get('js', []) + c.get('css', [])],
        *m.get('icons', {}).values(), m['action']['default_popup'], 'src/app/app.html', 'src/desk.html', 'src/manage.html']
import re
store = '--store' in sys.argv
if store and 'key' in m: sys.exit('the store package must not contain a key')
if not store and 'key' not in m: sys.exit('the development package keeps the key that fixes the extension ID')
missing = [r for r in refs if r not in names]
if missing: sys.exit("manifest points at files that are not packaged: %s" % missing)
PY
echo "Packaged: $OUT ($(echo "$LIST" | wc -l | tr -d ' ') files)"
