#!/bin/bash
# Builds this checkout and opens it on separate development data, so it can be tried without touching the installed
# app's data. Does not install anything and does not register with Chrome.
# Data folder: $NEXUSDESK_HOME, else ~/Library/Application Support/NexusDesk-Dev.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh
DATA="${NEXUSDESK_HOME:-$HOME/Library/Application Support/NexusDesk-Dev}"
mkdir -p "$DATA"
echo "Opening on development data: $DATA"
open -n --env NEXUSDESK_HOME="$DATA" "build/DerivedData/Build/Products/Release/Nexus Desk.app"
