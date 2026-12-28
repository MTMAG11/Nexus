#!/bin/bash
# Builds Nexus Mobile and opens it in a simulator.
#   scripts/run.sh                     an invented student (a busy school day, now)
#   scripts/run.sh fresh               as a new phone: welcome screen, nothing saved
#   scripts/run.sh keep                whatever was there last time
#   DEVICE="<name>" scripts/run.sh     another simulator, if there is one
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-$(ls -d /Applications/Xcode*.app/Contents/Developer | tail -1)}"; DEVICE="${DEVICE:-iPhone 18 Pro}"
../scripts/storage.sh check; NEXUS_SIMULATOR="$DEVICE" ../scripts/storage.sh simulator > /dev/null; ./scripts/project.sh; mkdir -p out
xcodebuild build -project NexusMobile.xcodeproj -scheme NexusMobile -destination "platform=iOS Simulator,name=$DEVICE" -derivedDataPath DD -quiet > out/run-build.log 2>&1 || { grep -E "error:" out/run-build.log | sort -u | head; echo "build failed: NexusMobile/out/run-build.log"; exit 1; }
xcrun simctl boot "$DEVICE" 2>/dev/null || true; xcrun simctl bootstatus "$DEVICE" > /dev/null
# Newer Xcodes show simulators in Device Hub instead of Simulator.
for v in "$DEVELOPER_DIR/Applications/Simulator.app" "$DEVELOPER_DIR/../Applications/DeviceHub.app"; do [ -d "$v" ] && { open "$v"; break; }; done || echo "the app is running, but no window for it was found: open Device Hub from Xcode"
xcrun simctl install "$DEVICE" DD/Build/Products/Debug-iphonesimulator/NexusMobile.app
case "${1:-sample}" in fresh) a=(-reset);; keep) a=();; *) a=(-reset -sample busy);; esac
xcrun simctl launch --terminate-running-process "$DEVICE" com.nexusdesk.mobile ${a[@]+"${a[@]}"}
