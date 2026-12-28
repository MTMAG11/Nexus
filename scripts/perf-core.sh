#!/bin/bash
# How long the shared core takes for a very large account (6,000 assignments, 1,500 to-dos), optimised as in the apps. Invented data, nothing kept.
set -euo pipefail
cd "$(dirname "$0")/../Shared"; source ../scripts/xcode-env.sh >/dev/null
swift test -c release -Xswiftc -enable-testing --scratch-path .build/perf --filter LargeAccountTests 2>&1 | grep -E "LARGE|error|failed|passed" | grep -v "^Test Suite"
