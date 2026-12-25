#!/bin/bash
# Makes NexusMobile.xcodeproj from project.yml when it is missing or older. Needs XcodeGen (brew install xcodegen).
set -euo pipefail
cd "$(dirname "$0")/.."
# The Safari version of the extension, made again when the extension, or the kind of build, changed.
want=$([ "${LAB:-0}" = 1 ] && echo lab || echo real); made=Enhanced/Built/.made
if [ "$(cat $made 2>/dev/null)" != "$want" ] || [ -n "$(find ../NexusExtension/src ../NexusExtension/manifest.json Enhanced/Safari scripts/safari-extension.py -newer $made -print -quit)" ]; then python3 -I scripts/safari-extension.py; fi
newest=$(find project.yml App Common Glance Widgets Tests UITests Enhanced/App Enhanced/Safari Enhanced/UITests One -newer NexusMobile.xcodeproj/project.pbxproj -print -quit 2>/dev/null || echo missing)
if [ ! -f NexusMobile.xcodeproj/project.pbxproj ] || [ -n "$newest" ]; then
  command -v xcodegen >/dev/null || { echo "XcodeGen is needed once: brew install xcodegen"; exit 2; }
  xcodegen -q
fi
