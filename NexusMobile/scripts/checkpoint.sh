#!/bin/bash
# Everything there is to look at, in one simulator, ready to touch: Nexus Mobile with an invented student, and the Schoology prototype on an invented school.
# Ctrl-C ends the invented school. Nothing real is read or written.
set -euo pipefail
cd "$(dirname "$0")/.."; export DEVELOPER_DIR="${DEVELOPER_DIR:-$(ls -d /Applications/Xcode*.app/Contents/Developer | tail -1)}" LAB=1; export DEVICE="${DEVICE:-iPhone 18 Pro}"
../scripts/storage.sh check; ./scripts/project.sh; mkdir -p out; echo "building the Schoology prototype"
xcodebuild build -project NexusMobile.xcodeproj -scheme EnhancedSchoology -destination "platform=iOS Simulator,name=$DEVICE" -derivedDataPath DD -quiet > out/run-build.log 2>&1 || { grep "error:" out/run-build.log | sort -u; exit 1; }
echo "building Nexus Mobile"; ./scripts/run.sh > /dev/null
xcrun simctl install "$DEVICE" DD/Build/Products/Debug-iphonesimulator/EnhancedSchoology.app
SERVER=""; trap '[ -z "$SERVER" ] || kill "$SERVER" 2>/dev/null' EXIT
nc -z 127.0.0.1 8765 2>/dev/null || { python3 -I lab/server.py > out/server.log 2>&1 & SERVER=$!; }
sleep 1; xcrun simctl launch --terminate-running-process "$DEVICE" com.nexusdesk.schoology -lab > /dev/null
cat <<'T'

Ready. In the simulator are two apps:
  Nexus for Schoology   in front. Sign in as alice, any password. Then try Today, Courses, Calendar, Grades, and More.
  Nexus                 on the Home Screen, with an invented student. New: Courses > GPA; Settings > Reminders, Class times, Backups.
Press Ctrl-C here when finished.
T
[ "${1:-}" = once ] || wait ${SERVER:-} || true
