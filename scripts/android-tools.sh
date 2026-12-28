#!/bin/bash
# What building and testing Nexus for Android needs on a Mac, once: Swift's own toolchain with its Android kit, Google's tools, one emulator and one system image.
# About 4.3 GB to fetch, 18 GB on disk. Nothing is installed twice. `remove` takes it all away again.
set -euo pipefail
SWIFT=6.4.3; NDK=28.2.13676358; API=36; IMAGE="system-images;android-$API;default;arm64-v8a"; AVD=Nexus_Test
KITSUM=a78839edf4ec161e03b9f1e22a0ef94e565ece3f3ce5c03e3c79246c6b71f0a9
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
swiftbin="$HOME/Library/Developer/Toolchains/swift-$SWIFT-RELEASE.xctoolchain/usr/bin"
free() { df -g /System/Volumes/Data | awk 'NR==2{print $4}'; }
case "${1:-install}" in
env) echo "export ANDROID_HOME='$ANDROID_HOME' ANDROID_NDK_HOME='$ANDROID_HOME/ndk/$NDK' NEXUS_SWIFT='${NEXUS_SWIFT:-$swiftbin/swift}' PATH=\"$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$ANDROID_HOME/cmdline-tools/latest/bin:\$PATH\""; exit;;
size) du -sh "$ANDROID_HOME" "$HOME/Library/Developer/Toolchains/swift-$SWIFT-RELEASE.xctoolchain" "$HOME/Library/org.swift.swiftpm/swift-sdks" "$HOME/.android" "$HOME/.gradle" 2>/dev/null || true; exit;;
remove) echo "Removes the Android tools, the emulator and Swift $SWIFT's toolchain. Type yes:"; read -r a; [ "$a" = yes ] || exit 1
  rm -rf "$ANDROID_HOME" "$HOME/Library/Developer/Toolchains/swift-$SWIFT-RELEASE.xctoolchain" "$HOME/.android/avd/$AVD.avd" "$HOME/.android/avd/$AVD.ini"; exit;;
esac
[ "$(free)" -ge 75 ] || { echo "Less than 75 GB free: not now."; exit 1; }
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
if [ ! -x "$swiftbin/swift" ]; then
  echo "Swift $SWIFT"; curl -fsSL -o "$tmp/swift.pkg" "https://download.swift.org/swift-$SWIFT-release/xcode/swift-$SWIFT-RELEASE/swift-$SWIFT-RELEASE-osx.pkg"
  pkgutil --check-signature "$tmp/swift.pkg" | grep -q "Swift Open Source" || { echo "The toolchain is not signed by Swift.org."; exit 1; }
  installer -pkg "$tmp/swift.pkg" -target CurrentUserHomeDirectory; rm "$tmp/swift.pkg"
fi
"$swiftbin/swift" sdk list 2>/dev/null | grep -q "${SWIFT}-RELEASE_android" || "$swiftbin/swift" sdk install "https://download.swift.org/swift-$SWIFT-release/android-sdk/swift-$SWIFT-RELEASE/swift-$SWIFT-RELEASE_android.artifactbundle.tar.gz" --checksum "$KITSUM"
if [ ! -x "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" ]; then
  echo "Google's tools"; curl -fsSL -o "$tmp/c.zip" https://dl.google.com/android/repository/commandlinetools-mac_arm64-17093898_latest.zip
  mkdir -p "$ANDROID_HOME/cmdline-tools"; unzip -q "$tmp/c.zip" -d "$tmp"; mv "$tmp/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"
fi
mgr="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"

"$mgr" "platform-tools" "platforms;android-37.2" "build-tools;37.0.0" "ndk;$NDK" emulator "$IMAGE" > "$tmp/log" || { tail -20 "$tmp/log"; exit 1; }
bundle="$(find "$HOME/Library/org.swift.swiftpm/swift-sdks" -maxdepth 1 -name "*${SWIFT}-RELEASE_android*" | head -1)"
ANDROID_NDK_HOME="$ANDROID_HOME/ndk/$NDK" "$bundle/swift-android/scripts/setup-android-sdk.sh"
"$ANDROID_HOME/cmdline-tools/latest/bin/avdmanager" list avd -c | grep -qx "$AVD" || echo no | "$ANDROID_HOME/cmdline-tools/latest/bin/avdmanager" create avd -n "$AVD" -k "$IMAGE" -d pixel_9 > /dev/null
echo "Installed. $(free) GB free."
