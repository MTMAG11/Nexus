# Where things live, and what may be tidied

Set up on 2026-12-27, after eight folders had grown beside each other. The rule: **four places, each with one purpose.** Nothing for Nexus is started in a new folder in the home directory.

| Place | Holds | May it be deleted? |
|---|---|---|
| `~/Github/Nexus` | The repository, branch `main`. The owner's Chrome loads `NexusExtension/` from here every day. `beta-builds/` holds every package ever made (not in Git) | **Never.** Only `NexusDesk/build` can be made again |
| `~/Github/Nexus-Mobile` | The worktree of `feature/mobile-alpha`. Goes when that branch is merged (`git worktree remove`) | Not while the branch is open. `device.local` and `phone.local.yml` (signing, not in Git) are to be kept |
| `~/NexusBackups` | Private copies of the owner's data, each in a folder named after what and when. Never committed, uploaded or printed | **Never without the owner**, not even old ones |
| `~/NexusArchive` | What is finished but not reproducible: prototypes, experiments without their build output | With the owner's yes |

Two more, with a reason of their own:

- `~/NexusLiveTest`: Desk Dev's data and a separate Chrome profile for `NexusDesk/scripts/live-test.sh`. The profile may hold a sign-in, so it is neither copied nor cleaned by a script. Its `bridge.sh` still names a worktree that is gone; the script writes a new one on its next run.
- `~/Github/Nexus-history-backup-2026-12-18`: the repository before its messages were rewritten (`history-rewrite-2026-12-18.md`). It stays where the documents of `main` say it is.

## What can be made again

| | Made by | Tidy |
|---|---|---|
| `NexusMobile/out/*.xcresult`, `shots-*`, `unrest-*`, `upgrade-*` | the test scripts | When a milestone is pushed |
| `NexusMobile/DD`, `DD-device`, `NexusDesk/build` | builds | When space is needed; the next build takes some minutes longer |
| `Shared/.build` | `swift test` | Same |
| Xcode's `DerivedData/Nexus*` | Xcode | When the project it names is gone |

`make tidy` removes the first row and nothing else.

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
| `NexusMobile/DD`, `DD-device`, `NexusDesk/build`, `Shared/.build` | 4.7 GB | Free whenever space is short: all of it can be built again |
| `NexusMobile/out` | 0.9 GB before `make tidy` | `make tidy` after a milestone |
| Xcode's `Nexus-fdzb…`, `NexusPhone-…` | 370 MB | Xcode's own working copies, made again when it opens the projects |
| Xcode's `Nexus-fsao…`, `NexusDesk-…`, `NexusMobile-…`, `NexusSafariProbe-…` | under 1 MB | Empty shells: may go to the Trash |
| `~/NexusLiveTest` | 223 MB | The Chrome profile may hold a sign-in. Once Desk 1.5.0 is out: the owner decides |
| `~/NexusBackups` | 69 MB | `after`, `before` and their files say neither what nor when. Rename after looking at them together with the owner |
| `~/Github/Nexus-history-backup-2026-12-18` | 12 MB | Belongs in `~/NexusArchive` once `main`'s documents are changed to say so |
| `~/nxnative` | 2.1 GB | Not Nexus, in spite of its name |

After the merge of `feature/mobile-alpha`: `device.local` and `phone.local.yml` move to `main`'s folder first, then `git worktree remove`.
