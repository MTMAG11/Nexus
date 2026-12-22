# Handoff

The current state of the work, for whichever agent picks it up next. Read it (with [AGENTS.md](../AGENTS.md)) before changing
anything; **rewrite it before ending a session**. This file is current state, not history: history goes, append-only, in
[DEVELOPMENT_LOG.md](DEVELOPMENT_LOG.md). Keep it short. No credentials, tokens or private student data.

Last updated: 2026-12-23, V1.4.3.1 released to `main`; V1.4.4 (calendar) started on `feature/v1.4.4`.

## State

- **Completed version:** 1.4.3.1 (extension manifest 1.9.9, Desk build 21, sync protocol 3), merged as `64d05b9`. Local beta only
  (`beta-builds/Nexus-Extension-1.4.3.1-beta.zip`); nothing tagged, published or distributed.
- **Outstanding from 1.4.3.1:** the owner's keyboard check: Tab-key navigation in Desk with System Settings > Keyboard > Keyboard navigation on.
- **Beta archive:** `beta-builds/` holds every package from 1.0.2 to 1.4.3.1 (ignored by Git; details in `NexusExtension/CHANGELOG.md`).
- **Known limits:** Desk's Calendar and event date pickers use the Mac's clock and its own events move with the Mac's zone (V1.4.4 fixes this:
  until then, do not edit events in Desk in another zone); an open browser tab is not reused; the extension drops themes beyond 60; Desk cannot
  choose a background picture itself; a deadline saved before 1.4.3.1 as local midnight is read on the Mac's zone.
- **Stash:** `stash@{0}` (retired `feature/v1.4.2`) is not ours to drop.
- **The owner's Chrome** loads `NexusExtension/` from the main checkout as the daily extension. Never ask them to Remove it; Reload.

## Active work

**V1.4.4, calendar overhaul:** branch `feature/v1.4.4`, worktree `~/Github/Nexus-1.4.4`. Specification: `docs/planning-1.4.4/calendar-spec.md` on that
branch, approved in principle on 2026-12-23. Its own HANDOFF has the current state. No merge, version bump or package without the owner.
**Then:** Nexus Mobile preparation (`docs/planning-1.4.4/`: architecture, Schoology, sync, iPhone, testing, roadmap). Experiments:
`~/NexusExperiments/2026-12-22-mobile-groundwork/`.

Notes that still matter from 1.4.3 (details in the development log and `docs/audit-1.4.3.md`):
- `nx:look` holds only sync stamps; the looks themselves are in the backup. A restore does not push looks to Desk until they are changed (intended).
- Overdue is `Assignment.isOverdue`; `WorkCounts` is the one definition of the counts; `DueDate` the one definition of a deadline's day.
- Dev tooling: DEBUG-only `DemoData` (`NEXUSDESK_DEMO=1`, `NEXUSDESK_HOME`, `NEXUSDESK_LOOK`, `NEXUSDESK_NOW`) seeds made-up data; new Swift files
  are added with `NexusDesk/scripts/add-source.py`. Live two-way test on isolated data: `NexusDesk/scripts/live-test.sh`.
- History was rewritten once (messages only) on 2026-12-18: `docs/history-rewrite-2026-12-18.md`.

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
