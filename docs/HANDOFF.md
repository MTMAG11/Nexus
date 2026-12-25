# Handoff

The current state of the work, for whichever agent picks it up next. Read it (with [AGENTS.md](../AGENTS.md)) before changing
anything; **rewrite it before ending a session**. This file is current state, not history: history goes, append-only, in
[DEVELOPMENT_LOG.md](DEVELOPMENT_LOG.md). Keep it short. No credentials, tokens or private student data.

Last updated: 2026-12-25, night, on `feature/mobile-alpha`: the two iPhone apps joined into one (`NexusOne`, `docs/mobile-one-app.md`), one reader and one answer about grades, moving over tested, iOS 18.4 for everything, a check on GitHub for Mobile. Mobile is not merged.

## State

- **Released to `main`:** 1.4.4 (extension manifest 1.9.10, Desk build 22, sync protocol 3, Desk database version 7). Local beta only
  (`beta-builds/Nexus-Extension-1.4.4-beta.zip`); nothing tagged, published or distributed.
- **Versions from here (owner, 2026-12-24):** Desk and Mobile share a native track starting at 1.5.0; the Chrome and Safari extensions keep one of their own;
  Mobile stays `0.x` until finished. `docs/versioning.md`, "Two tracks", says what to change with the next release.
- **Outstanding:** the owner's keyboard check: Tab-key navigation in Desk with System Settings > Keyboard > Keyboard navigation on.
- **Beta archive:** `beta-builds/` holds every package from 1.0.2 to 1.4.4 (ignored by Git; details in `NexusExtension/CHANGELOG.md`).
- **Known limits on `main`:** an open browser tab is not reused; the extension drops themes beyond 60; Desk cannot choose a background picture itself; a deadline saved
  before 1.4.3.1 as local midnight is read on the Mac's zone.
- **Stash:** `stash@{0}` (retired `feature/v1.4.2`) is not ours to drop.
- **A bug in every Desk so far, fixed on this branch only:** Settings > General > "Text beside the icon" freezes Desk at full load. Leave it at none until a Desk with the fix is installed.
- **Desk's widgets** have been seen by macOS (registered, started) and their permissions tried; nobody has looked at them in the widget gallery yet.
- **The owner's Chrome** loads `NexusExtension/` from the main checkout as the daily extension. Never ask them to Remove it; Reload.

## Active work

**V1.4.4, calendar: done and merged.** What changed and why: `docs/calendar.md` (what time an event has; drags), the development log and the changelog.
- Desk's database becomes version 7 when this build first opens it; a copy is kept beside it (`nexus.pre-migration-v6.sqlite`). An older build cannot open
  version 7.
- `NexusDesk/scripts/calendar-check.sh` works the calendar in Desk's own window with invented data (drags across days, length, Escape, repeats, over midnight, month and
  strip drops, a trackpad swipe, keys, right-click menus; `ZONE=` for a school elsewhere). 26 checks pass here and for Los Angeles; 25 for Auckland, where one does not apply.
- `NexusDesk/scripts/apple-calendar-check.sh` saves, moves, repeats and deletes in Apple Calendar for real, in a calendar of its own that it removes (13 checks). On a Mac
  with no "On My Mac" calendars it needs `ICLOUD=1` and the person's yes. A store just opened does not know a brand new iCloud calendar for a moment; the app's own does.
- Not checked: VoiceOver by ear, frame rate.
- Decisions taken, open to the owner: work due at a time is both listed above the hours and marked at its minute (23:59 only above); Desk's week
  starts as macOS says, the extension keeps its own setting; a single click on empty time adds an event; in the week, three or more things due at the
  same minute share one mark.
- Look at the calendar without touching the screen: `NEXUSDESK_SHOTS=<folder> NEXUSDESK_SIZES=940x620,1680x1000` (Debug, test data).

**Nexus Mobile, alpha 0.1.0, and Enhanced Schoology, a prototype:** branch `feature/mobile-alpha`, worktree `~/Github/Nexus-Mobile`, holding all of `main`. **No merge or release without the owner.** Target: V1.5.0, not to be hurried.
How Mobile is made, run and installed: `docs/mobile.md`. The extension on iPhone: `docs/mobile-schoology.md`. `make mobile-try` opens both on invented data.
- **Seen on the owner's iPhone, 2026-12-24, with the alpha at `02cac20`** (18 Pro Max, iOS 27.3, free Apple Account): both apps install and open; the owner signed in to the real school in both and in
  Safari; real work, courses and grades appear (a quick look, not a comparison line by line); 19 of 21 touch tests; a theme kept; a real reminder on time.
- **Second session on the phone, 2026-12-25** (`scripts/device.sh own <test>`, the owner's real account, looked at only): both apps updated and kept their data; three readings in a row saved and signed
  in after one touch; the real school search answers; a real PDF opens after one touch; theme kept; a real reminder on time; in Enhanced Schoology the real header, Courses and Groups menus, Messages and
  Notifications fit and their addresses are right. The previous version had saved nothing after signing in: see "Signing in" in `docs/audit-mobile-alpha.md`.
- **New since:** school search, several accounts and one school picker for both apps; one web store per account, so a sign-in lasts as long as the school lets it; Desk's "Set Up an iPhone…" with a
  code to scan; restores that happen wholly or not at all; a separate app "Nexus Test" for tests on a phone; Enhanced Schoology with a header and menus that fit, accounts, and honest
  states without a connection. Defects found and fixed: `docs/audit-mobile-alpha.md`.
- **A Google school asks for one touch after the app was fully closed** (confirmed). Schoology's session is a cookie without a date; `WebStores` holds each account's store while the app runs, so it lasts
  until then. Never make a `WKWebsiteDataStore(forIdentifier:)` elsewhere: letting go of the last one signs the student out.
- **Scores belong to the device that read them:** one received from another device is kept apart (`shared`), never exported or passed on as one's own, and goes when that device withdraws. Alpha
  files that did not say so are settled once, on opening (`DeviceExchange.settle`).
- **Joined for real, 2026-12-25:** Nexus Dev on the phone and Nexus Desk Dev on this Mac share through iCloud Drive (folder "Nexus Dev"), joined by a code from the phone (`scripts/join-mac.sh`). `NexusDesk/scripts/install-dev.sh`
  installs that Desk beside the released one with data of its own (`NexusDesk-Live`, copied once from the real data). Same 241 deadlines on both Desks; 237 of 238 on the phone, the last has its time only in the calendar feed.
  The stable Desk installed on this Mac is **1.4.3 (build 20)**, not 1.4.4; untouched. Copies: `~/NexusBackups/desk-before-dev-20261225`, `phone-before-joining-20261225`.
- **One app, decided by the owner on 2026-12-25:** `NexusOne` replaces Nexus Mobile and Enhanced Schoology; the Safari extension stays on its own. `docs/mobile-one-app.md` says how it is joined and how data moves over. Until the owner
  says so it has an identity of its own ("Nexus One Dev") and **neither of the two installed apps nor their data is removed**. Private copies of both: `~/NexusBackups/phone-before-one-app-20261225-1636`.
  Moving over was checked in simulators with invented data, and with the copy of the owner's Nexus Mobile data opened by the combined app: 418 records and 12 grade readings, no value changed. On the phone it is installed and was started once;
  **nothing in it has been tried there**: sign-in, widgets, Live Activities, Shortcuts, offline, sharing with the Mac.
- **The phone answers for about a minute at a time over Wi-Fi**, while it is unlocked. Installing takes half of that. For longer work: a cable, or the owner beside it. A free account holds three apps, so touch tests of the combined app need one place freed.
- **The extension on a phone shares with Nexus Mobile** (`docs/sync.md`, "The extension on a phone"). Simulators only: on the real phone it needs the App Group registered once in Xcode (Signing & Capabilities) by the owner,
  then `GROUPS_ON=1 scripts/device.sh`. Without it the apps are built without that entitlement and everything else works.
- **Missing work** (owner, 2026-12-25): stays visible until dealt with, in every product; old work of unknown state is not called missing.
- **Only half shown on real devices:** a change on the phone reached Desk Dev within about a minute, twice. The other direction, with the phone open the whole time, was fixed after the first try and then cut short by a loose cable:
  `TEST_RUNNER_OWN_THEME=<theme> scripts/device.sh own testLookTravels`, and choose that theme in Nexus Desk Dev while it waits.
- **Not tried on a real phone:** scanning the code with the camera, grade sharing with the Mac, offline (by hand only), background refresh, VoiceOver by ear, handing in and discussions, a second real account.
- **Known limits:** a note edited on two devices while apart keeps the later text only. Desk's own setup of an iPhone needs the development Desk or the next release.
- **Not built:** iCloud's own database, widgets (deferred by the owner).
- Core changes Desk also gets from this branch: `FullRestore` and account checks in backups, `School`, `SetupCode`, `DeviceExchange` and the Other Devices settings, shared task values (`tk:`, never sent to the extension), an optional
  `beside` part in backups, an optional `gpa` in preferences. Older builds pass over both.
- The Xcode project and the Safari build are generated and not committed. GitHub builds the three apps and runs the phone's unit tests (`.github/workflows/nexus-mobile.yml`); touch tests run on this Mac only.
- GitHub's Desk and Extension checks pass on this branch (2026-12-24). Mac machines there are scarce: a cancelled run with no steps means none was free, not a failure.

Notes that still matter from 1.4.3 (details in the development log and `docs/audit-1.4.3.md`):
- `nx:look` holds only sync stamps; the looks themselves are in the backup. A restore does not push looks to Desk until they are changed (intended).
- Overdue is `Assignment.isOverdue`; `WorkCounts` is the one definition of the counts; `DueDate` the one definition of a deadline's day.
- Dev tooling: DEBUG-only `DemoData` (`NEXUSDESK_DEMO=1`, `NEXUSDESK_HOME`, `NEXUSDESK_LOOK`, `NEXUSDESK_NOW`) seeds made-up data; new Swift files
  are added with `NexusDesk/scripts/add-source.py`. Live two-way test on isolated data: `NexusDesk/scripts/live-test.sh`.
- History was rewritten once (messages only) on 2026-12-18: `docs/history-rewrite-2026-12-18.md`.

## Roadmap and pending features

Not decided by the owner yet except where marked.

- **V1.4.3 (scope and design direction to be set by the owner; Desk and cross-platform integration):** per `docs/audit-1.4.2.md`: historical grade reconstruction,
  letter-grade insights and multi-year GPA. Foundation: `NexusReport.rowsOf` and the kept earlier-record sets; every row is
  marked recorded and no number is calculated.
- **Appearance library (later release, owner 2026-12-18):** curated collections (Cyberpunk, Pixel Worlds, Botanical, Retro Computing, Cosmic, Studio) as complete experiences (artwork, type, surfaces, backgrounds, covers, optional animation); quality over quantity, licensed or original art only; larger library in Desk, extension stays independent and portable. 1.4.3 prepares the architecture only: `docs/review-1.4.3-assessment.md`, `docs/theme-packs.md`.
- **Prototype experiments (2026-12-19, disposable HTML, kept outside the repo; findings only):** three browser prototypes were built and rejected as
  wholes. (1) *Atelier / Tidepool*: a refined sidebar layout and an immersive scene-backdrop layout. (2) *Workbench*: command centre, inspector, focus
  sessions, quick notes, drag-and-drop planning, live Studio preview; owner: overwhelming. (3) *Quiet surface*: extension-style Today and a Course
  workspace with row details that expand in place, right-click menus, a dedicated Studio with a live preview. Owner: none to be pursued in full. What
  stays as ideas for later releases, each needing its own approval: a Studio screen with a live preview of Today; row details that expand in place;
  planning drag-and-drop in Schedule only; a focus timer; quick notes per course; menu-bar current class; a stronger command centre (Search);
  higher-quality or licensed artwork, animated scenes and covers (the packaged 160x64 scenes look blocky when large); a larger theme contract
  (composition, not only skins) with presets staying compatible. **V1.4.3 design scope is frozen after the refinement pass of 2026-12-19.**
- Appearance sharing between the extension and Desk, and a preset system (save, edit, duplicate, import, export): needs a
  sync capability on both sides (`docs/audit-1.4.2.md`, "Not done").
- Widgets for Mac and iPhone together; Website.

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

## Unresolved decisions

- Scope and order of V1.4.3 (above).
- Whether the shown-only-for-open-courses panel should also keep changed collapsed courses visible.
- Whether the "Skip" checkbox on each what-if row should stay (it is hover-revealed now).

## Tests

- **1.4.4 as released (2026-12-24), 0 failures:** Shared 479, Desk 4, extension pages 1,483 checks, real Chrome and Desk 221 checks in 10 scripts, upgrades from all 27 beta
  packages, Apple Calendar for real 13; GitHub's Desk, Extension and Repository checks at `e011e7c`.
- **V1.4.4 (2026-12-23), all with 0 failures:** Shared 479 in India, Los Angeles, Auckland and London, and 478 on an iPhone simulator (1 skipped, needs a signed
  app); Desk 4; extension parser 65, sync 249, schedule 99, cal 41, look 124, core 514, ui 238, page 153; `make check`; packaging. Real Chrome:
  run 61, first_run 21, history 8, links 11, grades 16, backup 5, calendar_sync 19, desk_sync 25, appearance_sync 43, calendar_drag 12. Upgrades to the
  branch from 1.4.3.1, 1.4.3, 1.4.2.5 and 1.0.2; a 1.4.3.1 Desk database opened by the new build. Upgrades from all 27 beta packages
  to the branch: 27 of 27, 0 failures. CI's older Xcode could not compile two long expressions in Desk's calendar (local builds could); split, no change in behaviour.
- **Nexus Mobile, third round (2026-12-25), on `4783bd4`, invented data:** Shared 548 in four zones; Desk 4 and a Release build; extension 1,497 checks; real Chrome run 61, first_run 21, grades 16, history 8, links 11, backup 5,
  calendar_drag 12, and with Desk desk_sync 25, calendar_sync 19, appearance_sync 43; extension upgrades from 1.4.4, 1.4.3.1, 1.4.3, 1.4.2.5 and 1.0.2; Nexus Mobile's screen tests on three simulators, 35 unit tests, two phones and one
  folder; Chrome, Desk and phone together 22; Enhanced Schoology 4 and Safari; `NexusOne` 4; upgrades of both phone apps from `02cac20`. Not in one uninterrupted run: one group was cut off by its time limit and two of Enhanced's
  tests failed while three simulators ran web extensions; run again alone, all passed. Idle, Nexus Mobile holds 29 MB and uses no measurable processor time (simulator, debug build).
- **Seen twice, unexplained:** after a school was chosen in `testFindingASchool`, something in the app went on moving and every touch waited a minute (2026-12-24 and 2026-12-25). Eight runs in a row did not show it again. The fix of 2026-12-24
  was not the whole cause. `sim-test.sh` now reports it and keeps the log in `out/unrest-…`.
- **Nexus Mobile, second round (2026-12-24, night), simulators and invented data only, 0 failures on the final code:** Nexus Mobile 41 screen tests on iPhone 18 Pro Max, 17e and 18 Pro, 32 unit
  tests, the exchange between two phones, the phone session's own tests (3) in a simulator; Enhanced Schoology 3, and the Safari extension's walk through; Shared 522 (523 on 2026-12-25); Desk 4 and builds; `device.sh` with false tools 18; both phone apps built unsigned for a phone. Before the last changes to screens: Desk, extension and
  phone together 14; upgrades of both apps from `02cac20`. Extension (source unchanged): its suite, and with this Desk in real Chrome desk_sync 25, calendar_sync 19, appearance_sync 43. Calendar in
  Desk's window 25 (the event over midnight is tried only when the week shows it).
- One earlier complete run failed: two devices never came to rest after a school was chosen. It did not come back on demand; the likely cause is fixed (`docs/audit-mobile-alpha.md`) and the same run then passed.
- **Nexus Mobile (2026-12-23), one complete run on the final app code, 0 failures:** 33 screen tests across iPhone 18 Pro Max, 17e and 18 Pro (iOS 27.3 simulators), 7 unit
  tests, the exchange between two phones in three steps. Also 0 failures: the tour in the dark theme (before the month page's swipe changed), Shared 491 in four zones and
  on iOS (1 skipped, needs a signed app), Desk's tests on this branch. The accessibility audit leaves out the contrast of rows behind the bottom bars. A signed-in reading is
  tested against `NexusMobile/lab`, an invented school, only.
- **For the documentation task:** `make check` and a privacy scan only. Nothing else applies.
- **Still required, always:** the owner's check on their real Chrome and Schoology; the full battery before any version ships.
  Procedure for the battery: run `NexusExtension/scripts/test.sh`, Desk `scripts/test.sh` and a Desk Release build, then every
  `tests/e2e/*.py` against the extracted package, and `update.py` once per earlier beta ZIP (see `tests/e2e/update.py`).

## Where things are

- Version: `version.json`; changelog and package records: `NexusExtension/CHANGELOG.md`; audits: `docs/audit-*.md`.
- What-if: `NexusExtension/src/page/whatif.js` (page, panel, layout), `src/core/whatif.js` (engine); tests
  `tests/page.test.html`, `tests/whatif-layout.html`, `tests/e2e/whatif_layout.py`.
- Last commits: `c233e96` record the 1.4.2.4 beta package; `6d66bf7` final what-if test fix; `822069b` collapsed rows stay
  hidden; `6bcd9b7` roomier panel; `f1711dc` panel lists only open courses; `3c346b1` always-on panel with one score box;
  `63abf24` and `988f8be` workspace/anchor fix.

## Recommended next steps

1. The owner's answer on one app or two; then steps 1 and 2 of `docs/mobile-one-app.md`. The App Group step in Xcode. Steps 6, 9 and 10 of "Next session on the phone" in `docs/mobile.md`.
2. With the next release, split the version tracks (`docs/versioning.md`).
3. Keep this file and the development log up to date as you go, not at the end only.
