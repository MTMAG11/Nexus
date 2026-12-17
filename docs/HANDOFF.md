# Handoff

The current state of the work, for whichever agent picks it up next. Read it (with [AGENTS.md](../AGENTS.md)) before changing
anything; **rewrite it before ending a session**. This file is current state, not history: history goes, append-only, in
[DEVELOPMENT_LOG.md](DEVELOPMENT_LOG.md). Keep it short. No credentials, tokens or private student data.

Last updated: 2026-12-17, V1.4.2.5 reviewed and completed on `feature/v1.4.2.5`; awaiting the owner's approval of the rendered pages.

## State

- **Completed version:** 1.4.2.4 (extension manifest 1.9.6, Desk build 18). Released to the owner as a local beta only; nothing is
  tagged, published or distributed. The owner tested 1.4.2.4 on their real Schoology page and approved the What-if layout.
- **Branch:** `main` only, in sync with `origin/main`; the feature branch and worktree for 1.4.2.4 were removed. CI was green
  for 1.4.2.4 (Extension, Desk, Repository).
- **Beta archive:** `beta-builds/` holds `Nexus-Extension-1.4.2.3-beta.zip` and `Nexus-Extension-1.4.2.4-beta.zip` (ignored by
  Git; older packages are in the owner's Desktop folder; details in `NexusExtension/CHANGELOG.md`).
- **Working copy:** clean at the last check. Earlier, an uncommitted Xcode change to `NexusDesk.xcscheme` (the owner's, not ours)
  appeared and later vanished. If a change you did not make shows up in `git status`, leave it alone and say so. One old stash
  (`stash@{0}`, on the retired `feature/v1.4.2`) also exists: not ours to drop.
- **The owner's Chrome** loads `NexusExtension/` from this checkout as the daily extension. Never ask them to Remove it.

## Active work

**V1.4.2.5 (UI polish of Schedule, Insights, GPA, History and Settings) is complete but not approved or merged.** It lives on
`feature/v1.4.2.5` in the worktree `../Nexus-v1.4.2.5` (two commits on top of `main`: the first is Google Antigravity's work, which
was left uncommitted when its weekly quota ran out, committed unchanged; the second is the review corrections). Version numbers
are still 1.4.2.4: the bump, merge, push, CI check, beta ZIP and changelog record happen only after the owner approves the
rendered pages. Do not start V1.4.3 (Desk and cross-platform integration) until asked.

What the owner should check: the five pages at a normal and a narrow width (Schedule and Settings, Grades > Insights, GPA,
History). Not run yet for this version: Desk tests, the e2e suites and the upgrade tests (the extension unit, static and
packaging suites pass: ui 234, page 153).

## Roadmap and pending features

Not decided by the owner yet except where marked. V1.4.3 has not been started.

- **V1.4.3 (planned, scope to be confirmed by the owner):** per `docs/audit-1.4.2.md`: historical grade reconstruction,
  letter-grade insights and multi-year GPA. Foundation: `NexusReport.rowsOf` and the kept earlier-record sets; every row is
  marked recorded and no number is calculated.
- Appearance sharing between the extension and Desk, and a preset system (save, edit, duplicate, import, export): needs a
  sync capability on both sides (`docs/audit-1.4.2.md`, "Not done").
- Calendar redesign beyond 1.4.2 (overlap handling, drag and resize, event types in Desk); a full Desk redesign.
- Nexus Mobile, Website and Shared products: not started.

## Known bugs and limitations

- V1.4.2.5: Antigravity reported five modified files (+485/-174); the worktree held four (+277/-170). The difference was not
  recoverable, and the interrupted verification (its steps 5 and 6) was never recorded. Everything was reviewed from the files.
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
