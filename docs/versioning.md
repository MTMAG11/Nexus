# Versioning

**Windows and Android count for themselves** until they are released beside the others: `NexusWindows/version.props` and `NexusAndroid/version.properties`, one number for both, each with a build number that only rises. The numbers are at the end of this page.

Two tracks since 1.4.4 (owner, 2026-12-24). Everything is kept in [`version.json`](../version.json) and nowhere else; `scripts/version.py show` prints it.

| Track | Products | Now | Next release |
|---|---|---|---|
| **Extension** | Nexus Extension for Chrome, and its Safari build | 1.5.1, in development; 1.5.0 is in the store's review | its first public release, when the owner says so. It does not wait for the native track |
| **Native** | Nexus Desk (Mac), Nexus Mobile (iPhone, iPad) | Desk 1.5.0 and Mobile 0.8.4, in development, one build counter | **1.5.0**, one number for both |

**A development version is not a release.** `stage` says which it is, `milestones` and `builds` list what was made on the way, and `history` only what was completed under a release number. The last of those is 1.4.4.
Nothing has ever been published in a store.

## The extension: one number until it is published

**Standing instruction from the owner, 2027-01-01.** Everything new goes into the version after the last published one (1.5.1 since 2027-01-01) and stays under that number until the owner publishes it. Then the next begins: 1.5.1.1 for small fixes, 1.5.2 for more (owner, 2027-01-01). Nobody raises the number for a session, a fix or a beta in between. `version.json` holds it (`extension.hold`) and `scripts/version.py check` refuses any other. Published means: in the Chrome Web Store. It replaces the instruction of 2026-12-30 that kept every build at 1.5.0; **1.5.0 itself (`5d77976`) is in the store's review and is not changed any more.** Should the store ask for a correction, ask the owner which number it gets.

To begin the next: `public` and `hold`, a new entry at the end of `milestones.extension`, `scripts/version.py sync`, the first lines of `NexusExtension/docs/beta-install.txt`.

What tells builds apart:

- **The Git commit.** `package.sh` stamps date and commit into the package; Settings, About and the diagnostic information show them. Run from source, they say "from source".
- **The dated folder.** `NexusExtension/scripts/archive.sh` puts a finished package into `beta-builds/<date>-<commit>/Nexus-Extension-<version>-beta.zip`. It refuses an uncommitted tree and never replaces a package.
- **What's new** is remembered by number and by the date of its top entry, so a tester sees the note of a new build although the number is the same. A build with something to tell gets an entry with its date at the top of `CHANGES` in `views-settings.js`.

How it came about: on 2026-12-30 the extension went back from 1.7.0 (manifest 1.12.0) to 1.5.0 with **one number** for people and Chrome. Chrome refuses a lower number only in the store, where nothing of ours has ever been; `version.py` allows this one restart and no second.
Nothing stored, no sync message and no other program looks at the number. `tests/e2e/restart.py` updates a real Chrome from 1.6.0, 1.6.1 and 1.7.0 and compares every stored byte.

**`beta-builds/Nexus-Extension-1.5.0-beta.zip` is another, older package** (manifest 1.10.0, commit `aeba5d8`, SHA-256 in the changelog). It stays where it is. Packages with a number of their own, up to 1.7.0, lie beside it.

## The numbers

| Public | Meaning | Example |
|---|---|---|
| `x.x` | major development milestone | 1.5 |
| `x.x.x` | significant feature, architectural change or improvement | 1.5.0 |
| `x.x.x.x` | small public update: a fix or refinement to the release before it | 1.5.0.1 |

Platforms do not all accept four parts, so each has its own number; `scripts/version.py` derives or checks them.

| Where | Value | Rule |
|---|---|---|
| Extension `version` and `version_name`, About page, backups | `extension.public` | 1 to 4 integers up to 65535, for people and for Chrome alike; held at the one in progress. 1.5.0 is also the number of the first public version (owner, 2026-12-31). Shown as "Nexus for School", betas as "Nexus for School (beta)" |
| `CFBundleShortVersionString` | the first three parts of `native.target` (Desk) or `native.mobile` | Apple allows three. 1.5.0.1 is given as 1.5.0 with a higher build |
| `CFBundleVersion` | `native.build` | **one counter for Desk and Mobile**, only ever rises, never reset. Continues Desk's 22 |
| Sync protocol, database schema, import and backup format | numbers of their own in code | sync.md, import-format.md |

**Compatibility never depends on public versions.** An extension and an app of any two versions work together while they share a protocol. No code compares public versions across products.

## While developing

- **A build that goes on a device or is handed to somebody** gets the next number first: `scripts/version.py build "what it is for"`, then commit. So a build number names one commit in either app. A build that only runs in a simulator needs none.
- **A milestone** (a new `0.x.0` for Mobile, not for the extension, see above) is named when a piece of work is complete: raise the number, add it to `milestones`, `scripts/version.py sync`.

## Releasing, only when the owner says so

1. Set `stage` to `release`; for the native track also `mobile` to the target. Raise `extension.public` or the build. `scripts/version.py sync`, `make check`.
2. The upgrade tests from the earlier packages, and the rest of `HANDOFF.md`, "Checking".
3. Move the release into `history`, record the package in the changelog, tag with the track's name (`extension-v1.4.6`, `native-v1.5.0`).

Desk was once called 1.5.0 before the numbers were unified (build 12, 2026-12-17). Say "1.5.0 (build N)" where the two could be confused.

## Milestones, reconstructed on 2026-12-25

From 23 to 25 December the apps went on calling themselves 0.1.0 (build 1), Desk 1.4.4 (22) and the extension 1.4.4 (1.9.10), whatever was in them. The numbers below were given afterwards, from the commits, to name what each stretch
of work held. **No package, tag or release of these existed**, and no commit was changed.

| Mobile | Last commit | Date | Held |
|---|---|---|---|
| 0.1.0 | `c7d737a` | 23 Dec | The first native app: Today, Tasks, Calendar, Courses, sign-in, exchange between devices |
| 0.2.0 | `886dbca` | 24 Dec | Reminders, class times, GPA, backups; the redesigned Schoology in Safari and in an app of its own |
| 0.3.0 | `4e17b8a` | 25 Dec | First real iPhone and real school; several accounts, school search, setup from the Mac |
| 0.4.0 | `ce47d7b` | 25 Dec | One student on three devices: joining, projects and notes, the school's time everywhere |
| 0.5.0 | `dacf090` | 25 Dec | Breaks, appearance library, focus timer, widgets, Live Activities, Shortcuts, iPad |
| 0.6.0 | `938b9af` | 26 Dec | One app instead of two; the real-device session; app icons |
| 0.6.1 | `11119de` | 26 Dec | A quiet focus timer away from Today, a searchable school time zone, visual polish |
| 0.6.2 | `59c9d76` | 27 Dec | Reliability: findings of the real phone, rows that answer anywhere, Schoology's header out of the way |
| 0.7.0 | `34c3b92` | 27 Dec | The course as a workspace, and an audit of what a student needs of Schoology (`schoology-coverage.md`) |
| 0.7.1 | `bec8d37` | 27 Dec | What the course page showed on a real school: past work, one course over another, what-if |
| 0.7.2 | `618e8d9` | 27 Dec | Whose page it is and whether grades may be kept is asked at the moment of keeping |
| 0.7.3 | `6fd2035` | 27 Dec | Schoology's course pages fit a phone; links and pictures inside posts are no longer lost |
| 0.7.4 | `6bd036a` | 27 Dec | Schoology's notifications are sentences on a phone; a course's notification settings can be seen; writing tools readable on dark |
| 0.7.5 | `b475b25` | 27 Dec | A course nobody chose a picture for has the same one in Nexus, in the Schoology tab and in the browser |
| 0.7.6 | `983e573` | 27 Dec | Past work nobody knows the state of is no longer called late; a Schoology page left open follows a change of look; Automatic reaches Schoology |
| 0.8.0 | `22486cc` | 28 Dec | What people wrote: inbox with notifications, messages and updates; discussions; feedback, rubrics and comments with the work |
| 0.8.1 | `ff221d2` | 28 Dec | Files, links and folders of every course are found by searching; each class says what is due for it; graded work is not late |
| 0.8.2 | `110e2f4` | 28 Dec | Teachers' feedback follows the permission for grades; choosing the usual picture is a choice; sessions reopened during cleanup stay; build 57's crash at launch is gone |
| **0.8.3** | now | | An open editor no longer undoes what arrives from the other device; a to-do's block of time and assignment are saved on the Mac; the icon can become a widget of three sizes |

| Extension | Last commit | Held |
|---|---|---|
| 1.4.5 | `0f7a730` | Breaks and school calendars, the appearance library, sharing with the apps on an iPhone |
| 1.4.6 | `938b9af` | Fields that can be read in every theme, bookmark the page one is on, search ready to type in. The first with a manifest number of its own (1.9.11) |
| 1.4.7 | `11119de` | A searchable school time zone that is shared; pictures that move when pointed at (1.9.12) |
| 1.4.8 | `bec8d37` | Dark themes reach group posts, messages and the bands above lists (1.9.13) |
| 1.4.9 | `6bd036a` | A finger on a picture no longer starts it, which could swallow the press (1.9.14) |
| 1.4.10 | `b475b25` | Default pictures, colours and time zone reach the app from Schoology's page too; reading begins at once after signing in (1.9.15) |
| 1.4.11 | `983e573` | Small dark icons, such as the envelope and the bell in Schoology's header, are readable in dark themes; Automatic chosen in Nexus takes the old theme off (1.9.16) |
| 1.4.12 | `2071879` | Every reading knows its own name; a backup never answers whether grades may leave (1.9.17) |
| **1.4.12.1** | now | Work the grade report has settled is not overdue in Nexus and Desk (1.9.18) |

Desk had no milestones of its own: its work since 1.4.4 (exchange with a phone, the library, breaks, timer, widgets) is 1.5.0 in development, counted by builds from 23 on.

Releases up to 1.4.4 were one number for everything; they are in `history` and in `NexusExtension/CHANGELOG.md`, as they were.

## Windows and Android

| Version | Held |
|---|---|
| 0.1.0 (1) | 2026-12-29. The first alphas: Today, tasks, calendar, courses, appearance, backup, sharing. Packages `Nexus-Windows-0.1.0-alpha*`, `Nexus-Android-0.1.0-alpha.apk` |
| 0.2.0 (2) | Android reads Schoology itself, with course pages, grades and messages. Both: grade history, GPA and what-if, focus timer, projects and notes, class times, days off, quiet hours, later from a reminder. Windows: the extension comes with the program and is tested in the real Chrome and Edge. No package |
| 0.3.0 (3) | A Windows computer keeps the shared folder for a phone at home; codes to scan; a report of a problem without private data; betas with one key. No package |
| 0.5.0 (4) | The private beta: what a sheet could not save stays in it; very large text; the test in the real browsers complete. Package `Nexus-Beta-0.5.0` |
| 0.6.0 (5) | Worlds: their pictures, typefaces and course covers; themes shown by their picture; the new mark. Not packaged for testers yet |
| 0.7.0 (6) | Progress rings; eight moving woodblock prints, the six living themes and two new ones; an unknown theme falls back quietly. The optional service (account, feedback, community, updates) is inside and shown nowhere. Package `Nexus-Beta-0.7.0` |
| 0.7.1 (7) | The extension inside plays painted covers for a third of the processor time with seven courses or more; no empty box under finished work on Android. Package `Nexus-Beta-0.7.1`: **this one is to hand out**, 0.7.0 went to nobody |

0.9.0 is for the version that somebody has used on a physical Windows computer and an Android phone for a school week without losing or misreading anything.
