#!/bin/bash
# Builds Nexus Mobile once and runs its tests, one after the other, on the one simulator this project keeps (AGENTS.md, "Disk space and simulators").
# Every result comes from an exit code. Logs and screenshots stay in out/ until "make tidy"; the large result files go at once (KEEP=1 keeps them).
# Shuts down only what it started. Makes no simulator. Invented data only.
#   scripts/sim-test.sh                      everything one iPhone can show
#   scripts/sim-test.sh only <Class[/test]>...     some tests           LABEL=unit scripts/sim-test.sh only      the unit tests
#   SECOND="<name>" / PAD="<name>"  another iPhone for the test of two phones / an iPad for its tests, when the owner has allowed one
#   DEVICE="<name>" another simulator that exists     SCHEME=NexusOne: its tests; SCHEME=EnhancedSchoology with "only"
#   NOBUILD=1 to use the last build, THEME=<id> for the tour in another theme, LIMIT=<seconds>
set -uo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-$(ls -d /Applications/Xcode*.app/Contents/Developer | tail -1)}"
DEVICE="${DEVICE:-iPhone 18 Pro}"; SECOND="${SECOND:-}"; PAD="${PAD:-}"; LIMIT="${LIMIT:-2400}"; export SCHEME="${SCHEME:-NexusMobile}"
case "$SCHEME" in NexusMobile) UI=NexusMobileUITests;; NexusOne) UI=OneUITests; export LAB=1;; *) UI=EnhancedUITests;; esac
../scripts/storage.sh check || exit 3; NEXUS_SIMULATOR="$DEVICE" ../scripts/storage.sh simulator > /dev/null || exit 4
mkdir -p out; fail=0; say() { echo "$(date +%H:%M:%S)  $*"; }
# The extension inside these apps knows the invented school only when it was made for it. Without this every test of it fails and seems a real fault.
case "${SCHEME:-}" in NexusOne|EnhancedSchoology) if [ "${NOBUILD:-0}" = 1 ] && [ "$(cat Enhanced/Built/.made 2>/dev/null)" != lab ]; then echo "The last build was made for the real Schoology. Build again with LAB=1."; exit 2; fi;; esac
[ "${NOBUILD:-0}" = 1 ] || ./scripts/project.sh || exit 2      # the last build needs no new project, and runs side by side would write it at once
if [ "${NOBUILD:-0}" != 1 ]; then
  say "building"; xcodebuild build-for-testing -project NexusMobile.xcodeproj -scheme "$SCHEME" -destination "generic/platform=iOS Simulator" ONLY_ACTIVE_ARCH=YES ARCHS=arm64 -derivedDataPath DD -quiet > out/build.log 2>&1 \
    || { grep -E "error:" out/build.log | sort -u | head -20; say "BUILD FAILED (out/build.log)"; exit 1; }
fi
udid() { xcrun simctl list devices available -j | python3 -I -c "import json,sys;print(next((d['udid'] for l in json.load(sys.stdin)['devices'].values() for d in l if d['name']==sys.argv[1]),''))" "$1"; }
started=(); results=(); boot() { local u; u=$(udid "$1"); [ -n "$u" ] || { say "no simulator called $1"; exit 2; }; xcrun simctl list devices booted | grep -q "$u" || { xcrun simctl boot "$u" && started+=("$u"); }; }
finish() { [ "${KEEP:-0}" = 1 ] || for r in ${results[@]+"${results[@]}"}; do rm -rf "$r"; done; for s in $(cat "out/servers.$$" 2>/dev/null); do kill "$s" 2>/dev/null; done; rm -rf "out/servers.$$" "out/dav.$$"; for u in ${started[@]+"${started[@]}"}; do xcrun simctl shutdown "$u" 2>/dev/null; done; ../scripts/storage.sh simulator-snapshots; }
trap finish EXIT; trap "exit 130" INT; trap "exit 143" TERM HUP
caffeinate -i -w $$ &
# The invented school: LABPORT gives a run that shares the time with another its own, since each changes how the school behaves.
export LABPORT="${LABPORT:-8765}"
school() { nc -z 127.0.0.1 "$1" 2>/dev/null && return; python3 -I lab/server.py "$1" > "out/server-$1.log" 2>&1 & echo $! >> "out/servers.$$"; sleep 1; }
# A folder over WebDAV, as a server of the student's own gives it: one port above the school, emptied with the run.
dav() { nc -z 127.0.0.1 "$1" 2>/dev/null && return; python3 -I ../Shared/Tests/webdav.py "$1" "out/dav.$$" > /dev/null 2>&1 & echo $! >> "out/servers.$$"; }
run() { # label, device, tests...
  local l=$1 d=$2 s=$SECONDS only=() rc; shift 2; for t in "$@"; do only+=("-only-testing:$UI/$t"); done
  case "$l" in unit) only=("-only-testing:NexusMobileTests");; unit-*) only=(); for t in "$@"; do only+=("-only-testing:NexusMobileTests/$t"); done;; esac
  school "$LABPORT"; dav $((LABPORT + 1))
  # The prototype starts from nothing: what its extension kept goes with the app.
  case "$SCHEME" in EnhancedSchoology|NexusOne) for i in schoology one mobile; do xcrun simctl uninstall "$(udid "$d")" com.nexusdesk.$i; done;; esac 2>/dev/null      # each brings an extension to Safari, and a test must not meet the other one, nor what Nexus left for it
  # Safari keeps its tabs, and what an extension stored even when its app is gone. A test of it begins without either: an old tab of another invented
  # school is another account to the extension. This simulator's Safari only; nothing else is ever opened in it.
  # A mark made in Safari by one test comes back in the next one, as it should for a student: each class of Nexus One's tests is a run of its own.
  case "$SCHEME $*" in *Safari*|NexusOne*) local u; u=$(udid "$d"); xcrun simctl terminate "$u" com.apple.mobilesafari 2>/dev/null
    [ -n "$u" ] && for f in ~/Library/Developer/CoreSimulator/Devices/"$u"/data/{Library/Safari/{SafariTabs,BrowserState}.db*,Containers/Data/Application/*/Library/WebKit/com.apple.mobilesafari/WebExtensions/Default/com.nexusdesk.*}; do [ -e "$f" ] && rm -rf "$f"; done;; esac
  # Nexus Mobile beside it, for the test of both, when it has been built.
  beside=0; [ "$SCHEME" = EnhancedSchoology ] && case "$*" in *testSharesWithNexus*) ;; *) false;; esac && [ -d DD/Build/Products/Debug-iphonesimulator/NexusMobile.app ] && xcrun simctl install "$(udid "$d")" DD/Build/Products/Debug-iphonesimulator/NexusMobile.app 2>/dev/null && beside=1
  rm -rf "out/$l.xcresult" "out/shots-$l"; results+=("out/$l.xcresult")
  TEST_RUNNER_BESIDE=$beside TEST_RUNNER_LABPORT="$LABPORT" TEST_RUNNER_TOUR_THEME="${THEME:-}" perl -e 'alarm shift; exec @ARGV' "$LIMIT" xcodebuild test-without-building -project NexusMobile.xcodeproj -scheme "$SCHEME" -destination "platform=iOS Simulator,name=$d" -derivedDataPath DD -collect-test-diagnostics never -resultBundlePath "out/$l.xcresult" "${only[@]}" > "out/$l.log" 2>&1
  rc=$?; [ $rc != 142 ] || say "$l TIMED OUT after ${LIMIT}s"
  [ $rc != 0 ] || grep -qE "' (passed|skipped) \(" "out/$l.log" || { rc=9; say "$l RAN NOTHING: is the test in the last build?"; }      # xcodebuild calls that a success
  # Every test that began has to have ended, whatever xcodebuild says at the end.
  b=$(grep -oE "Test Case '[^']+' started" "out/$l.log" | sort -u | cut -d"'" -f2 | while read -r x; do grep -qF "Test Case '$x' passed" "out/$l.log" || grep -qF "Test Case '$x' failed" "out/$l.log" || grep -qF "Test Case '$x' skipped" "out/$l.log" || echo "$x"; done)
  [ -z "$b" ] || { say "$l NEVER ENDED: $b"; [ $rc != 0 ] || rc=10; }
  say "$l on $d: $([ $rc = 0 ] && echo passed || echo "FAILED ($rc)"), $(grep -c "' passed (" "out/$l.log") passed, $(grep -c "' failed (" "out/$l.log") failed, $(grep -c "' skipped (" "out/$l.log") skipped, $((SECONDS-s))s"
  # Now and then XCTest misses that an animation is over, and every touch then waits a minute. The app is at rest (looked at with a debugger, see the development log of 2026-12-25).
  w=$(grep -c "animations complete notification not received" "out/$l.log"); [ "$w" -lt 3 ] || { say "$l: the app did not come to rest $w times; log and pictures kept in out/unrest-$l"; rm -rf "out/unrest-$l"; mkdir "out/unrest-$l"; cp "out/$l.log" "out/unrest-$l/"; }
  [ $rc = 0 ] || grep -E "error:" "out/$l.log" | sort -u | head -8
  xcrun xcresulttool export attachments --path "out/$l.xcresult" --output-path "out/shots-$l" > /dev/null 2>&1
  python3 -I - "out/shots-$l" <<'P' 2>/dev/null
import json,os,re,sys
d=sys.argv[1]
for t in json.load(open(d+'/manifest.json')):
    for a in t['attachments']:
        n=re.sub(r'_\d+_[0-9A-F-]{36}','',a['suggestedHumanReadableName']); os.replace(f"{d}/{a['exportedFileName']}",f"{d}/{n}")
P
  return $rc
}
up() { boot "$1"; perl -e 'alarm 240; exec @ARGV' xcrun simctl bootstatus "$(udid "$1")" > /dev/null 2>&1; }      # until it is really up: XCTest loses count of animations on a Mac still busy starting one
up "$DEVICE"
if [ "$SCHEME" = NexusOne ] && [ $# = 0 ]; then run one "$DEVICE" OneTests || fail=1; run trouble "$DEVICE" TroubleTests || fail=1
elif [ "${1:-}" = only ]; then shift; run "${LABEL:-only}" "$DEVICE" "$@" || fail=1
else
  run unit "$DEVICE" || fail=1
  run look "$DEVICE" TourTests AccessTests CalendarTests AppearanceTests || fail=1
  run courses "$DEVICE" CourseTests DayTests || fail=1      # were in no list until 2026-12-28
  run work "$DEVICE" WorkTests StateTests MoreTests FocusTests || fail=1
  run projects "$DEVICE" ProjectTests || fail=1      # by itself: after the focus tests XCTest twice missed the end of a keyboard's animation in it (2026-12-30), alone never
  run school "$DEVICE" SchoolTests || fail=1
  if [ -n "$SECOND" ]; then
    rm -rf /tmp/nexus-mobile-pair /tmp/nexus-mobile-pair-code.txt; mkdir -p /tmp/nexus-mobile-pair; up "$SECOND"      # this test's own folder, invented data only
    # The phone that shows the code has to be open to answer it, so these two run at once.
    run pair-1 "$DEVICE" PairTests/testFirst & p1=$!; run pair-2 "$SECOND" PairTests/testSecond || fail=1; wait $p1 && run pair-3 "$DEVICE" PairTests/testFirstAgain || fail=1
    rm -rf /tmp/nexus-mobile-pair /tmp/nexus-mobile-pair-code.txt
  else say "NOT RUN: PairTests, which need a second iPhone (SECOND)"; fi
  if [ -n "$PAD" ]; then up "$PAD"; run pad "$PAD" PadTests AppearanceTests/testTheWholeLibraryScrolls AppearanceTests/testThemeIsKept || fail=1; else say "NOT RUN: PadTests, which need an iPad (PAD)"; fi
fi
say "$([ $fail = 0 ] && echo "ALL THAT RAN PASSED" || echo "SOMETHING FAILED: see NexusMobile/out/")"; exit $fail
