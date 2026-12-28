# Where things live, and what may be tidied

Set up on 2026-12-27, after eight folders had grown beside each other. The rule: **three places, each with one purpose.** Nothing for Nexus is started in a new folder in the home directory.

| Place | Holds | May it be deleted? |
|---|---|---|
| `~/Github/Nexus` | The repository, branch `main`. The owner's Chrome loads `NexusExtension/` from here every day. `beta-builds/` holds every package ever made (not in Git) | **Never.** Only `NexusDesk/build` can be made again |
| `~/NexusBackups` | Private copies of the owner's data, each in a folder named after what and when. Never committed, uploaded or printed | **Never without the owner**, not even old ones |
| `~/NexusArchive` | What is finished but not reproducible: prototypes, experiments without their build output | With the owner's yes |

Two more, with a reason of their own:

- `~/NexusLiveTest`: Desk Dev's data and a separate Chrome profile for `NexusDesk/scripts/live-test.sh`. The profile may hold a sign-in, so it is neither copied nor cleaned by a script. Its `bridge.sh` still names a worktree that is gone; the script writes a new one on its next run.
- `~/Github/Nexus-history-backup-2026-12-18`: the repository before its messages were rewritten (`history-rewrite-2026-12-18.md`). It stays where the documents of `main` say it is.

## What can be made again

| | Made by | Tidy |
|---|---|---|
| `NexusMobile/out/*.xcresult`, `shots-*`, `unrest-*`, `upgrade-*` | the test scripts | At once for result files; the rest when a milestone is pushed |
| `NexusMobile/DD`, `DD-device`, `NexusDesk/build` | builds | When space is needed; the next build takes some minutes longer |
| `Shared/.build` | `swift test` | Same |
| Xcode's `DerivedData/Nexus*` | Xcode | When the project it names is gone |

`make tidy` removes the first row, temporary folders of tests that no longer run, and the wallpaper pictures the shut-down simulator hoards. `scripts/storage.sh deep`
removes the builds as well. The rules are in [AGENTS.md](../AGENTS.md), "Disk space and simulators".

## Before anything is moved or removed

1. Is it used? `git worktree list`, a search of the scripts, running programs, Chrome's native-messaging entries.
2. Is it the only copy? A database, a sign-in, a signing file, a package or a picture somebody made is, until shown otherwise.
3. Only copy: move it, comparing checksums before and after. Reproducible: the Trash (`/usr/bin/trash`), not `rm`, unless a script of ours made it.
4. Not clear: leave it and ask.
5. Write down here what moved.

New work: experiments go to `~/NexusArchive/experiments/<date>-<name>` from the start; test profiles and logs to the system's temporary folder; a second worktree beside this one only for risky work, and removed after the merge.

## Moved on 2026-12-27

| Was | Now |
|---|---|
| `~/NexusDeskDevData` (a snapshot of Desk Dev's data of 17 December) | `~/NexusBackups/desk-dev-data-20261217`, same checksums |
| `~/NexusExperiments` | `~/NexusArchive/experiments`, same checksums; 1.1 GB of build output is in the Trash |
| `~/NexusPrototype` | `~/NexusArchive/prototype-1.4.3-20261219`, same checksums |
| Xcode's cache for the removed `Nexus-143` worktree | Trash |

## Looked through again on 2026-12-28

The four places hold: nothing new has grown beside them, and nothing was moved or deleted. One worktree beside `main`, one stash (`stash@{0}`, kept), no leftover branches.

| | Size | Suggestion |
|---|---|---|
| `NexusMobile/DD`, `NexusDesk/build`, `NexusDesk/.build`, `Shared/.build` | 2.4 GB | Free whenever space is short: all of it can be built again |
| `NexusMobile/out` | 0.9 GB before `make tidy` | `make tidy` after a milestone |
| Xcode's `Nexus-fdzb…` | 214 MB | Its working copy of this workspace. The eight others belonged to projects that are gone: in the Trash since the evening |
| `~/NexusLiveTest` | 223 MB | The Chrome profile may hold a sign-in. Once Desk 1.5.0 is out: the owner decides |
| `~/NexusBackups` | 227 MB | `after`, `before` and their files say neither what nor when. Rename after looking at them together with the owner |
| `~/Github/Nexus-history-backup-2026-12-18` | 12 MB | Belongs in `~/NexusArchive` once `main`'s documents are changed to say so |
| `~/nxnative` | 2.1 GB | Not Nexus, in spite of its name |

The worktree `~/Github/Nexus-Mobile` was removed on 2026-12-28 after its branch was merged. `NexusMobile/device.local` and `phone.local.yml` (signing, not in Git) are in the main folder now and are to be kept.
Work that must not reach the owner's daily extension half done gets a short-lived worktree beside this folder; it goes, with its branch, when merged.

Three files in `~/Downloads` are the owner's own (`nexus-backup-before.json`, `-after.json`, `nexus-desk-snapshot-2026-12-17.json`). The first two lie in `~/NexusBackups` as well, the third nowhere else: not to be deleted.

## Cleaned on 2026-12-28, when the disk was full

14.6 GB were free of 494. Removed: eleven of twelve simulators (invented data only, looked at first), 45 GB of wallpaper pictures inside the one that stays, 1,679
browser profiles and other leftovers of tests in the temporary folder, support files for an iOS the phone no longer runs (27.0.1), old builds and test
results. Backups, beta packages, the stash, signing and Desk Dev's data were not touched. The scripts now clean up after themselves.
