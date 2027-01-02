#!/bin/bash
# Nexus for Android: the Swift core as one library, then the app. usage: scripts/android-app.sh [core|debug|release|beta|install|test]   (default: core and debug)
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
beta)      # the same, signed with the one key every beta has: only so an update keeps what the student has. The key is made once, outside the repository. Lost, no beta can be updated again.
  keys="${NEXUS_KEYS:-$HOME/.nexus-signing}"; note="$keys/android-beta.properties"; want="$(sed -n 's/^signer=//p' NexusAndroid/version.properties)"; tool="$(command -v keytool || echo "$(/usr/libexec/java_home)/bin/keytool")"
  if [ ! -f "$note" ]; then
    [ -z "$want" ] || { echo "The key of the betas is not in $keys. Without it an update would lose the tester's data. Put it back; do not make another."; exit 1; }
    umask 077; mkdir -p "$keys"; word="$(openssl rand -hex 24)"; "$tool" -genkeypair -keystore "$keys/android-beta.p12" -storetype PKCS12 -storepass "$word" -alias nexus-beta -keyalg RSA -keysize 4096 -validity 10950 -dname "CN=Nexus beta" 2>/dev/null; printf 'file=%s\npassword=%s\n' "$keys/android-beta.p12" "$word" > "$note"
  fi
  core; NEXUS_ANDROID_SIGNER="$note" g assembleRelease lintRelease; apk=NexusAndroid/app/build/outputs/apk/release/app-release.apk; is="$("$(ls -d "$ANDROID_HOME"/build-tools/* | tail -1)/apksigner" verify --print-certs "$apk" | sed -n 's/.*certificate SHA-256 digest: //p' | head -1)"
  [ -n "$is" ] || { echo "not signed"; exit 1; }; if [ -z "$want" ]; then echo "signer=$is" >> NexusAndroid/version.properties; elif [ "$want" != "$is" ]; then echo "signed by $is and not by $want"; exit 1; fi
  echo "$apk signed by $is";;
install) core; g assembleDebug; adb install -r -g NexusAndroid/app/build/outputs/apk/debug/app-debug.apk | tail -1;;
test) core   # with the invented school and the stand-in for Google beside it, which only this run starts and stops
  for p in 8765 8899; do ! nc -z 127.0.0.1 $p 2>/dev/null || { echo "Something still uses port $p, perhaps the stand-in of an earlier run with what it holds. Stop it first: lsof -iTCP:$p"; exit 1; }; done
  python3 -I -B NexusMobile/lab/server.py 8765 > "${TMPDIR:-/tmp}/nexus-lab.log" 2>&1 & lab=$!; node Cloud/test/google.mjs 8899 > /dev/null & stand=$!; trap 'kill $lab $stand 2>/dev/null || true' EXIT; adb reverse tcp:8765 tcp:8765 > /dev/null; adb reverse tcp:8899 tcp:8899 > /dev/null
  # The engine starts once in a process, and Google is read around the real day: its tests run on their own, or the stopped clock of the others would be lost.
  # CommunityFlowTests need the service on this computer (make community) and NEXUS_SERVICE=http://127.0.0.1:8787; without it they are skipped.
  [ -z "${NEXUS_SERVICE:-}" ] || adb reverse "tcp:${NEXUS_SERVICE##*:}" "tcp:${NEXUS_SERVICE##*:}" > /dev/null
  one() { g connectedDebugAndroidTest ${NEXUS_SERVICE:+-Pandroid.testInstrumentationRunnerArguments.service=$NEXUS_SERVICE} -Pandroid.testInstrumentationRunnerArguments.google=1 "-Pandroid.testInstrumentationRunnerArguments.$1" || { bad=1; python3 -I -B scripts/android-failures.py; }; }; bad=""; to=class=app.nexus.student.
  if [ -n "${2:-}" ]; then one "$to$2"; else one "$to"FlowTests,app.nexus.student.SchoolFlowTests,app.nexus.student.ToolFlowTests; r=NexusAndroid/app/build/outputs/androidTest-results/connected; rm -rf "$r-first"; cp -R "$r" "$r-first"; one "$to"DriveFlowTests; fi; [ -z "$bad" ];;
*) echo "core, debug, release, beta, install or test"; exit 1;;
esac
