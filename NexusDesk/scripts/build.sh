#!/bin/bash
# Builds Nexus Desk (Release) with the Xcode workspace. --install copies it to /Applications.
# For day-to-day work open ../Nexus.xcworkspace in Xcode; this is the same build from the command line.
set -euo pipefail
cd "$(dirname "$0")/.."
source ../scripts/xcode-env.sh
python3 -I ../scripts/version.py check
if [ ! -f App/Resources/AppIcon.icns ]; then
  swift scripts/make_icons.swift build/AppIcon.iconset build/extension-icons
  iconutil -c icns build/AppIcon.iconset -o App/Resources/AppIcon.icns
fi
xcodebuild -workspace ../Nexus.xcworkspace -scheme NexusDesk -configuration Release \
  -derivedDataPath build/DerivedData -destination "${UNIVERSAL:+generic/}platform=macOS" -quiet build      # UNIVERSAL=1: for Macs with Intel too
APP="build/DerivedData/Build/Products/Release/Nexus Desk.app"
codesign --verify --deep --strict "$APP"
echo "Built: $APP ($(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist"), build $(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Contents/Info.plist"))"
if [ "${1:-}" = "--install" ]; then
  if pgrep -xq "Nexus Desk"; then echo "Quit Nexus Desk first, then run this again."; exit 1; fi
  rm -rf "/Applications/Nexus Desk.app"
  ditto "$APP" "/Applications/Nexus Desk.app"
  echo "Installed to /Applications/Nexus Desk.app"
fi
