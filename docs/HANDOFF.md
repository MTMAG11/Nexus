# Handoff

The current state of the work, for whichever agent picks it up next. Read it (with [AGENTS.md](../AGENTS.md)) before changing
anything; **rewrite it before ending a session**. This file is current state, not history: history goes, append-only, in
[DEVELOPMENT_LOG.md](DEVELOPMENT_LOG.md). Keep it short. No credentials, tokens or private student data.

Last updated: 2026-12-28, night, with extension 1.4.16 and build 65, on `main`.

## Paused in the middle (2026-12-28, 23:12): the Mac's disk was full
Everything is committed; resume here, then rewrite this file.

- **Done this evening:** the phone holds one Nexus (Nexus One Dev, 0.8.8, build 66), every value compared before and after; two old apps removed. On the real iPhone seen: sign-in, reading, pages, Appearance (all four tabs, a theme's preview), Dynamic Island with a running timer, a reminder at the right minute. Wake-ups after the Schoology tab 165-185 → 0-16 a second.
- **Passed on this code:** extension suite, twelve real Chrome scripts, Shared 637, Desk 5, phone unit 62, Nexus One's 12 (one after a repair of the test), small phone 10, pairing 3; the core on GitHub's Linux 571 and built for Android.
- **To repeat or finish:** `CalendarTests/testATaskIsCarriedToAnotherDay` (failed once, at a load of 90) and `WorkTests/testSeveralAtOnceAndBack` (repaired, not run since); `SchoolTests` testClosingTheApp, testFindingASchool, testChoosingWhileStillSearching (never got to run properly); the iPad part; upgrades from the 32 packages (4 had passed); `audit.py`; three-devices; update check from build 65; Desk's Release build and `calendar-check.sh`; Nexus Mobile on GitHub (no Mac was free).
- **On the phone:** a task "Nexus check" is still to be deleted; `scripts/device.sh clean` removes the test runner; `scripts/device.sh home` (icon looks, widget, Siri) waits for the owner's passcode.
- **Then:** beta package 1.4.17, changelog line, development log, final report.

## State

- **`main` is the only branch**, and holds everything (owner, 2026-12-28). `feature/mobile-alpha` was merged and deleted, its worktree removed. Work that must not reach the owner's daily extension half done gets a short-lived worktree.
- **Nothing is published, tagged or distributed.** The first public release will be **Extension 1.5.0**, before Desk and Mobile and without waiting for them. The number is given when the owner says so, not before.
- **Versions in development:** extension 1.4.16 (manifest 1.9.23); Desk 1.5.0 and Mobile 0.8.7, one build counter (65). Before a build goes on a device: `scripts/version.py build "why"` (installing on the phone ends its sign-in; one touch on the Google account brings it back). `docs/versioning.md`.
- **Before the store:** `NexusExtension/store/release-checklist.md` says what is done and what only the owner can do. The store gives its own extension ID; Desk answers exact IDs only (`BridgeHost.callers`).
- **The owner's machines:** Chrome loads `NexusExtension/` of the main checkout every day: never ask to Remove it; Reload. The stable Desk is **1.4.3 (build 20)**; beside it Nexus Desk Dev with data of its own (`NexusDesk-Live`).
  On the phone: Nexus Dev, Enhanced Schoology (both in use, neither to be removed) and Nexus One Dev. Three is all a free Apple account allows. Nexus One holds everything the other two do (compared by value on 2026-12-28, `mobile-one-app.md`); removing them waits for the owner. Private copies in `~/NexusBackups`.
- **Stash:** `stash@{0}` (retired `feature/v1.4.2`) is not ours to drop. `beta-builds/` holds every package from 1.0.2.

## What is where

| | Where to read |
|---|---|
| **Nexus One**, the one iPhone app (owner, 2026-12-25): native screens and the redesigned Schoology together, one sign-in, one reader, one answer about grades. Replaces Nexus Mobile and Enhanced Schoology when the owner says so | `mobile-one-app.md` |
| How the phone app is made, run, installed | `mobile.md`; the extension on iPhone: `mobile-schoology.md` |
| Focus timer, widgets, Live Activities and Dynamic Island, Shortcuts, links, reminders with buttons; the timer, widgets, links and reminders on the Mac too | `outside-the-app.md` |
| How the galleries choose, play and load: one gallery in `views-library.js` for the panel, Themes, Artwork, the cover picker and the background; what is in sight plays (`watch`, `moving` in `views-cover.js`; `ArtSurface` in Shared) | `DESIGN.md`, `tests/e2e/gallery.py` |
| 48 moving artworks, 32 themes, My Library, in every product; 40 app icons for iPhone and the Mac's Dock | `appearance-library.md` |
| Breaks, short days, cancelled classes, school calendars | `calendar.md` |
| The school's time zone: one table for all products made by `scripts/gen-time-zones.py` (never edit its two outputs), searched by `ZoneBook` and `NexusZones` with the same answers (`Contracts/time-zone-vectors.json`); shared as `app:look` `zone` | `sync.md` |
| Sharing between a person's own devices through a folder; the extension on a phone through the App Group | `sync.md` |
| The course page (0.7.0): materials, grades, updates, members, the school's own sections; how its pages are read and kept | `schoology-coverage.md`, `DESIGN.md` |
| What a student needs of Schoology: native, inside Nexus, or not here | `schoology-coverage.md` |
| Which folders on this Mac are what, and what may be tidied | `workspace.md` |
| Windows and Android: what was tried, what it would take, in which order | `windows-and-android.md`, `experiments/portable-core` |
| Defects found and fixed | `audit-mobile-alpha.md` |
| How fast and how hungry each product is, and how to measure it again | `performance.md` |
| Agreement before anything is read; two copies in one Chrome; the store's ID | `NexusExtension/store/`, `src/core/util.js` (`agreed`, `TERMS`) |

## Seen on real devices, and not

- **Seen** (18 Pro Max, iOS 27.3, 2026-12-24 and 25, in the two older apps): sign-in, real work, courses, grades, school search, a real PDF, theme kept, a real reminder, Schoology's own header, Messages and Notifications; joining the Mac through iCloud Drive; a change on the phone reaching the Mac within a minute.
- **Nexus One, seen 2026-12-25 and 26, build 35:** App Group signed; sign-in in one touch, no password; every course and assignment, whole descriptions, a PDF; an assignment's page in the Schoology tab with the work first; a reading broken off goes on;
  the move from both older apps by their backups, compared by value, twice, nothing lost or doubled; the focus timer in the Dynamic Island and its end told to the second with the app closed; an app icon; little work for the processor (under 2 %) beside moving artwork.
  With the Mac, through iCloud Drive: joining by code, tasks added, ticked and deleted, themes, grades shared and withdrawn, each way; the Mac's changes reach a phone that lies open in about 15 seconds.
- **Nexus One, seen 2026-12-27 and 28, builds 45 to 47:** course pictures the same everywhere; marks from Nexus to Schoology's page and back; Safari on the real Schoology with several tabs, both ways; themes, also with a page left open; two Shortcuts.
- **Nexus One, seen 2026-12-28, builds 49 to 55** (touches through Device Hub, on the real school): sign-in in one touch; tasks added, filtered, deleted; the focus timer with the Dynamic Island, paused and stopped; a real reminder, "Mark done" with Undo and "In an hour" from its buttons;
  tasks and settings after restarts and reinstalling; nested folders, scores, a teacher's comment, what was handed in, attachments; grades by category; Inbox, Updates, classmates' comments, Groups, Resources; a file found by searching and opened; a task from the phone on the Mac in about 75 seconds and its tick written back; graded work no longer overdue on the Mac.
- **Nexus One, seen 2026-12-28, builds 58 to 62:** a discussion with posts; rubrics and the levels of one; the small widget; an invented class in the Dynamic Island; a reminder and both its buttons with the app not running; one task edited on phone and Mac at once.
- **Not seen:** a real school day's classes in the Dynamic Island (school is out), a medium widget and the Lock Screen ones, Siri by voice, a second real account, the camera, app icons on the Home Screen in Dark, Clear and Tinted (all 40 rendered with Apple's own tool, readable), offline on the phone (only in the simulator), background refresh, VoiceOver by ear, setting up from a Mac from nothing.
  **All of it is in one list: `phone-session.md`**, with what is done ticked.
- **Never tried, on purpose:** handing in work, posting.
- A Google school asks for one touch after the app was fully closed. Schoology's session is a cookie without a date; `WebStores` holds each account's store while the app runs. Never make a `WKWebsiteDataStore(forIdentifier:)` elsewhere: letting go of
  the last one signs the student out.
- Over Wi-Fi the phone answers for about a minute at a time, while unlocked. Longer work: a cable.

## Rules that are easy to break

- **An ordinary Schoology page does not hold the workspace** (1.4.16). Code in `src/page/` that uses a screen calls `load('screens')` or `load('report')` first; what every page needs lives in `kit.js`, `picture.js`, `settings.js`. The lists are the manifest's own `content_scripts`; `page.js` stays last. `tests/e2e/parts.py`.
- Waiting with a redraw (`NexusUtil.gather`) is never for a change of account: `accountMoved`.
- Desk hears of files through `FolderNews`; there is no timer to fall back on except the slow one in `beat()`.
- **The extension reads nothing before the student agreed** (`NexusUtil.agreed`): every new way of reading goes through `mayRead` in `background.js` or `may()` in `content.js`. If what is read or shared changes, raise `TERMS` and change `store/privacy-policy.md` in the same commit. A backup never carries the answer.
- Say where data goes exactly: "stays in this browser" is only true with "unless you connect Nexus Desk". Grade history goes with shared grades.
- `Course.schoologyIDs` is stored in the order of letters and is a key for pictures and sharing. What is **shown** (pages, grade) goes by `Course.sections`, newest first: a class goes on under a new number in the second semester.
- A course page is a copy (`Pages/`, outside backups). It is shown at once with its age, then asked for again. What a reader does not know it counts in `unread`; a screen that shows the page shows that count.
- Scores belong to the device that read them: one received from another is kept apart (`shared`), never exported or passed on, and goes when that device withdraws.
- Missing work stays visible until dealt with, in every product; old work of unknown state is not called missing.
- Overdue is `Assignment.isOverdue`; `WorkCounts` the one definition of the counts; `DueDate` of a deadline's day.
- `WKWebView.url` is already the next page's while the one before still stands. Never ask a page anything while `isLoading`.
- A reminder carries the account it is for (`Reminders.owner`); one of another account's does nothing. What tells or changes something of the student's asks for an unlocked phone (`authenticationPolicy`).
- Never claim something is gone from a page because it was not found there. At the owner's school an empty element of the same class stands before the one with the description, so the parser takes the first with **text**. When pages are read better, raise `READER` in `scanner.js`: everything is read once more.
- A score without a time is from an earlier version and the device's own, however equal it is to one that is shared. (For two days it was taken for the other device's, and withdrawing emptied it.)
- iOS brings another device's file promptly only to an app that watches the folder (`FolderWatch`, a file presenter, while the app is open). Looking at names and times is not enough: minutes went by.
- Desk names a scheme for every window, also when it follows the Mac (`MacLook`). SwiftUI does not let go of a forced one.
- A Desk row that has buttons of its own gives `rowAction` its name, or VoiceOver's press on "Complete" opens the editor.
- A developer's build writes `Library/Application Support/Nexus/page-shapes.txt` after a reading: how up to six pages without a found description are built, elements and lengths only, no text. `reminders-shown.txt` beside it: kinds and times of reminders.
- Answers to a notification finish on the main thread (`Reminders.swift`): the `async` forms ended the app when it had been closed.
- A value stamped 0 is a default, nobody's choice. What was chosen here before anything was connected has no stamp at all: `LookSync.keepChoices` writes it down before a default arrives. A new kind of look that has defaults must be named there.
- `nx:look` holds only sync stamps; the looks are in the backup. A restore does not push looks until they are changed (intended).
- History was rewritten once (messages only) on 2026-12-18: `history-rewrite-2026-12-18.md`. Never again without the owner.

- Device Hub: letters arrive one at a time as key presses, not as typed text; a switch wants a slow slide, a page a drag. Do not open Notification Center or the app switcher: they show other apps' private things.

## Checking

- Which suites, and how: `development.md` (Mac and extension), `mobile.md` (phone). Invented data everywhere; the invented school is `NexusMobile/lab`. Counts of past runs are in the development log.
- Before any version ships: every `tests/e2e/*.py` in real Chrome, `update.py` from every earlier package, Shared in four time zones, Desk's tests and a Release build, the phone suite, Nexus One's tests, three devices together, both upgrade checks (`NexusMobile/scripts/upgrade-check.sh`).
- GitHub's Mac needs seconds for each step of a web page. The tests wait longer there (`PATIENCE`), for the same things; a limit that ran out there says something about the machine first.
- GitHub has few Macs to give. A grey run there means none was free, not a failure; the Result job says which. Touch tests run on this Mac only.
- One simulator, the iPhone 18 Pro, one test after the other (AGENTS.md, "Disk space and simulators"). With three simulators, builds and Chrome at once this Mac reached a load of 230 and tests failed by time.
- Real-Chrome scripts side by side each need a port: `NEXUS_E2E_PORT`. A page read with `--dump-dom` draws no frames, so nothing about playing or loading while scrolling can be tested there.
- Touch tests sometimes wait a minute for nothing. That is XCTest missing the end of an animation, not the app (caught with a debugger); the run passes with a longer limit.
- Test data for Desk: `NEXUSDESK_DEMO=1`, `NEXUSDESK_HOME`, `NEXUSDESK_LOOK`, `NEXUSDESK_NOW`, pictures with `NEXUSDESK_SHOTS`. New Swift files there: `NexusDesk/scripts/add-source.py`.

## Known bugs and limitations

- History chart text is small at narrow widths (the SVG scales down); the "Point to or focus a reading" line is a readout placeholder.

- What-if: one course's calculated grade differs from the grade Schoology records; this was never reproduced here, and the
  cause needs that account's own report (`docs/audit-1.4.2.3.md`). The panel no longer explains calculation differences on screen (the owner did not want estimate
  captions), so `NexusWhatIf.diagnose` exists but is not shown; the panel's "Calculated" line appears only when it differs.
- What-if: assignments with no maximum in Schoology (ungraded work) still show a small "Out of" field, because a score cannot be
  calculated without one. Rows inside a collapsed category are hidden by Schoology, so they cannot be edited until opened.
  Edits made in a course the owner then collapses stay (and count toward "Reset all") but leave the panel until it is reopened.
  Schoology's own leftover marks (a "–", a file icon) sit beneath some score boxes and are not ours.
- The What-if layout depends on Schoology's markup; its container ids could not be checked against the live site except by the
  owner. The layout verifies itself at run time (`data-nx-wi-layout`) and pins the panel to the window if it is not beside the
  report.
- Native card drag-and-drop cannot be driven by synthetic input in headless Chrome; covered by drop tests only.
- Builds are ad-hoc signed (no hardened runtime or notarization); Web Store copy would need its own ID taught to the app
  (`docs/audit-1.4.1.md`, `NexusExtension/store/release-checklist.md`). `SWIFT_VERSION = 5.0`; Desk's large SwiftUI files
  and `AppModel` are unsplit.
- Real Chrome plus a real Schoology account can only be exercised by the owner.
- iPhone: a note edited on two devices while apart keeps the later text only. Sharing goes through a folder; iCloud's own database is not built (it needs a paid Apple membership).
- In released builds only, fixed on the branch: Desk's Settings > General > "Text beside the icon" freezes Desk. Leave it at none until a Desk with the fix is installed.
- iPhone icons cost about 2 MB each whatever is drawn (Apple stores flattened copies beside the layers): 40 make the app some 90 MB larger. The Mac shows a chosen icon only while Desk is open.
- A free Apple account's signature lasts seven days: what was installed on 2026-12-25 stops opening on 2027-01-01 until it is installed again. The data stays.
- The phone accepts three apps of such an account, so there is no room for a test runner; touches go through iPhone Mirroring or the owner.
- Switching accounts drops what was snoozed in the first; its planned reminders come back with it.
- An open browser tab is not reused; the extension drops themes beyond 60 and takes moving pictures up to 2 MB (its storage is 10 MB); a deadline saved before 1.4.3.1 as local midnight is read on the Mac's zone.

## Waiting for the owner

- **The phone:** "The next session" at the end of `phone-session.md`, about 45 minutes, best before 2027-01-01 when the older two apps stop opening. No app is removed before the owner says so there.
- **Before any store:** two theme names, the name "Nexus", Schoology's terms and a licence for the repository (`licensing.md`); a support address, a statement on age and schools, a place for `Website/` (built, never deployed; `Website/build.py --release` refuses while something is missing).
- Chrome Web Store: `NexusExtension/store/release-checklist.md`. App Store: a paid membership and what reviewers are shown (`app-review.md`).
- Tab-key navigation in Desk with System Settings > Keyboard > Keyboard navigation on.
- What-if: whether changed courses stay listed when collapsed, and whether the hover-revealed "Skip" box stays.
- What comes after: `roadmap.md`.
