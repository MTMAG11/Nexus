#!/bin/bash
# Nexus for Android: the Swift core as one library, then the app. usage: scripts/android-app.sh [core|debug|release|install|test]   (default: core and debug)
set -euo pipefail; cd "$(dirname "$0")/.."; eval "$(scripts/android-tools.sh env)"; unset DEVELOPER_DIR; what="${1:-debug}"
core() {
  mkdir -p Shared/.build
  (cd Shared && NEXUS_PORTABLE=1 "$NEXUS_SWIFT" build -c release --static-swift-stdlib --scratch-path .build/android-release --swift-sdk aarch64-unknown-linux-android28 --product NexusHost \
    -Xlinker --gc-sections -Xlinker --no-undefined -Xlinker -lcurl -Xlinker -lssl -Xlinker -lcrypto -Xlinker -lz -Xlinker -z -Xlinker max-page-size=16384 -Xlinker --version-script="$PWD/../NexusAndroid/exports.map" > .build/android-app.log 2>&1) || { grep "error:" Shared/.build/android-app.log | sort -u | head -20; exit 1; }
  local to=NexusAndroid/build/core/arm64-v8a bin; bin="$(echo "$ANDROID_NDK_HOME"/toolchains/llvm/prebuilt/*/bin)"; mkdir -p "$to"
  "$bin/llvm-strip" --strip-unneeded -o "$to/libNexusHost.so.new" Shared/.build/android-release/release/libNexusHost.so; cmp -s "$to/libNexusHost.so.new" "$to/libNexusHost.so" && rm "$to/libNexusHost.so.new" || mv "$to/libNexusHost.so.new" "$to/libNexusHost.so"
  cp "$bin/../sysroot/usr/lib/aarch64-linux-android/libc++_shared.so" "$to/"
}
g() { (cd NexusAndroid && ./gradlew --console=plain -q "$@"); }
case "$what" in
core) core;;
debug) core; g assembleDebug;;
release) core; g assembleRelease lintRelease;;
install) core; g assembleDebug; adb install -r -g NexusAndroid/app/build/outputs/apk/debug/app-debug.apk | tail -1;;
test) core; g connectedDebugAndroidTest;;
*) echo "core, debug, release, install or test"; exit 1;;
esac
