#!/bin/bash
# Removes what the phone's tests left behind and can make again: results, pictures, old builds of the upgrade check. Nothing else, ever (docs/workspace.md).
set -euo pipefail
cd "$(dirname "$0")/../NexusMobile"
if pgrep -f "xcodebuild test.*NexusMobile" > /dev/null; then echo "Tests are running. Later."; exit 1; fi
[ -d out ] || { echo "Nothing to tidy."; exit 0; }
before=$(du -sm out | cut -f1)
find out -maxdepth 1 -type d \( -name "*.xcresult" -o -name "shots-*" -o -name "unrest-*" -o -name "upgrade-*" \) -exec rm -rf {} +
echo "NexusMobile/out: $before MB before, $(du -sm out | cut -f1) MB now."
