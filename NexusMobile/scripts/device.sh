#!/bin/bash
# Builds Nexus Mobile for your own paired iPhone, installs it and opens it. PREPARED, NEVER RUN: it needs the owner's Apple Account and phone.
# First put two lines in NexusMobile/device.local (never committed):
#   TEAM=XXXXXXXXXX    from Xcode > Settings > Accounts, or the project's Signing tab
#   PHONE=<identifier from: xcrun devicectl list devices>
# Installing again keeps the app's data. With a free Apple Account the app stops opening after 7 days; run this again.
set -euo pipefail
cd "$(dirname "$0")/.."; export DEVELOPER_DIR="${DEVELOPER_DIR:-$(ls -d /Applications/Xcode*.app/Contents/Developer | tail -1)}"
[ -f device.local ] || { echo "NexusMobile/device.local is missing: see the top of scripts/device.sh"; exit 2; }
. ./device.local; : "${TEAM:?}" "${PHONE:?}"; ./scripts/project.sh; mkdir -p out
xcodebuild build -project NexusMobile.xcodeproj -scheme NexusMobile -destination "id=$PHONE" -derivedDataPath DD-device -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Automatic CODE_SIGN_IDENTITY="Apple Development" -quiet > out/device-build.log 2>&1 || { grep -E "error:" out/device-build.log | sort -u | head; echo "build failed: NexusMobile/out/device-build.log"; exit 1; }
xcrun devicectl device install app --device "$PHONE" DD-device/Build/Products/Debug-iphoneos/NexusMobile.app
xcrun devicectl device process launch --terminate-existing --device "$PHONE" com.nexusdesk.mobile
