#!/bin/bash
# Live two-way sync test on real Schoology data, without touching anything you use every day.
#
#  * Nexus Desk Dev opens on its own data folder (default ~/NexusLiveTest/desk-data), in "Test data" mode.
#  * A SEPARATE Chrome profile (default ~/NexusLiveTest/chrome-profile) gets its own native-messaging registration that points to
#    this Dev build's bridge and that data folder. Chrome reads a profile's own NativeMessagingHosts folder before the system one.
#  * Your daily Chrome profile, its extension and its registration, the installed Nexus Desk and ~/Library/Application Support/NexusDesk
#    are never read or written.
#
# Usage: NexusDesk/scripts/live-test.sh          build, check, open Desk and the test Chrome
#        NexusDesk/scripts/live-test.sh verify   afterwards: did the test Chrome really talk to the isolated bridge?
#        NEXUS_LIVE_HOME=<folder> uses another place; NEXUS_LIVE_NO_LAUNCH=1 sets up and checks without opening anything.
# A failed build stops everything: an older build is never opened by mistake.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(cd .. && pwd)"
LIVE="${NEXUS_LIVE_HOME:-$HOME/NexusLiveTest}"
case "$LIVE" in "$HOME/Library/Application Support"*) echo "Refusing to use $LIVE"; exit 1;; esac
DATA="$LIVE/desk-data"; PROFILE="$LIVE/chrome-profile"; LOG="$LIVE/bridge.log"
APP="$PWD/build/DerivedData/Build/Products/Debug/Nexus Desk Dev.app"
EXT_ID="dnbacdgjknkfkiokddeebkfkaeeblbdd"
fail() { echo "STOP: $*" >&2; exit 1; }

if [ "${1:-}" = "verify" ]; then
  [ -f "$LOG" ] || fail "no bridge calls recorded yet ($LOG). Load the extension in the test Chrome and turn on Nexus Desk sync, then run verify again."
  ours=$(grep -c "chrome-extension://$EXT_ID/" "$LOG" || true)
  echo "Bridge calls from the extension in the test profile: $ours (last: $(tail -1 "$LOG"))"
  [ "$ours" -gt 0 ] || fail "the bridge was only called by something else; the extension has not reached it."
  [ -f "$DATA/nexus.sqlite" ] || fail "no database in $DATA: Nexus Desk Dev has not run on this data folder."
  pgrep -f "$APP/Contents/MacOS" >/dev/null || fail "Nexus Desk Dev from this build is not running."
  echo "OK: the test Chrome profile reaches the isolated bridge and Desk runs on $DATA."
  exit 0
fi

source ../scripts/xcode-env.sh
mkdir -p "$LIVE"
echo "Building Nexus Desk Dev ($(git rev-parse --short HEAD)$(git diff --quiet HEAD -- . ../Shared ../Contracts 2>/dev/null || echo ' plus uncommitted changes'))..."
if ! xcodebuild -workspace ../Nexus.xcworkspace -scheme NexusDesk -configuration Debug -derivedDataPath build/DerivedData \
     -destination 'platform=macOS' -quiet build > "$LIVE/build.log" 2>&1; then
  tail -25 "$LIVE/build.log" >&2
  fail "the build failed (full log: $LIVE/build.log). Nothing was opened."
fi
BIN="$APP/Contents/MacOS/Nexus Desk Dev"; HELPER="$APP/Contents/Helpers/nexus-bridge"
[ -x "$BIN" ] && [ -x "$HELPER" ] || fail "the build succeeded but $APP is incomplete."
# The build we are about to open must be newer than every source file it was made from.
newest=$(find App ../Shared/Sources ../Contracts -type f \( -name '*.swift' -o -name '*.json' \) -exec stat -f '%m' {} + | sort -n | tail -1)
built=$(stat -f '%m' "$BIN")
[ "$built" -ge "$newest" ] || fail "Nexus Desk Dev is older than its source (built $built, newest source $newest). Nothing was opened."
echo "Build is current."

mkdir -p "$DATA" "$PROFILE/NativeMessagingHosts"
cat > "$LIVE/bridge.sh" <<SH
#!/bin/sh
echo "\$(date '+%Y-%m-%d %H:%M:%S') \$*" >> "$LOG"
NEXUSDESK_HOME="$DATA" exec "$HELPER" "\$@"
SH
chmod 755 "$LIVE/bridge.sh"
cat > "$PROFILE/NativeMessagingHosts/com.nexusdesk.bridge.json" <<JSON
{ "name": "com.nexusdesk.bridge", "description": "Nexus Desk live test bridge", "path": "$LIVE/bridge.sh", "type": "stdio",
  "allowed_origins": ["chrome-extension://$EXT_ID/"] }
JSON
# The registration must point at this script and the script at this build and data, and the bridge must answer (sync protocol 3).
python3 -I - "$PROFILE/NativeMessagingHosts/com.nexusdesk.bridge.json" "$LIVE/bridge.sh" "$HELPER" "$DATA" "$EXT_ID" <<'PY'
import json, struct, subprocess, sys
manifest, script, helper, data, ext = sys.argv[1:6]
m = json.load(open(manifest))
assert m['path'] == script, 'manifest does not point at the isolated bridge'
body = open(script).read()
assert helper in body and 'NEXUSDESK_HOME="%s"' % data in body, 'bridge script does not point at this build and data folder'
p = subprocess.Popen([script, 'chrome-extension://%s/' % ext], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
req = json.dumps({'type': 'ping'}).encode(); p.stdin.write(struct.pack('<I', len(req)) + req); p.stdin.flush()
n = struct.unpack('<I', p.stdout.read(4))[0]; reply = json.loads(p.stdout.read(n)); p.kill()
assert reply.get('ok') and reply.get('protocols', {}).get('sync') == 3, 'bridge answered wrongly: %r' % reply
print('Bridge check: the registration, the script, this build and protocol 3 all agree.')
PY
: > "$LOG"      # the check above was ours: only real Chrome calls count for `verify`
echo "Desk data:      $DATA"
echo "Chrome profile: $PROFILE"
echo "Extension to load (once, chrome://extensions > Developer mode > Load unpacked): $ROOT/NexusExtension"
[ "${NEXUS_LIVE_NO_LAUNCH:-0}" = 1 ] && exit 0
open -n --env NEXUSDESK_HOME="$DATA" "$APP"
for _ in $(seq 1 40); do pgrep -f "$APP/Contents/MacOS" >/dev/null && break; sleep 0.5; done
pgrep -f "$APP/Contents/MacOS" >/dev/null || fail "Nexus Desk Dev did not start."
open -na "Google Chrome" --args --user-data-dir="$PROFILE" --no-first-run --no-default-browser-check
echo "Opened. After turning on sync in the extension, run: NexusDesk/scripts/live-test.sh verify"
