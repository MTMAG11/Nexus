#!/bin/bash
# Works the calendar in Desk's own window (Debug build, invented data in a temporary folder) and says what passed. The real pointer, screen and data
# are not touched. About a minute after the build. Exit 0 only when every check passed. NOBUILD=1 uses the last build; ZONE=<identifier> puts the school there.
set -uo pipefail
cd "$(dirname "$0")/.."
source ../scripts/xcode-env.sh
DD="${DERIVED:-build/DerivedData}"
[ "${NOBUILD:-0}" = 1 ] || xcodebuild -project NexusDesk.xcodeproj -scheme NexusDesk -configuration Debug -derivedDataPath "$DD" -destination 'platform=macOS' -quiet build || exit 1
HOMEDIR="$(mktemp -d)"; OUT="$HOMEDIR/result.txt"; trap 'rm -rf "$HOMEDIR"' EXIT
env NEXUSDESK_HOME="$HOMEDIR/data" NEXUSDESK_DEMO=1 NEXUSDESK_CALCHECK="$OUT" ${ZONE:+NEXUSDESK_SCHOOLZONE="$ZONE"} "$DD/Build/Products/Debug/Nexus Desk Dev.app/Contents/MacOS/Nexus Desk Dev" -ApplePersistenceIgnoreState YES > "$HOMEDIR/log.txt" 2>&1 & P=$!
for _ in $(seq 1 90); do [ -f "$OUT" ] && break; kill -0 $P 2>/dev/null || break; sleep 1; done
kill $P 2>/dev/null; wait $P 2>/dev/null
[ -f "$OUT" ] || { grep "Nexus Desk Dev\[" "$HOMEDIR/log.txt" | tail -4; echo "FAILED: no result"; exit 1; }
cat "$OUT"; tail -1 "$OUT" | grep -q DONE && ! grep -q "^FAIL" "$OUT"
