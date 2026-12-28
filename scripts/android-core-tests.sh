#!/bin/bash
# The shared core's own tests and the engine's, built here and run on Android: in the one emulator, started if none runs and stopped again. usage: scripts/android-core-tests.sh [filter]
set -euo pipefail; cd "$(dirname "$0")/.."
eval "$(scripts/android-tools.sh env)"; unset DEVELOPER_DIR; export NEXUS_PORTABLE=1
port=18434; server=""
at=/data/local/tmp/nexus-tests; out="$(mktemp -d)"; mine=""
done_() { adb shell rm -rf $at >/dev/null 2>&1 || true; [ -z "$mine" ] || scripts/android-emulator.sh stop; [ -z "$server" ] || kill "$server" 2>/dev/null || true; rm -rf "$out"; }; trap done_ EXIT
(cd Shared && "$NEXUS_SWIFT" build --scratch-path .build/android --swift-sdk aarch64-unknown-linux-android28 --build-tests > "$out/build.log" 2>&1) || { grep "error:" "$out/build.log" | sort -u | head -20; exit 1; }
adb devices | grep -qE "^emulator-.*device$" || { scripts/android-emulator.sh start; mine=1; }      # one that ran already goes on
libs="$HOME/Library/org.swift.swiftpm/swift-sdks/swift-6.4.3-RELEASE_android.artifactbundle/swift-android/swift-resources/usr/lib/swift-aarch64/android"
strip="$(echo "$ANDROID_NDK_HOME"/toolchains/llvm/prebuilt/*/bin/llvm-strip)"; b=Shared/.build/android/debug
mkdir -p "$out/t/repo/Shared/Tests" "$out/t/lib"
for f in NexusCoreTests NexusHostTests; do cp "$b/$f-test-runner" "$out/t/"; "$strip" --strip-unneeded -o "$out/t/lib/$f.so" "$b/$f.so"; done
cp "$libs"/*.so "$out/t/lib/"; cp "$(find "$ANDROID_NDK_HOME/toolchains/llvm/prebuilt" -path '*aarch64-linux-android/libc++_shared.so' | head -1)" "$out/t/lib/"
cp -R "$b"/*.bundle "$out/t/" 2>/dev/null || true
cp -R Contracts "$out/t/repo/"; mkdir -p "$out/t/repo/NexusExtension/tests"; cp -R NexusExtension/tests/fixtures "$out/t/repo/NexusExtension/tests/"; cp -R Shared/Tests/NexusCoreTests "$out/t/repo/Shared/Tests/"
adb shell rm -rf $at; adb push "$out/t" $at > /dev/null
adb shell "mkdir -p $at/tmp"
python3 -I -B Shared/Tests/webdav.py $port "$out/dav" & server=$!      # 10.0.2.2 is this Mac, seen from the emulator
fail=0; for f in NexusHostTests NexusCoreTests; do
  adb shell "cd $at && chmod 755 $f-test-runner && HOME=$at/tmp TMPDIR=$at/tmp TZ=America/Chicago NEXUS_REPO=$at/repo NEXUS_DAV=http://10.0.2.2:$port LD_LIBRARY_PATH=$at/lib timeout 300 ./$f-test-runner ${1:-} --testing-library xctest" > "$out/$f.log" 2>&1 & jobs="${jobs:-} $!"; done; wait $jobs || true
for f in NexusHostTests NexusCoreTests; do echo "== $f on Android $(adb shell getprop ro.build.version.release | tr -d '\r')"; grep -aE "error:|Fatal|CANNOT|rror while|Executed [0-9]+ test" "$out/$f.log" | sort -u | tail -${LINES_SHOWN:-25} | cut -c1-300; tail -1 "$out/$f.log" | cut -c1-200
  grep -aqE "Executed [1-9][0-9]* tests?, with ([0-9]+ tests? skipped and )?0 failures" "$out/$f.log" && ! grep -aqE "with .*[1-9][0-9]* failure|Fatal error" "$out/$f.log" || fail=1; done
cp "$out"/*Tests.log Shared/.build/ 2>/dev/null || true; exit $fail
