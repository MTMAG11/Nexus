# Handoff

The current state of the work, for whichever agent picks it up next. Read it (with [AGENTS.md](../AGENTS.md)) before changing
anything; **rewrite it before ending a session**. This file is current state, not history: history goes, append-only, in
[DEVELOPMENT_LOG.md](DEVELOPMENT_LOG.md). Keep it short. No credentials, tokens or private student data.

Last updated: 2026-12-22, V1.4.3.1 finalized on feature/v1.4.3.1 and fully checked, **not merged or packaged**; V1.4.4 and Nexus Mobile planned.

## State

- **Completed version:** 1.4.3 (extension manifest 1.9.8, Desk build 20, sync protocol 3): Nexus Desk redesign and Nexus Extension connection
  (one-button Connect; looks, themes, pictures and opt-in grades). Local beta only (`beta-builds/Nexus-Extension-1.4.3-beta.zip`); nothing
  tagged, published or distributed. Independent review complete; owner approved finalization.
- **Branch:** `main` only, pushed. The `feature/v1.4.3` branch and its worktree were removed after the merge.
- **Beta archive:** `beta-builds/` holds every package from 1.0.2 to 1.4.3 (ignored by Git; details in `NexusExtension/CHANGELOG.md`).
- **Remaining limits (accepted for 1.4.3, candidates for V1.4.3.1):** the Desk sidebar still feels bland; Sol's question-mark button report
  (details to be collected); minor visual feedback from the owner; date wording ("Today, 11:59 PM") and the Calendar screens use the
  Mac's clock when it differs from the school's zone (Today, its counts, the sidebar and the Inbox use the school's day); Retro theme has low
  contrast for some list text; pixel-art covers look blocky at large sizes; animated-cover CPU was not measured with the window frontmost.
- **Working copy:** clean. One old stash (`stash@{0}`, on the retired `feature/v1.4.2`) exists: not ours to drop.
- **The owner's Chrome** loads `NexusExtension/` from this checkout as the daily extension. Never ask them to Remove it; Reload.

## Active work

**Next, in order (2026-12-22).**
1. V1.4.3.1 is reviewed, approved and finalized at `cd9c44e` (versions, changelogs). All checks pass, including the Chrome battery and upgrades from all
   22 betas (915 checks, 0 failures). The owner gave the go-ahead on 2026-12-23: merge `--no-ff` to `main`, push, CI, beta package with checksum and upgrade
   check, changelog package record, then remove the branch and worktree. Outstanding: the owner's keyboard navigation check.
2. V1.4.4 starts with step A1 of `docs/planning-1.4.4/calendar-spec.md`: Desk keeps own events as moments, so they move with the Mac's zone, deleted
   repeats return, and a drag then sends the wrong time to the extension. Until fixed, do not edit events in Desk in another zone.
3. `docs/planning-1.4.4/` (untracked in the main checkout, a proposal awaiting the owner) holds the V1.4.4 specification, mobile architecture, Schoology,
   sync, iPhone and testing documents, the roadmap, risks and decisions. Experiments: `~/NexusExperiments/2026-12-22-mobile-groundwork/`.

**V1.4.3.1 (focused functionality and polish): on branch `feature/v1.4.3.1`, worktree `~/Github/Nexus-1431`; awaiting review and owner
approval. No version bump, merge or package.** Done: Chrome profile routing (`ChromeProfiles.swift`, `BrowserRouter.swift`, Settings › Browser &
Links, `NexusDesk/scripts/test-browser-routing.py`), "?" help marks made real buttons (Sol's report), school-clock due wording and day grouping
(`DueDate.day`; date-only deadlines keep the written day), sidebar polish, status-colour legibility, Retro panels, keyboard row actions, Reduce
Motion, stale "Set up sync" wording. Review follow-up: a deadline with no time is stored as its day anchor (noon UTC) wherever it is created or edited, and everything that asks
a calendar about it goes through `DueDate.start` (rules in `Models.swift`, tests in `DateOnlyDeadlineTests.swift`). Older values are not
migrated. Checked by eye: minimum window width, Terminal, Brutalist, Retro, the extension's "?" bubble.
Limits: an existing matching tab is never reused; Calendar screens and event date pickers still use the Mac's clock, and all-day events are
unchanged (V1.4.4); quick-capture times and "today" are the Mac's; a value saved before this as local midnight is read on the Mac's zone
(exactly UTC+12 local midnight looks like an anchor for the day before). Tab-key traversal was not verified: it needs System Settings ›
Keyboard › Keyboard navigation turned on.

**V1.4.3 (Nexus Desk redesign, connectivity, shared themes): finished and merged; the notes below are its record. Next: V1.4.3.1 only when the owner starts it, then V1.4.4 (Calendar overhaul, native widgets).**
The owner approved [plan-1.4.3.md](plan-1.4.3.md) and its six recommendations, with refinements: grades cross only with explicit opt-in
and stay local and one-way; polished native themes over recolours (all extension themes stay compatible through shared tokens);
Settings is a Settings window (⌘,) that must stay discoverable; Needs attention gets its own full view; sync is immediate while both
are active, two-minute fallback, manual Sync Now, honest messaging when Chrome is closed; the Xcode build gets a read-only real-data
snapshot, and two-way sync is tested on isolated data; synced pictures are deduplicated, never lost, and limits are reported.
**The owner reviews in Xcode at checkpoints A (Today, Schedule, Tasks), B (Courses, Projects, Needs attention) and C (connectivity,
presets, final audit). (All done.) Distribution still needs explicit approval.**

**Latest (2026-12-19):** after the owner's live test, a look and connect pass: Desk type/spacing/width larger, real clear-day state, and the
extension's one-button Connect card (see DESIGN.md and the development log). Awaiting the owner's re-test in the isolated live setup.

**Release verification (2026-12-19, owner accepted the design; scope frozen):** full regression, 21-beta upgrade tests, integration checks, Today/school-time-zone fix (header, week strip, Tomorrow now use the school's day), consent line restored on the extension's grade switch. See the development log. **V1.4.3.1 backlog (owner, record only):** the sidebar still feels bland; a report from Sol about a question-mark button (details still to be collected from them); minor visual feedback from the owner. Review corrections after 5471d02: grade consent is applied before linking (yes and no), erase-everything delivers the grade withdrawal durably (stored, alarm, immediate attempt), and all of Today, the sidebar and the Inbox count on the school's day. Known limit: date wording ("Today, 11:59 PM") and the Calendar screens use the Mac's clock. Retro theme: low contrast for some list text (pre-existing).

**Final refinement (2026-12-19, design scope frozen):** Today's lead shows the focused course's picture behind the heading and the time-left figure on glass, the Day Line shows the class on with its cover (and a hint on hover), the Courses panel is a grid of cover tiles (grade chip, overdue dot, animate on hover), course headers are taller, the clear-day panel shows the next course's picture, completion has a haptic and a bounce, Today content is capped at a readable width. No navigation, feature or data change.

**Navigation shell (2026-12-19):** sidebar redesigned (own type system, brand header, one footer bar); the user inspects the Dev build. Open question: Calendar due dates on the time grid (V1.4.4?).

Phase state:
- Phase 0 audit: code and design audit done (plan doc). Still owed: run Desk in isolated "Test data" mode for a visual audit, write `docs/audit-1.4.3.md` (consistency of assignments, completion, grades, schedules, course identity, time zones), add the Desk section to DESIGN.md.
- Phase 1 shared data foundation: **done except grades** (commit `6e07231` and the next on the branch). Sync protocol 3: course looks (`crs:`), active theme (`app:look`), presets (`pre:`), pictures by content (`asset` request, `AssetStore`). Extension: `looksync.js`, `store.js` look store (`nx:look`), `background.js` (`assetRound`). Desk: `AppearanceValues.swift` (`LookSync`), `AssetStore.swift`, schema 6 (theme presets, course look fields, `preferences.look`). Shared vectors: `Contracts/look-sync-vectors.json`. Tests: extension look 60, sync 249; Desk Shared 372.
  - Grades channel (decision 1) is deliberately built in phase 4 together with the Courses screen that uses it, so its schema is designed from what is shown. It is not dropped: explicit opt-in, extension to Desk only, local only; update `NexusDesk/docs/security.md` when built.
  - `nx:look` holds only sync stamps; the data itself (settings, courses) is already in the backup, so the backup format did not change. A restore does not push restored looks to Desk until they are changed; this is intended (a restore never switches sharing or overwrites the other product).
  - Not yet wired: Desk does not yet display covers/GIFs or use `Course.nickname` etc.; the bridge `ping` reports sync 3. Desk-side UI for looks comes with phases 2-4.
- Phase 2 shell and design system: **done** for checkpoint A. Native theme engine (`DeskTheme`, `.deskThemed().environment(model)` order matters), grouped sidebar, Settings window (⌘,) with an Appearance tab (theme tiles for all built-ins and presets, accent, spacing, text size; writes `preferences.look`, which sync captures), Needs attention view (overdue + not placed + notes, sidebar count). Terminal and Paper checked visually; the other 14 themes are not yet audited screen by screen.
- Phase 3 Today/Schedule/Tasks: **ready for checkpoint A (owner review in Xcode).** Today: Day Line hero. Schedule: opens at the current time (anchor fix in `ScheduleTimeline.swift`). Tasks: grouped by when (Overdue, Today, Tomorrow, This week…), filter/View menu. Owner review of A found it generic/flat: refined in a second pass (`Views/DayLine.swift`): selective Liquid Glass via `deskGlass` (floating capture bar, toast, now pin, sidebar live-class pill; falls back to material before macOS 26), a named/timed/interactive Day Line (`DayStrip`, tap a block to focus it, after-school and day-off modes show the next school day), containerless `FeedSection` feed with empty sections omitted, `TomorrowGlance` and `WeekStrip` rail. Verified in Nexus Dark, Nexus Light and Paper; Terminal and the other themes still need a pass. Third pass (owner: sidebar generic/oversized): custom `SidebarView` (`Views/Sidebar.swift`): groups Time / Work / Courses, your courses listed with their colours (pinned/order/hidden/nickname honoured), monochrome symbols, theme-aware selection, compact symbols-only mode (`sidebarCompact` AppStorage), live-class glass pill. `WorkCounts` is the single definition of overdue / due today used by sidebar, summary and lists; each item is listed once (priorities lead, tomorrow lives in the rail). Capture is now an inline row; heading and Day Line calmed (only the live class is full colour). Courses page chips removed (sidebar replaces them). Verify with `scratchpad`-style private copy under its own bundle id so the owner's running Dev app is untouched.
- Phase 4 Courses and grades: **ready for checkpoint B (owner review in Xcode).** Grades channel built both sides (opt-in `deskShare.grades`, `gradeshare.js`, `gradesRound` in `background.js`, `GradeShare.swift`, `BridgeHost` `grades`, `AppModel.grades`, Settings → Data erase, `Contracts/grade-share-vectors.json`; tests extension look 74 / Shared 378). Courses overview (`CoursesView.swift`: cover cards with grade mark, open/overdue, next due, sparkline), course header with cover and `CourseGradePanel`, `Covers.swift` (asset covers incl. animated GIFs, drawn course-colour fallback), `Grades.swift`. Today rail now in selective surfaces with a Courses glance. Terminal truncation fixed (sidebar title scales; alert badge readable). **Open decision for the owner:** `lib:` library covers (drawn by extension code) and `https://` covers cannot be shown by Desk (it never loads remote pictures); they get the drawn course-colour cover. Options: port the generators, or have the extension share a rendered copy as an `asset:`. Projects restyle, Needs attention polish and the remaining 12 themes are still owed.
- Phase 4b (after checkpoint B, owner approved: sync real library/web covers; finish connectivity/snapshot/presets; cohesion pass without a redesign): **done, ready for the owner's real-data review (checkpoint C candidate).** `coverArt` field (extension `coverart.js`, background `nxCoverArt`; Desk `Course.coverArt`), web covers copy as stills only when readable (animated web GIFs need a connect permission: not requested, owner decision), packaged pixel GIFs animate. Snapshot: extension `nxSnapshot` + Settings card, Desk `DeskSnapshot.swift`/`importSnapshot` (test data only). Connectivity: sidebar `ConnectionRow` + `AppModel.connection`, Settings status and Check Now, extension share alarm 5→2 min. Presets: `PresetTools.swift`, Desk save/rename/duplicate/export/import/delete (sync both ways). Cohesion: glow ~40% of before, Day Line blocks 78→62pt, Courses glance shows only overdue.
- History was rewritten on 2026-12-18 (message-only, owner-approved): old hashes map to new ones in docs/history-rewrite-2026-12-18.md; backup in ~/Github/Nexus-history-backup-2026-12-18.
- Real-data review findings (owner, 2026-12-17, fixed 2026-12-18): Desk showed 30 overdue vs 3 in the extension. Causes: work first seen after its deadline with no sign it was late was called overdue; handed-in and graded work (even 1/1) counted as overdue; missing-submission work was archived instead of kept open. Now `Assignment.isOverdue` = past due, open, not graded/handed in, and (when from Schoology) Schoology flagged it or says it is missing or it was tracked before its deadline; counted on the owner's snapshot: overdue 2 (was ~30). Handed-in work no longer shows as overdue (it waits for your tick); this reverses an older rule, tell the owner. Grades: the extension shared only typed grades; now the dashboard resolves what it shows (`ui/deskfacts.js`, `nxOfficial`). Course colours and default pixel-art covers were defaults, never stored, so the snapshot had none; the snapshot now carries them (colour, default scene as lib:px-… plus its GIF), copies of library/web covers and the school time zone. Needs a fresh snapshot export to see it. Theme-pack architecture: `docs/theme-packs.md`.
- Phase 6 and 7 **done 2026-12-18** (owner approval of the independent-review order): Desk appearance engine (`ThemeStyle`, `ThemeEngine.swift`: skins, textures, backgrounds incl. the extension's picture via `app:look backgroundArt`, fonts, sizes, reduced motion), contrast fixes (Y2K sidebar, Retro quiet text), Projects and Needs attention restyled, `docs/audit-1.4.3.md` (every finding, fix and regression test), DESIGN.md Desk section, docs updated. Verification: all Swift and extension suites, `make check`, the whole real-Chrome battery (`NexusExtension/tests/e2e/all.sh`, new `appearance_sync.py`) and upgrade tests from every beta 1.4.0 to 1.4.2.5, all green. Pushed to `origin feature/v1.4.3` for independent review.
- Second independent review (of 9d6ef97) **fixed 2026-12-18**: real stamp for `backgroundArt` (replace/remove/restore/offline), full per-theme tweak overlay in `Themes.resolve`, pictures filed per sending account, 60-theme limit with "waiting" notice, grade-clear semantics, snapshot prepare/commit. Table, tests and resource measurements: `docs/audit-1.4.3.md`. Live two-way test on real data: `NexusDesk/scripts/live-test.sh` (separate Chrome profile + Dev Desk, never the daily setup). Known: the extension silently drops arriving themes beyond 60; Desk cannot choose a background picture.
- Third independent review (of e3ee7a0) **fixed 2026-12-18**: live-test.sh hardened (`verify` subcommand), durable grade withdrawal in the extension (`withdrawGrades`), deletion records compacted and backups tolerant, waiting themes counted in the extension, explicit shared/owned/unknown pictures. Details: `docs/audit-1.4.3.md`.
- **Waiting on the owner:** one consolidated Xcode review checkpoint, then approval to finalize (version 1.4.3, manifest 1.9.8, Desk build 20, beta ZIP, merge). Not done: version bump, beta, merge, V1.4.4. Owner to know: handed-in work is no longer overdue in Desk (reversal of the 1.4.2.x rule); Desk cannot yet choose a background picture itself (it shows the extension's).
- Dev tooling: DEBUG-only `DemoData` (`NEXUSDESK_DEMO=1`, `NEXUSDESK_HOME`, `NEXUSDESK_LOOK`, `NEXUSDESK_NOW`) seeds made-up data; new Swift files must be added with `NexusDesk/scripts/add-source.py`.

## Roadmap and pending features

Not decided by the owner yet except where marked. V1.4.3 is in progress (above).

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
- Calendar redesign beyond 1.4.2 (overlap handling, drag and resize, event types in Desk); a full Desk redesign.
- Nexus Mobile, Website and Shared products: not started.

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

- **Completed for 1.4.2.4 (all passing):** extension suites (parser 65, sync 240, schedule 47, cal 41, core 501, ui 233, page 153),
  Desk Swift tests (Shared 361, NexusDesk 4), `make check`, packaging, e2e suites (run, backup, first_run, grades, links, history,
  desk_sync, calendar_sync), upgrades from 1.0.2, 1.3.0, 1.3.5, 1.3.6, 1.3.7, 1.3.8 beta 4 and 5, 1.4.0, 1.4.1, 1.4.2, 1.4.2.1,
  1.4.2.2, 1.4.2.3, and the rendered-layout check `tests/e2e/whatif_layout.py` at 1280, 1440, 1920 px.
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

1. Ask the owner to confirm the V1.4.3 scope (or something else), and the open decisions above.
2. Start from a fresh `main`; use a feature worktree only if the change is risky.
3. Keep this file and the development log up to date as you go, not at the end only.
