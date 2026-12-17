# Sourced by the build scripts. If `xcode-select` still points at the Command Line Tools, use the newest Xcode in
# /Applications for this run only (nothing system-wide is changed). Prints the toolchain it will use.
if [ -z "${DEVELOPER_DIR:-}" ] && ! xcodebuild -version >/dev/null 2>&1; then
  for app in $(ls -d /Applications/Xcode*.app 2>/dev/null | sort -rV); do
    if [ -d "$app/Contents/Developer" ]; then export DEVELOPER_DIR="$app/Contents/Developer"; break; fi
  done
fi
xcodebuild -version >/dev/null 2>&1 || { echo "Xcode is required (Xcode 16 or newer). Install it, then: sudo xcode-select -s /Applications/Xcode.app"; exit 1; }
