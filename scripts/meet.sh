#!/bin/bash
# Two real machines meet: Nexus's core on this Mac and Nexus for Android in the emulator, through a WebDAV server on this Mac, each with its own build, clock and key store.
# Needs the emulator running and both the shared tests and the Android tests built (scripts/android-app.sh debug; ./gradlew assembleDebugAndroidTest).
#   scripts/meet.sh home: the Windows program itself, built for this Mac, keeps the folder, and the phone finds it by the setup code alone.
set -euo pipefail; cd "$(dirname "$0")/.."; adb="${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb"; tmp="$(mktemp -d)"; trap 'kill $(jobs -p) 2>/dev/null || true; wait 2>/dev/null || true; rm -rf "$tmp"' EXIT
phone() { "$adb" shell am instrument -w -e class app.nexus.student.FlowTests#meetsAComputerThroughAServer -e meet "$1" -e code "'$(cat "$tmp/code")'" app.nexus.student.dev.test/app.nexus.student.StoppedClockRunner > "$tmp/phone.log" 2>&1 || true; }
if [ "${1:-}" = home ]; then
  NEXUS_HOME="$tmp/home" scripts/windows-app.sh meet "$tmp/code" > "$tmp/pc.log" 2>&1 & pc=$!; for _ in $(seq 180); do [ -s "$tmp/code" ] || ! kill -0 $pc 2>/dev/null || { sleep 0.5; continue; }; break; done; [ -s "$tmp/code" ] || { cat "$tmp/pc.log"; exit 1; }
  phone home; ok=0; wait $pc || ok=1; cat "$tmp/pc.log"; grep -E "^OK|Error|Exception|Refused|FlowTests.kt" "$tmp/phone.log" | head; grep -q "^OK (1 test)" "$tmp/phone.log" || ok=1; exit $ok
fi
python3 -I -B Shared/Tests/webdav.py 18435 "$tmp/dav" > "$tmp/server.log" 2>&1 & sleep 0.5
(cd Shared && NEXUS_MEET=http://127.0.0.1:18435/Meeting NEXUS_MEET_CODE="$tmp/code" swift test --skip-build --filter testAnotherMachineOnAnotherSystem > "$tmp/mac.log" 2>&1) & mac=$!
for _ in $(seq 60); do [ -s "$tmp/code" ] && break; sleep 0.5; done; [ -s "$tmp/code" ] || { cat "$tmp/mac.log"; exit 1; }
"$adb" shell am instrument -w -e class app.nexus.student.FlowTests#meetsAComputerThroughAServer -e meet http://10.0.2.2:18435/Meeting -e code "$(cat "$tmp/code")" app.nexus.student.dev.test/app.nexus.student.StoppedClockRunner > "$tmp/phone.log" 2>&1 || true
grep -q "^OK (1 test)" "$tmp/phone.log" || { sleep 3; pkill -P $mac 2>/dev/null || true; }      # no need to wait for a phone that gave up
ok=0; wait $mac || ok=1; grep -E "error:|Executed 1" "$tmp/mac.log" | sort -u | head; grep -E "^OK|Error|Exception|Refused|FlowTests.kt" "$tmp/phone.log" | head; grep -q "^OK (1 test)" "$tmp/phone.log" || ok=1
echo "In the server's folder: $(ls "$tmp/dav/Meeting" | wc -l | tr -d ' ') files, readable words: $(cat "$tmp/dav/Meeting"/* | grep -acE "chapter|phone|computer|school.schoology" || true)"; exit $ok
