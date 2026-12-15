#!/bin/bash
# Builds Nexus Desk. Use --install to copy it to /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."
command -v xcodegen >/dev/null || { echo "XcodeGen is required: brew install xcodegen"; exit 1; }
if [ ! -f App/Resources/AppIcon.icns ]; then
  swift scripts/make_icons.swift build/AppIcon.iconset build/extension-icons
  iconutil -c icns build/AppIcon.iconset -o App/Resources/AppIcon.icns
fi
xcodegen generate --spec App/project.yml --quiet
xcodebuild -project App/NexusDesk.xcodeproj -scheme NexusDesk -configuration Release \
  -derivedDataPath build/DerivedData -destination 'platform=macOS' -quiet build
APP="build/DerivedData/Build/Products/Release/Nexus Desk.app"
codesign --verify --deep --strict "$APP"
echo "Built: $APP"
if [ "${1:-}" = "--install" ]; then
  if pgrep -xq "Nexus Desk"; then echo "Quit Nexus Desk first, then run this again."; exit 1; fi
  rm -rf "/Applications/Nexus Desk.app"
  ditto "$APP" "/Applications/Nexus Desk.app"
  echo "Installed to /Applications/Nexus Desk.app"
fi
