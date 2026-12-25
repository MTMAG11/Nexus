#!/bin/bash
# Installs the development version beside the released app: /Applications/Nexus Desk Dev.app, with its own identity, settings and data folder
# (~/Library/Application Support/NexusDesk-Live). The released app, its data and Chrome's registration are only read, never changed.
#   scripts/install-dev.sh          builds and installs; its data stays
#   scripts/install-dev.sh --seed   the same, and on an empty data folder first copies in the released app's data, to be tried with real work
# It says "Test data" in the sidebar. To remove it, delete the app and that folder.
set -euo pipefail
cd "$(dirname "$0")/.."
source ../scripts/xcode-env.sh
APP="/Applications/Nexus Desk Dev.app"; DATA="$HOME/Library/Application Support/NexusDesk-Live"; REAL="$HOME/Library/Application Support/NexusDesk"
if pgrep -f "$APP/Contents/MacOS" >/dev/null; then echo "Quit the installed Nexus Desk Dev first, then run this again."; exit 1; fi
xcodebuild -workspace ../Nexus.xcworkspace -scheme NexusDesk -configuration Debug -derivedDataPath build/DerivedData -destination 'platform=macOS' -quiet build
STAGE="$(mktemp -d)"; trap 'rm -rf "$STAGE"' EXIT
ditto "build/DerivedData/Build/Products/Debug/Nexus Desk Dev.app" "$STAGE/app"
P="$STAGE/app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Delete :LSEnvironment" "$P" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :LSEnvironment dict" -c "Add :LSEnvironment:NEXUSDESK_HOME string $DATA" -c "Add :LSEnvironment:NEXUSDESK_ICLOUD string 1" "$P"
codesign --force --sign - --preserve-metadata=identifier,entitlements,flags "$STAGE/app"; codesign --verify --deep "$STAGE/app"
if [ "${1:-}" = "--seed" ]; then
  if [ -f "$DATA/nexus.sqlite" ]; then echo "$DATA has data already, so nothing was copied in."
  elif [ -f "$REAL/nexus.sqlite" ]; then
    (umask 077; mkdir -p "$DATA")
    # Without the installation's name (two devices must not share one) and without its shared-folder settings.
    python3 -I - "$REAL" "$DATA" <<'PY'
import os, shutil, sqlite3, sys
real, data = sys.argv[1:]
a = sqlite3.connect('file:' + real.replace(' ', '%20') + '/nexus.sqlite?mode=ro', uri=True); b = sqlite3.connect(data + '/nexus.sqlite'); a.backup(b); b.close(); os.chmod(data + '/nexus.sqlite', 0o600)
for f in ('Assets', 'Grades'):
    if os.path.isdir(f'{real}/{f}'): shutil.copytree(f'{real}/{f}', f'{data}/{f}')
print('Copied the released app\'s data in.')
PY
  else echo "There is no data to copy in."; fi
fi
rm -rf "$APP"; ditto "$STAGE/app" "$APP"
echo "Installed: $APP ($(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist"), $(git rev-parse --short HEAD)$(git diff --quiet HEAD -- . ../Shared || echo ' plus uncommitted changes'))"
