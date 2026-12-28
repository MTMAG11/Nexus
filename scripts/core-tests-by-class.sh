#!/bin/bash
# The shared core's tests, one class after the other, each in a process of its own: a crash in one does not hide the others, and its stack is shown whole. For systems the core is new on.
#   scripts/core-tests-by-class.sh [flags for swift test]      after `swift build --build-tests` with the same flags
set -uo pipefail; cd "$(dirname "$0")/../Shared"; logs=.build/by-class; rm -rf "$logs"; mkdir -p "$logs"; bad=0; ran=0; skipped=0
swift test list --skip-build "$@" 2> "$logs/list.err" | tr -d '\r' > "$logs/list"; classes=$(sed -nE 's/^([A-Za-z_]+\.[A-Za-z_0-9]+)\/.*/\1/p' "$logs/list" | sort -u); all=$(grep -cE '^[A-Za-z_]+\.[A-Za-z_0-9]+/' "$logs/list")
[ "$all" -gt 0 ] || { cat "$logs/list.err" "$logs/list"; echo "NO TESTS FOUND: that is not a pass"; exit 1; }
limit() { if command -v timeout > /dev/null; then timeout 120 "$@"; else "$@"; fi; }
py=$(command -v python3 || command -v python || true); if [ -n "$py" ]; then "$py" -I -B Tests/webdav.py 18437 "$logs/dav" > "$logs/dav.log" 2>&1 & web=$!; trap 'kill $web 2> /dev/null' EXIT; export NEXUS_DAV=http://127.0.0.1:18437; fi
for c in $classes; do
  f="$logs/$c.log"; limit swift test --skip-build "$@" --filter "^${c/./\\.}/" > "$f" 2>&1; code=$?; n=$(grep -aE "^Test Case.*' (passed|failed|skipped)" "$f" | sort -u | wc -l | tr -d ' '); e=$(sed -nE 's/.*Executed ([0-9]+) tests?,.*/\1/p' "$f" | sort -n | tail -1); [ $code = 0 ] && [ -n "$e" ] && n=$e      # a line can be torn by other output; the total is not
  s=$(grep -acE "^Test Case.*' skipped" "$f"); ran=$((ran + n)); skipped=$((skipped + s)); want=$(grep -cE "^${c/./\\.}/" "$logs/list")
  if [ $code != 0 ] || [ "$n" != "$want" ]; then bad=$((bad + 1)); echo "== $c: $n of $want ended, exit $code"; grep -aE "error:|Fatal|^Test Case.*started" "$f" | grep -av "' started" | sort -u | head -30; grep -aE "' started" "$f" | tail -1; grep -a -A45 "Program crashed" "$f" | cut -c1-260 | head -60; fi
done
echo "$ran of $all tests ended ($skipped skipped); $bad classes with something wrong"; [ $bad = 0 ] && [ "$ran" = "$all" ]
