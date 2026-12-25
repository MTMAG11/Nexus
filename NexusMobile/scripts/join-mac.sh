#!/bin/bash
# The real thing: "Nexus Dev" on your iPhone and "Nexus Desk Dev" on this Mac (NexusDesk/scripts/install-dev.sh) meet in the iCloud Drive folder "Nexus Dev".
# The phone shows a setup code, which is taken over the cable instead of by a camera. Both keep their data; only new things are added.
set -uo pipefail
cd "$(dirname "$0")/.."; export DEVELOPER_DIR="${DEVELOPER_DIR:-$(ls -d /Applications/Xcode*.app/Contents/Developer | tail -1)}"; . ./device.local
F="$HOME/Library/Mobile Documents/com~apple~CloudDocs/Nexus Dev"; A="/Applications/Nexus Desk Dev.app"; DATA="$HOME/Library/Application Support/NexusDesk-Live"; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
[ -d "$A" ] && [ -d "$F" ] || { echo "Install Nexus Desk Dev and make the folder first"; exit 2; }
ID="dev.nexus.$(echo "$TEAM" | tr 'A-Z' 'a-z').mobile"; copy() { xcrun devicectl device copy from --device "$PHONE" --domain-type appDataContainer --domain-identifier "$ID" --source tmp/code.txt --destination "$T/code.txt" > /dev/null 2>&1; }
copy && cp "$T/code.txt" "$T/old.txt"; rm -f "$T/code.txt"
TEST_RUNNER_OWN_FOLDER="Nexus Dev" LIMIT=480 ./scripts/device.sh own testShareWithTheMac & p=$!
while kill -0 $p 2>/dev/null; do sleep 4; copy && ! cmp -s "$T/code.txt" "$T/old.txt" && break; done
if [ -s "$T/code.txt" ] && ! cmp -s "$T/code.txt" "$T/old.txt"; then      # an old code is no code
  echo "  $(date +%H:%M:%S) the Mac has the code"; for x in $(pgrep -x "Nexus Desk Dev"); do kill "$x"; done; sleep 1
  open -n --env NEXUSDESK_HOME="$DATA" --env NEXUSDESK_ICLOUD=1 --env NEXUSDESK_SYNC="$F" --env NEXUSDESK_JOIN="$T/code.txt" "$A"
fi
wait $p; rc=$?; grep -oE "own: .*" out/device-own.log | sort -u | cut -c1-200; exit $rc
