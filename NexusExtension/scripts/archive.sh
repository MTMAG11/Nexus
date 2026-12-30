#!/bin/bash
# Keeps the package scripts/package.sh made as a beta: beta-builds/<date>-<commit>/Nexus-Extension-<version>-beta.zip. The number stays the same from
# build to build (docs/versioning.md), so the folder says which one it is. Only from committed source, and never over a package that is there.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -z "$(git status --porcelain -- . ../version.json)" ] || { echo "Commit first: a kept package belongs to a commit."; exit 1; }
VERSION="$(python3 -I ../scripts/version.py get extension)"; HEAD="$(git rev-parse --short=7 HEAD)"; FROM="build/nexus-extension-$VERSION.zip"
[ -f "$FROM" ] || { echo "No package yet: run scripts/test.sh."; exit 1; }
STAMP="$(unzip -p "$FROM" src/ui/views-settings.js | sed -n "s/^  const BUILD = '\(.*\)';.*/\1/p")"
case "$STAMP" in *" $HEAD") ;; *) echo "The package was made from '$STAMP', the commit is $HEAD: run scripts/package.sh again."; exit 1;; esac
TO="../beta-builds/${STAMP% *}-$HEAD"
[ ! -e "$TO" ] || { echo "$TO exists already. A package is never replaced."; exit 1; }
mkdir -p "$TO"; cp -n "$FROM" "$TO/Nexus-Extension-$VERSION-beta.zip"
( cd "$TO"; echo "$(pwd)/Nexus-Extension-$VERSION-beta.zip"; stat -f '%z bytes' *.zip; shasum -a 256 *.zip )
