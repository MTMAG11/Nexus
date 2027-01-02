#!/bin/bash
# The Windows app's interface on this Mac, over the same engine built for the Mac: to look at it while working, with invented data in a folder of its own. It is not a test of Windows; CI does that
# (.github/workflows/windows.yml).   usage: scripts/windows-app.sh [build|run|check|school folder|pictures folder|meet file] [more arguments for the app]
set -euo pipefail; cd "$(dirname "$0")/.."; what="${1:-run}"; shift || true; export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
mkdir -p Shared/.build; (cd Shared && NEXUS_ENGINE=1 swift build --scratch-path .build/engine-mac --product NexusHost > .build/engine-mac.log 2>&1) || { grep "error:" Shared/.build/engine-mac.log | sort -u | cut -c1-240 | head; exit 1; }
(cd NexusWindows/Nexus && dotnet build -v q > ../../Shared/.build/windows-app.log 2>&1) || { grep "error" Shared/.build/windows-app.log | sort -u | cut -c1-240 | head -20; exit 1; }
out=NexusWindows/Nexus/bin/Debug/net11.0; from=Shared/.build/engine-mac/out/Products/Debug; cp "$from/libNexusHost.dylib" "$out/"; cp -R "$from"/*.bundle "$out/" 2>/dev/null || true
export NEXUS_HOME="${NEXUS_HOME:-$PWD/NexusWindows/Nexus/bin/Home}"; now=1794939600
case "$what" in
run) exec "$out/Nexus" --sample --now $now "$@";;
meet) exec "$out/Nexus" --meet "$1" --home "$NEXUS_HOME";;
build) ;;
school) if nc -z 127.0.0.1 8765 2>/dev/null; then echo "Another test uses the invented school now. Each changes how it behaves: wait for it."; exit 3; fi; to="$1"; rm -rf "$to" "$NEXUS_HOME-school"; mkdir -p "$to"; python3 -I -B NexusMobile/lab/server.py 8765 > "$to/server.log" 2>&1 & lab=$!; trap 'kill $lab 2>/dev/null; rm -rf "$NEXUS_HOME-school"' EXIT; sleep 1
  NEXUS_HOME="$NEXUS_HOME-school" "$out/Nexus" --lab --school-check "$to" > "$to/app.log" 2>&1 & app=$!; for _ in $(seq 1 240); do kill -0 $app 2>/dev/null || break; sleep 1; done; kill $app 2>/dev/null || true; cat "$to/result.txt"; ! grep -q "^FAIL" "$to/result.txt";;
check) rm -rf "$NEXUS_HOME-check"; "$out/Nexus" --check --home "$NEXUS_HOME-check"; rm -rf "$NEXUS_HOME-check";;
pictures) to="$1"; shift; rm -rf "$NEXUS_HOME-pictures"; NEXUS_HOME="$NEXUS_HOME-pictures" "$out/Nexus" --sample --now $now --pictures "$to" "$@"; rm -rf "$NEXUS_HOME-pictures";;
esac
