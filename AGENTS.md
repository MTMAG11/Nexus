# Agent guide for Nexus

For any coding agent working in this repository, whichever tool it runs in. These conventions are permanent. The owner decides
what to build; this file says how. Where a technical document already holds the detail, it is linked here, not repeated.

## Start of every session

1. Read this file and [docs/HANDOFF.md](docs/HANDOFF.md) before changing anything. Read the recent entries of
   [docs/DEVELOPMENT_LOG.md](docs/DEVELOPMENT_LOG.md) that touch the area you will work in.
2. `git status` and `git log --oneline -10`, then `git fetch origin && git merge --ff-only origin/main`. Look at existing
   uncommitted work before starting: it may be the owner's (for example an Xcode change). Leave it alone and say so.
3. Only one session modifies the repository at a time. Never leave unfinished changes another session could trip over.
4. If the request is ambiguous in a way that changes the result, ask; otherwise state your interpretation in the log.

## End of every session (or when pausing)

Update [docs/HANDOFF.md](docs/HANDOFF.md) (current state, active work, next steps) and append an entry to
[docs/DEVELOPMENT_LOG.md](docs/DEVELOPMENT_LOG.md). Both are part of finishing: unfinished work is recorded as unfinished.
Details of the format are at the top of each file. Leave the Mac as tidy as you found it: [docs/workspace.md](docs/workspace.md) says where things go and what may be removed. Never write credentials, tokens, feed URLs, private student data or anything
from a real Schoology account into them, or anywhere in the repository (the repository is public).

## What this repository is

One repository, several products sharing contracts, not code: Nexus Desk (Mac app, Swift), Nexus Extension (Chrome MV3,
plain JavaScript), and a shared Swift core. Layout, layering rules and the cross-language contracts:
[docs/architecture.md](docs/architecture.md). Product overviews: [README.md](README.md). The wire formats between the products
([integration](docs/integration.md), [import format](docs/import-format.md), [sync](docs/sync.md)) are cross-product contracts:
change them only intentionally, together on both sides, and describe the change.

## Build, test, verify

How to build and run each product, and what CI does: [docs/development.md](docs/development.md). In short:

- Extension: `cd NexusExtension && ./scripts/test.sh`. Desk: `cd NexusDesk && ./scripts/test.sh`. Repository: `make check`.
- Never push work that fails its tests. After pushing, check CI (`gh run list`).
- Tests are not enough for anything a person sees: verify with rendered screenshots, and measure rendered geometry rather
  than DOM contents when layout is the point (a layout once passed every DOM test and failed on the real page).
- Before release, run the end-to-end suites (`NexusExtension/tests/e2e/`) and the upgrade tests from every packaged earlier
  version. Say plainly what was and was not run. Never claim something was tested, or approved, when it was not.
- Real Chrome with a real Schoology account can only be exercised by the owner ([verification](NexusDesk/docs/verification.md)).
  Fixtures are made-up and in the observed shape; whatever they cannot show is a limitation to record, not to assume away.

## Versioning and beta packages

Two tracks, the extension and the native apps, in `version.json`; development milestones and builds are listed apart from releases: [docs/versioning.md](docs/versioning.md). Build numbers
only ever rise. **The extension: Everything new goes into the version after the last published one (1.5.1 since 2027-01-01) and stays under that number until the owner publishes it. Then the next begins: 1.5.1.1 for small fixes, 1.5.2 for more (owner, 2027-01-01). Commits and dated archive folders tell builds apart.** It has no other number in between. Never bump a version, tag, release or publish without the owner's explicit authorization; a task that is only
documentation or maintenance is not a release.

Every completed extension build gets a beta ZIP made from the committed source: `NexusExtension/scripts/archive.sh` puts it into `beta-builds/<date>-<commit>/` (ignored by Git)
as `Nexus-Extension-<version>-beta.zip`. Never overwrite or delete one. Record commit, size,
SHA-256 and path in `NexusExtension/CHANGELOG.md` in a separate commit. Steps: "Beta packages" in
[docs/development.md](docs/development.md). Intermediate builds get none. Do not write user or tester guides unless asked.

## Publishing and distribution

A ZIP is not authorization to distribute. Drive uploads, sending to testers, tags, GitHub releases, Chrome Web Store and Mac
distribution each need the owner's explicit approval, every time. Run `build.sh --install` (installing the Mac app) only when
asked. Do not add analytics, tracking, remote code or fonts, broader host permissions or paid external services without
discussing it first.

## User data and privacy (permanent requirement)

- Stored data is irreplaceable unless Schoology can give it again: recorded grade history and the changes between readings,
  notes, bookmarks, completion marks, entered grades, GPA setup, what-ifs, course customisation and pictures, themes,
  school calendar, preferences, and anything added later. Never reset, replace, fabricate, thin or silently discard it,
  including under storage pressure; users lose it only by deleting it or removing the extension.
- Every change to stored data needs a backward-compatible, repeatable migration that duplicates nothing. A new kind of stored
  data goes into the complete backup and restore (`NexusExtension/src/core/backup.js`) in the same change.
- No version ships without the upgrade test (`NexusExtension/tests/e2e/update.py`) from the previous packaged versions comparing
  values, not counts, and a backup restored into a clean profile giving them back. Removing a link or clearing a cache never
  deletes data. Recorded grade history in particular must stay on, identical, graphed and unchanged by a reload.
- Hypothetical (what-if) values live only in the page; they are never sent, stored or recorded as history.
- Never ask the owner to **Remove** the extension (it erases its storage); use **Reload** in `chrome://extensions`. Chrome holds one
  unpacked copy of the extension (one ID). Do not reload, uninstall or alter the owner's Chrome, and do not use their browser
  profile or personal records for tests, design work or fixtures. Never touch the Mac app's real data folder or the installed
  app; try the app with `make desk-dev` (separate data).
- Private backups of the owner's data exist outside the repository: never commit, upload or print them.
- Nothing private in the repository: no real school records, other students' data, backups, calendar feed URLs, cookies,
  tokens or diagnostics. Themes and exports carry no executable code and none of the above. `make check` enforces part of this.

## Disk space and simulators (mandatory)

Tests once filled this Mac: 92 GB of simulators and 53 GB of temporary browser profiles, with 14 GB left (2026-12-28).

- **One simulator or emulator at a time, never more than two on the whole Mac** (owner, 2026-12-29). Two only for a test that needs two devices. Look for running ones first; other projects may use them.
- Reuse what is there: the iPhone 18 Pro (iOS 27.3) and one Android emulator, `Nexus_Test` (`scripts/android-emulator.sh`). Another device or runtime only for a real technical reason, and removed right after its test. Nothing with unique data is erased.
- Run tests one after the other by default. Several at once only for a stated reason.
- Reuse the same build folders: `NexusMobile/DD` (simulator), `DD-device` (iPhone), `NexusDesk/build/DerivedData`, each package's `.build`.
  No new ones per run, feature or session.
- Test profiles, result files and other disposable output are removed automatically after success, failure, cancellation and timeout. A new
  script writes to one folder named `/tmp/nx<process>-…` and removes it on exit; Python tests get that from `tests/e2e/cdp.py`.
- Check free space before a substantial build or test: `scripts/storage.sh check` (the build and test scripts do it themselves).
  **Below 50 GB**: investigate and remove unnecessary development files first. **Below 25 GB**: no storage-heavy work until space is recovered.
- Clean stale build caches at every completed milestone, and clean up after every substantial session: `make tidy`; `scripts/storage.sh deep`
  removes the builds too.
- Never delete unique data or necessary development files: real user data, source, Git history and stashes, `beta-builds/`, `~/NexusBackups`,
  `~/NexusArchive`, signing files and provisioning profiles, or anything on the owner's iPhone. Unsure what something is: leave it and ask.

## Git and worktrees

`main` in the primary checkout is the development branch; completed, tested work is committed and pushed there. Use a temporary
feature branch only for a particularly risky or substantial change, in its own worktree
(`git worktree add ../Nexus-feature -b feature/name main`), so the primary folder stays on `main` and keeps loading cleanly;
merge it back (fast-forward, history preserved) only when tested and, for visible changes, approved. Remove the worktree and
branch when finished (no `--force`). Never force-push or rewrite history. `main` is the only permanent branch.
Commits are plain and descriptive; work done with an AI tool is acknowledged in plain text (a line such as "AI-assisted: developed with Claude Sonnet 5.5 (Claude Code).") and in docs/DEVELOPMENT_LOG.md, not through an automatic co-author trailer. Do not add `Co-Authored-By` lines for tools. Local-only instruction files are kept out of
Git through `.git/info/exclude`, not `.gitignore`.

The owner's Chrome loads the `NexusExtension/` folder in the primary checkout as the daily extension, so an edit there reaches
them at their next Reload: keep that folder loadable (Chrome refuses names starting with `_`, such as `__pycache__`), finish
and test before handing back, and tell them what to test.

## Design and visual approval

Read [DESIGN.md](DESIGN.md) before changing anything a student sees, and follow it: the Day Line direction, one job per
screen, no duplicated information, colour means a course, no invented academic facts, themes never change data, quiet wording
(no explanatory captions where design should do the work). A decision that changes the direction goes to the owner first and then
into DESIGN.md.

Visible changes are verified with rendered screenshots at realistic widths and shown to the owner. For visible changes
the owner approves the rendered result before anything is merged to `main` or packaged, when they asked for that gate. Their
approval is theirs to give: absent it, the status is "not approved".

## Things to remember about this codebase

- Fix root causes. Investigate a reported failure on the real structure before rewriting; reproduce it first.
- No unrelated changes in a task. Do not begin the next version until asked.
- Keep documentation concise. Technical docs and changelogs stay current; do not add summaries nobody asked for.
