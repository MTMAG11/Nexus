#!/bin/bash
# Runs the Swift tests and the extension parser tests (the latter in headless Chrome).
set -euo pipefail
cd "$(dirname "$0")/.."
swift test
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
if [ ! -x "$CHROME" ]; then echo "Google Chrome not found; extension tests skipped."; exit 0; fi
PROFILE="$(mktemp -d)"
OUT="$("$CHROME" --headless=new --disable-gpu --no-first-run --virtual-time-budget=5000 --user-data-dir="$PROFILE" --dump-dom "file://$PWD/extension/tests/parser.test.html" 2>/dev/null)"
rm -rf "$PROFILE"
echo "$OUT" | sed -n '/<pre id="out">/,/<\/pre>/p' | sed 's/<[^>]*>//g'
echo "$OUT" | grep -q "checks, 0 failures" || { echo "Extension tests failed"; exit 1; }
