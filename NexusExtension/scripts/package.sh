#!/bin/bash
# Packages the extension as a zip for loading or inspection and checks what went into it.
# Output: NexusExtension/build/nexus-extension-<version>.zip. Nothing is published anywhere.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="$(python3 -I -c "import json;print(json.load(open('manifest.json'))['version'])")"
OUT="build/nexus-extension-$VERSION.zip"
mkdir -p build
rm -f "$OUT"
zip -qr "$OUT" manifest.json src icons -x '*.DS_Store'
LIST="$(unzip -Z1 "$OUT")"
for need in manifest.json src/background.js src/content.js src/parser.js icons/icon128.png; do
  echo "$LIST" | grep -qx "$need" || { echo "FAIL: $need is missing from the package"; exit 1; }
done
if echo "$LIST" | grep -qE '(^|/)(tests|scripts|build)/|\.(md|sh)$'; then echo "FAIL: development files are in the package"; exit 1; fi
python3 -I - "$OUT" <<'PY'
import json, sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
m = json.loads(z.read('manifest.json'))
names = set(z.namelist())
refs = [m['background']['service_worker'], *[i for c in m['content_scripts'] for i in c.get('js', []) + c.get('css', [])],
        *m.get('icons', {}).values(), m['action']['default_popup']]
missing = [r for r in refs if r not in names]
if missing: sys.exit("manifest points at files that are not packaged: %s" % missing)
PY
echo "Packaged: $OUT ($(echo "$LIST" | wc -l | tr -d ' ') files)"
