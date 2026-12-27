#!/bin/bash
# Makes a package of the shared core without Apple's frameworks, in a new folder. Changes nothing in Shared/.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; core="$here/../../Shared"; out="${1:?a new folder}"
[ ! -e "$out" ] || { echo "$out is there already."; exit 1; }
mkdir -p "$out"; cp -R "$here/../../Contracts" "$out/"; mkdir -p "$out/NexusExtension/tests"; cp -R "$here/../../NexusExtension/tests/fixtures" "$out/NexusExtension/tests/"; out="$out/Shared"      # the tests look for the shared examples beside their package
mkdir -p "$out/Sources/CSQLite" "$out/Tests"
cp -R "$core/Sources/NexusCore" "$out/Sources/NexusCore"; cp -R "$core/Tests/NexusCoreTests" "$out/Tests/NexusCoreTests"
cp "$here/Package.swift" "$out/"; cp "$here/module.modulemap" "$here/shim.h" "$out/Sources/CSQLite/"
# What Apple alone has: replaced whole.
rm "$out/Sources/NexusCore/Persistence/SecretStore.swift" "$out/Sources/NexusCore/Sync/PictureIntake.swift"
cp "$here"/stand-ins/*.swift "$out/Sources/NexusCore/"
# Tests of exactly those things, and tests that need Apple's networking or pictures to run.
for t in $(cat "$here/tests-left-out.txt"); do rm "$out/Tests/NexusCoreTests/$t.swift"; done
python3 -I - "$out" <<'PY'
import pathlib, re, sys
for f in pathlib.Path(sys.argv[1]).rglob('*.swift'):
    if f.name == 'Package.swift': continue
    s = o = f.read_text()
    s = re.sub(r'^import CryptoKit$', 'import Crypto', s, flags=re.M)
    s = re.sub(r'^import SQLite3$', 'import CSQLite', s, flags=re.M)
    s = re.sub(r'^import (CommonCrypto|JavaScriptCore)\n', '', s, flags=re.M)
    s = re.sub(r'^import Foundation$', 'import Foundation\n#if canImport(FoundationNetworking)\nimport FoundationNetworking\n#endif\n#if canImport(Android)\nimport Android\n#endif', s, count=1, flags=re.M)
    if 'FoundationNetworking' not in s: s = re.sub(r'^import XCTest$', 'import XCTest\n#if canImport(FoundationNetworking)\nimport FoundationNetworking\n#endif', s, count=1, flags=re.M)
    s = s.replace('socklen_t(name.count)', 'numericCast(name.count)')      # Android counts names in another type
    if '@MainActor final class' in s:            # the open XCTest does not say that it clears up on the main thread
        s = re.sub(r'^(    override func tearDown\(\)) \{(.*)\}$', r'\1 { MainActor.assumeIsolated {\2} }', s, flags=re.M)
    if f.name == 'FolderTransport.swift':      # iCloud's own files: another platform's shared folder keeps whole files there
        s = '\n'.join(l for l in s.split('\n') if 'ubiquitousItemDownloadingStatus' not in l and 'startDownloadingUbiquitousItem' not in l)
    if s != o: f.write_text(s)
PY
echo "Assembled in $out: $(find "$out/Sources/NexusCore" -name '*.swift' | wc -l | tr -d ' ') files, $(find "$out/Tests" -name '*.swift' | wc -l | tr -d ' ') test files"
