#!/bin/bash
# Installs an older version in a simulator, fills it, installs this version over it and compares what is stored, value by value. Invented data only.
#   scripts/upgrade-check.sh <commit> [NexusMobile|EnhancedSchoology|NexusOne] ["iPhone 18 Pro"]       NOBUILD=1 uses the last builds of both, NOBUILD=old the older one's
# NexusOne: Nexus Mobile as it was, and the combined app installed over it as its update.
# The older version is built in a folder of its own under out/, from the repository's history; no branch is made or changed.
set -uo pipefail
cd "$(dirname "$0")/.."; export DEVELOPER_DIR="${DEVELOPER_DIR:-$(ls -d /Applications/Xcode*.app/Contents/Developer | tail -1)}" LAB=1
OLD=$1; S=${2:-NexusMobile}; DEV=${3:-iPhone 18 Pro}; ROOT=$PWD/out/upgrade-$S; TREE=$ROOT/tree; mkdir -p "$ROOT"
OLDS=$S; NEWDD=$PWD/DD; AS=();
[ "$S" = NexusOne ] && { OLDS=NexusMobile; NEWDD=$PWD/DD; AS=(NEXUS_ONE_AS=mobile); }
[ "$S" != EnhancedSchoology ] && { APP=com.nexusdesk.mobile; UI=NexusMobileUITests; BEFORE=Before; AFTER=UpgradeTests; IN=UITests; } || { APP=com.nexusdesk.schoology; UI=EnhancedUITests; BEFORE=BeforeSchoology; AFTER=UpgradeSchoologyTests; IN=Enhanced/UITests; }
../scripts/storage.sh check || exit 3
say() { echo "$(date +%H:%M:%S)  $*"; }
build() { (cd "$1" && ./scripts/project.sh && xcodebuild build-for-testing -project NexusMobile.xcodeproj -scheme $4 ${5:-} -destination "generic/platform=iOS Simulator" ONLY_ACTIVE_ARCH=YES ARCHS=arm64 -derivedDataPath "$2" -quiet) > "$3" 2>&1 || { grep "error:" "$3" | sort -u | head; say "BUILD FAILED ($3)"; exit 1; }; }
if [ "${NOBUILD:-0}" = 0 ]; then
  rm -rf "$TREE"; mkdir -p "$TREE"; git -C .. archive "$OLD" NexusMobile Shared NexusExtension Contracts Nexus.xcworkspace version.json | tar -x -C "$TREE" || exit 2
  # The older app is as it was; only the hands that fill it are today's, which wait for a row to stand still.
  cp scripts/upgrade/$BEFORE.swift "$TREE/NexusMobile/$IN/"; [ "$IN" != UITests ] || cp UITests/PhoneCase.swift "$TREE/NexusMobile/UITests/"; say "building $OLD"; build "$TREE/NexusMobile" "$ROOT/DD" "$ROOT/build-old.log" $OLDS; say "building this version"
fi
[ "${NOBUILD:-0}" = 1 ] || build "$PWD" "$NEWDD" "$ROOT/build-new.log" $S ${AS[@]+"${AS[@]}"}
U=$(xcrun simctl list devices available -j | python3 -I -c "import json,sys;print(next((d['udid'] for l in json.load(sys.stdin)['devices'].values() for d in l if d['name']==sys.argv[1]),''))" "$DEV"); [ -n "$U" ] || exit 2
nc -z 127.0.0.1 8765 2>/dev/null && { say "something uses port 8765 already"; exit 2; }
xcrun simctl list devices booted | grep -q "$U" && MINE=0 || { MINE=1; xcrun simctl boot "$U"; }
python3 -I "$TREE/NexusMobile/lab/server.py" > "$ROOT/server.log" 2>&1 & SV=$!; trap 'kill $SV; wait $SV 2>/dev/null; [ $MINE = 0 ] || xcrun simctl shutdown "$U"; [ "${KEEP:-0}" = 1 ] || rm -rf "$TREE" "$ROOT/DD" "$ROOT/old" "$ROOT/new"' EXIT; sleep 1      # the older school too: its sign-ins must go on working
test_() { perl -e 'alarm shift; exec @ARGV' "${LIMIT:-900}" xcodebuild test-without-building -project "$1/NexusMobile.xcodeproj" -scheme $4 -destination "id=$U" -derivedDataPath "$2" -collect-test-diagnostics never "-only-testing:$5/$3" > "$ROOT/$3.log" 2>&1 || { grep "error:" "$ROOT/$3.log" | sort -u | head -5; say "$3 FAILED ($ROOT/$3.log)"; return 1; }; say "$3 passed"; }
keep() { rm -rf "$ROOT/$1"; mkdir -p "$ROOT/$1"; cp -R "$(xcrun simctl get_app_container "$U" $APP data)/Library" "$ROOT/$1/"; }
for i in mobile one schoology; do xcrun simctl uninstall "$U" com.nexusdesk.$i 2>/dev/null; done      # nobody beside it: Nexus and the extension would link to each other, which is a change of its own
test_ "$TREE/NexusMobile" "$ROOT/DD" $BEFORE $OLDS $UI || exit 1
# A course dressed by hand before anything was linked (0.8.4 let the extension's defaults replace it).
[ "$S" = EnhancedSchoology ] || python3 -I scripts/upgrade/dress.py "$(xcrun simctl get_app_container "$U" $APP data)/Library/Application Support/Nexus" || exit 1
keep old; NEWUI=$UI; [ "$S" = NexusOne ] && NEWUI=OneUITests; test_ "$PWD" "$NEWDD" $AFTER $S $NEWUI || exit 1; keep new
python3 -I scripts/upgrade/compare.py "$ROOT/old/Library" "$ROOT/new/Library" $OLDS
