#!/bin/bash
# Makes the copy of Nexus Desk that could be given to others: a Release build, signed from the inside out with the hardened runtime, checked, zipped.
#   scripts/package.sh                         a rehearsal signed with no certificate: everything but the name on it. Not for giving away
#   IDENTITY="Developer ID Application: …" scripts/package.sh            the same with the owner's certificate
#   IDENTITY="…" PROFILE=<name> scripts/package.sh --notarize            also sends it to Apple and attaches the answer. The owner's step: it leaves this Mac
#     (PROFILE is made once by the owner with: xcrun notarytool store-credentials)
# Nothing is installed. The installed app and its data are not touched.
set -euo pipefail
cd "$(dirname "$0")/.."
source ../scripts/xcode-env.sh
IDENTITY="${IDENTITY:--}"
[ "${NOBUILD:-0}" = 1 ] || UNIVERSAL=1 ./scripts/build.sh
OUT=build/package; rm -rf "$OUT"; mkdir -p "$OUT"; APP="$OUT/Nexus Desk.app"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
ditto "build/DerivedData/Build/Products/Release/Nexus Desk.app" "$APP"
stamp=(); [ "$IDENTITY" = - ] || stamp=(--timestamp)
sign() { codesign -f -s "$IDENTITY" -o runtime ${stamp[@]+"${stamp[@]}"} "$@"; }
# What Xcode gave the widget, without the permission to be debugged: Apple refuses anything that carries it.
W="$APP/Contents/PlugIns/NexusDeskWidgets.appex"
codesign -d --entitlements - --xml "$W" 2>/dev/null > "$T/widget.plist"; /usr/libexec/PlistBuddy -c 'Delete :com.apple.security.get-task-allow' "$T/widget.plist" 2>/dev/null || true
sign "$APP/Contents/Helpers/nexus-bridge"; sign --entitlements "$T/widget.plist" "$W"; sign --entitlements App/Nexus.entitlements "$APP"
codesign --verify --deep --strict "$APP"
for x in "$APP" "$W" "$APP/Contents/Helpers/nexus-bridge"; do
  how=$(codesign -dv "$x" 2>&1); may=$(codesign -d --entitlements - "$x" 2>/dev/null)
  [[ "$how" =~ flags=[^\ ]*runtime ]] || { echo "Not hardened: $x"; exit 1; }
  [[ "$may" != *get-task-allow* ]] || { echo "May be debugged, which Apple refuses: $x"; exit 1; }
done
V=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist"); Z="$OUT/Nexus-Desk-$V.zip"
ditto -c -k --keepParent "$APP" "$Z"
if [ "${1:-}" = --notarize ]; then
  [ "$IDENTITY" != - ] && [ -n "${PROFILE:-}" ] || { echo "Needs IDENTITY and PROFILE."; exit 2; }
  xcrun notarytool submit "$Z" --keychain-profile "$PROFILE" --wait; xcrun stapler staple "$APP"; rm "$Z"; ditto -c -k --keepParent "$APP" "$Z"; spctl --assess --type execute -v "$APP"
fi
lipo -archs "$APP/Contents/MacOS/Nexus Desk"; ls -l "$Z" | awk '{print $5, "bytes"}'; shasum -a 256 "$Z"
[ "$IDENTITY" != - ] || echo "A REHEARSAL: no certificate. On another Mac macOS would refuse to open it at first."
