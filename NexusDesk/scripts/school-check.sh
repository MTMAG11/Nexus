#!/bin/bash
# Nexus Desk against the invented school: signs in, reads everything, walks through a course, and tries being offline, signed out and somebody else. Data of
# its own in a temporary folder, no real school. Pictures and the result stay in build/school-check until the next run. NOBUILD=1 uses the last build.
set -uo pipefail
cd "$(dirname "$0")/.."
source ../scripts/xcode-env.sh
[ "${NOBUILD:-0}" = 1 ] || xcodebuild -workspace ../Nexus.xcworkspace -scheme NexusDesk -configuration Debug -derivedDataPath build/DerivedData -destination 'platform=macOS' -quiet build || exit 1
PORT="${LABPORT:-8795}"; DATA="$(mktemp -d)"; OUT="$PWD/build/school-check"; rm -rf "$OUT"; mkdir -p "$OUT"
python3 -I -B ../NexusMobile/lab/server.py "$PORT" > "$OUT/server.log" 2>&1 & LAB=$!
trap 'kill $LAB $APP 2>/dev/null; rm -rf "$DATA"' EXIT; APP=
sleep 1
NEXUSDESK_HOME="$DATA" NEXUSDESK_LABPORT="$PORT" NEXUSDESK_SCHOOLCHECK="$OUT" "build/DerivedData/Build/Products/Debug/Nexus Desk Dev.app/Contents/MacOS/Nexus Desk Dev" -ApplePersistenceIgnoreState YES > "$OUT/app.log" 2>&1 & APP=$!
for _ in $(seq 1 "${WAIT:-240}"); do grep -q DONE "$OUT/result.txt" 2>/dev/null && break; kill -0 $APP 2>/dev/null || break; sleep 1; done
cat "$OUT/result.txt"; grep -q DONE "$OUT/result.txt" && ! grep -q "^FAIL" "$OUT/result.txt"
