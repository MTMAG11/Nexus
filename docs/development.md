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
| `nexus-desk.yml` | `NexusDesk/**`, the sync fixture and manifest, the written protocol, `scripts/**`, itself change | Swift tests, app build |
| `nexus-extension.yml` | `NexusExtension/**`, `NexusDesk/Sources/NexusCore/Sync/**`, the protocol, `scripts/**`, itself change | static checks, test pages, package |
| `repository.yml` | every push and pull request | `scripts/check-repo.sh` |

All can be started by hand (**Actions › Run workflow**). Nothing publishes anything. The product workflows are
path-filtered, so they are not suitable as *required* status checks; if branch protection is ever added, require
**Repository checks** (never skipped) or turn the filters into a changed-files step first.

## Stable checkout and development worktree

Two folders, one repository (one `.git`, one GitHub repo):

```
Github/
├── Nexus/       stable checkout, branch main: approved code, installs, releases
└── Nexus-Dev/   development worktree, branch dev: experiments, upcoming updates, work awaiting approval
```

Both products live in both folders. Only one session changes `Nexus-Dev` at a time; work on whichever product is
relevant, inside its own folder, and keep cross-product changes deliberate.

```bash
# one-time setup (from Nexus/)
git worktree add ../Nexus-Dev -b dev main
git worktree list
```

- **Work:** open `Nexus-Dev`, start from an up-to-date `dev` (below), change the product, run its tests and build,
  commit. `git push origin dev` lets CI check it (the workflows run on pushes to `dev` and on pull requests).
- **Keep dev current:** in `Nexus-Dev`, `git fetch origin && git merge origin/main`.
- **Promote approved work:** after review and testing, open a pull request from `dev` into `main`, or from `Nexus/`
  run `git merge --no-ff dev` and `git push origin main`. Never merge unapproved work into `main`; never force-push.
  Every merge to `main` keeps each product's own version: bump a product's version only when that product is
  being released.
- **Remove and recreate:** `git worktree remove ../Nexus-Dev` (refuses if there are uncommitted changes); the `dev`
  branch stays. Recreate with `git worktree add ../Nexus-Dev dev`. `git worktree prune` clears records of folders
  deleted by hand. A branch can be checked out in only one folder at a time.

### Stable and development installs

A worktree isolates files, not your Mac. Stable and development builds share the installed
`/Applications/Nexus Desk.app`, its data in `~/Library/Application Support/NexusDesk`, the registered native messaging
host, the Keychain and Chrome.

- **Never** run `build.sh --install` from `Nexus-Dev`; installing is done from `Nexus/` after promoting.
- **Try a development build without touching stable data:** `make desk-dev` (in `Nexus-Dev`) builds and opens it on
  separate data in `~/Library/Application Support/NexusDesk-Dev` (override with `NEXUSDESK_HOME`). The sidebar shows
  "Test data", and that mode also leaves the native messaging registration and global shortcuts alone. Build output
  is per folder (`NexusDesk/build`), so it does not collide with the stable build. The dev copy shares the stable
  app's bundle ID, so macOS permissions and the Keychain item for a calendar feed are shared.
- **The extension has one ID** (from its manifest key), so Chrome can hold only one unpacked copy at a time, and the
  installed app's host manifest points at the stable app. Normally leave Chrome loading `Nexus/NexusExtension`. To
  try a development extension, remove that entry in `chrome://extensions`, **Load unpacked** `Nexus-Dev/NexusExtension`,
  and switch back afterwards. Either copy talks to the installed stable app (the allowed ID is the same), and each
  switch clears the extension's own Chrome storage, which a sync repopulates. The development build of the app is
  not registered with Chrome, so extension-to-app testing of unreleased app code needs a deliberate
  **Install Connection** from that build and then again from the stable app afterwards.

## Local-only files

Personal, machine-local instruction or settings files are not part of the repository. Keep them out with
`.git/info/exclude` (shared by every worktree of a clone, but never committed or cloned) rather than `.gitignore`.
A worktree starts with only tracked files, so copy any such local files into a new worktree yourself.

## Beta packages

Every completed, versioned extension build gets an installable beta ZIP: not every intermediate commit.

1. Commit the finished source on `dev`, then run `cd NexusExtension && ./scripts/test.sh` from a clean tree.
2. Copy `NexusExtension/build/nexus-extension-<manifest version>.zip` to the Desktop as
   `Nexus-Extension-<product version>-beta.zip`, beside the earlier ones. Never overwrite or delete one.
3. Check the packaged extension in a real Chrome (`tests/e2e/`).
4. Record product version, manifest version, commit, size, SHA-256 and path in `NexusExtension/CHANGELOG.md`.

Building a ZIP is not permission to distribute it. Tester guides, uploads, sending it to testers, merging into `main`,
tags, GitHub releases, Web Store publishing and Mac distribution each need the owner's explicit approval.

## Versions and releases

Products are numbered independently. Moving files is not a release. Never create a tag, GitHub release,
Chrome Web Store upload or App Store upload without the owner's explicit say-so.
