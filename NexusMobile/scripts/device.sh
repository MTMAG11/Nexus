#!/bin/bash
# Nexus Mobile and the Schoology prototype on your own iPhone. First run on a real one 2026-12-24.
#   scripts/device.sh check       what is ready and what is missing, one line each; changes nothing
#   scripts/device.sh             build, install and open "Nexus Dev", the copy you use. Keeps its data, always
#   scripts/device.sh schoology   the same for Enhanced Schoology, with its Safari extension
#   scripts/device.sh one         "Nexus One Dev", both in one app (docs/mobile-one-app.md), beside the two and with data of its own. Replaces neither
#   scripts/device.sh groups      opens Xcode with your phone's identity filled in, to register the App Group once (docs/phone-session.md). Installs nothing
#   scripts/device.sh own         looks and a real reminder on Nexus Dev as it is: resets nothing, puts back what it changed. The person allows notifications
#   scripts/device.sh home        icon, widget, Dynamic Island, Siri and a reminder of Nexus One Dev on the Home Screen; puts back what it changed (GROUPS_ON=1 as for "one")
#   scripts/device.sh signin      how long the sign-ins in Nexus Dev are meant to last: names and dates of cookies, never their values
#   scripts/device.sh sample      "Nexus Test", another app beside it, with an invented student
#   scripts/device.sh test        touch tests in Nexus Test
#   scripts/device.sh clean       removes Nexus Test and the test runners. Never Nexus Dev
#   scripts/device.sh build       build for a phone without signing: works without a phone or an account
# Only Nexus Test is ever started with nothing: this script never passes a reset to another app, and the apps refuse one (Common/TestCopy.swift).
# NexusMobile/device.local holds these lines and is never committed:
#   TEAM=XXXXXXXXXX               Xcode > Settings > Accounts, or a target's Signing tab
#   PHONE=<identifier>            xcrun devicectl list devices
#   GROUPS_ON=1, DRIVE=1         once the App Group is registered, and Nexus Dev is signed in to Google: keep both lines in device.local too. An update without them takes the
#                                 widgets their data and the app its Google sign-in
#   GOOGLE=<client ID>            optional: this copy offers sync through Google Drive (docs/device-ring.md, "Google"). "Nexus Test" only, or another copy with DRIVE=1
# All have their own identity (made from your team), so a later real Nexus never meets their data.
# Installing again keeps data; deleting the app erases it. With a free Apple Account an app stops opening after 7 days: run this again.
# A free account also allows three such apps on a phone at once, the test runner included: "clean" makes room.
set -uo pipefail
cd "$(dirname "$0")/.."; export DEVELOPER_DIR="${DEVELOPER_DIR:-$(ls -d /Applications/Xcode*.app/Contents/Developer | tail -1)}"; mkdir -p out
what="${1:-mobile}"; TEAM=""; PHONE=""; GOOGLE=""; LOCAL="${DEVICE_LOCAL:-./device.local}"; [ ! -f "$LOCAL" ] || . "$LOCAL"
note() { printf '%-9s %s\n' "$1" "$2"; }
problems() { grep -E "error:|requires|No Account|not available" "$1" | sed -E "s/${TEAM:-@@}/<team>/g;s/${PHONE:-@@}/<phone>/g" | sort -u | head -8; }
if [ "$what" = check ]; then
  xcodebuild -version | head -1 | sed 's/^/ready     /'; xcrun --sdk iphoneos --show-sdk-version > /dev/null 2>&1 && note ready "iPhone tools" || note missing "iPhone tools: Xcode > Settings > Components"
  command -v xcodegen > /dev/null && note ready XcodeGen || note missing "XcodeGen: brew install xcodegen"
  [ -n "$TEAM" ] && note ready "team" || note missing "TEAM in NexusMobile/device.local: Xcode > Settings > Accounts, + , your Apple Account (free is enough)"
  if [ -z "$PHONE" ]; then note missing "PHONE in NexusMobile/device.local: connect the iPhone, tap Trust, then: xcrun devicectl list devices"; exit 1; fi
  # Its details are remembered from the last visit, so only a live question shows that it is really there.
  if xcrun devicectl device info lockState --device "$PHONE" --timeout 20 2>/dev/null | grep -q passcodeRequired && xcrun devicectl device info details --device "$PHONE" --json-output out/phone.json > /dev/null 2>&1; then python3 -I - <<'P'
import json
d=json.load(open('out/phone.json'))['result']; v=d.get('deviceProperties',{}); ok=lambda b,t,f: print(('ready     ' if b else 'missing   ')+(t if b else f))
ok(True,'the phone answers, iOS '+str(v.get('osVersionNumber')),''); ok(v.get('developerModeStatus')=='enabled','Developer Mode','Developer Mode: Settings > Privacy & Security > Developer Mode, then restart')
n=[int(x) for x in str(v.get('osVersionNumber','0')).split('.')[:2]]+[0]; ok(n[:2]>=[18,4],'iOS is new enough','iOS 18.4 or later')
P
    rm -f out/phone.json
  else note missing "the phone does not answer: unlock it, on the same Wi-Fi as this Mac or by cable, and tap Trust"; exit 1; fi
  exit 0
fi
case "$what" in mobile|schoology|one|groups|own|home|signin|sample|test|clean|build) ;; *) sed -n '3,13p' "$0"; exit 2;; esac
case "$what" in schoology) S=EnhancedSchoology;; one|home) S=NexusOne;; *) S=NexusMobile;; esac
[ "$what" = clean ] || [ -n "${DEVICE_LOCAL:-}" ] || LAB=0 ./scripts/project.sh || exit 2
if [ "$what" = build ]; then
  for S in NexusMobile EnhancedSchoology NexusOne; do xcodebuild build -project NexusMobile.xcodeproj -scheme $S -destination generic/platform=iOS -derivedDataPath DD-device CODE_SIGNING_ALLOWED=NO -quiet > out/device-$S.log 2>&1 && note built "$S for a phone, unsigned" || { problems out/device-$S.log; note FAILED "$S: NexusMobile/out/device-$S.log"; exit 1; }; done; exit 0
fi
if [ "$what" = groups ]; then
  # The ordinary project carries no team, so Xcode would register a group nobody uses. This one is the same project under the phone's identity; Git ignores it.
  [ -n "$TEAM" ] || { note missing "TEAM in NexusMobile/device.local"; exit 2; }
  id="dev.nexus.$(echo "$TEAM" | tr 'A-Z' 'a-z')"
  sed -e 's/^name: NexusMobile$/name: NexusPhone/' -e "s/NEXUS_ID: com.nexusdesk, NEXUS_MARK: \"\"/NEXUS_ID: $id, NEXUS_MARK: \" Dev\", DEVELOPMENT_TEAM: $TEAM/" project.yml > phone.local.yml
  grep -q "NEXUS_ID: $id" phone.local.yml && xcodegen -q --spec phone.local.yml || { note FAILED "making the project"; exit 1; }
  [ -n "${ONLY_BUILD:-}" ] || open -a "${DEVELOPER_DIR%/Contents/Developer}" NexusPhone.xcodeproj; note open "NexusPhone in Xcode: docs/phone-session.md, step 1"; exit 0
fi
[ -n "$TEAM" ] && [ -n "$PHONE" ] || { ./scripts/device.sh check; exit 2; }
# A bundle identifier must be nobody else's in the world, so it is made from the team.
DEV="dev.nexus.$(echo "$TEAM" | tr 'A-Z' 'a-z')"; TEST="$DEV.test"
case "$what" in sample|test) ID=$TEST; MARK=" Test"; DD=DD-device-test;; *) ID=$DEV; MARK=" Dev"; DD=DD-device; [ -n "${DRIVE:-}" ] || GOOGLE="";; esac
SIGN=(NEXUS_GOOGLE_APPLE="${GOOGLE:-}" NEXUS_GOOGLE_CALENDAR="${GOOGLE:+YES}" DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Automatic "CODE_SIGN_IDENTITY=Apple Development" NEXUS_ID="$ID" "NEXUS_MARK=$MARK")
[ -n "${GROUPS_ON:-}" ] && [ "$ID" = "$DEV" ] || SIGN+=("CODE_SIGN_ENTITLEMENTS=")
full() { ! grep -qiE "maximum number of (installed )?apps|0xe8008021|free development profile" "$1" || note full "three apps of a free account are on the phone already. Make room with: scripts/device.sh clean"; }
tests() { # label, seconds, tests...
  local l=$1 t=$2 only=() rc; shift 2; for x in "$@"; do only+=("-only-testing:${UI:-NexusMobileUITests}/$x"); done
  perl -e 'alarm shift; exec @ARGV' "$t" xcodebuild test -project NexusMobile.xcodeproj -scheme "${UI_SCHEME:-NexusMobile}" -destination "id=$PHONE" -derivedDataPath $DD -allowProvisioningUpdates -collect-test-diagnostics never "${SIGN[@]}" "${only[@]}" > out/device-$l.log 2>&1 & local p=$!
  # No diagnostics: after a failure Xcode would copy the phone's own logs, with its owner's name and places, to this Mac.
  # What is going on, while it goes on.
  while kill -0 $p 2>/dev/null; do sleep "${TICK:-5}"; local now; now=$(grep -oE "[A-Za-z]+Tests test[A-Za-z]+\]' (started|passed|failed)" out/device-$l.log 2>/dev/null | tail -1); [ -z "$now" ] || [ "$now" = "${last:-}" ] || { last=$now; echo "  $(date +%H:%M:%S) ${now/\]\'/}"; }; done
  wait $p; rc=$?; [ $rc != 142 ] || note stopped "after ${t}s"
  note "$([ $rc = 0 ] && echo passed || echo FAILED)" "$(grep -c "' passed (" out/device-$l.log) passed, $(grep -c "' failed (" out/device-$l.log) failed (NexusMobile/out/device-$l.log)"
  ! grep -q "enabling automation mode" out/device-$l.log || note waiting "the phone asks for its passcode, to let tests touch it. Enter it, then run this again. Nothing was changed"
  [ $rc = 0 ] || { problems out/device-$l.log; full out/device-$l.log; }; return $rc
}
case "$what" in
clean)
  for b in "$TEST.mobile" "$TEST.schoology" "$TEST.mobile.uitests.xctrunner" "$DEV.mobile.uitests.xctrunner" "$DEV.one.uitests.xctrunner"; do xcrun devicectl device uninstall app --device "$PHONE" "$b" > /dev/null 2>&1 && note removed "${b/$DEV/…}"; done; exit 0;;
own)
  tests own "${LIMIT:-600}" "OwnPhoneTests${2:+/$2}"; rc=$?; grep -oE "reminder came: .*" out/device-own.log | tail -1
  # A test that was cut off could not tidy up after itself.
  [ $rc = 0 ] || { echo "putting back what it changed"; tests own-back 240 OwnPhoneTests/testPutBack || note look "Nexus Dev may still hold a task called \"Nexus check\", another theme, or reminders on"; }; exit $rc;;
home) UI=OneUITests UI_SCHEME=NexusOne; SIGN+=(NEXUS_RUNNER_AS=mobile);      # a free account may make ten identities a week, and this one exists
  tests home "${LIMIT:-900}" "HomeTests${2:+/$2}"; rc=$?; grep -oE "^own: .*" out/device-home.log; exit $rc;;
test) tests test "${LIMIT:-1500}" TourTests WorkTests CalendarTests AccessTests MoreTests; exit $?;;
esac
xcodebuild build -project NexusMobile.xcodeproj -scheme $S -destination "${DEST:-id=$PHONE}" -derivedDataPath $DD -allowProvisioningUpdates "${SIGN[@]}" -quiet > out/device-build.log 2>&1 || { problems out/device-build.log; note FAILED "NexusMobile/out/device-build.log"; exit 1; }
# The date that counts is the profile's inside the app: Xcode goes on using one it made days ago, and the app stops opening with it.
until=$(security cms -D -i "$DD/Build/Products/Debug-iphoneos/$S.app/embedded.mobileprovision" 2>/dev/null | plutil -extract ExpirationDate raw - 2>/dev/null) || until=""
note until "${until:-unknown}: the app stops opening then. For a full week, first move this app's profiles out of ~/Library/Developer/Xcode/UserData/Provisioning Profiles (docs/mobile.md)"
[ -z "${ONLY_BUILD:-}" ] || { note built "$S, signed for this phone"; exit 0; }
xcrun devicectl device install app --device "$PHONE" "$DD/Build/Products/Debug-iphoneos/$S.app" > out/device-install.log 2>&1 || { problems out/device-install.log; full out/device-install.log; note FAILED "installing: NexusMobile/out/device-install.log"; exit 1; }
case $S in NexusMobile) b=$ID.mobile; n="Nexus$MARK";; NexusOne) b=$ID.one; n="Nexus One$MARK";; *) b=$ID.schoology; n="Nexus for Schoology$MARK";; esac; a=(); [ "$what" != sample ] || a=(-reset -sample busy)
if [ "$what" = signin ]; then perl -e 'alarm 60; exec @ARGV' xcrun devicectl device process launch --console --terminate-existing --device "$PHONE" -- $b -signin-report 2>&1 | sed -n '/^account/,/^end of sign-in report/p;/^end of sign-in report/q'; exit 0; fi
xcrun devicectl device process launch --terminate-existing --device "$PHONE" -- $b ${a[@]+"${a[@]}"} > out/device-launch.log 2>&1 && note open "$n is open on the phone" \
  || { grep -qiE "trust|profile has not|security|locked" out/device-launch.log && note waiting "installed, but iOS would not open it. Unlock the phone. The first time: Settings > General > VPN & Device Management, trust yourself, then again" \
    || { note FAILED "opening: NexusMobile/out/device-launch.log"; problems out/device-launch.log; exit 1; }; }
