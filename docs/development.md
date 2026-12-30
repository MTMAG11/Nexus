# Developing Nexus

One repository: the Mac app, the Chrome extension and what they share. Architecture: [architecture.md](architecture.md).
Versions: [versioning.md](versioning.md).

| Folder | What | Tools |
|---|---|---|
| `Nexus.xcworkspace` | open this in Xcode | Xcode 16 or newer (built with 27.3) |
| `Shared/` | Swift package `NexusCore`: models, engines, sync, persistence | Swift package manager or Xcode |
| `NexusDesk/` | Mac app (`NexusDesk.xcodeproj`) and the Chrome bridge | Xcode |
| `NexusExtension/` | Chrome extension (Manifest V3, plain JavaScript) | Chrome; no build step |
| `Contracts/` | test vectors both languages run | none |
| `Website/` | the website, `python3 -I -B Website/build.py`; not published | |

## In Xcode

```bash
make xcode            # opens Nexus.xcworkspace
```
Pick the **NexusDesk** scheme and press Run: it builds the *Debug* configuration, "Nexus Desk Dev" (bundle ID
`com.nexusdesk.app.dev`), on separate data (`~/Library/Application Support/NexusDesk-Dev`, set by the scheme's
`NEXUSDESK_HOME`). It shows "Test data", does not touch Chrome's registration, and shares no permissions with the installed
app. Product > Test (Command-U) runs all 365 Swift tests. Use the debugger as usual. The Shared package can be opened and
tested on its own with its own scheme. If `xcodebuild` says it needs Xcode, run
`sudo xcode-select -s /Applications/Xcode.app/Contents/Developer` once.

## From the command line

```bash
make test               # repository checks, Desk (both Swift packages), extension
make desk-test          # swift test in Shared/ and NexusDesk/
make desk-build         # Release build of "Nexus Desk" (identity unchanged); desk-install copies it to /Applications
make desk-dev           # Debug build opened on separate data
make ext-test           # extension checks, test pages, package
make mobile-test        # Nexus Mobile on three iPhone simulators (needs XcodeGen); mobile-run opens it. See mobile.md
make check              # private data, credentials, version numbers, shared-code rules
make version            # what each platform is given
```
Requirements: macOS 14+, Xcode, Google Chrome (set `CHROME` if it is not in `/Applications`). The scripts use the newest
Xcode in /Applications if `xcode-select` points elsewhere. Nothing depends on where the repository is cloned.

### When a test process ends early

`scripts/swift-tests.py <package>` runs the Swift tests and compares the tests that exist with those that ended. A test that began and never ended is a failure, whatever the exit code says; the whole output stays in
`<package>/.build/test-logs/`. macOS itself can end a test process: it reuses the number of a suspended system extension and takes our process, holding a file claim, for the suspended one. To tell:

```bash
/usr/bin/log show --last 30m --predicate 'process == "filecoordinationd" AND eventMessage CONTAINS "suspension"'
```

A line with our process number at that second is that case: run again. Without one, look for the fault in Nexus.

## CI

| Workflow | Runs when | Does |
|---|---|---|
| `nexus-desk.yml` | `NexusDesk/**`, `Shared/**`, `Contracts/**`, `version.json`, the sync fixture and manifest, the written protocol, `scripts/**`, itself change | Swift tests, the shared core compiled for iOS, app build |
| `nexus-extension.yml` | `NexusExtension/**`, `Shared/Sources/NexusCore/Sync/**`, the protocol, `scripts/**`, itself change | static checks, test pages, package |
| `nexus-mobile.yml` | `NexusMobile/**`, `Shared/**`, `Contracts/**`, the extension's source or itself change | all phone apps compiled, and the unit tests in a simulator |
| `repository.yml` | every push and pull request | `scripts/check-repo.sh` |

On `main`. Each ends in a **Result** job (`scripts/ci-verdict.sh`): red means the code failed, grey means GitHub had
no Mac free and nothing was tried. Run a grey one again; it says nothing about the code.

All can be started by hand (**Actions › Run workflow**). Nothing publishes anything. The product workflows are
path-filtered, so they are not suitable as *required* status checks; if branch protection is ever added, require
**Repository checks** (never skipped) or turn the filters into a changed-files step first.

## Branches and installs

`main` is the primary development branch. Completed, tested versions are committed and pushed to it. Use a temporary
feature branch only for a particularly risky or substantial change, preferably in its own worktree
(`git worktree add ../Nexus-feature -b feature/name main`), and merge it back once tested. Never force-push or rewrite
history. The versions are in `version.json` (see versioning.md).

`main` is the only permanent branch (owner, 2026-12-28). A feature branch and its worktree are deleted once merged.

A checkout isolates files, not your Mac. Every build shares the installed `/Applications/Nexus Desk.app`, its data in
`~/Library/Application Support/NexusDesk`, the registered native messaging host, the Keychain and Chrome.

- **Install the app** (`build.sh --install`) only from a tested commit, deliberately.
- **Try an app build without touching your data:** `make desk-dev` builds and opens it on separate data in
  `~/Library/Application Support/NexusDesk-Dev` (override with `NEXUSDESK_HOME`). The sidebar shows "Test data", and
  that mode leaves the native messaging registration and global shortcuts alone. It has its own bundle ID, so
  macOS permissions and notifications are separate; the Keychain item for a calendar feed is kept apart by the data folder.
- **The extension has one ID** (from its manifest key), so Chrome holds one unpacked copy. If it is loaded from this
  folder, press Reload in `chrome://extensions` to pick up changes. **Do not remove it to switch copies:** removing an
  extension erases its storage, including recorded grade history, which a sync cannot bring back.
- The development build of the app is not registered with Chrome, so testing the extension against unreleased app code
  needs a deliberate **Install Connection** from that build and again from the installed app afterwards.

## Local-only files

Personal, machine-local instruction or settings files are not part of the repository. Keep them out with
`.git/info/exclude` (shared by every worktree of a clone, but never committed or cloned) rather than `.gitignore`.
A worktree starts with only tracked files, so copy any such local files into a new worktree yourself.

## Beta packages

Every completed extension build that is worth testing gets an installable beta ZIP: not every intermediate commit. The number stays 1.5.0 (`versioning.md`).

1. Commit the finished source, then run `cd NexusExtension && ./scripts/test.sh` from a clean tree.
2. `./scripts/archive.sh` keeps the package as `beta-builds/<date>-<commit>/Nexus-Extension-1.5.0-beta.zip`. The folder is ignored by Git and is not
   part of any package or Xcode target. Never overwrite or delete one.
3. Check the packaged extension in a real Chrome (`tests/e2e/`). `service.py` starts the service itself (`Cloud/`, port 8787) and walks two browsers through account, feedback, gallery and schools.
4. Record commit, date, size, SHA-256 and path in `NexusExtension/CHANGELOG.md`.

Building a ZIP is not permission to distribute it. Uploads, sending it to testers,
tags, GitHub releases, Web Store publishing and Mac distribution each need the owner's explicit approval. Tester and user guides are written only on request.

## Versions and releases

The extension and the native apps have a version each ([versioning.md](versioning.md)). Moving files is not a release. Never create a tag, GitHub release,
Chrome Web Store upload or App Store upload without the owner's explicit say-so.
