#!/bin/bash
# Makes NexusMobile.xcodeproj from project.yml when it is missing or older. Needs XcodeGen (brew install xcodegen).
set -euo pipefail
cd "$(dirname "$0")/.."
newest=$(find project.yml App Tests UITests -newer NexusMobile.xcodeproj/project.pbxproj -print -quit 2>/dev/null || echo missing)
if [ ! -f NexusMobile.xcodeproj/project.pbxproj ] || [ -n "$newest" ]; then
  command -v xcodegen >/dev/null || { echo "XcodeGen is needed once: brew install xcodegen"; exit 2; }
  xcodegen -q
fi
