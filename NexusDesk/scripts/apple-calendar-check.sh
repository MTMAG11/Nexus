#!/bin/bash
# Saves, changes and deletes events in Apple Calendar for real, through Nexus Desk Dev (invented data in a temporary folder). It makes a calendar called
# "Nexus test, safe to delete" and removes it at the end. It is kept on this Mac only; a Mac without "On My Mac" calendars needs ICLOUD=1, which puts it in
# the person's iCloud for that minute: ask them first. The first run needs a person: macOS asks whether Nexus Desk Dev may use
# the calendars. Events in other calendars are not read. Exit 0 only when every check passed. NOBUILD=1 uses the last build.
set -uo pipefail
cd "$(dirname "$0")/.."
source ../scripts/xcode-env.sh
DD="${DERIVED:-build/DerivedData}"
[ "${NOBUILD:-0}" = 1 ] || xcodebuild -project NexusDesk.xcodeproj -scheme NexusDesk -configuration Debug -derivedDataPath "$DD" -destination 'platform=macOS' -quiet build || exit 1
HOMEDIR="$(mktemp -d)"; OUT="$HOMEDIR/result.txt"; trap 'rm -rf "$HOMEDIR"' EXIT
# Opened by macOS, not from this shell, so the question names Nexus Desk Dev and the answer is given to it alone.
open -n -W --env NEXUSDESK_HOME="$HOMEDIR/data" --env NEXUSDESK_DEMO=1 --env NEXUSDESK_APPLECHECK="$OUT" --env NEXUSDESK_APPLECHECK_ICLOUD="${ICLOUD:-0}" "$DD/Build/Products/Debug/Nexus Desk Dev.app" --args -ApplePersistenceIgnoreState YES & P=$!
echo "If macOS asks whether Nexus Desk Dev may use your calendars, choose Allow Full Access."
for _ in $(seq 1 "${WAIT:-180}"); do [ -f "$OUT" ] && break; kill -0 $P 2>/dev/null || break; sleep 1; done
[ -f "$OUT" ] || { pkill -f "$PWD/$DD/Build/Products/Debug/Nexus Desk Dev.app" 2>/dev/null; echo "FAILED: no answer"; exit 1; }
cat "$OUT"; tail -1 "$OUT" | grep -q DONE && ! grep -q "^FAIL" "$OUT"
