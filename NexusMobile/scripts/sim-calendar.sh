#!/bin/bash
# Lets Nexus into a simulator's own calendar, for AppleShelfTests. The simulator has to run, and the app has to be built in DD.   usage: scripts/sim-calendar.sh <device>
set -euo pipefail; cd "$(dirname "$0")/.."; app=DD/Build/Products/Debug-iphonesimulator/NexusMobile.app
xcrun simctl install "$1" "$app"; xcrun simctl privacy "$1" grant calendar "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")"
