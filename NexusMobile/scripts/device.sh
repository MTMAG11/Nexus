#!/bin/bash
# Nexus Mobile and the Schoology prototype on your own iPhone. First run on a real one 2026-12-24.
#   scripts/device.sh check       what is ready and what is missing, one line each; changes nothing
#   scripts/device.sh             build, install and open Nexus Mobile (invented student: "device.sh mobile sample")
#   scripts/device.sh schoology   the same for Enhanced Schoology, with its Safari extension
#   scripts/device.sh test        touch tests on the phone with the invented student. ERASES this test copy's data, so do it before signing in
#   scripts/device.sh own         looks and a real reminder on the app as it is: resets nothing, removes its own tasks. The person allows notifications
#   scripts/device.sh build       build for a phone without signing: works without a phone or an account
# NexusMobile/device.local holds two lines and is never committed:
#   TEAM=XXXXXXXXXX               Xcode > Settings > Accounts, or a target's Signing tab
#   PHONE=<identifier>            xcrun devicectl list devices
# The copies are called "Nexus Dev" and have their own identity (made from your team), so a later real Nexus never meets their data.
# Installing again keeps data; deleting the app erases it. With a free Apple Account an app stops opening after 7 days: run this again.
set -uo pipefail
cd "$(dirname "$0")/.."; export DEVELOPER_DIR="${DEVELOPER_DIR:-$(ls -d /Applications/Xcode*.app/Contents/Developer | tail -1)}"; mkdir -p out
what="${1:-mobile}"; TEAM=""; PHONE=""; [ ! -f device.local ] || . ./device.local
note() { printf '%-9s %s\n' "$1" "$2"; }
problems() { grep -E "error:|requires|No Account|not available" "$1" | sed -E "s/${TEAM:-@@}/<team>/g;s/${PHONE:-@@}/<phone>/g" | sort -u | head -8; }
if [ "$what" = check ]; then
  xcodebuild -version | head -1 | sed 's/^/ready     /'; xcrun --sdk iphoneos --show-sdk-version > /dev/null 2>&1 && note ready "iPhone tools" || note missing "iPhone tools: Xcode > Settings > Components"
  command -v xcodegen > /dev/null && note ready XcodeGen || note missing "XcodeGen: brew install xcodegen"
  [ -n "$TEAM" ] && note ready "team" || note missing "TEAM in NexusMobile/device.local: Xcode > Settings > Accounts, + , your Apple Account (free is enough)"
  if [ -z "$PHONE" ]; then note missing "PHONE in NexusMobile/device.local: connect the iPhone, tap Trust, then: xcrun devicectl list devices"; exit 1; fi
  if xcrun devicectl device info details --device "$PHONE" --json-output out/phone.json > /dev/null 2>&1; then python3 -I - <<'P'
import json
d=json.load(open('out/phone.json'))['result']; v=d.get('deviceProperties',{}); ok=lambda b,t,f: print(('ready     ' if b else 'missing   ')+(t if b else f))
ok(True,'the phone answers, iOS '+str(v.get('osVersionNumber')),''); ok(v.get('developerModeStatus')=='enabled','Developer Mode','Developer Mode: Settings > Privacy & Security > Developer Mode, then restart')
n=[int(x) for x in str(v.get('osVersionNumber','0')).split('.')[:2]]+[0]; ok(n[:2]>=[18,4],'new enough for the Schoology prototype','iOS 18.4 for the Schoology prototype (Nexus Mobile needs only 17)')
P
    rm -f out/phone.json
  else note missing "the phone does not answer: unlock it, connect it, tap Trust"; exit 1; fi
  exit 0
fi
case "$what" in schoology) S=EnhancedSchoology;; *) S=NexusMobile;; esac
LAB=0 ./scripts/project.sh || exit 2
if [ "$what" = build ]; then
  for S in NexusMobile EnhancedSchoology; do xcodebuild build -project NexusMobile.xcodeproj -scheme $S -destination generic/platform=iOS -derivedDataPath DD-device CODE_SIGNING_ALLOWED=NO -quiet > out/device-$S.log 2>&1 && note built "$S for a phone, unsigned" || { problems out/device-$S.log; note FAILED "$S: NexusMobile/out/device-$S.log"; exit 1; }; done; exit 0
fi
[ -n "$TEAM" ] && [ -n "$PHONE" ] || { ./scripts/device.sh check; exit 2; }
# A bundle identifier must be nobody else's in the world, so it is made from the team.
ID="dev.nexus.$(echo "$TEAM" | tr 'A-Z' 'a-z')"; SIGN=(DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Automatic "CODE_SIGN_IDENTITY=Apple Development" NEXUS_ID="$ID" "NEXUS_MARK= Dev")
if [ "$what" = own ]; then
  perl -e 'alarm shift; exec @ARGV' 900 xcodebuild test -project NexusMobile.xcodeproj -scheme NexusMobile -destination "id=$PHONE" -derivedDataPath DD-device -allowProvisioningUpdates "${SIGN[@]}" "-only-testing:NexusMobileUITests/OwnPhoneTests${2:+/$2}" > out/device-own.log 2>&1
  rc=$?; grep -E "' (passed|failed) \(|reminder came|airplane mode was" out/device-own.log | sed 's/.*NexusMobileUITests\.//'; [ $rc = 0 ] || grep "error:" out/device-own.log | sed 's/.*error: //' | sort -u | head -6; exit $rc
fi
if [ "$what" = test ]; then
  read -r -p "This erases everything in the Nexus Dev app on the phone. Type yes: " a; [ "$a" = yes ] || exit 1
  perl -e 'alarm shift; exec @ARGV' 900 xcodebuild test -project NexusMobile.xcodeproj -scheme NexusMobile -destination "id=$PHONE" -derivedDataPath DD-device -allowProvisioningUpdates "${SIGN[@]}" \
    -only-testing:NexusMobileUITests/TourTests -only-testing:NexusMobileUITests/WorkTests -only-testing:NexusMobileUITests/CalendarTests -only-testing:NexusMobileUITests/AccessTests -only-testing:NexusMobileUITests/MoreTests > out/device-test.log 2>&1
  rc=$?; xcrun devicectl device process launch --terminate-existing --device "$PHONE" -- "$ID.mobile" -reset > /dev/null 2>&1      # the tests' invented student does not stay
  note "$([ $rc = 0 ] && echo passed || echo FAILED)" "on the phone: $(grep -c "' passed (" out/device-test.log) passed, $(grep -c "' failed (" out/device-test.log) failed (NexusMobile/out/device-test.log)"; [ $rc = 0 ] || problems out/device-test.log; exit $rc
fi
xcodebuild build -project NexusMobile.xcodeproj -scheme $S -destination "id=$PHONE" -derivedDataPath DD-device -allowProvisioningUpdates "${SIGN[@]}" -quiet > out/device-build.log 2>&1 || { problems out/device-build.log; note FAILED "NexusMobile/out/device-build.log"; exit 1; }
xcrun devicectl device install app --device "$PHONE" "DD-device/Build/Products/Debug-iphoneos/$S.app" > out/device-install.log 2>&1 || { problems out/device-install.log; note FAILED "installing: NexusMobile/out/device-install.log"; exit 1; }
[ $S = NexusMobile ] && b=$ID.mobile || b=$ID.schoology; a=(); [ "${2:-}" != sample ] || a=(-reset -sample busy)
xcrun devicectl device process launch --terminate-existing --device "$PHONE" -- $b ${a[@]+"${a[@]}"} > out/device-launch.log 2>&1 && note open "$S is open on the phone" \
  || { grep -qiE "trust|profile has not|security|locked" out/device-launch.log && note waiting "installed, but iOS would not open it. Unlock the phone. The first time: Settings > General > VPN & Device Management, trust yourself, then again" \
    || { note FAILED "opening: NexusMobile/out/device-launch.log"; problems out/device-launch.log; exit 1; }; }
