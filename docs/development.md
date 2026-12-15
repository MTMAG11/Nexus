# Developing Nexus

One repository, several products, each in its own folder with its own scripts, tests, README and version.

| Folder | Product | Status |
|---|---|---|
| `NexusDesk/` | Mac app (SwiftUI, Swift package `NexusCore`, XcodeGen project) | in development, V1.4.3 |
| `NexusExtension/` | Chrome extension for Schoology (Manifest V3, plain JavaScript) | in development, 1.4.3 (own numbering to follow) |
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

## Parallel work with git worktrees

Two sessions must never edit the same folder. A worktree is a second checkout of the same repository, on its own
branch, in its own folder, sharing one `.git`. Suggested layout (siblings of the main checkout):

```
Github/
├── Nexus/                 main checkout, branch main: integration, releases, cross-product work
├── Nexus-Desk-Dev/        worktree, branch dev/desk       -> Mac app work
└── Nexus-Extension-Dev/   worktree, branch dev/extension  -> extension work
```

```bash
cd Nexus
git worktree add ../Nexus-Desk-Dev -b dev/desk main
git worktree add ../Nexus-Extension-Dev -b dev/extension main
git worktree list
```

- **Update a worktree from main:** `git fetch origin && git merge origin/main` (or `git rebase origin/main` for a
  branch nobody else uses) inside the worktree.
- **Integrate finished work:** from the worktree push the branch (`git push -u origin dev/desk`) and open a pull
  request into `main`, or from `Nexus/` run `git merge --no-ff dev/desk` after checking `git log main..dev/desk`.
  Never merge unfinished work; never force-push.
- **Remove:** `git worktree remove ../Nexus-Desk-Dev` (refuses if there are uncommitted changes), then
  `git branch -d dev/desk` once merged. `git worktree prune` clears records of folders deleted by hand.
- **Recreate:** run the `git worktree add` line again; use `-b` only if the branch no longer exists.
- A branch can be checked out in only one worktree at a time.

What worktrees do **not** isolate: merge conflicts still happen when both branches touch the same files (keep
cross-product changes in `docs/integration.md`, `docs/import-format.md`, the fixture and `BridgeHost.swift`
deliberate and rare), and they share your Mac: the installed `/Applications/Nexus Desk.app`, its data in
`~/Library/Application Support/NexusDesk`, the registered native messaging host and the extension loaded in Chrome.
To keep a development build from touching your real data, launch it with `NEXUSDESK_HOME=<scratch folder>`
(the sidebar then shows "Test data"), and only run `build.sh --install` from the main checkout. Build output
(`NexusDesk/build`, `NexusExtension/build`) is per worktree, so builds do not collide.

## Local-only files

Personal, machine-local instruction or settings files are not part of the repository. Keep them out with
`.git/info/exclude` (shared by every worktree of a clone, but never committed or cloned) rather than `.gitignore`.
A worktree starts with only tracked files, so copy any such local files into a new worktree yourself.

## Versions and releases

Products are numbered independently. Moving files is not a release. Never create a tag, GitHub release,
Chrome Web Store upload or App Store upload without the owner's explicit say-so.
