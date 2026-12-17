#!/bin/bash
# Builds the Debug configuration ("Nexus Desk Dev", its own identity) and opens it on separate development data, so it
# can be tried without touching the installed app, its data, its permissions or Chrome's registration.
# Data folder: $NEXUSDESK_HOME, else ~/Library/Application Support/NexusDesk-Dev. Same as running the NexusDesk scheme in Xcode.
set -euo pipefail
cd "$(dirname "$0")/.."
source ../scripts/xcode-env.sh
xcodebuild -workspace ../Nexus.xcworkspace -scheme NexusDesk -configuration Debug \
  -derivedDataPath build/DerivedData -destination 'platform=macOS' -quiet build
DATA="${NEXUSDESK_HOME:-$HOME/Library/Application Support/NexusDesk-Dev}"
mkdir -p "$DATA"
echo "Opening on development data: $DATA"
open -n --env NEXUSDESK_HOME="$DATA" "build/DerivedData/Build/Products/Debug/Nexus Desk Dev.app"
