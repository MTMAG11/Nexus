# Developing Nexus

One repository, several products, each in its own folder with its own scripts, tests, README and version.

| Folder | Product | Status |
|---|---|---|
| `NexusDesk/` | Mac app (SwiftUI, Swift package `NexusCore`, XcodeGen project) | in development, V1.4.3 |
| `NexusExtension/` | Chrome extension for Schoology (Manifest V3, plain JavaScript) | V1.0.1 in development (technical version 1.5.1) |
| `NexusMobile/`, `Shared/`, `Website/` | iPhone app, shared code, website | **not started**; folders are created when the work begins |

`docs/` holds what belongs to more than one product: [integration.md](integration.md) and [import-format.md](import-format.md).

## Build and test

From the repository root (these only delegate to the product scripts below):

```bash
make test           # repository checks, Nexus Desk, Nexus Extension
make desk-test      # or: make desk-build, make desk-install
make ext-test       # or: make ext-package
```

Per product:

```bash
cd NexusDesk && ./scripts/test.sh          # static checks + Swift tests
cd NexusDesk && ./scripts/build.sh         # release build; --install copies it to /Applications
cd NexusExtension && ./scripts/test.sh     # static checks, headless-Chrome test pages, packaging
./scripts/check-repo.sh                    # private data, credentials, nested repositories
```

Requirements: macOS 14+, Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`),
Google Chrome (for the extension test pages; set `CHROME` to its executable if it is not in `/Applications`).
Nothing depends on where the repository is cloned.

## CI

| Workflow | Runs when | Does |
|---|---|---|
| `nexus-desk.yml` | `NexusDesk/**`, the sync fixture and manifest, the written protocol and sync vectors, `scripts/**`, itself change | Swift tests, app build |
| `nexus-extension.yml` | `NexusExtension/**`, `NexusDesk/Sources/NexusCore/Sync/**`, the protocol, `scripts/**`, itself change | static checks, test pages, package |
| `repository.yml` | every push and pull request | `scripts/check-repo.sh` |

All can be started by hand (**Actions › Run workflow**). Nothing publishes anything. The product workflows are
path-filtered, so they are not suitable as *required* status checks; if branch protection is ever added, require
**Repository checks** (never skipped) or turn the filters into a changed-files step first.

## Branches and installs

`main` is the primary development branch. Completed, tested versions are committed and pushed to it. Use a temporary
feature branch only for a particularly risky or substantial change, preferably in its own worktree
(`git worktree add ../Nexus-feature -b feature/name main`), and merge it back once tested. Never force-push or rewrite
history. Bump a product's version only when that product has a new version.

The older `dev` branch is kept for reference and takes no new work.

A checkout isolates files, not your Mac. Every build shares the installed `/Applications/Nexus Desk.app`, its data in
`~/Library/Application Support/NexusDesk`, the registered native messaging host, the Keychain and Chrome.

- **Install the app** (`build.sh --install`) only from a tested commit, deliberately.
- **Try an app build without touching your data:** `make desk-dev` builds and opens it on separate data in
  `~/Library/Application Support/NexusDesk-Dev` (override with `NEXUSDESK_HOME`). The sidebar shows "Test data", and
  that mode leaves the native messaging registration and global shortcuts alone. It shares the app's bundle ID, so
  macOS permissions and the Keychain item for a calendar feed are shared.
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

Every completed, versioned extension build gets an installable beta ZIP: not every intermediate commit.

1. Commit the finished source, then run `cd NexusExtension && ./scripts/test.sh` from a clean tree.
2. Copy `NexusExtension/build/nexus-extension-<manifest version>.zip` to the Desktop as
   `Nexus-Extension-<product version>-beta.zip`, beside the earlier ones. Never overwrite or delete one.
3. Check the packaged extension in a real Chrome (`tests/e2e/`).
4. Record product version, manifest version, commit, size, SHA-256 and path in `NexusExtension/CHANGELOG.md`.

Building a ZIP is not permission to distribute it. Uploads, sending it to testers,
tags, GitHub releases, Web Store publishing and Mac distribution each need the owner's explicit approval. Tester guides are written on request.

## Versions and releases

Products are numbered independently. Moving files is not a release. Never create a tag, GitHub release,
Chrome Web Store upload or App Store upload without the owner's explicit say-so.
