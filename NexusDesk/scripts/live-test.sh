#!/bin/bash
# Live two-way sync test on real Schoology data, without touching anything you use every day.
#
#  * Nexus Desk Dev opens on its own data folder (default ~/NexusLiveTest/desk-data), in "Test data" mode.
#  * A SEPARATE Chrome profile (default ~/NexusLiveTest/chrome-profile) gets its own native-messaging registration that points to
#    this Dev build's bridge and that data folder. Chrome reads a profile's own NativeMessagingHosts folder before the system one.
#  * Your daily Chrome profile, its extension and its registration, the installed Nexus Desk and ~/Library/Application Support/NexusDesk
#    are never read or written.
#
# Usage: NexusDesk/scripts/live-test.sh        (build, set up, open Desk and the test Chrome)
#        NEXUS_LIVE_HOME=<folder> to use another place; NEXUS_LIVE_NO_LAUNCH=1 to set up without opening anything.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(cd .. && pwd)"
LIVE="${NEXUS_LIVE_HOME:-$HOME/NexusLiveTest}"
case "$LIVE" in "$HOME/Library/Application Support"*|"$HOME/Library/Application Support/Google"*) echo "Refusing to use $LIVE"; exit 1;; esac
DATA="$LIVE/desk-data"; PROFILE="$LIVE/chrome-profile"
source ../scripts/xcode-env.sh
xcodebuild -workspace ../Nexus.xcworkspace -scheme NexusDesk -configuration Debug -derivedDataPath build/DerivedData -destination 'platform=macOS' -quiet build 2>&1 | grep -E "error:" | grep -v "exit code 0" || true
APP="$PWD/build/DerivedData/Build/Products/Debug/Nexus Desk Dev.app"
[ -d "$APP" ] || { echo "The Dev build is missing: $APP"; exit 1; }
mkdir -p "$DATA" "$PROFILE/NativeMessagingHosts"
cat > "$LIVE/bridge.sh" <<SH
#!/bin/sh
NEXUSDESK_HOME="$DATA" exec "$APP/Contents/Helpers/nexus-bridge" "\$@"
SH
chmod 755 "$LIVE/bridge.sh"
cat > "$PROFILE/NativeMessagingHosts/com.nexusdesk.bridge.json" <<JSON
{ "name": "com.nexusdesk.bridge", "description": "Nexus Desk live test bridge", "path": "$LIVE/bridge.sh", "type": "stdio",
  "allowed_origins": ["chrome-extension://dnbacdgjknkfkiokddeebkfkaeeblbdd/"] }
JSON
echo "Desk data:      $DATA"
echo "Chrome profile: $PROFILE"
echo "Extension to load (once, chrome://extensions > Developer mode > Load unpacked): $ROOT/NexusExtension"
[ "${NEXUS_LIVE_NO_LAUNCH:-0}" = 1 ] && exit 0
open -n --env NEXUSDESK_HOME="$DATA" "$APP"
open -na "Google Chrome" --args --user-data-dir="$PROFILE" --no-first-run --no-default-browser-check
