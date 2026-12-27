# Handoff

The current state of the work, for whichever agent picks it up next. Read it (with [AGENTS.md](../AGENTS.md)) before changing
anything; **rewrite it before ending a session**. This file is current state, not history: history goes, append-only, in
[DEVELOPMENT_LOG.md](DEVELOPMENT_LOG.md). Keep it short. No credentials, tokens or private student data.

Last updated: 2026-12-28, after 0.7.6 (what the long session on the real phone showed), on `feature/mobile-alpha`.

## State

- **Released to `main`:** 1.4.4 (extension manifest 1.9.10, Desk build 22, sync protocol 3, Desk database version 7). Local beta only (`beta-builds/Nexus-Extension-1.4.4-beta.zip`); nothing tagged, published or distributed.
- **On `feature/mobile-alpha`** (worktree `~/Github/Nexus-Mobile`, holding all of `main`): everything since. **No merge or release without the owner.** Target: native 1.5.0, not to be hurried.
- **Versions in development:** Mobile 0.7.6 and Desk, both heading for 1.5.0 with one build counter (47, on the phone since 2026-12-28; installing ends its sign-in, one touch on the Google account brings it back); the extension 1.4.11 (manifest 1.9.16) on its own track. Not releases. Before a build goes on a device: `scripts/version.py build "why"`. `docs/versioning.md`.
- **The owner's machines:** Chrome loads `NexusExtension/` of the main checkout every day: never ask to Remove it; Reload. The stable Desk is **1.4.3 (build 20)**; beside it Nexus Desk Dev with data of its own (`NexusDesk-Live`).
  On the phone: Nexus Dev, Enhanced Schoology (both in use, neither to be removed) and Nexus One Dev. Three is all a free Apple account allows. Private copies in `~/NexusBackups`.
- **Stash:** `stash@{0}` (retired `feature/v1.4.2`) is not ours to drop. `beta-builds/` holds every package from 1.0.2.

## What the branch holds

| | Where to read |
|---|---|
| **Nexus One**, the one iPhone app (owner, 2026-12-25): native screens and the redesigned Schoology together, one sign-in, one reader, one answer about grades. Replaces Nexus Mobile and Enhanced Schoology when the owner says so | `mobile-one-app.md` |
| How the phone app is made, run, installed | `mobile.md`; the extension on iPhone: `mobile-schoology.md` |
| Focus timer, widgets, Live Activities and Dynamic Island, Shortcuts, links, reminders with buttons; the timer, widgets, links and reminders on the Mac too | `outside-the-app.md` |
| 48 moving artworks, 32 themes, My Library, in every product; 40 app icons for iPhone and the Mac's Dock | `appearance-library.md` |
| Breaks, short days, cancelled classes, school calendars | `calendar.md` |
| The school's time zone: one table for all products made by `scripts/gen-time-zones.py` (never edit its two outputs), searched by `ZoneBook` and `NexusZones` with the same answers (`Contracts/time-zone-vectors.json`); shared as `app:look` `zone` | `sync.md` |
| Sharing between a person's own devices through a folder; the extension on a phone through the App Group | `sync.md` |
| The course page (0.7.0): materials, grades, updates, members, the school's own sections; how its pages are read and kept | `schoology-coverage.md`, `DESIGN.md` |
| What a student needs of Schoology: native, inside Nexus, or not here | `schoology-coverage.md` |
| Which folders on this Mac are what, and what may be tidied | `workspace.md` |
| Defects found and fixed | `audit-mobile-alpha.md` |

## Seen on real devices, and not

- **Seen** (18 Pro Max, iOS 27.3, 2026-12-24 and 25, in the two older apps): sign-in, real work, courses, grades, school search, a real PDF, theme kept, a real reminder, Schoology's own header, Messages and Notifications; joining the Mac through iCloud Drive; a change on the phone reaching the Mac within a minute.
- **Nexus One, seen 2026-12-25 and 26, build 35:** App Group signed; sign-in in one touch, no password; every course and assignment, whole descriptions, a PDF; an assignment's page in the Schoology tab with the work first; a reading broken off goes on;
  the move from both older apps by their backups, compared by value, twice, nothing lost or doubled; the focus timer in the Dynamic Island and its end told to the second with the app closed; an app icon; little work for the processor (under 2 %) beside moving artwork.
  With the Mac, through iCloud Drive: joining by code, tasks added, ticked and deleted, themes, grades shared and withdrawn, each way; the Mac's changes reach a phone that lies open in about 15 seconds.
- **Nexus One, seen 2026-12-27 and 28, builds 45 to 47:** course pictures the same everywhere; marks from Nexus to Schoology's page and back; Safari on the real Schoology with several tabs, both ways; themes, also with a page left open; two Shortcuts.
- **Not seen, and needs the owner's hand:** a discussion, widgets, Siri, snoozing or answering a reminder, a second real account, the camera, icons in Dark, Clear and Tinted and after a restart, offline, background refresh, VoiceOver by ear;
  Desk's widgets in the widget gallery. **All of it is in one list: `phone-session.md`**, with what is done ticked.
- **Never tried, on purpose:** handing in work, posting.
- A Google school asks for one touch after the app was fully closed. Schoology's session is a cookie without a date; `WebStores` holds each account's store while the app runs. Never make a `WKWebsiteDataStore(forIdentifier:)` elsewhere: letting go of
  the last one signs the student out.
- Over Wi-Fi the phone answers for about a minute at a time, while unlocked. Longer work: a cable.

## Rules that are easy to break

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
- `nx:look` holds only sync stamps; the looks are in the backup. A restore does not push looks until they are changed (intended).
- History was rewritten once (messages only) on 2026-12-18: `history-rewrite-2026-12-18.md`. Never again without the owner.

## Checking

- Which suites, and how: `development.md` (Mac and extension), `mobile.md` (phone). Invented data everywhere; the invented school is `NexusMobile/lab`. Counts of past runs are in the development log.
- Before any version ships: every `tests/e2e/*.py` in real Chrome, `update.py` from every earlier package, Shared in four time zones, Desk's tests and a Release build, the phone suite, Nexus One's tests, three devices together, both upgrade checks.
- GitHub's Mac needs seconds for each step of a web page. The tests wait longer there (`PATIENCE`), for the same things; a limit that ran out there says something about the machine first.
- GitHub has few Macs to give. A grey run there means none was free, not a failure; the Result job says which. Touch tests run on this Mac only.
- Not more than two simulators beside each other, and Chrome alone: with three, builds and Chrome at once this Mac reached a load of 230 and tests failed by time.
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

- `phone-session.md`, about an hour. Then: Nexus One instead of the two apps, or not yet.
- Merging the branch and releasing 1.5.0.
- Tab-key navigation in Desk with System Settings > Keyboard > Keyboard navigation on.
- What-if: whether changed courses stay listed when collapsed, and whether the hover-revealed "Skip" box stays.
- What comes after: `roadmap.md`.
