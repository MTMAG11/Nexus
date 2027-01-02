# Development log

Chronological and **append-only**: add new entries at the end; never edit or delete an earlier one (correct it with a later entry,
and keep failed approaches and what they taught). Current state lives in [HANDOFF.md](HANDOFF.md); rules in
[AGENTS.md](../AGENTS.md). The repository is public: prompts are quoted with anything private redacted (school and course names,
grades, names, addresses, feed URLs, tokens), and the agent and model are recorded when known. Do not log terminal commands.

Write the entry for each meaningful session before ending it. Keep *intended* and *done* apart, and never write that something
was tested or approved unless it was and the owner said so. Use "not recorded" rather than inventing a prompt or a decision.

```
### YYYY-MM-DD, <short title>   (agent: tool and model, if known; "not recorded" otherwise)
Prompt:        quoted, redacted (or "not preserved")
Interpretation / intended outcome / acceptance criteria:
Assumptions and decisions (with why):
Implemented:   what actually changed
Commits, files:
Tests:         what ran and the result (or "not run")
Deviations from the request, and why:
Remaining / follow-up:
Owner feedback and approval:   quoted, or "none recorded"
```

---

## Reconstructed history, 2026-12-15 to 2026-12-17

Entries before this log existed. Rebuilt from `git log`, `NexusExtension/CHANGELOG.md` and `docs/`. The owner's prompts and the
reasons behind decisions were not kept in the repository, so they are marked "not preserved" instead of being invented. The
commits are the evidence of what was done; owner approval before 1.4.2.4 is "not recorded" unless a document says otherwise.
All dates are commit dates.

### 2026-12-15, Nexus Desk 1.0 to 1.4.3, monorepo
Prompt: not preserved. Implemented (commits `1f1fa3a` to `2e4eac6`): the native Mac app in stages (sync, imports, backups,
dashboard, schedule, projects, notes), reliability and security hardening (`0153e5b`), CI (`5321aaa`). Then the repository was
restructured into `NexusDesk/` and `NexusExtension/` (`16c7231`, `6db350c`). Tests: Swift tests and CI per commit; outcomes not
restated here. Approval: not recorded.

### 2026-12-15 to 2026-12-16, Nexus Extension 1.0 to 1.3.8
Prompt: not preserved. Implemented, version by version (see `NexusExtension/CHANGELOG.md`):
- 1.0 to 1.0.3 (`52b2536` to `9923904`): standalone Schoology tools with an optional Desk link; in-flow workspace, theme tokens,
  course covers, optional native messaging, real-Chrome package tests, first beta documentation.
- 1.1.0 to 1.2.0 (`c5c1d35`, `2dedcbc`): courses and upcoming work first, bounded refresh; Grades workspace with GPA, letter
  grades, scales, history.
- 1.3.0 to 1.3.2 (`98f3036`, `1308566`, `b585765`): official grades from the grade report, verified-account isolation, safer
  storage; account read from Schoology's navigation data; linking report courses with differing numbers.
- 1.3.3 to 1.3.5: evidence-based status, grade insights and a record of changes between readings, one GPA calculation,
  complete backup and restore, discussion ids with a repeatable migration. Decision visible in the commits: grade history is
  never trimmed, cleared or deleted by other controls (`81a6c01`, `be8f254`).
- 1.3.6 to 1.3.8: theme engine and Appearance Studio, built-in covers, the Day Line home screen and `DESIGN.md` (1.3.7),
  consolidated To do, branding choices, sharing done marks with Desk (1.3.8, several betas and a correction).
Beta ZIPs were built for each (recorded in the changelog). Tests: the extension suites and upgrade tests from earlier packages
(counts in the changelog). Approval: not recorded.

### 2026-12-17, Extension 1.4.0 and 1.4.1
1.4.0 (`f58f62e`): calendar (month, week, day, agenda), school schedule engine shared with Desk by vectors, events and schedules
shared with Desk (sync protocol 2). 1.4.1 (`458e873`, `d497646`): technical restructuring: `Shared/` Swift core, `Contracts/`
vectors, split native-messaging layer, committed Xcode project, one public version in `version.json`; audit in
`docs/audit-1.4.1.md`. Decision: contracts, not shared code, between the JavaScript and Swift sides (`docs/architecture.md`).
Prompt: not preserved. Tests: suites and upgrades from 1.0.2 onward (changelog). Approval: not recorded.

### 2026-12-17, Extension 1.4.2
Calendar events belong to the confirmed Schoology account (the older calendar kept untouched and offered, never assumed); the
school's clock, not the browser's, decides "today"; rolled-off grade-report courses and periods are kept as earlier records and
included in backup; Terminal theme; Desk sections as headed lists (`35907d1`, audit in `docs/audit-1.4.2.md`). Prompt: not
preserved. Not done and recorded as such: appearance sharing with Desk, calendar redesign, full Desk redesign, historical grade
reconstruction (planned for 1.4.3). Approval: not recorded.

### 2026-12-17, Extension 1.4.2.1 to 1.4.2.3
Prompts: not preserved (the owner's 1.4.2.3 brief asked for the what-if workspace, wording polish, picker fixes, the beta archive
workflow and completion rules).
- 1.4.2.1 (`ebc5fea`, `0b3547e`, `19c56ee`): what-if mode on the native grade report using the Nexus grade engine, hypothetical
  scores never stored or sent; custom colour picker; percentage and letter together.
- 1.4.2.2 (`1dacc3f`, `2447753`, `daa2e4e`): what-if redesign; picker as a floating popover; letters shown from a standard scale
  until the owner's is confirmed (root cause: letters required a confirmed scale existing users never had); assignment summary
  moved below Schoology's content.
- 1.4.2.3 (`43145ea` to `b6c9131`): what-if workspace with a sticky inspector, calculation differences measured and not adjusted,
  quieter wording with help tooltips, picker actions kept visible, beta ZIPs archived in `beta-builds/` (`470c18b`).
Tests: all suites passed at release (changelog). **Later found wrong:** the 1.4.2.3 what-if layout did not appear on the
owner's real page (next entry). Its DOM-only tests could not have caught that. Approval: the owner rejected the layout.

---

### 2026-12-17, 1.4.2.4: What-if layout corrective   (agent: Claude Code; model reported for the session: Claude Sonnet 5.5, earlier context segments not individually verified)
Prompt (partly quoted; the requirements list that followed was not kept word for word):
> V1.4.2.3 did not deliver the intended What-if layout on my actual Schoology page. See the attached screenshots, before and
> after modifying an assignment. The right-hand inspector is completely missing. Calculations work, but projected grades and
> changes still appear underneath existing grades, making the report more cluttered. Implement V1.4.2.4 as a focused corrective patch.

Requirements as summarised then: investigate the root cause first (do not blindly rewrite) and explain why the tests passed;
report on the left and a persistent inspector on the right (about 70-75% / 25-30%) shown at once, even before any change; move
projected grades, categories, assignment changes, differences and resets into it, not repeated in the report; reachable on narrow
windows; verify rendered layout at 1280, 1440 and 1920 px with screenshots (off, on, several changes); do not merge or build the
final beta until tests pass and the owner approves the rendered layout; no unrelated changes; do not begin V1.4.3.

Interpretation / acceptance: a corrective patch whose proof is rendered geometry, not DOM text.

Root cause found: 1.4.2.3 attached the inspector to the first course's parent and relied on Schoology's CSS for a grid. On the
owner's page every course sits in its own wrapper, so the panel landed after the first course; a site rule could also hide an
`<aside>`. Failure was reproduced with a fixture of five nestings (`tests/whatif-layout.html`). Tests passed before because they
only read DOM contents with one ideal nesting.

Decisions and why:
- Nexus builds its own two-column workspace around the smallest element holding every course and verifies at run time that the
  panel is displayed beside the report, pinning it to the window if not (trust what renders, not what was asked).
- The panel is a plain `div`, not an `<aside>`, so a site rule for `aside` cannot hide it.
- Rendered-layout test added (`tests/e2e/whatif_layout.py`), run at three widths and five nestings.

**Owner feedback, in order, with what changed (all quoted as written):**
1. Screenshot of the old build and: "the bar is literally at the top, nothing return when i run the command. why is the info thing
   underneath the top thing. i also dont want the small grey text that says if its like accurte or not, this is supposed to look
   goo dbruh". Decision: remove the grey accuracy/estimate captions and the calculation-difference note from the what-if UI
   (this overrode the earlier "keep estimate labels" requirement); anchor to the common ancestor of all courses.
2. After a question about which build Chrome was running, and being given a temporary copy of the branch to load: "ok change:
   dont make a what if toggle option: it should always be enabled. when nothing has been changed, but the grade in the right
   collum. but instead of having 2 separate boxes underneath, the how many points its out of isnt going to change right, so u can
   compact it by removing the 2 empty boxes, and then replace the numerator or the grade with a box thats editable, but if there
   is a grade posted fill that in, but its editable so you have the option to change the numerator. denominator is always fixed by
   teach". Implemented: no toggle; the panel lists every course's grade from the start; one score box per row, prefilled with the
   posted score, over the maximum as plain text (a field only where Schoology gives none). Typing the posted score again, or
   nothing, counts as no change.
3. "okkkk muuuuch better 1 last thing. if i expand one of my courses in the collum i only want it to show the grades and stuff for
   only that course". Interpreted as the report's expanded courses (ambiguous: the panel's own courses were another reading; the
   reading was stated to the owner, who did not object). Implemented: the panel lists only open courses once any is open.
4. "it looks very cluttered on the right, maybe space it out a bit more?" Interpreted as both the panel and the score cells.
   Implemented: more spacing in the panel, assignment names on their own line, the Skip checkbox shown on hover or focus only.
5. "ok amazing work, one last thing. i tried closing the home and class work tab, but the assignments didnt hide". Cause: my own
   rule forced hidden rows to display. Removed; a test checks Schoology's hidden rows stay hidden. (A first attempt at the
   test failed because it changed the row's own classes; fixed.)
6. After testing on the real page: "I've tested V1.4.2.4 on my actual Schoology page, and the redesigned What-if workspace is
   approved. It feels significantly better." with the instruction to finalize: run all suites, merge (preserving history), push,
   verify CI, build the beta, update the changelog, confirm the extension folder is final, explain the Chrome switch, then remove the
   worktree and branch; no user guides, nothing published, no V1.4.3.

Implemented (merged by fast-forward to `main`; temporary branch and worktree removed afterwards at the owner's confirmation):
`NexusExtension/src/page/whatif.js` (workspace, always-on panel, score boxes, open-course filtering, spacing), the version bump to
1.4.2.4 (manifest 1.9.6, Desk build 18), `NexusExtension/CHANGELOG.md`, What's New text, `tests/page.test.html`,
`tests/whatif-layout.html`, `tests/e2e/whatif_layout.py`. Commits `63abf24` to `6d66bf7`; package record `c233e96`.
Beta: `beta-builds/Nexus-Extension-1.4.2.4-beta.zip` (details in the changelog).

Tests (run before merge, all passing): extension suites, Desk Swift tests, `make check`, packaging, eight e2e suites, upgrades
from every packaged version 1.0.2 to 1.4.2.3, rendered layout at 1280/1440/1920 px; CI green on `main` afterwards. Real-page
check: done by the owner, not by the agent.

Deviations: the grey estimate captions were removed on the owner's later instruction, against the original brief. Both ideas of
what the panel should list for collapsed courses are open (see HANDOFF).
Remaining: see HANDOFF (limitations, V1.4.3 scope). Failed approach worth keeping: anchoring to one course's parent, and fixing it
by CSS alone; rendered measurement and a runtime fallback were needed.
Approval: the owner approved the rendered What-if workspace after testing on their real page.

---

### 2026-12-17, Agent-independent handoff system   (agent: Claude Code, Claude Sonnet 5.5)
Prompt (condensed; the original was longer): "Before starting V1.4.3, establish an agent-independent development and handoff system
for Nexus. I may use different coding agents interchangeably. [tool names omitted] This is an interim repository
maintenance task, not a versioned release." Create `AGENTS.md` consolidating the permanent conventions (structure, tests,
versioning and betas, data preservation and privacy, Git and worktrees, design and visual approval, no publishing without
approval), referencing existing documents; point the local agent instruction file at it; create `docs/HANDOFF.md` (current state, active
work, roadmap, bugs, decisions, tests, branches, next steps) and `docs/DEVELOPMENT_LOG.md` (append-only, per session: prompt
redacted, interpretation, criteria, decisions, changes, commits, tests, deviations, follow-ups, feedback), reconstructing history
without inventing prompts; every agent reads before and updates after; no credentials or private data; concise; commit and push
to `main` after verification; no functionality change, version bump, beta ZIP or V1.4.3.

Interpretation / acceptance: three documents that a different agent can start from cold, a local pointer from the owner's local agent instruction file, and
nothing else changed.

Decisions and why:
- `AGENTS.md` links to `docs/development.md`, `docs/versioning.md`, `docs/architecture.md`, `DESIGN.md` and the audits rather than
  copying them; it adds only what was previously only in local instruction files (data preservation, privacy, approval gates).
- The repository is public, so the documents contain no tool or model names (the owner's standing no-attribution rule), no real
  grades or school details, and the prompts above are condensed or redacted. The owner asked for "agent/model if known": this
  was resolved in favour of the standing rule and is listed as an open decision in HANDOFF.
- The local agent instruction file is untracked (excluded locally), so its update is local and not part of the commit; a pointer line was added and a
  duplicated block removed.
- Historical entries are grouped by version, not by chat session, because session boundaries are not recoverable.

Implemented: `AGENTS.md`, `docs/HANDOFF.md`, `docs/DEVELOPMENT_LOG.md`, a documentation link in `README.md`.
Commits: the commit that adds these files (see `git log -- AGENTS.md`).
Tests: `make check` and a scan of the new files for private data (see HANDOFF: nothing else applies). No application code,
version or package changed.
Deviations: none known beyond the model-name choice above.
Remaining: the owner confirms the open decisions in HANDOFF; V1.4.3 not started.
Approval: none recorded yet.

---

### 2026-12-17, Attribution policy reversed   (agent: Claude Code, Claude Sonnet 5.5)
Prompt (condensed): revert the commit that removed references to AI, coding agents and model names; restore the original handoff and
development documentation; keep the agent/model field and record it accurately when known; do not rewrite history or invent
historical attribution; keep every privacy redaction (school information, personal grades, credentials, student data); from now on
write professional, tool-independent documentation without concealing AI involvement or adding AI branding; remove standing
instructions about hiding AI use from the local instruction file; verify, commit, push; no version bump, application change or beta.

Context: shortly before this, the owner asked for the documents to carry no trace of AI, and a neutral-wording commit (`cdfd9ab`)
did that. This entry supersedes the earlier decision recorded in the handoff-system entry that "the documents contain no tool or
model names (the owner's standing no-attribution rule)": that rule is withdrawn.
Implemented: `cdfd9ab` reverted by a new commit (history untouched); the agent field filled in for the entries above for which
the model is known, and left "not recorded" for the reconstructed history, which was not attributed at the time and is not guessed;
`AGENTS.md` now says commits made with an AI tool carry its co-author trailer; the rule against AI attribution removed from the
local `CLAUDE.md` (untracked, not in the commit) and from the agent's own saved notes. Earlier commits in Git do not carry
attribution lines and are not rewritten. Privacy redactions are unchanged.
Tests: `make check`; a scan of the changed files for private data. Nothing else applies (documentation only).
Deviations / remaining: none known. The model recorded for the 1.4.2.4 sessions is what the session reports now; the work spanned
several context windows and the model in each was not logged separately.
Approval: the owner gave the instruction; nothing further recorded.

---

### 2026-12-17, V1.4.2.5 polish: Antigravity's interrupted session, reviewed and completed   (agents: Google Antigravity, model Gemini 4 Hydrogen High as stated by the owner; then Claude Code, Claude Sonnet 5.5)
Prompt (condensed, owner): Antigravity attempted V1.4.2.5 and exhausted its weekly quota midway through verification, completing
4 of 6 steps and reporting five modified files (+485/-174). Read the handoff documents; locate its changes (uncommitted work or
other worktrees) and preserve them; review the implementation independently for quality, design consistency, maintainability and
regressions; finish what is incomplete without redoing good work; show screenshots of the affected pages and give an honest
assessment; update the handoff and log for both agents; finalize (commit, merge, push, CI, beta ZIP) only after approval; do not
start V1.4.3.
Intended scope (from the owner): polish Schedule, Insights, GPA, History and Settings: responsive controls, GPA alignment, chart
presentation, less explanatory text.

Antigravity's session (not recorded by it in this log; reconstructed from the files): four modified, uncommitted files in the
pre-made worktree `../Nexus-v1.4.2.5` on `feature/v1.4.2.5` (no commits): `styles.js`, `views-grades.js`, `views-schedule.js`,
`views-settings.js`. No version change, no test changes, no docs. Its prompt, plan and the two unfinished steps are not available.

Review findings (rendered with made-up data, before and after, at 1280 and 700 px; extension tests run on its unmodified code first,
all passing):
- Good, kept: GPA page (summary card, aligned course/grade columns, wrapping on narrow widths); Insights (summary strip, two-column
  tables, explanation moved into help icons); History (axis and gridlines, readout line); Schedule and Settings (repeated
  explanatory paragraphs replaced by help icons, controls that reflow on narrow widths, sections with consistent spacing).
- Corrected by Claude Code: (1) a second "Reset all settings" button had been added beside "Erase everything" on Data and privacy,
  duplicating General's and placing two destructive buttons together; removed, heading restored to "Preferences only, or erase".
  The existing unit test had clicked the first reset button it found, so it passed regardless; it now goes to General for the
  reset and asserts the Data screen has no second one. (2) The disclosure that the picture host can see the student's internet
  address had been dropped from the course-picture setting; restored in one sentence. (3) Times rows on Schedule stretched the
  period label and the time fields to opposite edges of a wide window; capped the list width.
- Not changed, noted: the History chart's text is small at narrow widths; the "Point to or focus a reading" line is a placeholder.
- Not done by Antigravity and not claimed: any test additions, Desk tests, e2e and upgrade suites, a version bump.

Implemented: commit 1 (Antigravity's four files, unchanged); commit 2 (the corrections above, one test, this documentation).
Tests: `NexusExtension/scripts/test.sh` all passing (parser 65, sync 240, schedule 47, cal 41, core 501, ui 234, page 153, static,
packaging). Not run: Desk tests, e2e suites, upgrade tests (to run after approval, before the beta).
Deviations: none from the request. Version still 1.4.2.4 until approval.
Owner feedback and approval: none recorded yet; rendered pages sent for review.

Finalization (same day, after the owner's approval of the rendered pages and the instruction to finalize, record the Antigravity
model as Gemini 4 Hydrogen High, and not start 1.4.3): version 1.4.2.5 (manifest 1.9.7, Desk build 19); full battery passed:
extension suites (ui 234, page 153 and the rest), Desk Shared 361 and NexusDesk 4, Release build, `make check`, eight e2e suites,
whatif_layout, 14 upgrade runs from 1.0.2 to 1.4.2.4. Note: the first upgrade pass failed with file-not-found for 12 runs because the
older packages had been moved from the Desktop into `beta-builds/`; rerun from the new location, all passing. Merged
fast-forward to main (`95bb6cb`), pushed; Repository and Extension CI green. Beta ZIP and changelog record added. Worktree and
branch removed. Gaps: the known limitations in HANDOFF; real Chrome/Schoology check is the owner's.

---

### 2026-12-17, V1.4.3 audit and plan   (agent: Claude Code, Claude Sonnet 5.5)
Prompt (condensed): start V1.4.3, a major Desk overhaul and extension integration: redesign Desk (dashboard, navigation, schedule,
tasks, school, projects, inbox, settings; Day Line, course colours, covers, GIFs; grades and insights from extension data; useful
dashboard customisation; native macOS conventions; polished empty/disconnected/populated states); connectivity and shared data
(setup, auto sync, reconnection, offline, audit of assignments, completion, grades, schedules, course identity and time zones;
sync colours and nicknames; safe read-only way to give the Xcode build real extension data); shared themes (two-way active theme,
covers, GIFs, presets saved/edited/duplicated/renamed/deleted/imported/exported across both products, offline and conflict handling,
extensible for a phone app). Work in phases with checkpoints; no concept boards or user guides; owner tests Desk in Xcode;
beta ZIP in `beta-builds/`; do not finalize or distribute without approval. Start with an audit and concise plan, and flag
decisions. Do not silently defer requested features.
Done: read AGENTS.md, HANDOFF, log, DESIGN.md, architecture, integration, sync and sync-design docs, Desk and extension source
layout; wrote `docs/plan-1.4.3.md` with findings, phases and six decisions (grades crossing to Desk, dev-build read-only snapshot,
native theme fidelity, two-way pictures, navigation, sync cadence).
Not done: Desk was not run or screenshotted yet (the visual audit is phase 0 of the plan); no code changed.
Approval: none recorded; awaiting answers.

---

### 2026-12-17, V1.4.3 phase 1 (shared data foundation)   (agent: Claude Code, Claude Sonnet 5.5)
Prompt (condensed): proceed with the plan and all six recommendations with refinements (explicit opt-in, local, one-way grades; native themes
over recolours; discoverable Settings; full Needs attention view; immediate sync with fallback and Sync Now; read-only snapshot for the dev
build and isolated data for two-way tests; pictures deduplicated and never lost); phases with recoverable checkpoints; stop at A, B, C.
Done: branch `feature/v1.4.3` in worktree `Nexus-143`. Sync protocol 3: course looks, active theme, presets as stamped per-field values
(`looksync.js`, `AppearanceValues.swift`, shared `look-sync-vectors.json`); pictures by content in parts (`asset` request, `AssetStore`,
extension `putAsset`/`assetRound`); Desk schema 6; docs (sync.md, integration.md, Desk security.md). `sync.js`'s `absorb` now projects a
value only where it just won, so a restored value is never undone by an older one. Old (protocol 2) peers are neither sent nor accepted
these values (tested both sides). Tests: extension look 60, sync 249, core 501, ui 234, page 153; Desk Shared 372, NexusDesk 4; Desk
Release build. Not run yet: e2e suites, upgrade tests (phase 6 battery).
Not done: grades channel (moved to phase 4 with the screen that uses it, still required); Desk UI (phases 2-6); visual audit and audit doc.
Approval: owner approved the plan; no checkpoint reached yet.


## 2026-12-17: V1.4.3 phases 2-3 (checkpoint A), Claude Sonnet 5.5
- Desk theme engine and shell, Today Day Line hero, Settings window with Appearance tab, Tasks grouped by when, Needs attention view, Schedule opens at the current time.
- Tests: `NexusDesk/scripts/test.sh` passed (Shared 374, Desk 4). Visual checks on made-up demo data only.
- Stopped for the owner's Xcode review (checkpoint A). Nothing merged, versioned or distributed.

## 2026-12-17: V1.4.3 checkpoint A refinement, Claude Sonnet 5.5
- Owner found checkpoint A generic, flat and too rectangular. Reworked Today: Liquid Glass on floating elements only, new Day Line (class names, times, progress pin, tap to focus, tomorrow mode after school), containerless feed with empty sections omitted, Tomorrow and This week rail, ambient course-colour glow.
- Desk tests passed. Checked visually in Nexus Dark, Nexus Light, Paper and the after-school state on made-up data.

## 2026-12-17: V1.4.3 sidebar and dashboard refinement, Claude Sonnet 5.5
- Owner feedback: sidebar generic and oversized; heading too large; Day Line too saturated; floating add bar like a chatbot input and overlapping content; duplicated items and inconsistent counts.
- New sidebar with grouping, course shortcuts in course colours, compact mode; inline capture; one `WorkCounts`; de-duplicated Today lists. Desk tests passed; visual checks in Nexus Dark and Terminal on made-up data.

## 2026-12-17: V1.4.3 checkpoint B (courses, covers, grades), Claude Sonnet 5.5
- Grades channel, opt-in, one way, local: extension `deskShare.grades` setting and card, `gradeshare.js`, `gradesRound`; Desk `GradeShare`, `BridgeHost` `grades`, Settings erase; shared vectors; docs in security.md, sync.md, integration.md.
- Courses overview and course header with covers (stills and GIFs from the asset store), grade panel and sparkline; Today rail in surfaces with a Courses glance; Terminal sidebar truncation fixed.
- Tests: extension all pass (look 74, ui 234), Shared 378, Desk 4. Visual checks in Nexus Dark and Terminal on made-up data. Stopped for the owner's Xcode review (checkpoint B). Nothing merged, versioned or distributed.

## 2026-12-17: V1.4.3 library/web covers, snapshot import, connectivity, presets, Claude Sonnet 5.5
- Owner approved synchronising library and web covers as validated local copies. Built `coverArt` (extension and Desk), snapshot export/import for real-data review on the test build, connection status, 2-minute extension share alarm, preset management in Desk, and a calmer Today (glow, Day Line height, duplicate course info).
- Tests: extension all pass, Shared swift tests pass, Desk build passes. Not run: e2e/upgrade tests, Release build.

## 2026-12-18: V1.4.3 real-data discrepancies, Claude Sonnet 5.5
- Investigated the owner's snapshot with counts only: overdue 30 vs 3, graded work overdue, no colours/covers/grades/time zone. Fixed the overdue rule (graded/handed-in settled; Schoology-sourced work first seen after its deadline is history unless flagged late or missing), kept missing work open, resolved grades and default colours/art in the dashboard for the snapshot and live share, shared the school time zone. Tests: Shared 384, extension all pass. Wrote docs/theme-packs.md.

## 2026-12-18: history rewrite for the co-author trailers, Claude Sonnet 5.5
- Owner-approved (limited rewrite, force-push with lease). Replaced 15 automatic co-author trailers with a plain-text AI acknowledgement; trees, authors and dates verified identical. Old-to-new hashes: docs/history-rewrite-2026-12-18.md. Earlier entries citing old hashes (for example `95bb6cb` is now `dbfe12b`) use the table there. AGENTS.md now says to acknowledge AI help in plain text, not by trailer.

## 2026-12-18: review of cab7534, assessment, Claude Sonnet 5.5
- Traced the independent review's findings in code: all P1 and P2 items confirmed except asset interruption/stale references (partly, needs tests). Assessment and order of work: docs/review-1.4.3-assessment.md. No code changed yet; roadmap updated for the later appearance library.

## 2026-12-18: V1.4.3 Phases 6 and 7 (Claude Sonnet 5.5, Claude Code)

Desk appearance engine (shared `ThemeStyle`, `ThemeEngine.swift`, skins/textures/background/fonts/sizes/reduced motion), `backgroundArt` look value
and `nxBackgroundArt`, sidebar-quiet and Retro contrast fixes with `ThemeContrastTests`, Projects and Needs attention restyle, activity-aware animation.
New `tests/e2e/appearance_sync.py` (22 checks: two-way appearance sync, offline edits, reconnection, account isolation, deletion, background) and
`tests/e2e/all.sh` (live progress, timings, limits). Stale protocol-2 expectations in `desk_sync.py` and `calendar_sync.py` updated to 3.
Full battery and upgrade tests from every beta 1.4.0 to 1.4.2.5 passed. An apparent 47-minute stall was a filtered foreground rerun, not a hang.
`docs/audit-1.4.3.md` written. No version bump, beta, merge or tag.

## 2026-12-18: V1.4.3 second independent review fixes (Claude Sonnet 5.5, Claude Code)

Fixed the six findings on 9d6ef97 (table in `docs/audit-1.4.3.md`): stamped `backgroundArt` with removal, generic per-theme tweak overlay,
per-account picture ownership, 60-theme limit with waiting notice, grade-clear and consent edge cases, snapshot prepare/commit. Regression tests in
`AuditFollowUpTests.swift`, `ThemeTweakTests`, look.test.html; `appearance_sync.py` now 28 checks (background replace/remove/restore/theme switch/offline).
Added a scrim over background pictures, DEBUG env `NEXUSDESK_ART`/`NEXUSDESK_ANIMATED` for resource tests, and `NexusDesk/scripts/live-test.sh`
(isolated Chrome profile + Dev Desk for live sync on real data). Measured CPU/memory with animated covers and background, foreground and hidden.
No version bump, beta, merge or tag.

## 2026-12-18: V1.4.3 third independent review fixes (Claude Sonnet 5.5, Claude Code)

Four targeted corrections (table in `docs/audit-1.4.3.md`): `live-test.sh` fails on build errors and verifies build, bridge and Chrome profile;
grade withdrawal is a durable request independent of linked exchanges (`withdrawGrades`, retry alarm, survives erase-all); saved-theme deletion
records are compacted once stamped, backups tolerate them, the extension counts and later takes in themes beyond 60; pictures are explicitly
shared, owned or unknown. Tests: `AssetOwnershipTests`, `PresetLifecycleTests`, look.test.html (withdrawal, capacity), `appearance_sync.py` section 8.
No version bump, beta, merge or tag.

## 2026-12-19: V1.4.3 look and connect pass after hands-on live testing (Claude Sonnet 5.5, Claude Code)

Owner feedback after live sync worked: Desk felt compact and squished, empty Today was a blank page, sync setup was too long. Desk: type boost
1.14 (`DeskFonts.boost`), panel padding 20, row padding, wider Today rail and content, wider Tasks/Inbox/Plan columns, a real "You're clear for
today" panel (`ClearDay`), larger `DeskEmpty`. Extension: Settings › Nexus Desk is one **Connect** card (permission, link on, restart of the
worker when Chrome needs it, ping, preview, link, first sync, optional grades), a connected status card, and a "More" section for tools;
new background messages `nxNativeReady`, `nxRestart`, `nxConnectPending`. `desk_sync.py` updated (18 checks); first_run, appearance_sync, run and
unit suites pass. DESIGN.md records the decisions. No version bump, beta, merge or tag.

## 2026-12-19: V1.4.3 navigation shell redesign (Claude Sonnet 5.5, Claude Code)

Owner: the larger type made the sidebar bulky. Rebuilt `Sidebar.swift`: `DeskTheme.nav` (unboosted navigation type), `NexusMark` brand header,
26-pt rows, one Courses heading with fold and "All", compact course rows with tooltips, a single footer bar (status dot, Settings, collapse),
resizable 188-300 wide (compact 60). Also fixed the Calendar toolbar (Today and date were collapsing) and the extension's "Open Nexus settings"
link (opens Settings › Nexus Desk). Checked in Nexus Dark, Nexus Light, Retro, Glass and compact mode; tests pass. No version bump, beta, merge or tag.

## 2026-12-19: V1.4.3 assignments on the Calendar time grid (Claude Sonnet 5.5, Claude Code)

Owner: assignments must be visible on the Calendar at their due time. Timed deadlines are now drawn on the Day and Week time grid as outlined
flag blocks whose top edge is the due minute (same lanes as events, completed ones dimmed); the top strip of deadline chips stays as the
at-a-glance row. Not part of the later Calendar overhaul (V1.4.4). No version bump, beta, merge or tag.

## 2026-12-19: V1.4.3 copy cleanup (Claude Sonnet 5.5, Claude Code)

Owner: explanatory and reassurance text under controls is clutter. Removed about 45 captions across the extension (grades what-if and history,
covers, Studio, Settings, schedule, home, tour) and Desk (Settings hints, timetable, day and period editors, quick add, onboarding); trimmed the
Nexus Desk connect, grades and snapshot cards. The statements were merged into one list each: extension Settings › Data and privacy, Desk Settings › Data
("Your data and privacy"). Kept: honest-data labels (scales start as presets), empty and error states, destructive confirmations. Tests pass.

## 2026-12-19: prototype experiments recorded; V1.4.3 final refinement (Claude Sonnet 5.5, Claude Code)

Three disposable browser prototypes (outside the repo) explored Desk's direction; the owner rejected all three as wholes and froze the V1.4.3 design
scope. Findings are in HANDOFF (Roadmap). One targeted refinement of the production Desk, with the extension as the reference: `DayLine.swift` (course
picture behind the Today lead, figure on glass, class-on block shows its cover, hover hint), `CoursesView.swift` (`CoursesGlance` is a grid of
`CourseTile` covers; taller `CourseHeader`), `DashboardView.swift` (content width cap, clear-day picture), `Theme.swift` (`CheckButton` haptic and bounce).
No navigation, feature, storage, sync or theme-contract change. Release verification: see the next entry. No version bump, beta, merge or tag.

Release verification of this state (2026-12-19): Desk tests (Shared 436, Desk 4), extension suites, `make check`, Release build of Desk; real-Chrome
battery run 61, first_run 21, grades 16, history 8, links 11, backup 5, calendar_sync 19, desk_sync 18, appearance_sync 43, all 0 failures; upgrade
test from each of the 21 packaged betas (1.0.2 to 1.4.2.5), all 0 failures. Review of the branch diff: no network calls, no HTML injection, no new
permission or entitlement, no change to stored data or backup format (`nx:look` holds sync stamps only).

## 2026-12-19: V1.4.3 release verification pass (Claude Sonnet 5.5, Claude Code)

- **Time zones.** Cause of the Today date versus week-strip mismatch: the Today header formatted `now` on the Mac's calendar while the week strip, Day Line
  and Schedule use the school's day (`schoolToday`). Reproduced with a debug-only `NEXUSDESK_SCHOOLZONE` and `TZ` (Mac in Auckland, school in Los Angeles,
  02:00: header said Saturday 19, strip highlighted Friday 18). The header, week strip day-matching and Tomorrow now use the school's day; checked with the
  same setup (both Friday December 18). Not changed (known limit, in HANDOFF): Due today and "Today" wording in due dates use the Mac's calendar; Calendar
  views use the Mac's clock.
- **Performance** (Debug check copy, demo data, nothing else running): idle with the window not visible, 0.0-0.2 percent CPU and about 95 MB over 30 s,
  also with animated covers and an animated background set (animation is paused while the app is not active, by design). Animated playback with the window
  frontmost could not be measured: the owner's current Space is full screen, so the window could not be shown. Earlier foreground figures are in the
  2026-12-18 entry. Tiles are stills until pointed at, so at most the hero picture and the class-on block animate.
- **Themes.** Checked Today in Nexus Light, Nexus Dark, Glass and Retro (art, glass figure, tiles, completion with Undo toast). Not checked: Terminal and
  Brutalist, and hover states (cannot be driven in the background).
- **Text cleanup audit.** Compared removed strings of the cleanup commit: consent, erase, privacy and warning statements survive once in Settings › Data and
  privacy (extension) and Settings › Data (Desk); accessibility labels and `.help` text counts are unchanged. One gap fixed: the extension's grade switch lost
  where grades go; it now says "only to the app on this computer, one way. Off by default."
- **Tests on the final state:** Shared 436 and Desk 4, extension suites, `make check`, Release build; real Chrome: run 61, first_run 21, grades 16,
  history 8, links 11, backup 5, calendar_sync 19, desk_sync 18, appearance_sync 43; upgrade from each of the 21 betas (1.0.2 to 1.4.2.5); all 0 failures
  (the full battery ran before the time-zone and text edits; desk_sync, first_run, extension and Desk suites re-run after them).
- **Review of the branch diff:** no network calls, no HTML injection, no new permissions or entitlements, no storage or backup format change.
No version bump, beta, merge or tag.

## 2026-12-19: review corrections to 5471d02 (Claude Sonnet 5.5, Claude Code)

Independent review of 5471d02 found three blockers; all fixed, no other change.
1. **Connect and grade consent** (`views-settings.js`): the choice, yes or no, is applied before the link starts any sync; a failed link restores the earlier choice. Previously only "yes" was written, so reconnecting with the box unchecked could keep sharing. Regression test in `tests/e2e/desk_sync.py`: disconnect, reconnect unchecked, grades setting off and the sent record withdrawn.
2. **Erase everything** (`background.js` `nxEraseAll`): the pending withdrawal is stored, a repeating `nexus-grades` alarm is created before the first attempt, and delivery starts at once (not waited for, so a closed app cannot hold the screen). It survives a closed Desk, worker stop and browser restart (startup and alarm both run `withdrawGrades`). The confirmation now says grades already shared are erased in Desk too, as soon as it can be reached. e2e: app closed (withdrawal and alarm kept, delivered after the app opens) and app open (delivered at once).
3. **Today day boundaries** (Desk): every count and list on Today, the sidebar counts, the Inbox count and the Overdue marks use one school-zone calendar (`AppModel.schoolCalendar`): Overdue, Due today, Tomorrow, the header counts and the clear-day state can no longer gap or overlap. The "today" priority marker is still stamped and read on the Mac's day (Rows sets it). `SchoolDayBoundaryTests` (3 tests): Mac ahead of and behind the school, every 15 minutes either side of the school's midnight across three zones, all-day deadlines. Visual check: Mac in Auckland, school in Los Angeles, 02:00: header, counts, list and week strip all Friday December 18.
Known, unchanged: date wording ("Today, 11:59 PM") shows the Mac's clock and Calendar screens use the Mac's clock; Desk's zone note already says so.
Tests after the corrections: Shared 439 (3 new) and Desk 4; extension suites all pass; `make check` pass; Release build OK; full real-Chrome battery (run 61, first_run 21, grades 16, history 8, links 11, backup 5, calendar_sync 19, desk_sync 25 including the new grade-consent and erase checks, appearance_sync 43) and the upgrade test from every one of the 21 betas: 0 failures. No version bump, merge, package or new branch.

## 2026-12-19: V1.4.3 finalized (Claude Sonnet 5.5, Claude Code)

Owner approved after independent review. `version.json`: public 1.4.3, extension manifest 1.9.7 to 1.9.8, Desk build 19 to 20 (history gained the missing 1.4.2.5 row); `scripts/version.py sync`; What's new entry in the extension; changelog and handoff finalized. Merged `feature/v1.4.3` into `main`; beta package and results recorded in `NexusExtension/CHANGELOG.md`; feature branch and worktree removed. No release, tag or distribution.
Final checks on 1.4.3: `make check`, Shared 439 and Desk 4, extension suites, Release build (1.4.3, build 20), nine real-Chrome scripts and the upgrade test from all 21 betas (0 failures). The first upgrade run used a stale 1.4.2.5 package left in `build/` (all 21 failed on version, correctly); `tests/e2e/all.sh` now uses the package of the version in `version.json` and stops if it is missing.

## 2026-12-22: V1.4.3.1 implementation (Claude Sonnet 5.6, Claude Code), branch feature/v1.4.3.1

- **Chrome profile routing.** Mechanism verified first on an isolated Chrome 159 (`--user-data-dir`, mock keychain): a second launch with
  `--profile-directory` is taken over by the running Chrome, which uses that profile's existing window even when another profile is in front, and
  opens one if none; a cold start goes straight to the profile; an unknown folder silently creates a new profile, so Desk validates against
  `Local State` first. Launch is through LaunchServices with a new instance so arguments are not dropped. Missing, changed (different account, or
  different name when not signed in) or uninstalled: an alert offers Browser Settings, Copy Link, Open in Default Browser or Cancel. Tab reuse was
  not built: not reliably possible per profile. Selection lives in UserDefaults. Tests: `ChromeProfilesTests` (6), `test-browser-routing.py` (9).
  An early test run used `data:` URLs, which go to the Mac's default handler and raised a macOS "no application" pop-up; the test now serves local pages.
- **Sol's report.** The "?" marks were non-interactive spans with a hover tooltip only. Now buttons with a bubble (4 new UI checks).
- **Time zones.** `DueDate.day` defines a deadline's day: the school's day for a time, the written day for a date. It also fixes a 1.4.3 fault where a
  date picked on a Mac ahead of the school could count as the day before. Used by wording, colours, Today, sidebar, Tasks, Courses groups. Timed
  wording is the school's clock, with the zone named when the Mac differs.
- **Polish.** Sidebar tiles and swatches; `ThemeInk` for status colours; panels for window skins; rows focusable and labelled as buttons; Reduce
  Motion cancels animations; removed one stale developer hint; "Set up sync" wording now says Connect.

## 2026-12-22: V1.4.3.1 review follow-up (Claude Sonnet 5.6, Claude Code)

- **Date-only deadlines.** The editor, project and milestone dates, quick capture, rescheduling, repeating tasks and Reminders still made local
  midnight, so a date could move between zones; several readers asked a calendar about the stored instant, which puts a noon-UTC anchor on the
  next day in Auckland. All now use `DueDate.dateOnly`/`start`/`pickerDate`/`repicked`/`setting`. Opening and saving an older value does not
  rewrite it; Reminders compares dates by day. An all-day feed item turned into an event now starts at local midnight like other events.
- Tests: `DateOnlyDeadlineTests` (9), Shared run with TZ India, Seattle, Auckland and UTC.
- Checks: minimum width, Terminal, Brutalist, help bubble. Keyboard: in the background and in front, Tab stays on the text field with macOS
  keyboard navigation off; left for the owner.


## 2026-12-22: V1.4.4 and Nexus Mobile investigation (Claude Opus 5.6, Claude Code)

Owner's request: prepare V1.4.4 and Nexus Mobile overnight; investigate, no production changes, no merge, version, package or push. Result: planning
documents in `docs/planning-1.4.4/` (uncommitted, not approved) and isolated experiments with invented data outside the repository.
- **Found (reproduced on a copy):** Desk events shift with the Mac's zone, skipped repeats return, and a drag then sends the shifted time; Desk's grid is an
  hour off on clock-change days; three extension drag faults at midnight, overnight and the bottom of a day.
- **Shown:** NexusCore unmodified on an iOS simulator (463 tests, 0 failures, 1 skipped); the extension's readers and grade engines unmodified in an iOS app
  against an invented school, with two separate accounts; three simulated devices converge with today's protocol over encrypted files.
- **Proposed, not decided:** native app with web fallback; CloudKit with a folder fallback; widgets moved out of V1.4.4; Mobile before V1.4.5.
- **V1.4.3.1:** Chrome battery and upgrades from 22 betas at `cd9c44e`: 915 checks, 0 failures. Not merged: this request said not to.
- **Correction:** the earlier claim that the core tests passed in Seattle time at `fd00244` was wrong; one test failed and the output filter hid it. Fixed in
  `7094589`; 458 pass in 8 zones.
- Not tested: a real phone, a real Schoology page or sign-in, CloudKit, background refresh.

## 2026-12-23: V1.4.3.1 merged and packaged (Claude Opus 5.6, Claude Code)

Owner approved. Merged `feature/v1.4.3.1` as `64d05b9`; its code is identical to `cd9c44e`, which passed the full battery and 22 upgrades (915 checks). Repeated
on the merge: extension suites, `make check`, Shared 458 with the Mac on Seattle time (the formerly hidden failure, read from the unfiltered log), and upgrades
from 1.4.3, 1.4.2.5 and 1.0.2 with the packaged file. Package record in `NexusExtension/CHANGELOG.md`. HANDOFF condensed: the 1.4.3 phase notes are in this log.

## 2026-12-23: V1.4.4 calendar (Claude Opus 5.6, Claude Code)

Owner approved the calendar specification and asked for the implementation, unattended, without merging, versioning or packaging.
- **Reproduced first:** `EventTravelTests` failed 27 checks in 6 tests on the old code. Then fixed: events that moved with the Mac's zone; deleted repeats that
  came back; shifted times sent to the extension; all-day events losing their last day; "this and following" doubling the split day; "all events"
  reviving deleted repeats (extension); the editor opening a repeat on the series' first date; busy time counting only the first repeat; the grid an hour off
  on clock-change days; extension drags at midnight, overnight and the bottom of a day.
- **How:** an event keeps the time it was written with (`EventItem.wall`); moments are derived. Schema 7, a copy kept first, uncertain times asked about once.
  One edit rule (`EventSeries`) and one drag rule (`CalendarDrag`) for both products, pinned by new vectors.
- **Desk's Calendar** rebuilt on it. **Found by a real pointer in Chrome:** a quick pull of an edge, a redraw or Escape spoiled a drag. **Found by drawing a
  very busy week:** several things due at one minute were unreadable; they now share a mark. The empty agenda sat off-centre.
- **Convergence:** three devices in three zones agree after partial, shuffled and repeated exchange (12 seeds), reopened in London.
- **Correction:** `appearance_sync` was reported as passed when only its wrapper had exited 0. Run again alone: 43 checks, 0 failures.
- **Mobile lab** (outside the repository): see `docs/planning-1.4.4/experiments.md`.
- **Later the same day:** upgrades from all 27 beta packages to the branch, 27 of 27, 0 failures. **Found by CI only:** Desk did not compile with GitHub's
  older Xcode ("unable to type-check in reasonable time", `CalendarGrid`, `CalendarMonth`); the first CI run had been cancelled for lack of a Mac runner,
  so this showed only when it was run again. Split into named parts (1.5 s to under 0.1 s here); Desk tests, 479 shared tests and a release build pass.
- **The checks left for a hand are now a script** (`calendar-check.sh`): Desk is sent pointer, key, swipe, drop and right-click events in its own window, without being brought to
  the front. **Found by it and fixed:** in the strip above the hours a day with little on it took a drop only at its top. Early failures were the script's (a window
  that is not in front swallows clicks; columns lie beside the sidebar), not Desk's.

## 2026-12-23: Nexus Mobile, first alpha (Claude Opus 5.6, Claude Code)

Owner asked for a real native app, unattended, without merging or releasing.
- **Decisions:** four tabs with Tasks rather than "Work"; one folder, database, web session and keychain set per account; one `SchoolSource` protocol so a reading can come from
  the web session, the calendar link or, one day, an API; the extension's page readers bundled unchanged; device exchange as sealed files over a replaceable transport,
  a folder first; the project generated by XcodeGen; no copy of cookies and no disguise when a sign-in refuses apps.
- **Core:** `WorkList` (one list of tasks and schoolwork), `TaskSync` (tasks shared field by field; the next of a repeating task has the same id on every device),
  `DeviceExchange` and `FolderTransport`.
- **Found by looking and by tests, and fixed:** the add sheet jumped when the keyboard came up, so "Add" was missed; buttons in settings looked like text; own tasks wore a blue that read as a
  course; rows repeated the day in their heading; rows showed between the add bar and the tab bar; Retro's calendar was unreadable on its page colour; class times were cut
  off and ticks overlapped titles at the largest text; on its side the calendar had no room for hours; Today did not say its times were the school's while travelling;
  switching accounts during an exchange could have put a picture in the other account's folder;
  opened attachments and exported backups outlived a removed account; in the month, a swipe below the grid did nothing, and one across a row opened its event.
- **Test runs that failed first:** the first full run on three phones at once had 3 failures (the month swipe above, a real defect; two where a touch landed while the
  keyboard moved, now waited for). The second had 1 failure (the same swipe, not yet fixed) and one group cut off at its time limit: XCTest waited 60 s again and again
  for "animations complete" with the app idle, and went on doing so in newly launched copies. Not explained; it has not come back in a new session.
- **Measured** (simulator, release build): 35 MB, about 0.5% of one core at rest; a moving cover costs nothing measurable. Not a phone's battery.
- **Not shown:** anything on a real phone, a real sign-in, iCloud. See `docs/mobile.md`.

## 2026-12-23 and 24: review corrections, Desk in the exchange, Mobile's missing parts, the extension on iPhone (Claude Opus 5.6, Claude Code)

Owner's brief: finish V1.4.4's checks, correct an outside review of `42413f9`, then everything that needs no phone; V1.5.0 is the target, not to be released early.
- **Review:** all five suspected defects were real. Nine tests showed them before the fixes. The audit around them found more: another device's grades replaced one's own history; a device that
  does not share grades blanked scores; an unreadable consent file read as "never agreed"; an incomplete reading passed as complete; a reading overtaken by an account switch ended
  the new account's; turning grade reading off erased its history without asking; a withdrawal in the extension did not reach the phone.
- **Desk** has Settings › Other Devices. Real Chrome with the extension, Desk and a simulator exchanged work, marks, looks and grades both ways, and a withdrawal.
- **Mobile:** reminders, class times, GPA and what if (the extension's `gpa.js`), complete backups with restore, an append-only grade record, a request for background refresh.
- **The extension on iPhone:** one Safari build generated from the unchanged source runs in Safari and, through `WKWebExtension`, in an app. It does not run on a page kept on the Home Screen.
  Schoology's app accepts only `/mobile/go`, so there is no handing over of assignments.
- **Failures on the way that were the tests':** typing before the keyboard was up; Safari keeping a sign-in and an extension's data between runs; the scanner rightly refusing an invented school without https.
  The Mac slept during one run, which made it look hung.
- **Not shown:** anything on a real phone, a real sign-in, a real Schoology page on a phone, iCloud, a delivered reminder, background refresh.

## 2026-12-24: V1.4.4 finished and merged (Claude Opus 5.6, Claude Code)

Owner decided the version tracks (Desk and Mobile share one from 1.5.0; the extensions keep theirs; Mobile 0.x until finished) and approved merging, packaging and cleaning up
once the branch's own CI passed and the calendar checks were complete.
- **Apple Calendar, for real:** Nexus Desk Dev, allowed by the owner, saved, moved, repeated and deleted events in a calendar of its own, removed afterwards. The Mac had no local
  calendars, so the owner allowed one in iCloud for that minute. The first runs failed twice on "this and following": the check read through a store just opened, which does
  not know a brand new iCloud calendar for a moment. The app's own store had all five dates throughout. The check now waits; no defect in Desk.
- **Checkpoint:** everything in HANDOFF, "Tests". `history` and `links` first failed because two scripts wanted the same port at once; run alone, both pass.
- **CI:** two runs lost a job because GitHub had no free Mac (0 steps ran). The job was run again until it had really run.

## 2026-12-24, evening: whose grades are whose, and the first session on a real iPhone (Claude Opus 5.6, Claude Code)

Owner's brief: check whether scores received from another device are passed on as one's own, fix it, then put the phone before new features. The owner did every sign-in, trust and permission.
- **The suspicion was right.** B passed on A's scores as B's own, so A's withdrawal did not reach C, and a received score could replace one's own. A score now says who read it, and only its reader
  shares it. Five tests, three devices.
- **Real phone** (18 Pro Max, iOS 27.3, free Apple Account): sign-in through Google works in both apps, and the extension works in Safari. What only the real school showed:
  - Schoology serves a desktop page, shrunk until unreadable; the app also stayed on it after signing in. Both fixed.
  - Reading every folder at once ran out of time and kept nothing. Now what is coming up first, then rounds, each kept.
  - Most courses had no grade and graded work was called late, because the report numbers courses differently. The extension's own matching is now used.
  - Class names in the calendar had too little contrast (2 of 21 touch tests). Fixed, rechecked in the simulator only.
  - A sign-in ends when the app is fully closed. The agent had first said it would be kept; it was wrong.
- **By test on the owner's own copy:** a theme kept after closing; a reminder delivered on time; its tasks removed afterwards.
- **A mistake:** a test turned airplane mode on, which cut the Mac's link before it could turn it off. It stayed on about a minute until a second test put it back. That test is gone; offline is checked by hand.
- **Not shown:** see HANDOFF, "Not tried on a real phone". The owner's word on grades was "I think it looks good", not a comparison.

## 2026-12-24, night: signing in, finding a school, setup from the Mac, and an audit (Claude Opus 5.6, Claude Code)

Owner's brief: make both phone apps usable every day, fix first run and signing in, review the code of the last days. The phone was not available, so everything here is from simulators.
- **Why a sign-in did not last,** in two parts. Ours: every sign-in made a new web store, so Google had forgotten the person too, and a page on the way through a sign-in service was read as "signed out".
  Theirs: Schoology's session appears to be one that ends with the browser, and it asks Google to show the choice of account every time. The first is fixed; the second is one touch and stays.
- **School search:** Schoology's own sign-in page has one that answers without an account. Used for what a student types, nothing else. There is no official directory.
- **Audit:** `docs/audit-mobile-alpha.md`. The worst: a restore that could end half done, a backup that could go into another person's account, and a script that could erase the owner's copy.
- **Mistakes on the way.** 51 pictures of a browser test were committed for a minute, not pushed, and taken out. The first fix for a time limit that did not work let one question to a page cancel another, so nothing was read after signing in; the tests found it. The code of a
  used setup could not be stored and ended the app. A test server was reset by hand while a test used it, and a test script was edited while it ran; both runs were thrown away and repeated. Three simulators
  with builds beside them were too much for the Mac and looked like failures; the limits were raised, not the checks lowered.
- **Not shown:** anything of this on a real phone, or against a real school's pages.

## 2026-12-25, night: the second session on the real phone (Claude Opus 5.6, Claude Code)

- **The sign-in was still broken, and the cause was ours.** After one touch the app said it was signed in, but the reading that followed was not, and nothing had been saved since the evening before. Schoology's
  session is a cookie without a date. WebKit keeps it only while something holds the store, and every page made and dropped its own. Yesterday's entry blames Schoology for this; that was mostly wrong. What is
  left of it: one touch after the app was fully closed. The invented school passed because it signs in by itself.
- With the store held: three readings in a row on the owner's phone, all saved. Same fix in Enhanced Schoology.
- Real files had their name twice; tidied where Desk and Mobile both read.
- The sign-in report listed no cookies because it asked a store no page had used. Fixed.
- After a failed run Xcode copied the phone's diagnostics to the Mac. Deleted, and turned off in `device.sh`.
- The owner allowed screenshots and use of both apps for this session. No password was typed, nothing was sent or handed in. Pictures and copies were deleted.

## 2026-12-25, morning: one student on three devices (Claude Opus 5.6, Claude Code)

Owner's brief: finish the link between Mac and phone and prove it with real data, settle the findings of an independent review, find out whether the two phone apps should be one, let the extension on the phone share, close
gaps in Mobile. The owner allowed use of the Nexus apps on their phone and a development Desk beside the released one.
- **Real data showed what invented data had not.** Minutes after the phone and Desk Dev were joined, 230 of 241 deadlines had moved: the phone had been signed in abroad and took that place for the school's zone. The owner's real Desk was not
  part of it. Times now travel as the school wrote them. Compared one by one afterwards.
- **The review's findings were right** and are fixed (`docs/audit-mobile-alpha.md`, third round). The setup code no longer holds the key.
- **One app is possible.** Tried, not argued: `docs/mobile-one-app.md`. Two apps remain until the owner decides.
- **Safari, Enhanced Schoology and Nexus Mobile** now share one store through the code that answers Chrome on a Mac. Apple's App Group could not be registered from the command line for the real phone, so there it is not tried.
- **Projects, notes and a search that finds everything** on the phone; both travel to Desk.
- **Found late, by trying a change in each direction on the real devices:** an open Nexus Mobile never looked for the Mac's changes, a change made just before leaving waited, and every exchange uploaded the whole file again. The simulator tests
  had opened the app anew each time and so hid the first two.
- **Mistakes on the way.** Tapping a course picture had done nothing for two days while its test passed, because the test never looked at the picture. A comparison of builds was made while three simulators ran; the Mac was overloaded and two runs
  had to be repeated. A cable came loose in the middle of a test on the phone; the theme it had changed was put back from the Mac.

## 2026-12-25, midday: school breaks, and the appearance library in every product (Claude Opus 5.6, Claude Code)

- Breaks, short days, cancelled classes and school calendars on phone, Mac and extension; the extension's grades kept apart from the app's.
- 48 drawn, moving artworks and 32 themes; Themes, Artwork and My Library in the extension, on the phone and on the Mac. `docs/appearance-library.md` says how they are made and why there is no GIF search.
- **Found by the phone's first test:** a grid of thumbnails decoded in Swift tasks used every thread the picture decoder waits for, and nothing arrived again. One queue now, with a test that asks for all of them at once.
- Moving pictures went on playing behind the sign-in sheet; they stop now.
- **Mistakes on the way.** The combined app was tested with an extension built for the real Schoology and failed everywhere; the script refuses that now. `device.sh check` said the phone answered from remembered details; it asks the phone now.

## 2026-12-25, evening: outside the app, and everyday work (Claude Opus 5.6, Claude Code)

- Focus timer, widgets, Live Activities, Shortcuts, links, quiet hours and alert buttons on iPhone and iPad; the timer, widgets, links and the same reminders on the Mac. `docs/outside-the-app.md`.
- iPad: the day beside the work, work beside its list, keyboard shortcuts.
- Quick add understands repeats and courses. Several pieces of work at once on the phone, taken back with one Undo.
- **Found on the way:** choosing any text for the menu bar has frozen Desk since that option exists. A TimelineView in a menu bar label sizes itself for ever. Met because the new timer did the same; tried
  on the old option and found the same there. Fixed, with a run that shows whether the app lives (`NEXUSDESK_MENU=deadline`).
- The combined app stopped compiling over two types with one name, seen only because it was built before the commit.
- **Tests of the day:** full phone suite: 88 passed and 2 failed of 90. One failure (a sign-in while other builds overloaded the Mac) passed when run again alone. The other was a test that pressed "the first button of the bar", which is now
  the timer; it names its button now. Alone and again: work, focus, accessibility, iPad. Combined app 4 of 4; three devices 22 of 22; Chrome with Desk 87 of 87; shared core 580.
- **Not explained:** once, the combined app kept XCTest waiting for an animation to end during sign-in. Three later runs, one with a sampler waiting for it, were quiet. Seen only while the Mac was overloaded.
- **GitHub had been red for this branch** (a repository check and a line an older Swift could not read) while everything passed here. Both fixed.
- The class countdown was watched on the Lock Screen: it goes on to the next class by itself, once.

## 2026-12-25, night: one app instead of two (Claude Opus 5.6, Claude Code)

The owner chose one app. Joined before anything new was built: one reader, one answer about grades, one record of them; and moving over from both apps. `docs/mobile-one-app.md`.
- **The school is asked once.** The app hands what it read to the extension inside it. Counted at the invented school, not assumed.
- **A copy of the owner's real phone data** was opened by the combined app in a simulator and compared value by value: nothing lost. The copy in the simulator was removed after.
- **Found by the upgrade check:** an extension that joins Nexus for the first time sent "system", the theme everybody starts with, as if it had been chosen, stamped now, and so replaced the theme chosen in Nexus. It concerned
  every product, also Chrome with Desk. It is no longer sent; a theme somebody chose still is.
- **Found by the audit of the last days' work:** a device whose clock had once been ahead was not heard again until that time came; snoozed alerts came back or were doubled; the app and the older apps shared one folder for widgets; widget
  contents were readable on a locked phone; large moving pictures were refused rather than made smaller; a picture being saved could go to the account chosen meanwhile. All fixed, with tests. Nothing found wrong in school breaks.
- **An extension asked often enough never answered:** each request put its work off again. Only seen because the combined app asks often.
- iOS 18.4 for every target; three iPads that have iOS 17 or 18.0 as their last cannot run it (`docs/mobile.md`).
- **Everyday use:** quick add, search, swipes, several at once, undo, notes and timer were there already on the phone. Missing was dragging: own tasks can be dropped on a day of the week strip or the month. School's deadlines stay where the school put them.
- **Library:** six pictures looked poor when looked at and were drawn again; sections by style, larger pictures, arrows to the next one. Phone and Desk.
- **Mistakes on the way.** A setting meant to halve the app for the phone changed nothing and was taken out. Two browser checks run at once met on one port; run again one after the other. A debug picture of Desk's settings had been photographing the menu
  bar icon.
- **The rare minute of waiting in touch tests is not the app.** It came back on a quiet Mac, about once in twenty openings of the sign-in page. Caught with a debugger while it waited: no layer of any window had an animation, and the app used no processor time.
  XCTest had missed that an animation was over. Two guesses at a cause in the app (the artwork's film, the loading wheel) were tried or checked and were wrong; nothing was changed for them. Such a run passes, but needs a longer limit.
- **Tests of the night:** shared core 591 in each of four time zones; phone suite 91, of which 2 failed at first and passed when run again (one read a field while it was still being typed into, now waits; the other was an error from inside Apple's
  frameworks, not seen again in three rounds); combined app 6 of 6; upgrade of Nexus Mobile to the combined app, no value lost; Enhanced Schoology 5 of 5; iPad 1 of 1; three devices 22 of 22; real Chrome 10 of 10 scripts, upgrades from 1.3.6, 1.3.8, 1.4.3, 1.4.3.1 and 1.4.4;
  Desk's own checks. The browser check for looks and presets once ran out of its time and was run again whole: 43 of 43.
- GitHub's first Mobile run found what this Mac could not: the root view of the combined app was too long an expression for Xcode 26. Split.

## 2026-12-25, late evening: trouble on purpose, and every theme looked at (Claude Opus 5.6, Claude Code)

The owner was out and the phone out of reach; everything here is simulators, this Mac and invented data.
- **GitHub:** Desk uses one Mac instead of two, the Mobile branch is checked, and a last job says whether the code failed (red) or no Mac was free (grey). Most of the "failures" the owner had asked about were the second.
- **Students' walk through all products:** fixes to small screens, repeated words, empty headings, search and bookmarks; no redesign.
- **A crash, found by answering a reminder with the app closed.** Everything else found under stress is in the table of `docs/audit-mobile-alpha.md`: ended in the middle, no signal, signed out in the middle, no permission, a full phone.
- **All 48 artworks and 32 themes looked at**, on the pages they are used on. Only Moon Village was drawn again. Several dark or glassy themes had fields that could hardly be read in the browser; a test now reads them in every theme.
- **For the phone:** `docs/phone-session.md` is the one list of what is left to try, and `scripts/device.sh groups` opens Xcode with the right identity: the ordinary project would have registered a group nobody uses.
- `HANDOFF.md` was rewritten: what belongs to history was taken out, and statements that had become wrong (widgets not built, one app undecided).
- **Mistakes on the way.** Two new tests were wrong before the app was: one pulled the sheet closed by scrolling, one expected a permission question that iOS asks only once.
- **Tests of the late evening:** shared core 592 in each of four time zones; phone suite 98 touch and unit tests and 3 for a pair of phones, of which 1 failed at first (a task dragged to another day, on an overloaded Mac): repeated alone six times, five passed and one ran out of time before
  its end, the drop itself did not fail again; combined app 10 of 11, the eleventh ("told not to notify") passed earlier the same evening and was not repeated. Two of them failed at first: one waited six seconds for a sign-out on a busy Mac and passed when repeated; one left the
  app before its first reading was over, and now waits for it. Three devices 22 of 22; real Chrome 10 of 10 scripts; upgrades from 1.4.4 and 1.3.8; Desk's own checks and a Release build.

## 2026-12-25 to 26, night: versions put right, the real phone, app icons (Claude Opus 5.6, Claude Code)

- **Versions.** Two tracks: the extension on its own (1.4.6), Mac and phone together towards 1.5.0 with one build counter. Milestones were named afterwards from the commits and say so; none was a release (`docs/versioning.md`).
- **The real phone, build 24 to 35.** App Group registered and signed. The first reading at the real school showed one course of seven: winter break had left six without work. It shows all after one page now.
  A reading ended by an update waited half an hour before it went on, and a faster pace made Schoology ask for a pause that was shown as a failure: both fixed. In the end 249 of 249 assignments, compared by value with the older app.
- **Descriptions.** The phone's own record said "incomplete": 81 descriptions had seemingly been removed at once, and the rule against believing that had held. Behind it, at that school hardly any assignment page's description was recognised, in Chrome either, and only the first words were kept.
  The first repair (build 29) helped with some; the phone then showed the cause: an empty element of the same class stands before the real one. With builds 30 to 32: 208 whole, 38 with nothing on the page either, 6 that cannot be opened from their folder. No description became shorter.
- **Account and lock screen.** A reminder answered after another account was opened could still be put off for an hour in the wrong account, and the class countdown stayed until the app was next opened: fixed. Next Class told the schedule on a locked phone, and a widget's tick worked there: both ask for the phone to be unlocked.
- **Icons.** 44 drawn, 40 kept, all looked at in six looks. The first build was 219 MB larger; Apple's flattened copies cannot be left out, so four were dropped and the rest made as small as they get.
- **The drag that failed now and then** was the test's: it took hold while the screen was still moving. 36 drags of 36 worked with three simulators running, before the test was changed.
- **The move, for real.** The backups of both older apps went into Nexus One, each twice: all shared values, tasks, the timetable, assignments and grade readings equal by value, none lost, none doubled. A page of the second app could not be scrolled from here, so its file was made by the extension's own code from a copy of its storage.
- **Phone and Mac, both ways** (builds 32 to 35, with Nexus Desk Dev over iCloud Drive). Joined in seconds; add, tick, delete, theme, grades on and off. Three defects no simulator had shown:
  - the Mac's changes did not reach an open phone in five minutes; with the folder watched, 13 seconds;
  - withdrawing the phone's grades emptied 37 of the Mac's **own** scores, those from a version that did not note when they were read. They were on the test copy only, and in its backups. Every released Desk has such scores;
  - pressing "Complete" on a Desk row with VoiceOver opened the editor instead (since V1.4.3.1).
- **Desk stayed light** on a dark Mac after a light theme had been tried. Now it follows again.
- **Also fixed on the phone:** an assignment's page opened as the school's page for a desk; the focus bar covered the button below it; Settings offered to read Schoology when signed out; an older backup put back left short descriptions.
- **iPhone Mirroring** gave taps for most of the night, never scrolling, typing or holding, and in the end no taps either. What needs those is left to the owner in `docs/phone-session.md`.
- **GitHub's extension run** failed once because its browser quit after some seconds, and the script read the page's own source as "1 failure". It reads only results now, and runs a page that was not finished once more, saying so.
- **GitHub's Desk run** found that `NexusMobile/Config/Icons.xcconfig` was ignored by Git, so a fresh copy of the repository could not make the phone project. Added, and checked from an exported copy.
- **Mistakes on the way.** The browser checks were run at once and met on one port, again; run one after the other they passed. A flag for the open settings outlived a change of account; the combined app's test found it.

## 2026-12-26, morning: Mobile 0.6.1, extension 1.4.7, build 36 (Claude Opus 5.6, Claude Code)

Brief: the timer off Today and simpler, a searchable time zone, a visual pass without redesign, what is left of the phone's results.

- **Focus timer.** No button on Today. A small sheet on the phone, a small window on the Mac that fits what it holds: what, the time, five lengths, Start. The moving background is off until chosen under "…"; five more minutes is there too.
- **School time zone.** The list of some 400 identifiers is gone. One table for all three products (418 places, 131 older names) is made by a script from the system's own zone data; phone, Mac and extension search it with the same answers, checked by one file of examples.
  City, state, country, PST, CST (Chicago and Shanghai both), GMT+5:30; rows show the time there now, summer time included. The choice is shared (`app:look`, `zone`); a guess never is. An older version leaves the unknown value alone.
- **One picture moves at a time.** Phone and Mac already did so. In the extension, pictures of a student's own all played at once: they wait for the pointer now, as the built-in ones did. Settings has Always and Never.
- **Looked at on every main screen, and changed:** the picture on the phone's Today opens its card, with "2 earlier" above it; course icons stand by the name, not on the picture; equal round buttons under an assignment; no bare "Due" in the calendar's list; less empty space under the extension's Day Line; fewer words in the Mac's settings.
- **The real phone's results** were read again: nothing confirmed was open but six descriptions on assessment pages drawn by a script, which cannot be read from the page.
- **Signed out, now and then, though signed in.** A test had failed once on GitHub and once here with nobody at home. WebKit gives a page's address as soon as it is asked for, while the page before it still stands; after a sign-in that passes through another site
  (Google schools do) the phone asked the wrong page who was there. It waits for the page now. A test with a slow first page failed every time before, and passes. How often it happened to anybody is not known.
- **Signing out** said so only after WebKit had erased the session, which can take many seconds, and then of whichever account was open. It says so at once.
- **Two checks that let failures through:** `check-repo.sh` passed over a failing version test, and `tests/e2e/run.py` ended as a success whatever it found. Both fail now.
- **Too much at once.** Shared tests in four zones, Chrome, a Release build and three simulators together brought the Mac to a load over 200; a page reload, a rail's width and a typed password then failed by time. The browser run was stopped and done again alone.
- **Checked:** shared core 598 in each of four time zones; extension pages, real Chrome 62 and every other browser check, upgrades from 1.4.4, 1.4.3.1, 1.4.2 (30 each) and 1.3.8 (38), all without failure; Desk's tests and a Release build; the phone's suite, whose failures under load were
  each run again alone after the repairs; 47 unit tests; the combined app's twelve; phone, Mac and Chrome together 22; both upgrades from build 35, value by value. Not on the real phone: it keeps build 35, because installing ends its sign-in and the owner was asleep.

## 2026-12-27: Mobile 0.6.2, build 37 (Claude Opus 5.6, Claude Code)

Brief: reliability first (0.6.2), then the complete Schoology (0.7.0), then the folders.

- **On the owner's phone** (build 36, installed over 35 after a copy of the app's data): 453 records before and after, equal but for one sync time and the mark that a time zone was guessed; the 19 grade readings kept; signed in again with one touch, no password; seven courses with grades.
  A reminder came once and to the second with the app in the background. Links from outside fill in a new task, "today 11:24pm" read in the school's time. The first two tries at the reminder proved nothing: finishing the task removes its reminder before the app has noted it. The third left the task open.
- **Found on the phone, fixed:** the empty space between a title and its date did nothing when touched, in every list since the first version. Tests had touched the middle of rows whose words happened to reach it. Schoology's own header took a third of the screen inside the app: it is away, its places are in the app's menu
  (groups, resources, calendar, recent activity, profile), and "Schoology's own menu" brings it back. A field in Shortcuts was called "AppPlace".
- **A page survey for developers** (`nexus://shapes`, debug builds): the structure of the school's pages, never their words, kept in the app's own folder. Its results stay out of the repository.
- **Checked:** the six task tests, the course tests and five of the combined app's, on two simulators and with the first of the 0.7.0 work already in the tree; the files of 0.6.2 alone were built, not tested apart. The whole suite and the upgrade checks run with 0.7.0. Build 37 has not been on the phone yet.
  Still open there: `docs/phone-session.md`.

## 2026-12-27, afternoon: Mobile 0.7.0, build 38 (Claude Opus 5.6, Claude Code)

Brief: a course page that is a workspace, and everything a student needs so that the official app can go.

- **Looked first at what there is.** 40 pages of one real school were looked at for their structure, never their words; the result, feature by feature, is `schoology-coverage.md`: native, inside Nexus, or not here.
- **The course page is new.** Materials and Grades, what is pinned, and More; the bar stays while the page moves. Materials: every folder level, in the school's order and colours, files, links, pages, tools, tests, discussions, with score and state of work. Grades: periods, categories with weights, every score, teacher's comment,
  what-if with the extension's own engine, history. Updates and members are native; whatever else the school's course menu holds opens inside Nexus. Sections are pinned and ordered once for all courses.
- **Nothing incomplete in silence.** Unknown rows are counted and lead to the page; a text cut by Schoology's lists is read whole from the assignment's own page, or says that there is more.
- **Handing in** has a row with a name on the assignment. It was an icon that looked like Share.
- **Second semester.** A class that goes on under a new number was one course with two numbers, and the first in the order of letters won: the page, and since 1.4 the grade on Desk too, would have been last semester's. The newest leads now, the earlier one is in the menu. Found by reading, before any student met it.
- **Folders:** `workspace.md` is the rule; what moved is listed there. `make tidy`.
- **Settings that shut by themselves.** The upgrade check failed once: right after a change of account the settings opened, closed again, and their button did nothing from then on. Its video shows it. iOS drops a sheet asked for while the last one is still leaving, and the flag stayed on.
  The button now waits until the old sheet is gone and asks anew. **Seen once, never made to happen on purpose:** eight changes of account in a row pass with the old code as well as the new. They are a test now.
- **The minute in which nothing happens, again.** Counted over all logs kept: until today 13 waits, always after a menu or the keyboard had left, and two starts of the app that waited at *every* touch, from choosing the school on. Two simulators did so at different times, so it is not the Mac's load.
  72 openings of that page, half of them with the keyboard left to itself, gave no wait, so neither way is shown to be better and the app was not changed. The tests throw such a start away, once, and the log says so.
- **Mistakes on the way.** Updates and members first never loaded: the work was hung on a view with nothing in it, which SwiftUI does not run. A test for the settings first "proved" the fault by choosing the account that was open already.
- **Checked:** shared core 607 in each of four time zones; the phone's suites (24, 15 and 7 touch tests, 49 unit tests), those touched by later changes run again; the combined app's 13; two phones joining; phone, Mac and Chrome together 22 of 22 (a first run failed three by its own time limit, now as long as the others'); the upgrade from build 36, 17 of 17 by value, grade history included; Desk's tests; accessibility audits light and dark, largest text.
  Two runs ended by time in the waits described above; what was cut off passed in a second run. **Not on the real phone yet:** the course page has seen real pages only as structure, and nothing was ever handed in.

## 2026-12-27, evening: Mobile 0.7.1, build 39, and extension 1.4.8 (Claude Opus 5.6, Claude Code)

The first hour of the new course page on the owner's phone and real school. 485 records and 19 grade readings were compared by value before and after installing 0.7.0: equal but for two time stamps.

- **What was right at once:** seven courses with 91 folder pages, 249 pieces of work, 232 graded rows and 22 comments, no row unread; updates and members, whose real pages had never been seen; files in Quick Look.
- **One course showed another's folders.** A course opened over a course (a class on Today or in the calendar, "Open course", a link) was the same screen to SwiftUI and kept the first one's page, section and what-if. Every such screen has its own identity now, and so have assignments and folders.
  The sample gave every course the same folders, so no test could see it; they differ now. The first test used `app.open(url)`, which starts the app anew and proves nothing; the one kept goes by "Open course" and fails without the change.
- **152 of 252 pieces of work said "This is no longer here".** Past work nobody ticked is put away after a while and was in no list the page looked at. It opens again, and a course's Assignments and the search find it.
- **What-if said nothing about its limits.** Typing the same scores again gives another grade in two of six courses (1.3 and 2.8 points): the teacher drops or weighs scores and the report does not show it. The extension says so; now the phone does, by the same half point.
- **"You need permission."** 96 of the 108 links in the work read here lead to Google, and iOS gave them to the Docs app with the owner's own account. The school's Google documents open inside Nexus, where the school's account is signed in.
- **Dark on dark (extension, so in Chrome too).** On a group's page no post could be read with a dark theme: the hairline between two columns is a background picture, and words above pictures were left alone. Small repeated or single pictures count as decoration now; photographs do not.
- **Small:** closing a file closes the empty page behind it; an attachment's long title no longer touches the edge; dates of grades and folders are written as everywhere else; "No open work" says it once.
- `nexus://shapes/tab` (debug builds) lists what is still light, dark on dark or off the side on the page that is open: elements and sizes, never words.
- **Owner's phone put back:** reminders off, the four test tasks deleted, the Nexus icon.
- **Checked:** the phone's unit tests (50), course, work, state and school-account touch tests (one group ran out of time and its rest was run again); shared core; the extension's own checks and its real-Chrome run (62) and the update from 1.4.4 (30, by value). A run beside another test browser reported four failures; alone it has none.
  The combined app's own suite, the upgrade check and the three-device chain were not repeated: nothing stored or shared changed. **Still open on the phone:** Safari's extension, widgets, Siri, the camera code, classes in the island, a night, airplane mode; nothing was handed in or sent.

## 2026-12-27, night: Mobile 0.7.2, build 40 (Claude Opus 5.6, Claude Code)

Two concerns of an independent review, both right, and the failing run on GitHub. No new features.

- **A session that names nobody was taken for the open account's.** `CoursePages` asked the school who is signed in and let an empty or missing answer pass. The page has to name the account now, and not only the first one: every answer is checked, because somebody else may sign in where the page that asks is still open.
  Parts of a page (updates, members) carry no name; for those the school's first page is asked in the same breath. The full reading always required a name.
- **Grades on their way came back after they had been taken back.** Turning off "read my grades" erased the kept grade pages, and a page still loading was then written again. Each request now carries whom it is for and under which permission; both are asked again at the moment of keeping. Off and on again before the answer comes does not count as the old yes, in the whole reading either.
- **Found beside them:** a page being opened for one account was handed to another that asked in the meantime; the second try after "signed out" asked as the new account and wrote into the old one's folder; two students of one course saw each other's page for a moment, since both have the same name;
  signing in anew without grades left the kept grade pages. A page that is still open no longer holds the session that is being removed.
- **GitHub's failure was two things.** Its Mac stalls about four seconds at every step of a web page, so a sign-in took just over the fifteen the test gives; the next run failed at a slow download instead. The tests wait four times as long there, for the same things, and stop when nobody is signed in.
  The seven silent minutes in both runs were probably the app's own: removing a web session is tried twenty times, meant as four seconds, and the timings fit a try of about twenty seconds each. Signing in again and removing an account waited for all of it. Five seconds at most now; the store is emptied before that, and the rest goes on behind.
- **Tests:** six new ones; each fails with the old behaviour put back and passes with the new. The invented school can leave out names (`/lab/set?names=off`).
- **A mistake on the way:** build 40 was on the owner's phone before a failed unit run was noticed, because an output filter showed only the last lines. The failures were the tests' own: a run that was cut off had left its invented accounts, with a grade, for the next one. The tests clear such leftovers first now.
- **Checked:** 56 unit tests; eight course and settings touch tests, three with two accounts, eight of the combined app; Enhanced Schoology builds. **Not yet:** the new check against the real school's pages (the phone was in use), and GitHub's run of this version.

## 2026-12-27, late: Mobile 0.7.3, builds 41 and 42 (Claude Opus 5.6, Claude Code)

The owner opened a course in the Schoology tab: "the notifications and book icon feel out of place". Looked at on the owner's phone through Xcode's Device Hub, which takes taps and drags.

- **The new check of 0.7.2 is right at the real school:** materials, grades and updates of a real course were read by build 40. GitHub's Mobile run of 0.7.2 passed; its Desk run got no machine within fifteen minutes and was cancelled, which says nothing about the code.
- **Schoology's course page on a phone.** Its two buttons hang from the right edge over the course's name, five boxes inside each other took about 70 of 440 points on the left, "All Materials" lay over the first line, and the course's menu was small grey rows on half the width.
  The page now begins with the materials: the app's bar has the name, and its menu has Course Notifications. In Safari and the app of its own the name has the whole width, with the button in a quiet line below it. The course picker is left out on a phone; every list of courses does the same. "Schoology's own menu" brings the top back. The course's menu has rows of 44 points.
- **Links and pictures inside a post were lost without a word.** A teacher's formula sheet for the final was a picture in a post, and Nexus showed only its title; another post's document was a link in the text. Links are listed under the post now, and pictures are counted with a way to them. Links in an assignment's text likewise.
- The sections of a course no longer jump up by eight points when Grades is chosen.
- `reader-check.py` had failed since 0.7.0 without being noticed: it did not load `course.js`. It does, and passes 7 of 7.
- **Tools:** `nexus://shapes/tab` (debug builds) also says where a page's parts stand and what room they take, never a word of them.
- **Safari: a reading that had died stayed "Finding your courses".** Found by a test of the combined app that failed under load, and looked into instead of run again. In Safari a reading runs in the extension's background page, which Safari ends when it likes; the mark "running" stayed for a minute and a half and kept every other reading from starting.
  A background page that begins clears such a mark now (`phone-link.js`, Safari's build only; build 42). That Safari had ended the page is concluded from the recording and the invented school's log, not seen directly. There is no test of its own for it: the one that found it passed twice since, once on the simulator where it had failed.
- **Checked in the simulator:** 56 unit tests, three course and eight assignment touch tests, all nine of the combined app, three of the Schoology app, the reader check. Three runs were cut off by their own time limits with two simulators at work and were finished in parts. One more failure was a tap that iOS Settings lost while its list was still moving; the test looks whether the page opened now.
- **Not yet:** the new course page, and links and pictures under posts, on the owner's phone at the real school. Device Hub cannot be used while the Mac shows a full-screen app. The upgrade check and the three-device chain were not repeated: no stored or shared format changed.

## 2026-12-27, night: Mobile 0.7.4, builds 43 and 44, and extension 1.4.9 (Claude Opus 5.6, Claude Code)

The first look at the owner's phone through Device Hub, at the real school, by the agent itself.

- **Seen on the phone:** the course page of 0.7.3 (nothing over the name, whole-width rows, the filter in a line of its own), the tabs that stay put, the formula sheet's picture and the document under the posts.
- **"Course Notifications" did nothing.** The school's settings open inside the course's top, which the app hides. That comes back first now (`data-nexus-told`). Seen open on the phone; nothing in them was changed. The invented course had put the answer elsewhere and so the test had passed: it is built like the real one now.
- **Notifications were columns a few letters wide.** Each is a sentence with its time under it. Seen on the phone, and `testNotificationsAreSentences`.
- **Smaller:** the word "Materials" in the course's menu stood at the far right; tools for writing a post, the course's few facts and a Cancel button could not be read on a dark theme (these three not seen on the phone yet).
- **A press on a course card could be lost** (extension 1.4.9). Found by a test that failed once and was looked into: the picture of the course pressed went blank and stayed so, and the school was never asked for the page. A touch started the moving picture, and iOS takes a touch that changes the page for pointing. That this is why the press was lost is concluded from the recording. Pictures answer a mouse or the keyboard only.
- **Known, not changed:** a course nobody chose a picture for has one in Courses and another in the Schoology tab: the app and the extension each pick their own. A chosen one is shared.
- **For developers:** `nexus://shapes/tab` also says what a course's Notifications button is and what a press on it changes.
- **The upgrade test had not looked at grade history since manifest 1.9.0:** it asked whether the earlier version began with "1.8.". It asks for 1.8 or later now. From the packages of 1.4.4 and 1.4.3.1 to 1.4.9: 34 checks each, tracking still on, every reading the same, new ones after them.
- **Checked in the simulator:** the two course-page tests and the one for notifications, the press on a course card four times out of four, the Schoology app's two page tests; all eight of the extension's check pages. The phone's other suites were not repeated: nothing they cover changed.
- **Not yet, on the phone:** Messages, a discussion, marks both ways, themes, widgets, reminders from the lock screen, Shortcuts. Device Hub takes touches only while its window is on the desktop in use.

## 2026-12-27, late: Mobile 0.7.5, build 45, and extension 1.4.10 (Claude Opus 5.6, Claude Code)

Prompt: "Continue the remaining real-device checks. Also test Safari synchronization with multiple tabs, verify grade history across recent upgrades, and investigate consistent default course artwork. Fix any confirmed problems before moving on."

- **Default pictures.** The extension was meant to tell the app which picture and colour it gives a course, and the app to take them. It never did from Schoology's page: the script that works them out was only loaded by the extension's own page. So
  the app chose for itself, from a list in another order. Both pages load it now; the app's own list begins with the same pictures, for the time before anything has been told. The colours match for the same reason. Seen side by side in the simulator.
  A picture that came that way does not count as chosen: a theme may still dress the course, and "Use the usual picture" is only offered when there is something to undo.
- **Safari with several tabs** (`testSafariWithSeveralTabs`): a mark made in one tab is in the other and in Nexus, once; a second one made in the other loses nothing; one taken back in Nexus is back in both.
  Most of its failures on the way were the test's own: leftovers of earlier runs, since Safari keeps its tabs and an extension's data when the app is removed. `sim-test.sh` clears both in the simulator now.
- **One was not.** A tab Safari had brought back tried to read with a sign-in that was over; the sign-in page then rightly threw the result away but left the time of the attempt, and after signing in nothing was read. Fixed in the background script, with two checks in `sync.test.html`.
- **Grade history:** upgraded from all 28 packages in `beta-builds/` to 1.4.9: no failure; from 1.3.0 on, the first that keeps it, tracking still on, every reading the same, new ones after them (the four before have none). To 1.4.10 from 1.3.0, 1.3.8, 1.4.0, 1.4.3, 1.4.3.1 and 1.4.4; after the reading fix again from
  the last two. The test gave an old version two seconds to save its first settings, too few on a busy Mac; it waits for them now.
- **Small:** a course's card said "Outline," with a comma before a date there is not.
- **Checked in the simulator:** eight tests of the combined app, 56 unit tests, the appearance tests, all eight check pages of the extension, 603 of the shared core; Desk's tests and build. `testCourseIsMine` failed once, a tap lost while a menu was opening, and passed three times after. The mark tests in Safari are the simulator's, not a phone's.
- **GitHub:** Mobile's runs for 0.7.3 and 0.7.4 are grey because no Mac was free, not for a fault.
- **Not yet, on the phone:** build 45 itself, and what the last entry lists. The phone was in private use, and it is not looked at then.

## 2026-12-27 and 28, night: Mobile 0.7.6, builds 46 and 47, and extension 1.4.11 (Claude Opus 5.6, Claude Code)

The remaining checks on the real iPhone, done by the agent through Device Hub, with the owner's leave.

- **Seen to work, on the real Schoology:** default course pictures the same in Courses, in the Schoology tab and in Safari; an old assignment marked done and unmarked, from Nexus to Schoology's page and back; Safari with three tabs: a mark made in one is gone from the other's list
  and done in Nexus, and taken back in Nexus it is back in Safari; artwork scrolls smoothly; What's Due and Next Class answer in Shortcuts; Messages. The extension was switched off in Safari; with the owner's yes it is on, for the school's own address only.
- **Four faults, fixed:**
  - *A Schoology page left open kept its old look.* The extension's background page sleeps when nothing happens, and one that sleeps hears nothing. It is woken first now. The first test paused 75 seconds and passed on the faulty app; with 150 it failed, and passes with the fix.
  - *Back to Automatic never reached Schoology.* It was sent as "no theme", which the extension takes for nothing to say. Nexus and Desk send `system` now, and the extension understands a theme being taken back (`sync.md`). A phone that already had the fault is right after choosing a look once more.
  - *"Late" for work nobody knows the state of.* Widgets and What's Due counted past work with "Check status" as late. They leave it out unless Schoology says it is missing.
  - *Automatic's preview* borrowed the lightness of the theme being worn instead of the phone's.
- **Two smaller ones in Safari:** Nexus's popup was narrower than the phone; the envelope and the bell in Schoology's header were dark on dark, in Chrome as well. Those icons only point at a drawing kept elsewhere in the page, so a first attempt changed only some of them. `nexus://shapes/tab` now also says how the header's icons are drawn.
- **Checked:** the extension's eight check pages (four new checks for looks, four for icons); 604 tests of the shared core, 56 unit tests, 7 of appearance, 5 of the combined app in the simulator; Desk's tests and build; upgrades to 1.4.11 from 1.3.0, 1.4.3.1 and 1.4.4, every grade reading the same.
- **Not seen:** a discussion (none in the folder looked at), widgets, a reminder's buttons, icon styles, Siri: they need a finger that holds, or a voice.

## 2026-12-28, night: Mobile 0.8.0 and 0.8.1, builds 49 to 57, and extension 1.4.12 to 1.4.12.1 (Claude Opus 5.6, Claude Code)

Prompt: a whole night of autonomous work: real device, Schoology's features, an audit of reliability, appearance, an ordinary school day, Windows and Android, tidiness.

- **Reliability, by reading the source again.** The suspicion was right: a reading in Safari that was only quiet could be written off as dead, and its late answer then counted for the next one. Every reading has a name now, and an answer counts only for its own. A lost answer about who is signed in is asked for again.
  A backup put back never answers for the student whether grades may go to the Mac.
- **Inbox, discussions, feedback** (0.8.0): notifications, messages and updates in one place; the teacher's comment, the rubric and what was handed in with the work; new grades on Today.
- **Found on the real phone, fixed:** a lab graded in October stood under Overdue on the Mac, because it was handed in on paper and the grade report's "graded" never left the extension (1.4.12.1); a "Time is up" three days old in Notification Center; the course's picture hidden by the bar with Reduce Transparency, which the simulator had not shown.
- **An ordinary day:** Today's name beside the buttons gives a row back; each class says what is due for it; reading goes on when the page that started it is left; **files, links and folders of all courses are found by searching** (they were only in their folders); short classes on the Mac keep their names, and Coming up leaves out ordinary lessons.
- **Winter break was full of classes:** "Next: History, tomorrow at 8:10" on 27 December, because nobody had opened the page for days off. Today asks now (`calendar.md`). Found by looking at the owner's own Today.
- **Same pictures everywhere**, on Desk too; courses wear them in its sidebar; Favorites in both libraries.
- **Windows and Android:** measured, not guessed. The shared core without Apple's frameworks: 549 tests pass on Linux, and it compiles for Android. `windows-and-android.md`.
- **A mistake of mine:** one commit was pushed though the repository check had failed (a test of the version script). Fixed in the next; check and push are one command since.
- **An emptied sign-in store could stay on the phone:** GitHub's slow Mac failed one check. The cookies were gone and the other account's kept, but Nexus gave up removing the empty store after four seconds of refusals. It now tries longer, and again at the next launch (`WebStores.finish`, `testAStoreThatWouldNotGoIsRemovedLater`).
- **Checked, phone app in simulators:** the complete suite on build 55's code: 58 unit tests, 57 screen tests, 3 with two devices, 0 failures. The screen suite was not repeated in full after that; build 56: searching, Today and a course's sections; build 57: all 59 unit tests.
- **Checked, combined app in simulators:** all 12 tests on build 56's code, 0 failures; one sign-in, two people and signing out again on build 57's.
- **Checked, Desk and extension:** Desk's `test.sh` with the break question in it. Extension 1.4.12.1: its suite, seven real Chrome runs and upgrades from 1.3.6, 1.4.2.3, 1.4.3.1 and 1.4.4 with grade history compared, 0 failures; upgrades from all 18 packages 1.3.6 to 1.4.4 on 1.4.12.
- **Not seen on the real phone:** a discussion, rubric levels, classes in the Dynamic Island, widgets and icons on the Home Screen, Siri by voice, a second real account, offline, reading in the background.

## 2026-12-28, morning: Mobile 0.8.2 and 0.8.3, builds 58 to 62 (Claude Opus 5.6, Claude Code)

Prompt: the remaining checks on the real phone, and three findings of an independent review: artwork choices that equal the usual picture, sessions reopened during cleanup, and permission for grades and separation of accounts in the new readers.

- **The review was right three times** (0.8.2). The usual picture chosen on purpose was not kept as a choice, so another device could replace it. A session opened again while it was being emptied could still be removed. A teacher's feedback was read and shown without the permission for grades, and what people wrote stayed in memory when the account changed.
  Rubrics show levels, not marks; discussions and comments are seen by the whole class: both unchanged.
- **Build 57 could crash at launch** when an emptied store was left over: it asked WebKit to remove it before WebKit had started. Never seen on the phone, which had no leftover. Reproduced by a test, fixed.
- **An open editor undid what arrived meanwhile** (0.8.3). Found while preparing check 8.5. On the phone, Save compared with the task as it is now instead of as it was opened, so a date moved on the Mac was put back; the same in assignments and projects. On the Mac, notes, projects, work sessions and the words of events were written back whole.
  Every editor now writes only what was changed in it (`EditSave`). `EditSaveTests`; `testAChangeThatArrivesWhileEditingStays` fails on the old editor and passes on the new.
- **On the Mac, a to-do's block of time and its assignment were not saved** when an existing to-do was edited: the shared save did not know the two fields. Saved now, and the block goes along when the to-do is moved.
- **The icon could only become a small widget.** iOS offers the sizes of the first widget in the bundle, and that was Class. It is Day now, in three sizes. Compared in the simulator, old order and new.
  The middle size said only "No classes" on a day without any; what is due takes that space now (build 62).
- **Seen on the real phone:** a discussion with its posts; two rubrics and the levels of one; the small widget with the next real class, and the icon back in its place; an invented class in the Dynamic Island, small and held; a reminder with the app closed; the same task edited on both devices at once.
- **A mistake of mine:** the first three versions of the new screen test failed for reasons of their own (scrolling, timing, a row that does not show its date). Only a failure for the right reason counts.
- **Checked:** Desk's `test.sh`, the shared core in it; the unit tests; editing a task, an event, a repeating event and a project; one sign-in in the combined app. The complete screen suite was not repeated.
- **A reminder's buttons with the app not running, on the real phone** (build 62, an invented task): "In an hour" stays planned after Nexus was opened and closed twice, and goes when its task does; "Mark done" does it. No crash.
- **GitHub's Desk run on a46fb2d failed by chance, and the test was at fault:** `testPairingCode` mistyped one letter of a new random code each time, and the code's check is one byte, so 1 mistake in 256 is let through. It uses one fixed code now and mistypes each of its 53 letters. The app is unchanged: a code let through by that chance only fails to find the other device.
- **A test process ended without a word**, twice at 09:46, with no crash report. Explained later the same day; see the next entry.
- **Not seen on the real phone:** a medium widget and the Lock Screen ones, icon styles (both are settings of the owner's own phone, left alone), Siri by voice, the camera, offline, a second account, reading in the background.

## 2026-12-28, late morning: toward the extension's first release; edits that cross (Claude Opus 5.6, Claude Code)

Prompt: consolidate the repository on `main`, prepare Nexus Extension 1.5.0, check the edit rules against deletion, overlap and repeats, explain the ended test process, performance baselines.

- **The ended test process was macOS, not Nexus.** At both moments the system's file coordination service logged "Detected process suspension" for the number of our test process. macOS had given it a number that a suspended system extension had before, took ours for the suspended one while it held a file claim, and ended it.
  Two such lines, two deaths, none in over 400 repeats; the thread and address sanitizers found nothing. How to recognise it: `development.md`.
- **What was ours: the run looked fine.** A filter on the output hid that a test had begun and never ended. `scripts/swift-tests.py` compares the tests that exist with those that ended, names the missing ones, keeps the whole output and the exit code; `sim-test.sh` does the same for the phone. The judge has tests of its own (`test-swift-tests.py`).
- **Edits that cross** (extension 1.4.13, Mobile 0.8.4, Desk with it). Ten new tests, written first; nine failed. A change saved after another device had deleted the thing was lost, and saving without a change brought deleted notes and projects back. One repeat changed on two devices became two events, a series cut on both became two series.
  A repeat kept the old time when its series had moved meanwhile. The extension's editor wrote the whole old event back. The rules are in `sync.md`; the same cases run in Swift (`EditConflictTests`) and in the extension (`cal.test.html`).

## 2026-12-28, midday: one branch, extension 1.4.14, the store (Claude Opus 5.6, Claude Code)

Prompt: the same brief: `main` as the only permanent branch, a full readiness audit of the extension, the store's material, the store's ID, performance baselines.

- **The most important finding: the extension read before it was allowed to.** Its first scan began while the welcome was still on screen. The Chrome Web Store asks, since August 2026, for agreement before any collection, also of data that stays in the browser.
  Nothing is read now before "Agree and continue", not even whose account it is. Who finished an earlier welcome has agreed. A real Chrome checks it (`first_run.py`).
- **Two sentences were not true.** The manifest said that data stays in the browser, and the History page that readings are "never sent anywhere"; with grades shared, they go to Nexus Desk. Both are exact now. What is shared did not change.
- **The store gives another extension ID.** Desk answers a list of exact IDs, with a place for the store's, empty until it is known. Stored data does not follow an ID: a tester moves with a complete backup. Two copies in one Chrome no longer dress the same page.
- **Seen while making the store's pictures:** course pictures disappeared in 10 of the skins, a background ended halfway down a short screen. While walking all screens in all 48 themes: small text under 4.5:1 in 17 themes, one page that scrolled sideways. Fixed.
- **`audit.py` was wrong four times before it was right.** It skipped controls without a word when the Mac was busy (375 pressed, then 349), changed stored data under its own feet, drove browsers from threads that share pipes, and lost its last line. Now 602 controls twice in a row, and one that cannot be reached is a failure.
- **The test browser waited a fixed time** for the extension's worker, and could speak to the old one after a reload. It asks for an answer now. Before that, three upgrades and one first run ended early with five browsers at once; none of them was the product.
- **The same rule broke Safari on the phone, and only the full run showed it.** Safari's copy is told whose work Nexus has open only after naming an account, and before the agreement it does not know one: each waited for the other. Nexus now answers that it has been set up on this phone, and nothing about whom.
- **Checked on 1.4.14:** the extension's suite; every real Chrome script; upgrades from all 28 packages; 630 shared tests, Desk's 5 and a Release build; the complete phone suite on the code before it (`bdbd654`: 62 unit, 58 of 59 screen tests, 3 with two devices; the one, a task dragged to another day while the Mac was overloaded, passed three times alone);
  Nexus One's 12 tests (two after the fix above); three devices together, 22.
- **`main` is the only branch.** `feature/mobile-alpha` was merged by fast-forward and deleted, its worktree removed.
- **Correction to the entry above:** the phone suite was 57 of 58 screen tests, not 58 of 59.
- **Baselines** for the three products are in `performance.md`, with the script that makes them. Nothing wasteful was found: no memory left behind, the worker sleeps, Desk wakes less than once a second. The first two versions of the script measured the wrong thing (a hidden browser's ten frames a second; "idle" while the background reading went on).

## 2026-12-28, afternoon: what the last checks found (Claude Opus 5.6, Claude Code)

- **A chosen course colour or picture could be replaced by a default** (Mobile 0.8.5, Desk with it, build 63). A course dressed on the phone or in Desk before the extension was ever connected had no record of being a choice. The first connection brought the extension's defaults, and they took its place.
  The upgrade check from build 62 to the combined app showed other colours in two courses; those two were made up by Nexus and may change, but nothing protected a chosen one either. The choice is now written down before a default can arrive; a real choice in the extension still wins.
  `testAChoiceMadeBeforeTheFirstConnectionIsNotReplacedByADefault` failed before. The upgrade check now dresses a course in the older app and expects it untouched.
- **Classes hidden on Home in a narrow window** (extension 1.4.14.1): on a day when nothing was due, the class list kept a fixed height and later classes lay under the course cards. Seen by looking at pictures; `audit.py` had walked past it and now notices anything that sticks out below its box.
- **Two failures that were the tests':** `update.py` left out the agreement that 1.4.14 stores, so the student of the test had never agreed; `run.py` failed four checks while a simulator started beside three browsers (load 168) and passed 62 of 62 alone.
- **Checked on extension 1.4.14.1, Desk and Mobile build 63:** the extension's suite, `audit.py` (969 screens, 602 controls), every real Chrome script (three with Desk, 87 checks), upgrades from all 29 packages; 631 shared tests, also in India's and California's time; Desk's 5, a Release build; the phone's unit tests on GitHub; the update from build 62, compared by value; three devices together, 22.
  Nexus One's 12 tests in three runs (the first was cut short by a second one started on the same simulator, a mistake of the session). The whole phone touch suite ran on 0.8.4 and was not repeated for this change.
- **The worktree and `feature/mobile-alpha` are gone,** here and on GitHub; no commit of it is missing from `main`. The packages of 1.4.4 to 1.4.13 that lay only there are in the owner's private backups. The extension's suite and the phone app were run and built from the main folder afterwards.

## 2026-12-28, evening: choosing a look (Claude Opus 5.6, Claude Code)

- **Asked by the owner** after trying 1.4.14.1: the theme choice was coloured blocks, the artwork picker rows of filters round a small grid, and artwork stood still.
- **Why it stood still:** no file and no player was broken. Since 1.4.7 the rule "one picture moves at a time" (owner, 2026-12-26: less animation), meant for course cards, also held in the galleries, so a picture there moved only while pointed at. Beside it a real fault: after any redraw, pointing at a course card played a picture that was no longer on the page.
  Now the galleries, the picker and its preview play what is in sight and nothing else; course cards stay calm unless "Always".
- **Why the blocks:** the quick panel's style sheet reduced each theme's miniature to its accent colour, and the themes with artwork were left out of it altogether.
- **What it costs,** measured in Chrome: sixteen paintings playing about 15 % of one core with the graphics process, sixteen pixel scenes 3 %, the same as stills 0 %. Only while the gallery is open, in sight and in front.
- **Extension 1.4.15:** one gallery for the panel, the Themes page, the Artwork page, the picker and the background; one sliding row of filters. The old gallery and its styles are gone. **Desk and Mobile, build 64:** themes and artwork play in their galleries, plain themes show a page instead of colours, at most 28 and 14 films at once.
- **`gallery.py`** is new, because only a browser that draws frames can say what plays. The page test had expected exactly 30 tiles, which depends on whether a frame happens to be drawn; it failed once in four and now leaves that to `gallery.py` (60 of 140 are loaded at rest, the rest by scrolling).
- **Cleaned up:** 51 pictures of `whatif_layout.py` that `all.sh` had written into the extension's folder and that were committed with other work; it can no longer do so. 25 screenshots of 17 December that no document used one by one. Eight of Xcode's caches for projects that are gone (Trash).
- **The three phone apps** were read, not touched. A private copy was made and compared by value: nothing in Nexus Dev or Enhanced Schoology is missing from Nexus One (`mobile-one-app.md`).
- **Checked on extension 1.4.15, Desk and Mobile build 64:** the extension's suite; every real Chrome script, `gallery.py` included, and three with Desk; `audit.py` (969 screens, 602 controls, no findings); upgrades from all 30 packages; 632 shared tests, also in California's time; Desk's 5 and a Release build; the phone's seven appearance tests; Nexus One's twelve (the one with two accounts ran out of time beside other work, XCTest waiting a minute for each touch, and passed alone in 87 s).
- **The iPad had tests that no standard run started,** and its appearance gallery stood in a small sheet. The sheet has the page's width now, artwork in rows of three, and `sim-test.sh` ends with an iPad. All of it in a simulator: no iPad was at hand.
- **Not run for build 64:** the rest of the phone's touch suite (last on 0.8.4) and the update check from build 63; nothing stored changed.

## 2026-12-28, night: speed, stability and what a release still needs (Claude Opus 5.6, Claude Code)

Prompt: "Performance optimization […] Stability and release readiness […] Release preparation […] Final report […] Do not publish, purchase anything or create developer accounts." The owner was away with the phone; nothing was done on it.

- **Extension 1.4.16** loads the workspace's screens on Schoology's home page only and the what-if panel on the grade report only; other pages fetch them when first needed (permission `scripting`). **Desk, build 65,** is told by its folders when something arrives instead of looking every five seconds. **Mobile** stops its five-second look in the background.
  Before and after: `performance.md`. The home page gained little (330 to 318 ms), because everything is needed there.
- **An old fault in every version: grades missing for ten minutes.** A page asks for the grade report and starts a reading in the same moment; beginning a reading aborted every request under way. The failed attempt then kept the next one away for ten minutes. It showed as two Safari tests failing on the phone. The first guess, on-demand loading in Safari, was wrong:
  the invented school's log said the report had never been asked for. A later run of the same test passed, so running it again would have hidden it.
- **Two mistakes of this session, found by its own tests:** a tab in the background went on showing the last account's work for up to six seconds after signing out, because redrawing waits there now (a change of account never waits); and `nxParts` changed the list of permissions one test expects.
- **macOS kept a picture of Desk's window on the disk,** grades included, to show while apps reopen. Desk's windows are left out now. That was also most of the memory found after an import (96 to 76 MB).
- **`calendar-check.sh` had been failing since the sidebar's courses take dropped work:** it counted them as days. It is not part of the standard run, so nobody saw it. 26 checks pass again.
- **`testPriorityAndDelete` failed once:** Undo is offered for six seconds and the test's own waiting used 6.5. It taps at once now.
- **Privacy manifest** for Apple in every bundle, and `NexusMobile/scripts/check-privacy.py`, which compares it with what the code really uses; part of `check-repo.sh`.
- **New documents:** `licensing.md`, `app-review.md`, "The next session" in `phone-session.md`. **`Website/`** is new: four static pages without scripts, made by `build.py`; not deployed.
- **Reviewed, nothing changed:** keychain entries stay on the device and are not synchronised; the phone's files are protected while it is locked; the page inspector is on in Debug builds only. `NSAllowsLocalNetworking` is in the released plists although only the invented school needs it: small, noted.
- **Oldest systems:** the newest thing used in the extension is `AbortSignal.any` (Chrome 116, the stated minimum). macOS 14 and iOS 18.4 are the build targets; the only simulator system on this Mac is 27.3, so nothing older was run here. GitHub builds and tests on macOS 15 and 26.
- **The privacy manifest was missing from the first push:** `NexusMobile/.gitignore` leaves out everything in `Config/`. The new check failed on GitHub, where the file did not exist; here it did. A check of the repository belongs on a clean copy.
- **Enhanced Schoology's own tests were out of date** since the welcome asks for an agreement first (1.4.14), and nobody had run them. Corrected; its accounts, first sign-in and course page pass, and so does its update check.
- **Checked on extension 1.4.16, Desk and Mobile build 65:** the extension's suite (1,663 checks); twelve real Chrome scripts, three with Desk; upgrades from all 31 packages; 636 shared tests, also in California's time; Desk's 5, its Release build and `calendar-check.sh`; the phone's 62 unit tests, focus, states without a connection, accounts and work;
  Nexus One's 12, four again after the grade fix; what goes wrong in the middle (4); an iPad; three devices together (22); updates from build 64 to the combined app and of Enhanced Schoology, compared by value. All phone work in simulators.
- **Not run:** the rest of the phone's touch suite (last on 0.8.4), `audit.py` after the last fix, anything on a real phone, any older macOS, iOS or Chrome here, and no test ran for hours.

## 2026-12-28 to 29, night: one app on the phone, a full disk, and tests that clean up (Claude Opus 5.6, Claude Code)

Prompts: "finalize the existing Nexus products before expanding into Windows and Android […] The goal is to finish what we already have"; then, in the middle of it, "URGENT: Pause your current Nexus work. My Mac has a serious storage problem".

- **One Nexus on the owner's iPhone.** Three private backups, build 66 over Nexus One Dev, every stored value compared before and after, then the two older apps removed with the owner's yes. The official Schoology app was not touched.
- **On the real phone, build 66:** sign-in in one touch, reading, all tabs, pages of Schoology, Appearance with its four tabs, the Dynamic Island with a running timer, a reminder at the right minute. Leaving the Schoology tab now leaves it at rest: 165 to 185 wake-ups a second before, 0 to 16 after (`performance.md`).
- **Not possible there:** tests that touch the Home Screen wait for the owner's passcode (`device.sh home`). Background refresh could not be forced, because Apple's debugger crashed twice when attaching.
- **The disk had 14.6 GB left of 494.** 92 GB were simulators: nearly 60 GB of that were pictures of the Home Screen, which iOS makes whenever an app comes or goes and never removes. 53 GB were temporary folders, 1,679 of them browser profiles that our own Chrome tests never deleted.
  Eleven simulators, those files, old results and support files for iOS 27.0.1 are gone: 177 GB free. What had been in the simulators was looked at first, and all of it was invented.
- **So that it does not come back:** every script in `tests/e2e` works in one folder `/tmp/nx<process>-…`, removed after success, failure, Ctrl-C, termination and timeout, and by the next script after a hard kill (`scripts/test-storage.py`, part of `make check`). `scripts/storage.sh` looks at the free space before heavy work and cleans up.
  Tests run one after the other, on the one simulator that is left. The rules are in `AGENTS.md`.
- **One at a time is not slower.** The extension's suite took 7 seconds on a quiet Mac.
- **`sim-test.sh` had never started `CourseTests` and `DayTests`.** They are in the standard run now; all nine passed.
- **A wrong conclusion corrected.** XCTest's minute-long waits were put down to the load of three simulators starting at once. With one simulator and a load of 4 they came back, in one test of 26, right after typing into a field whose keyboard was still arriving. The cause is XCTest missing the end of that animation; load makes it more likely, no more.
  Tests of other things can now start the app with `-still` (Debug builds only), which turns off UIKit's animations; the project test and the way to the school's sign-in page do. That test took 737 seconds before and 70 after.
- **Three failures, looked into one by one.** `TroubleTests/testEndedInTheMiddle`: the app was right. A test before it had ticked two items in Safari, and the marks arrived during the reading, as they should; each class of Nexus One's tests is a run of its own now, with Safari's kept data removed first.
  `SafariTests/testInSafari` still looked for "Skip" and met the agreement of 1.4.14; it agrees now. `AccessTests/testAuditDark` reported "Contrast nearly passed" once without naming an element, and nothing the next time. **Not explained;** the test writes down Apple's whole description if it comes back.
- **Two failures of the evening settled:** `testATaskIsCarriedToAnotherDay` passes on a quiet Mac; `testSeveralAtOnceAndBack` passes after its repair.
- **Checked on extension 1.4.17 and build 66:** the extension's suite (1,668 checks); all twelve real Chrome scripts; upgrades from all 32 earlier packages and over itself; `audit.py` (969 screens, 604 controls); 637 shared tests; Desk's 5, its Release build and `calendar-check.sh`; the phone's 62 unit tests and 62 touch tests; Nexus One's 16; Enhanced Schoology's 5;
  three devices together (22); updates from build 65 to the combined app and of Enhanced Schoology, compared by value. The core on GitHub's Linux: 571 tests, and it builds for Android.
- **Not run:** the iPad's tests and the pairing of two phones after the clean-up (both need a second simulator, so the owner's yes; the pairing passed on build 66 earlier that evening, the iPad last on build 65); the Home Screen on the real phone; any older macOS, iOS or Chrome.


## 2026-12-29, night: the first Nexus for Windows and for Android (Claude Opus 5.6, Claude Code)

- **One core on every system.** `NexusCore` runs outside Apple's systems with open replacements in `Platform/`, and a new target, `NexusHost`, answers with whole screens as JSON over a plain C interface. Kotlin and C# draw; neither knows a rule about due dates or grades. The Apple products do not use it and look as before.
- **Android: Kotlin and Compose.** Today, tasks, calendar, courses, details, grades, themes, artwork, backup, sharing, reminders, a widget, tablets. The core's 620 tests ran on Android itself, not only compiled. The app shows what another device read; it does not sign in to Schoology (`android.md`).
- **Windows: Avalonia, compiled ahead of time**, after measuring four frameworks on GitHub's Windows (`windows.md`). It was expected to be WebView2 with the extension's pages; that needed three times the memory and half a second even warm.
- **Sharing without Apple:** a folder, or a WebDAV server of the student's own. `scripts/meet.sh` joins the core on the Mac and the Android app through such a server: a code, notes in several scripts, done, deleted, renamed, the same item changed on both.
- **Things that only showed when run:** Windows has no `inet_aton`; Android's C++ library lacks a function Swift's runtime wants, and only `--no-undefined` tells at build time; a setup code expires at once when a test stops the clock; an emulator restored from a broken saved state hangs, so it always starts cold; the importer goes by the real clock, so an invented "November" assignment was filed away as long past.
- **A number that was wrong and thrown away:** the first measurement of Android said that a moving picture costs nothing. There was no picture on that page. On a page with one it is 2.2 % of a core.
- **Windows, found by running it there and not before:** setting the program's time zone ended the program (Swift 6.4.3's Foundation), so nothing worked at first although everything compiled; `SystemZone` goes round it. The window was larger than a small screen. Pages kept the width they were first laid out for, so the right edge was cut.
  A read-only folder stops nobody, and an open database cannot be moved. The workflow's own output filter had cut off the place of the crash; the tests run there class by class now, with the whole stack.
- **What a Mac seals, the others open:** `Contracts/sealed-elsewhere.json` was made with Apple's cryptography and is opened by every system's tests.
- **Two skipped tests had made Desk's check "incomplete".** `swift-tests.py` starts the little WebDAV server itself, so sharing through a server is tested in every ordinary run; the meeting with an Android device is `scripts/meet.sh`.
- **115 of 447 time zones ended Nexus on Windows,** at the first date written in words: Kolkata, Melbourne, Detroit, Indianapolis, Kyiv, Ho Chi Minh City and others that Windows calls something else (Swift 6.4.3's `DateFormatter`). Everything had passed, because sample student and tests live in Los Angeles or Chicago; it came out when a test gave a formatter Kolkata.
  Two theories were wrong before (the zone being set, the zone having been read before); `experiments/swift-on-windows` asked for every zone and settled it. The core makes its formatters in `ZonedFormatter` now, `check-repo.sh` refuses others, and a student's day is tested in five such zones.
- **Android's tests failed right after the emulator started and never otherwise:** the "device has started" message woke the core on the real clock before the first test stopped it. The tests' runner stops it first now, and a missing text says what stood on the screen instead.
- **The real Windows screen showed what drawn pages could not:** the framework wrote the window's title over the logo and added a button Windows programs do not have. Both off.
- **At the end, commit `84dcae7`, all seven workflows green:** the core 664 tests on the Mac, 647 on Windows (3 skipped), 634 on Android (1 skipped); Android's ten flows; Windows' own checks, 20 pages, the real window, installer in and out. No physical Windows or Android device, no real browser with the extension on Windows, no reminder seen appearing there.

### 2026-12-29, the timetable editor   (agent: Claude Code, Claude Opus 5.6)
Prompt: "a couple things with making the timetable: if i set a color to a class then add a class it resets the color, in times, i want to set it for day 1, like set my ct and lunch and it copies to day 2 and 3 but now the exact periods copy as well so its 12345 then 12345 instead of 12345 then 67123. it also doesnt show the names of the periods that i have inputted" (with two screenshots, not kept here)
- **Cause of the colour:** no redraw while typing, and every edit cloned the schedule on screen, so the second edit wrote the first one's old value back. All edits of the page did this; all now read the stored schedule first, one after the other.
- **Copying:** `NexusTimetable.copyTimes`. Periods that met least come first, going on from the day before; a day with the same number of periods in another order keeps its own. Schools differ, so the period of each entry can be chosen, which the owner had not asked for.
- **Tests:** suite 1,677 checks, 0 failures; `schedule_edit.py` 11 of 11, and it fails on the code before in the owner's three points. Seen wide and narrow. Not run: the other real-Chrome scripts and the upgrades (no version made; stored data unchanged).
- Owner feedback: none recorded yet.

### 2026-12-29, extension 1.4.18: a schedule in a few choices   (agent: Claude Code, Claude Opus 5.6)
Prompt: "make it easier to input like, like ik of a dropdown maybe? typing in the text is difficult and anooying. also add some sort of indicator to add if things are overlapping. another thing i want to add: like preset schedules, mainly just for students at my school [...] so it can autofill the times and stuff, they just havr to do classes. i also want the option to like link classes, [...] to the actual courses. add these 3 edits as a 3 point update like (for example) 1.7.3.x"
- **Version:** read as leave to raise the third number: 1.4.18.
- **Asked first:** bells, periods, dates, and whether the school may be named in public code. The owner chose "UPrep", gave 12345 / 67123 / 4567 Flex, and asked for the January intensive to be looked up and fitted.
- **From the school's website:** the rotation chart agrees with the owner and shows lunch and Community Time swapped for Middle School, so there are two presets. The first day is September 2; the August 25 the owner had confirmed was only Nexus's own starting guess, so the school's date is used.
- **Assumed, not found:** hours of the intensive (whole school day, usual lunch), its dates (January 4 to 22, between the break and the second semester the owner had set to January 25), and January 18 as a holiday.
- **A special schedule over a range also covers weekends,** in every product (the engines agree by contract), so the intensive is three entries, one a week. Worth deciding some day.
- **Links stay in the extension:** course numbers mean nothing in Desk's schedule, and an older Desk would drop an unknown field when it writes the class back.
- **Checked:** On these files: the suite (1,688 checks), all thirteen real Chrome scripts, three of them with Desk build 66, upgrades from all 33 earlier betas and over itself, 0 failures. Not run: `audit.py`; the owner's own Chrome.
- Owner feedback: none recorded yet.

### 2026-12-29, the intensive left out   (agent: Claude Code, Claude Opus 5.6)
Prompt: "just skip on doing the intensive stuff, ill let u know when school is back and when i know the schedule"
- The guessed day (8:10 to 3:00), its period, its tab and the assumed holiday are out of the UPrep preset. The three weeks stay as an entry with a name and no classes: without it Nexus would show ordinary classes on those days.
- Tests: the extension's suite and `schedule_edit.py`, 0 failures. No new number or package.

### 2026-12-29, Windows and Android towards a private beta   (agent: Claude Code, Claude Opus 5.6)
Prompt: "I have a friend who uses both Windows and Android daily and is willing to beta-test Nexus [...] get both products as close to feature-complete, polished and reliable as reasonably possible [...] Android Schoology integration, this is the highest priority [...] a proper counterpart to Nexus Desk [...] optional self-hosted synchronization [...] I would rather receive a reliable 0.5.0 than a broken 0.9.0" (shortened; the owner was away and wanted no questions)
- **Android reads Schoology itself.** The iPhone's rules for a reading moved into the shared core and both use them; the page readers are the extension's own files. A web profile for each account. Whether Google's sign-in is allowed in an app's web view stays unknown until somebody tries it with a real school; the app recognises a refusal and offers other ways.
- **Into the shared engine, so both got them at once:** grade history, GPA and what-if, focus timer, projects and notes, time set aside, class times, days off, quiet hours, later from a reminder.
- **Windows:** the extension comes along, registered for Chrome and Edge, and CI drives both real browsers with it. The program asks an open copy to end before an update. Closing the window no longer holds up Windows' own shutdown.
- **A decision of its own: the Windows program can keep the shared folder.** OneDrive and Drive do not offer their folders to other Android apps, so a student with only these two devices had no place to meet without a server. `HomeServer` gives the folder over the home network, off until asked for, sealed files only. The code to scan carries addresses and a password nobody types. Limits: `windows.md`.
- **Apple devices** can use a WebDAV server too. Nothing depends on one, and the owner's was not touched.
- **Left out, with reasons:** the Widgets board (needs a signed package), a trusted signature for Windows (costs money), bookmarks outside the extension.
- **Found on the way:** a file vanishing while the folder was being listed made the home server answer with an error (seen with 40 requests at once); a school's page could have called the app's own bridge on Android, and broken text from it would have ended the app; Android's phone-to-phone copy would have carried the school session and the device's identity along. All fixed, with checks.
- **A mistake of the agent's:** the script of the iPhone's screen tests was edited while it ran, so that run ended with a syntax error after all 19 tests had passed.
- **Looked for by trying to break it:** a phone without any room left. Nothing was damaged, but the sheet closed and the typed task was gone, under a message from the database. Now the sheet stays open and says so in plain words. At the largest text size Android's calendar cut its lines; its hours now grow with the text.
- **Not proven:** an iPhone reaching a home address. The Mac asked its owner something when the test opened a way in from the network, so it was not repeated.
- **On GitHub's Windows** (commit `6ae8aa2`): the program's own checks, 35 pictures, the real window, the real Chrome 159 and Edge 159 with the extension in both directions, the installer in, over an open program, and out, all passed. The first run had failed on an old file name in the build script, and its browser test on two mistakes of the test.
- **On the Mac:** 685 shared tests, 5 of Desk's, 62 of the iPhone's units and 20 of its screens; 25 on the Android emulator, and Windows' program and the Android app meeting by a code alone. The signed 0.5.0 installed over the signed 0.3.0 with a task and a theme kept.
- **Not on any physical Windows computer or Android phone, and no real school was signed in to on Android.** That, not a list of features, is why it is 0.5.0 and not 0.9.0.
- **One iPhone unit test failed on GitHub** and had passed here: it waited 100 seconds for WebKit to take away a store that Nexus had already emptied. Seen on a busy machine on 2026-12-28 too. It now checks what Nexus promises: emptied at once, and gone or noted for the next launch.
- Owner feedback: none recorded yet.

### 2026-12-29, testers' feedback on the extension, then the Mac and iPhone   (agent: Claude Code, Claude Opus 5.6)
Prompt: "Students don't necessarily want everyone around them in class seeing their grades on the homepage [...] star assignments [...] Prioritized [...] Schoology Plus [...] Keep this a focused update", then "close the remaining Apple app feature gaps and move both products toward release readiness, not introduce unnecessary features" (shortened)
- **Extension 1.4.19:** one eye covers every grade on screen, a star puts work under Prioritized, panels can be moved from Home, the welcome names Schoology Plus. Covering is visual only: reading, history and sharing go on.
- **Extension 1.4.20, a bug of 1.4.18 found by the audit:** what was typed into the school schedule on Schoology's own page was silently lost. Nexus lives in a shadow root there, and an event forgets its field while the change waits for storage. The test had only used the extension's own page. It now uses both, fails on the old code, and a static check refuses the pattern.
- **Mac and iPhone:** grade history, GPA and what-if on the Mac; Apple Calendar shown on the iPhone; bookmarks; covering grades and Prioritized on both; school timetables to start from; reporting a problem. On the iPhone one eye serves Nexus and the extension inside it.
- **Handing in** was tried only at the invented school: words and a picture arrive whole.
- **Staying signed in:** nothing more can be done properly. The school decides how long a session lasts, and Schoology's ends when the app is closed for good.
- **Camera and microphone:** the hand-in page can record a video, and iOS ends an app that asks for the microphone without saying why. The text was missing. Reasoned, not seen: a simulator has no camera.
- **Icons:** three cheaper ways to store them were measured and none was worth it, so all 40 stay.
- **Backups:** bookmarks in an altered backup were not checked before being restored. They are now.
- **Class times on the iPhone:** a class was only copied in when the schedule was made, so a course that came later, or a class of a student without Schoology, could be put in no period. Both can be chosen or added now. Found by looking at a picture of a passing test.
- **The Mac app can be packaged for others** by `NexusDesk/scripts/package.sh`, rehearsed without a certificate: there is none on this Mac.
- **On the Mac, in simulators:** 692 shared tests and Desk's 5; the iPhone's 62 units and its screens in groups: looks 21 of 21, courses 13 of 13, work and settings 28 of 29, school and calendar 12 of 13. Both failures were the new work's: a test pressed the new list of periods instead of the class below it, and the label for VoiceOver had become "95 percent". Corrected, run again, passed. The app with Schoology inside: 13 of 13. The extension: 1,714 checks, 14 real-Chrome scripts, upgrades from 35 betas.
- **Other sizes:** the tour and the accessibility audit on an iPhone SE, the tour and the split view on an iPad mini, in simulators made for it and removed. Two failures, both the test's: it pressed a row lying under the filter bar, and a way back that an iPad does not have. The pictures showed nothing wrong.
- **From build 66, the one on the owner's phone, to 68:** 37 of 37 comparisons, every stored file and grade reading kept.
- **GitHub:** Windows, Android, the extension and the portable core passed. Desk passed on a second try, the first having found no Mac free. Mobile found none twice, then one unit test failed there: it also timed WebKit's emptying on a busy Mac, and counted the tries of an earlier test still going on behind. The app was right. The test now measures only its own store, with that disturbance made on purpose.
- **Not on the owner's iPhone:** it was away. What to look at there is in `phone-session.md`.
- Owner feedback: none recorded yet.

### 2026-12-29, build 68 on the owner's iPhone   (agent: Claude Code, Claude Opus 5.6)
Prompt: "Phone is ready", then "i put in my schedule and winter break on my computer on the website, it should sync over to the phone right?"
- **Installed over build 66** after a private copy: 150 files before and after, 605 records, three of them different only in their times, 19 of 19 grade readings the same.
- **A wrong date found:** the documents said the app would open until January 4. That was a test runner's profile; the app's own ended on January 1, and installing again would have kept that. New profiles were made, the old ones kept. It runs until January 5 now, and `device.sh` prints the date.
- **Seen on the phone, touched through Device Hub, on the real school:** the eye in Nexus and in the Schoology tab, also after a restart; the star in both; the one-touch sign-in. Nothing handed in, no schoolwork or setting changed.
- **The schedule does not come over** as the owner's machines are set up: see `HANDOFF.md`, "Seen on real devices".
- **Left to the owner:** iOS's question for Apple Calendar, the hand-in page's pictures and video.
- Owner feedback: none recorded yet.

### 2026-12-29, one student on three devices for real; build 69   (agent: Claude Code, Claude Opus 5.6)
Prompt: "Update and link. Back up all real data first, compare the schedules on each device and preserve the latest intended changes, including winter break. Verify that sync works in both directions and that older data cannot overwrite newer entries. Make the latest Desk my daily-use installation [...]" (shortened)
- **Copied first:** all three of Desk's data folders, both apps, the phone's data and a complete backup from Chrome. The whole link was then rehearsed on copies, and only afterwards done for real.
- **The rehearsal found a bug:** a semester made in the extension carries no "when a day is removed" setting, because it takes it from its year. Desk and the phone could not read it without and dropped it silently. They fill in the usual value now; regression test in `CalendarSyncTests`.
- **Which schedule counts:** the one that began last. The old one from 2026-12-15 would have hidden winter break until the second semester, so it was archived in Desk after linking. The phone took that over although its own copy said otherwise.
- **Seen on the way:** after a long break Desk said "Next: Monday" for a Monday four weeks off. Past a week it names the date.
- **Seen on the real devices:** the numbers are in `HANDOFF.md`, "Seen on real devices". The test event was removed again.
- Owner feedback: none recorded yet.

### 2026-12-29, worlds: the design milestone; extension 1.4.50   (agent: Claude Code, Claude Opus 5.6)
Prompt: "Nexus — Major UI, UX and Customization Overhaul" (long brief), then "it need like personality, it needs to feel whole [...]", "please don't confuse simplicity with personality, or user-friendliness with fewer customization options", and "I really like the Worlds concept and interactive customization studio. However, hold off on the fox, companions and mascots entirely for now." (shortened)
- **The direction:** a theme is a place, with its own typeface, shapes, bar and family of pictures. Courses take their covers from it by themselves; a cover the student chose is never replaced. A mascot was proposed and dropped by the owner; so was anything like a game.
- **Extension:** Make it yours beside the live page (keep, undo, reset), Home rebuilt around one sentence, first run with a choice of world, grade history as steps with a plain switch, covers that play while in sight (Always, On hover, Never), separate switches for sharing the theme and the course pictures, no background picture unless chosen.
- **The nearly invisible navigation** the owner photographed: Schoology's own bar kept its text colour on a bar the theme had recoloured. The text now follows the bar; the audit measures it in every theme.
- **New mark:** the N's right stem is the pin of the Day Line. One file of numbers (`Artwork/shapes.py`) draws it for every product.
- **Desk, Mobile, Windows, Android** wear the same worlds. Desk can stay in the background when macOS opens it at login.
- **Found by measuring:** a typeface joining after the page had loaded restyled everything (long feed 15 % slower, now about 3 %), so it is added with the theme; Chrome keeps every decoded frame, so cards got small copies of the films (591 to 346 MB on the default Home). Numbers in `performance.md`.
- **Checked:** the extension's eight suites, `audit.py`, fourteen real-Chrome scripts, three against a Release Desk 70; upgrades from all 36 packages; 653 shared Swift tests; Windows' self-check on this Mac (not Windows); the iPhone's appearance and accessibility tests in a simulator. Looked at: the extension in many themes and widths, Desk, iPhone (simulator), Android (emulator), Windows' interface (drawn on this Mac), the website at two widths.
- **Not checked:** 1.4.50 in the owner's own Chrome, build 70 on the owner's Mac or iPhone, any physical Windows or Android device, the remaining iPhone screen tests and Android's own tests after this change. Editing and deleting events between Desk and Chrome is proven with test copies, not on the owner's own calendar.
- Owner feedback: "I'm not satisfied with 1.4.50. [...] it still feels like an engineering project rather than a polished consumer product." Not distributed.

### 2026-12-29, night, the design again from the start: a preview   (agent: Claude Code, Claude Opus 5.6)
Prompt: "Change your approach completely: Work exclusively on the extension for now. Design an outstanding default dashboard and one genuinely beautiful alternative theme before expanding further. [...] Stop for my visual approval" (shortened)
- **Studied:** BetterCampus's public site, its gallery and the Pixels theme. What makes them hold together: one idea per theme, art by one hand in one palette, an interface that steps back behind it, and choosing by picture. Nothing of theirs was copied or kept.
- **Why 1.4.50 looked finished to us and not to the owner:** the invented account had short names and a busy day. The preview has long names, a break and a first day.
- **Made:** `design/next/`, outside every product. A default whose courses wear covers drawn for their subject in overprinted inks; Nocturne, eight pictures of one night garden; customising under the live page. No picture files: all of it is drawn by 26 KB of script.
- **Checked:** used by hand in a browser; undo, redo, cancel, save, own pictures and every control pressed; text contrast at least 4.5 to 1 on the default's day bar and lists in six ink sets on three grounds; 1470, 1024 and 700 px wide.
- **Not made:** the other pages, real data, the change from old looks to new ones. No product was changed.
- Owner feedback: "This is a significantly better direction. Preserve the new layout and visual identity rather than starting over. However, I'm not ready to approve integration yet." The geometric covers "feel like textbook illustrations".

### 2026-12-29, night, the preview refined: animated art and a real gallery   (agent: Claude Code, Claude Opus 5.6)
Prompt: "I want genuinely beautiful, detailed, smoothly animated artwork with personality. [...] I'd rather have three outstanding themes than fifty mediocre ones. [...] Stop for my visual approval again." (shortened)
- **Art:** Pop-up (layered cut paper), Nocturne (the night garden, redrawn with light and depth), Marbled (ink patterns of old bookbinding, worked out on the graphics chip). 24 animated pictures, no picture or video files.
- **Page:** weights down to 400 and 500, the schedule is a thin line, names lie under the covers, the side bar is quiet.
- **Customize:** Themes, Colors, Fonts, Covers, Backgrounds, Cards, Navigation, Layout, Motion, each changeable alone; drawer resizes; search, filters, favorites; pointing at a card shows it on the page.
- **Checked:** 60 frames a second in headless Chrome with the real graphics chip for the three themes; undo and redo through every kind of change, cancel, save, search, favorites, uploads; contrast at least 4.5 to 1 in nine colour sets on plain grounds; 1470, 1024 and 640 px; reduced motion starts paused.
- **Not checked or made:** battery use over a school day, older computers, contrast over a student's own picture or colours, other pages, real data. No product was changed.
- Owner feedback: "Approved. This is the visual direction I want for Nexus. Preserve it and begin integrating it into the actual extension."

### 2026-12-30, Extension 1.5.0 beta: the approved design on every page   (agent: Claude Code, Claude Opus 5.6)
Prompt: "Approved. [...] begin integrating it into the actual extension. [...] Don't sacrifice existing functionality to achieve a cleaner interface. [...] Full feature parity is mandatory." (shortened)
- **Made:** the design on every page, the Customize drawer, the gallery, six themes with living artwork (three new), a parity checklist written first and a script that compares every control of two versions.
- **Found by looking and measuring:** a first Home in Nocturne took 6.4 s to draw, longer than the page waits, so Schoology showed instead; blur is now done once on a finished picture (about 0.1 s). Living pictures were blank in the cover picker. Contrast of quiet buttons was 4.2 to 1 in fourteen themes. All fixed.
- **Learned:** Desk and `kit.js` recognize a problem by its sentence ("no list Nexus recognises"): never change the spelling of a stored message.
- **Decided:** interface words in American English. The four older arrangements became one choice, where To do stands. Native products unchanged; living themes left out of `Contracts/`.
- **Not checked:** the owner's own Chrome and data, a real school's pages, battery over a school day, older computers.
- Owner feedback: "pressing like anything bring up the bottom bar, the sid bar covers the bottom bar". Both fixed the same day (Customize drawer: its left edge, and the address that kept asking for it), with tests that fail on the code before.

### 2026-12-30, Extension after 1.5.0: calmer drawer, smaller interface, performance, artwork research   (agent: Claude Code, Claude Opus 5.6)
Prompt: "when i hover over stained glass, it spazzes [...] only have it preview if you actually click on it, also zoom out the ui, it feels super packed", with a brief for a performance review and artwork research. (shortened)
- **Made:** themes are tried on press only; text 13 px and tighter spacing as the new middle; a paced stage; a gallery that plays under the pointer; Settings that opens at once; smaller caches. `tests/perf/live.py` measures all of it. `docs/artwork-sources.md`.
- **Found by measuring:** drawing was not the cost, changing the screen was. A quarter of the pixels saved nothing. One small picture 20 times a second takes 10.6 % of a core, so "under 10 %" is out of reach for lively art in any format.
- **Tried and dropped:** starting the films together (no change), three interleaved rhythms (more moments, more cost), GIF, WebP, WebM, a CSS sheet of frames.
- **Learned:** Chrome's fast test clock never delivers an animation frame: tests must not wait for one.
- **Checked:** page suites 1,770, audit 1,102 screens and 637 controls with 0 findings, eleven real-Chrome scripts. Not run: the three Desk sync scripts and the upgrades (nothing stored changed, no package made).

### 2026-12-30, night, Extension 1.6.0 beta: the student's own workspace   (agent: Claude Code, Claude Opus 5.6)
Prompt: "Nexus currently feels like it imposes the developer's vision of the perfect school experience onto its users. [...] I do not want Nexus to become a BetterCampus clone. I want to understand why its experience feels natural, intuitive, personal and enjoyable, and apply those principles through an original Nexus design." (a long brief, shortened)
- **What was wrong with 1.5.0:** it could be dressed, not arranged. Parts of Home were on or off, the side bar was fixed, the drawer hid half of the page being arranged, and customizing was sorted by property and not by place. One control did nothing at all (Cards, Material) and no test had noticed.
- **What was learned from BetterCampus' public page:** each thing carries its own small control where one looks at it, the choice shows on the real page, and leaving keeps the old. Nothing of it was copied.
- **Made:** product principles in `DESIGN.md`; Home and the side bar arranged by the student; ⋯ menus with Undo; three Homes to start from; Studio; keep when changing theme; earlier looks; origin and version rules in theme files; `docs/theme-format.md`.
- **Decided against:** a free grid (nobody wants to be a layout engineer, and it breaks at small widths); hiding Home, Settings, Customize or Original (a way out must stay); a second editor for Studio (it is the drawer, grown); more generated artwork; anything of a server.
- **Found by looking and by the wider audit:** Done cut off in Studio below 1,240 px; shortcuts pushing Customize out of a low window; drawer text hard to read in Retro; a menu that swallowed the next press; the selected place in the bar just under 4.5 to 1 in two themes, hidden until then because colors were measured while they faded.
- **Tests:** the audit now also opens Customize and Studio in every theme and presses their controls; the upgrade test arranges a Home in the old version first; the page tests run in a window wide enough for Studio.
- **Not checked:** the owner's own Chrome and data, a real school's pages, a slow computer, a student who is not the owner.
- **Speed:** old and new measured in turn: the same, except the Covers tab, a little heavier (24.5 to 26 to 32 percent of one core). A game ran on the Mac all the while: `docs/performance.md`.
- **Package:** `Nexus-Extension-1.6.0-beta.zip` from `2e8ef98`; checks and hash in the extension's changelog. Parity walked after packaging: no function gone.

### 2026-12-30, Extension 1.6.1: the side bar off Studio   (agent: Claude Code, Claude Opus 5.6)
Prompt (with a screenshot of Studio on the school's page): "hold off on artwork for now. [...] why is thew menu bar always over it"
- **Cause:** the workspace stands inside Schoology's own layer, the side bar outside it. The drawer was placed beside the bar for that reason the day before; Studio was then made to cover the window and did not get the same thought.
- **Why no check saw it:** 1,276 screens were drawn on an invented page without such a layer, and the checks asked whether controls exist and can be read, not whether something lies on them. Screens of 1.6.0 were called good on that ground.
- **Made:** the bar steps back by what is open; the invented pages are layered like the real one; checks at the pixel.
- **Artwork is on hold** (owner).

### 2026-12-30, Cloudflare prepared   (agent: Claude Code, Claude Opus 5.6)
Prompt: "Let's finish setting up Cloudflare for Nexus [...] keep this session focused on infrastructure preparation. [...] Do not begin substantial backend implementation, publish anything, purchase a domain, enable paid services or deploy publicly."
- **Made:** `docs/cloudflare.md`. **Decided:** sync over Cloudflare is one more transport for the sealed files that exist; accounts without passwords or addresses; website and service apart; accounts last.
- **Found:** the GitHub app is installed; the owner then signed the tools in, and the account is empty. From Cloudflare's side the repository is not found yet. R2 and Access ask for a payment method even when free.

### 2026-12-30, Extension 1.7.0: a refinement of 1.6   (agent: Claude Code, Claude Opus 5.6)
Prompt: "this is by far the closest we've gotten to what I want. However, it still doesn't quite meet my standards for visual polish, personality and intuitiveness. This is a refinement pass, NOT another fundamental redesign. [...]" (shortened)
- **Made:** what `NexusExtension/CHANGELOG.md` lists under 1.7.0.
- **Found:** completing work existed on every screen, in three copies with two different ways back; now one function. The Covers cost was the pointer, not the gallery. Under Studio's gallery, the save section held 40 percent of the height for things needed once.
- **Decided:** collections in a list and not a row of chips; no second completion control; no new artwork, themes or native work.
- **Checked:** Checked on that commit: the eight page suites (1,828 checks), `audit.py` (1,276 screens, 1,177 controls pressed, 0 findings), eleven real Chrome scripts, upgrades from all 40 earlier betas with a complete backup restored into a clean profile, 0 failures. Not checked: the Desk scripts, a real school's page, the owner's own Chrome and data.
- **Not checked:** the owner's own Chrome and data, a real school's page, the Desk scripts.

### 2026-12-30, Extension 1.5.0 again: the number held; progress, tasks, Studio only   (agent: Claude Code, Claude Opus 5.6)
Prompts (shortened): "Reset both the internal and public extension version to 1.5.0 [...]"; "[...] every Nexus Extension update must remain version 1.5.0 [...] Add assignment completion progress [...] Fix course cover switching [...]"; "clicking Customize anywhere in Nexus should take the user directly into the full Studio interface"; then, on seeing the first ring: "oh fuck no copy the exact style of better campus, that looks nothing like it"
- **Made:** what `NexusExtension/CHANGELOG.md` lists for this build.
- **The first ring was thrown away:** one ring cut into classes, a design of our own as the brief had asked. The owner wanted BetterCampus's: rebuilt from its public demo and film, by eye, with own code. Left out: streak (excluded by the owner before), their calendar sync button, the announcements tab (Nexus reads no announcements).
- **Lower number:** Chrome takes it with Reload; the upgrade battery to the reset build passed from all 41 earlier packages, with a real Reload besides.
- **Artwork:** researched, nothing downloaded: `artwork-sources.md`.
- **Checked:** the eight page suites (1,873 checks); eleven real Chrome scripts; `audit.py`; upgrades from all 41 earlier packages, with a complete backup restored into a clean profile; a real Reload over 1.7.0. Home at rest uses 0.5 percent of a core with the ring, one tick draws at 60 frames, no canvas stays.
- **Found by the audit:** class names on the new cards were too faint in 26 themes (324 places, down to 2.25:1). They now move toward black or white as far as each card needs. Drawn again in all 55 themes: 0 findings.
- **Corrected in the tests, not in the product:** the ring's percentage taken for an invented one of the reading, a replaced upload expected to be deleted, a dismissed notice expected under the bare number.
- **Not checked:** the Desk scripts, a real school's page, the owner's own Chrome and data.
- **Found by CI:** confetti for a hand-in waited for a panel that a second drawing of Home had already replaced, and never came. Not a flaky test: forcing the second drawing repeats it. Fixed, with that drawing now in the test; packaged again in a folder of its own.

### 2026-12-30 and 31, One Nexus: the optional service, accounts, community, website, updates; the apps brought closer   (agent: Claude Code, Claude Opus 5.6)
Prompt: "begin the next major Nexus development milestone [...] make Nexus feel like a complete, connected, polished ecosystem [...] implement as much of the following as reasonably possible. [...] prioritize secure foundations and complete working functionality. Do not rush, leave everything half-implemented or pretend untested features are production-ready." (shortened; Cloudflare only, nothing public, nothing bought, extension stays 1.5.0)
- **Made:** `Cloud/` (three Workers, a database, sealed accounts, dashboard with passkeys); accounts, sync, feedback, gallery and school schedules in every product, invisible while no address is set; the website with a live demo; the student's own tasks shared (protocol 4); progress rings, the six living themes and eight moving woodblock prints in every app; one signed check for updates on Mac, Windows and Android.
- **Decided:** an account has no name, mail address or password, only a recovery code: nothing to leak, no mail service, and nobody can reset it, us included. Sync over the service is the sealed folder that existed, so its merge and tests are the old ones. The dashboard signs in with its own passkeys, because Access asks for a payment method. Pictures in feedback lie in D1 for the same reason (R2). Updates are trusted by a signature made on the owner's Mac, never by the service.
- **Decided against:** Sparkle now (needs a notarized app to be any use); an own drawing engine for the living art in the apps (films of the same drawings instead, 15 frames a second); a Schoology reader in Desk and Windows; confetti in the apps.
- **Found and fixed on the way:** two sets of covers with one inner name (`garden`), so ten themes wore Nocturne's pictures; an upload with "only if it is not there" could overwrite a file that arrived while it was on its way; a development service without its key would have been open; while a version went to a tenth of the devices, the rest were offered nothing; an open computer window asked the service once a minute all day.
- **Failed first:** the films were made before the page had drawn; the Windows films were four times too large; browser scripts side by side shared one port.
- **Not checked:** anything over a real network or on Cloudflare; many users at once; the Windows installer started by the app on a real computer; the service's screens on a real phone; a security review by somebody else.
- **Not built:** the tools for preparing files before handing in; a GitHub connection beyond a link on each report; Sparkle; anything that needs the owner's sign-in at Cloudflare.
- **Found while measuring and testing, late that night:** the seventh painted cover tripled the cost of Home (Chrome's store of decoded frames overflowed; `performance.md`), in every build since the first 1.5.0; VoiceOver was never told the day at the top of the phone's Today, since a title
  in our own typeface is left out of what iOS reads; a change made elsewhere reached Chrome only every 15 minutes, now also when Nexus is opened; an empty box under finished work on Android.
- **Tests that were wrong, not the program:** the page suites run on Chrome's virtual clock, where waiting "five seconds" lasts no time and a frame may never come: wait for what a frame does with something that takes real time (`until` in `ui.test.html`). `perf-baseline.py` gave Desk's wake-ups since the start as wake-ups a second.
- **Still open:** XCTest waits a minute at each touch in `testAProjectWithItsParts`, in three of five runs, with the app at 0 % and at rest. Two causes were guessed (the progress ring on the hidden tab, the order of the tests); both were wrong and nothing was kept for them. It passed twice.
- **Five tests of the apps against the service were skipped** on GitHub, which rightly made the Mac's run red. `Cloud/test/apps.mjs` starts the service and runs them; it is part of `NexusDesk/scripts/test.sh` and needs `npm ci` in `Cloud/` once.
- **Not explained:** once, with three browsers and a build beside it, `testEveryScreenOfAVeryLargeAccount` took 257 s where it takes 0.5. The process wrote nothing to the system's log in that time; four runs and the whole suite afterwards were normal.
- **Updates tried:** 0.5.0 to 0.7.0 on the Android emulator (tasks, a finished one and the theme kept); the Windows installer over a running Nexus, which opened again by itself with the work as it was (on GitHub's Windows).
Owner feedback and approval: none recorded for this session.

## 2026-12-31: less text, more color (extension 1.5.0, same number)

Request: too much text, dropdowns, the right column missing outside Home, the GPA as a course card, the feel of BetterCampus, and smaller tests.
- Looked at BetterCampus's public page (nothing of theirs copied): color per class, few words, things that look pressable. Home, course cards, Grades, Assignments and Settings changed to match that; details in the extension's changelog.
- Found on the way: the side bar kept Home lit after changing screen; a switch inside a `.check` label was squashed to a dot.
- Tests: page suites `ui`, `core`, `page`, `look`, and one upgrade from 2026-12-30-f48a581. Not run, by the owner's wish: the other Chrome scripts and the other upgrades. Scripts in `tests/e2e` that press things on Grades (`links.py`, `audit.py`, `parity.py`) may need new selectors.
Owner feedback and approval: asked for the direction; the result not yet seen by them.

## 2026-12-31: One valley, the what-if back, a Home that is alive (extension 1.5.0, same number)

Request: the what-if panel in Grades instead of the progress column, less empty space atop Home, cohesive looping covers, the atmosphere of BetterCampus.
- The owner's "bar on the right" of the pass before was the what-if on Schoology's own report. It is now in Nexus's Grades too.
- The dark themes wore a mix of painted, photographic and drawn space pictures. One valley replaces that for plain themes. Seven cards on one page: 10.5 % of one core, Nocturne 15.5 %, reduced motion 0 (headless Chrome on the owner's Mac).
- Judged from rendered pages in Midnight, Nexus dark and light, and Nocturne, wide and at 820 px. Tests: `ui`, `core`, `page`, `look`, one upgrade from 2026-12-31-3b455f2.
Owner feedback and approval: not yet seen by them.

## 2026-12-31: Motion, theme colors, one way in (extension 1.5.0, same number)

Request: one polish pass before the package: small animations, class colors and badges that suit the theme, Schoology's top bar as part of Nexus, a better GPA card, no floating button beside the side bar, clean course names in the what-if.
- Judged from rendered pages in Midnight, Nexus light, Ocean and Red Fuji, a course page, the what-if panel, 820 px, and frames taken in the middle of each movement. That showed a finished row losing its look as it left, the GPA text running into its rings, and the new panel wearing the calendar's `.quick` class. A test found that the new course names were never filled in.
- Cost of Home with seven moving covers: valley 7.9 % of one core, Nocturne 12.7 %, reduced motion 0 (headless Chrome, the owner's Mac). Longest frame in a theme change: 17 ms.
- Tests: `ui`, `core`, `page`, `look`, `parts.py`, `marks.py`, one upgrade from 2026-12-31-e8229a3. A real Schoology header was not available: the top bar was judged on a simple stand-in.
Owner feedback and approval: not yet seen by them.

## 2026-12-31: Security milestone (extension 1.5.0, same number; Desk 1.5.0, Mobile 0.10.0, build 70)

Request: an outside audit of the beta found weaknesses. Check each point, harden every product and the service before anything is opened, prove it with tests, publish nothing, and say honestly what is left. What was found is in the report to the owner, not here: this repository is public.
- **Extension:** the screens on Schoology's page moved into a frame of the extension's own; the worker lists what a page may ask; the school's server says who is signed in; signing out closes every tab; credentials have a store of their own; backups can be locked with a password; "Are you sure?" is Nexus's own dialog there.
- **Service (not deployed):** all switches off at first; tokens run out and are replaced; what changes an account asks for the recovery code; new keys for a lost device; limits by address, account, day and in all; old accounts and feedback go by themselves; it refuses to run without its secrets.
- **Apps:** the same account rules; signed visits instead of a password on the home network; words about plain http; workflow actions pinned; the Android toolchain checked by its signature.
- **Decided:** a frame and not a closed root, since a closed root alone does not keep a page's scripts out. Recovery code and not a second password: no new secret to lose. No promise about cost on a paid plan.
- **Failed first, and changed:** an answer lost while the worker starts took Nexus off the page until it was loaded again (seen at each cold start on the phone; now it asks again). Browsers may refuse a frame their own dialogs, so each question would have been a silent no. A frame using `tabs` ends Safari's page process; it goes through the background there.
- **Tests that were wrong, not the program:** the two students share classes in the invented school, so the second one's own reading looked like the first one's data; the schedule script typed into a box that had become a list; the parser page lacked `guard.js`.
- **Not checked:** Cloudflare itself, a real school, a real phone, a real Windows computer with a phone on one network, anybody else's review.
Owner feedback and approval: asked for the milestone; the result not yet seen by them.

## 2026-12-31: Ready for the Chrome Web Store (extension 1.5.0, same number)

Request: prepare the first public release of the extension as "Nexus for School": settle how long an account's identity is believed, the store's texts and pictures, website, privacy, support and demo, a safe way from the beta, GitHub's private reports and alerts. No new features, nothing deployed, bought, uploaded or submitted.
- **Identity:** the school's answer counts for five minutes and one browser session, and there is nothing older to fall back on. When it is missing Nexus opens for nobody, says so, and looks again.
- **Two packages from one source.** The store's has no key, no Nexus Desk and no place for a service, since the store asks that nothing shown is out of order and no permission is there for later. Desk is not public and answers exact IDs only.
- **From the beta to the store:** another ID, so other storage. The backup carries it; `migrate.py` compares every value in a real Chrome.
- **Website:** the extension first, the apps only as "being tested". The privacy page is now made from the store's policy instead of being compared with it. Pictures taken anew.
- **Found on the way:** the demo had been empty since the security milestone (a file of the background was not copied, and Chrome's session storage was missing in it). No check opened the demo; `Website/check.py` does now. Studio offered an empty Community tab in a copy without a service.
- **Tests that were wrong, not the program:** the sync page read with Chrome's fast clock stopped half done; in real time it passes, as `scripts/test.sh` runs it.
- **Not checked:** a real school's page, the store's dashboard and its live wording, Schoology's terms, a lawyer's view, the phone and Mac apps (not touched; the Safari copy was only built).
Owner feedback and approval: asked for the preparation; the result not yet seen by them.

## 2026-12-31: Release review, feedback and the dashboard (extension 1.5.0, same number)

Request: first a last review before the store (who is signed in, storage and the store's rules, Schoology's terms, the name, the package, two dependency alerts, the website for Cloudflare Pages). Then feedback from the extension and the website, and the first real version of the owner's dashboard, both to work at the first public release. Nothing deployed, bought, accepted or published.
- **Storage:** the store's user data FAQ asks for strong encryption at rest. The store's copy now does that (AES-256-GCM). The key lies in the same browser profile, and the documents say so. The betas stay as they are, so the daily copy keeps opening in older ones.
- **Who is signed in:** closed the ways in which an answer for one student could still count for the next. The price: a Nexus page opened anew while the school is unreachable shows nothing until it answers.
- **Feedback:** one form in the extension, one on the website, no account. Each thing beyond the words needs a tick; the last error goes as its kind and a place in our own files. What looks private is taken out before sending, and the student sees the result first. The list of what was sent belongs to one student, not to the browser.
- **Dashboard:** overview, inbox with groups, notes, answers and priorities, feature requests, versions, service, notices, switches, record, access. What is not open yet is on a shelf of its own.
- **Decided:** the service's address on workers.dev, since a domain costs money; it is in the package, so changing it needs a new one. Direct Upload for the website, since a Git connection would publish every push. No analytics, not even counts by student.
- **Failed first, and changed:** signing in again left the dashboard on the page of the visit before; "Check for answers" showed with nothing to check; a fresh service called its first cleaning a fault.
- **Tests that were wrong, not the program:** the exchange with Nexus Desk could not find its own copy of the app through a link and left it open; two scripts still expected the store's copy to name no service.
- **Not checked:** Cloudflare itself, Turnstile with a real key, a real passkey device, a real school's page, the store's dashboard, the general terms of Schoology and PowerSchool (behind a check for robots, not circumvented).
Owner feedback and approval: asked for both milestones; the result not yet seen by them.

## 2026-12-31: The findings of an independent review (extension 1.5.0, same number)

Request: check eight findings and two small ones against the code, fix what is confirmed, before the first public release. No new features, nothing deployed, bought or accepted. All were confirmed, in whole or in part.
- **Storage:** a record that cannot be opened is an error now, not an empty record. Nothing is written over it, no new key is made while sealed records exist, and a page says what it is about, with two ways on: try again, or set it aside unchanged.
- **Accounts:** a page that was let in before needs the school's word as much as a new one. While it is missing the page is covered and saves nothing; what was being written waits in it for the same student only. The price: while Schoology is unreachable for more than five minutes, open Nexus pages are covered too.
- **Feedback:** words only, in both forms and at the service. The day's room is shared out between website and programs, opens over the day, and tightens for each network as it is used up; only what is about to be kept is counted. An ordinary school behind one address has 150 a day instead of 60. Email addresses go within 90 days of sending. Turnstile's answer must be for our address and this form, and its own outage is not blamed on the student.
- **Away or blocked:** a filter's page is no longer taken for an answer; an unsent message outlives the page. Sending no longer holds up saving a note.
- **Decided:** `workers.dev` stays for the launch, with a written way to a domain. Access is prepared in the code and switched off, since it means terms and perhaps a payment method that only the owner can accept.
- **Not claimed:** the limits make a flood dear, not impossible.
- **Failed first, and changed:** Chrome gives stored objects back with their keys in another order, so the check of a set-aside copy refused each time. The website's demo closed itself, since nobody vouched for its invented student.
- **Not checked:** Cloudflare itself, Turnstile and Access with real keys, a real school's page, a real school's filter.
Owner feedback and approval: asked for the fixes; the result not yet seen by them.

- **Dashboard at launch:** passkeys only, decided by the owner on 2026-12-31. Cloudflare Access stays prepared and off. Documents only; the packages are unchanged.

- **Side bar:** Feedback in the place of Original; "Show original Schoology" is in Settings, Appearance. Asked for by the owner.

- **Owner's list of 2026-12-31:** the side bar comes back at once after Cancel in Feedback; an answer to feedback stands at the top of Home until "Got it"; a set of covers chosen for all classes dresses every class in one press (their own covers can be put back, uploads stay under Yours); Home and Courses fill a wide or far zoomed out window. Asked for by the owner; the result not yet seen by them.
- **Website:** movement tied to scrolling, and arrows that draw themselves, in the style sheet alone. Nothing moves for somebody who asked for less motion. Not deployed: it waits for the owner's approval of the design.

- **Dashboard, 2026-12-31:** Analytics (store, website, feedback, service; days kept in `stats`, since Cloudflare forgets after 32 days). A number without a source is a dash. The store's interface gives users and installs but no ratings. Cloudflare's numbers come through a binding, so the optional token is gone. Icons, quieter page changes, dialogs of its own, filters folded away. Asked for by the owner.
- **A passkey for every tab:** the cookie alone opens nothing; a second secret lives in the tab. A reload keeps it; a new tab, a closed one, or fifteen idle minutes ask again. Asked for by the owner.
- **Website:** deployed. Before and after on the front page; "before" is a real page with every name, post and picture replaced. All texts rewritten twice, because they read as if written by a machine.
- **Studio** follows the theme's light or dark, or stays as chosen.
- **Words:** README, settings, store listing and most sentences of the extension rewritten in the owner's plain voice, as on the website.
- **Website:** prepared for search engines, with Google's verification file. Deployed.

## 2026-12-31: the independent review's findings, sixth candidate

- **Feedback:** answers are individual, receipts sealed, never dropped, changed in one step; a code for the website and for reports without an account. Service, dashboard and website deployed.
- **Found by trying the store package against the real service:** a report sent while no account was open lay in a list nobody sees later. It comes with its code now.
- **Texts:** the pages opened last are named in the store listing and on the first screen; policy and Settings say the feedback list is encrypted. Analytics keeps new installs, active users, website visits and Cloudflare requests apart by name.
- **Artwork:** every media file in the store package is the repository's own copy; the pixel pictures are matched to the drawing code. None of the owner's private pictures is inside.

## 2027-01-01: submitted, and a private theme

- **The owner submitted the extension to the Chrome Web Store.** Waiting for review.
- **Private themes:** `own/covers.json` may hold `themes`, checked like imported ones (`NexusThemes.addOwn`). Seen in a real Chrome, with invented courses.
- **Test:** the travel checks of the interface pinned the clock to December but left the calendar on the real month, so they failed from January on. They press Today now. The calendar itself was right.
- **Top bar:** a school with a white bar had it treated as a card (`recolor.js`, `bar`). Fixed, and `topBar` is a new optional color in the contract and both cores. Checked with an invented white bar, not on the real school. The version in review has the old behavior.
- **Schoology's pages:** `data-nx-bg=ground` for a white sheet at least 60% of the window wide that stands straight on the page (`recolor.js`). Studio draws a stand-in for the school's bar (`schoolBar` in `views-make.js`). The dark icons on the real school's bar were not reproduced: two likely causes are handled (a drawing that arrives late, or is kept in another file), to be confirmed by the owner.
- **The icons, found:** they point at a drawing kept once for the page, and a style rule that names an ancestor never reaches what `<use>` shows. The four ink rules name none now. Reproduced and fixed with an invented bar; the owner's screen still has to confirm it.
- **Site-wide background check:** the calendar, grade chart, GPA, Insights, What-if, course header and bookmark form wear `--nx-sheet` (the background, as see-through as the cards). On Schoology's pages white without an edge is the page, so the foot's links are words again.
- **Beta Program:** a page on the website, Beta releases in the dashboard, `GET /v1/beta` between them (`Cloud/src/betas.js`, migration `0004_betas.sql`). Service, dashboard and website deployed. Nothing is published: the owner has the Drive link. No extension code changed for it.
- **Beta or store in the inbox:** by the extension's ID in the browser's Origin header (`copyOf` in `feedback.js`), since the number is the same. The store's ID is not known here yet (`STORE_ID`).
- **Seventh candidate (`5d77976`):** the owner took the sixth back from review. Everything of this day is in it; three store pictures were made anew. The beta's instructions name the website's Beta page and the Feedback button.
- **Beta releases:** the version is filled in, an empty one is named as such, and publishing the number of an earlier beta asks once more. Dashboard deployed.
- **Published by the owner:** the first beta (`5d77976`) on the website, its Drive file the same bytes as the tested one; and the seventh candidate uploaded to the Chrome Web Store.
- **The store's ID** is known and in the service: reports from the store's copy say so. The listing is pending review.
- **Resolving a report:** the answer and its end are one box ("Send and mark done", "Send and decline", or only the answer), with "Open it again" afterwards. State, priority, labels, spam and delete are folded under More options and save by themselves. What is being written outlives a change beside it. Asked for by the owner. Dashboard deployed.
- **1.5.1 begins (owner):** everything new goes there until it is published, then 1.5.1.1 or 1.5.2. First in it: an answer to feedback reaches Home within a minute instead of a quarter of an hour. The wait also began again with every press on Check for answers, which is why the owner did not see theirs.

### 2027-01-01, the foundation for one Nexus on every device   (agent: Claude Code, Claude Opus 5.6)
Prompt: the owner asked for the foundation of the whole ecosystem: usable without an account, through a Google Drive of the student's choice, or through our own sealed cloud; connecting devices easy and secure; no data loss. "I want meaningful, working, tested progress rather than just planning documents." The plan was shown first and approved: "Start building. I like the direction." With it: the Google account is independent of Schoology, work outlives a school, three equal ways, care with pairing, lost devices, recovery, deletions, offline changes and conflicts.
Assumptions and decisions (with why):
- The exchange, the merge, the sealing and Nexus Cloud stay. A Drive checks nothing, so the devices themselves decide who belongs (`DeviceRing`), with new keys when one is taken off.
- Six digits are compared and never typed, after a promise of the keys. A typed code of six digits could be guessed by whoever can write in the place.
- Only `drive.appdata`. Nexus never ends its access by itself, because Google then deletes the folder for every device.
- Hidden by empty client IDs, and left out of the store's copy.
Implemented: the ring, the meeting, Drive and its failures in Swift and JavaScript with shared vectors; screens in the extension, Mac, iPhone, iPad, Windows and Android; both texts of a note kept; Recently deleted in the apps; a stand-in for Google.
Found while trying it: the stand-in had no CORS answer; the ring of a second account would have gone with the first; "It matches" was dark on the accent on the phone; a phone without Schoology said "Getting ready…" for ever; "Up to date, 59 seconds ago" right after syncing (the clock of the screens goes by minutes).
Tests: Shared 727 of 727; Cloud 137 of 137; the extension's suites 1,924 with no failure; two real Chromes through Google Drive 19 and through Nexus Cloud 40; the upgrade from 1.5.0 (`5d77976`) 39; the Swift side with a browser, through Drive and through the service. Mac, iPhone and Android build; the Windows interface passes its own check on the Mac. By hand on the stand-in: an iPhone in the simulator was let in by a browser with the same digits and opened the school's work without Schoology. An Android test signs in, stops and comes back with the recovery code. The store's copy has neither `identity` nor an address of Google's. Not tried: the real Google, real devices, a real Windows computer.
Remaining: the owner's Google Cloud project, then the list in roadmap.md.
Owner feedback and approval: the plan, quoted above.
- **Google Drive, for real:** the project at Google exists (Testing mode, only listed test users) and the client IDs are given to test builds only. Mac and iPhone synced through the real Drive with invented work. Found there and fixed: a new device asked twice at once; the same digits stood under every device that asked; leaving the screen ended the joining. New: "Get it from Google Drive" on the iPhone's first screen, a clean sign-in window, and a warning about school and supervised accounts. What has not been tried is in `device-ring.md`.
- **Offline, for real:** with the iPhone in airplane mode, a tick, a new task and a new title were kept and reached the Mac afterwards; the title changed on both became the later one on both. The gap this showed: a task's notes written on both kept the later text only. They now follow the rule notes already had: the other text becomes a note, "(other version)". Two devices also give that note the same name when the title changed on both. Tests: the sync tests in Shared, with a new one for this case. Not yet tried on the two devices.
- **A lost iPhone, for real:** removed on the Mac, which took about half a minute, and the phone stopped by itself within a minute and kept its work. It said so only deep in its settings; now a line says it wherever the student is, on the phone and the Mac. The Mac says that it is removing.
- **Recovery, for real:** the iPhone came back with a new recovery code alone and its work was all there. The Mac knew of it but an open window did not show it. Now the list follows by itself, and a device that came in is said on every screen of the Mac and the iPhone, since a stolen code would show nowhere else. A removed device is no longer named among those that came in.
- **The six digits again, for real:** one request, the same digits on both. Leaving the phone's screen right after "It matches" let the device in but did not switch sharing on until the screen was opened again, which looked like being asked twice. Sharing now starts wherever the student is, and a line says so (Mac, iPhone, Windows, Android). The browser extension still finishes only while its page is open. Tests: `testAskingAgainIsTheSameQuestion` covers it; not yet seen on the phone.
- **Two texts in one task's notes, for real:** written on the phone while the Mac copy ran without a network: the later one stood and the other became a note "(other version)". **Stop on this device** on the phone: it left, kept its work, and the Mac went on without it. The list of devices is now asked for before the exchange, because it took more than six seconds to appear.
- **The request that came back after the digits, found by the owner:** the iPhone was let in, but the Mac showed "wants to sync" with "Let it in" again until its first exchange with the phone was over. The screen drew an old list of requests during that time. A request now leaves the screen the moment it is let in, stopped or refused (Mac, iPhone; Android after a cancel; Windows and the extension did this already). Two devices asking at the same time no longer end in "was not let in" on Windows and Android. Tests: `testAskingAgainIsTheSameQuestion` checks the list right after each answer. The owner paired again on the real devices: one request, and it stayed gone. A device that leaves by itself is no longer said to have come in.

### 2027-01-01 and 02, the foundation before the native redesign   (agent: Claude Code, Claude Opus 5.6)
Prompt: the owner asked to close the remaining sync gaps, make it possible to change Google accounts, make sure that losing Google Drive loses no data, add Apple and Google Calendar, review the security of encryption, recovery, pairing and removal, and prepare Windows and Android for real devices, without needing them meanwhile.
- **Keys and removal reviewed:** a removed device opens nothing that is written afterwards, with its keys, old files or an old recovery code. For that every change of keys now makes a new recovery code, and a device takes keys only from devices it knows. Devices that slept while somebody came in and the keys changed stay in.
- **Another Google account:** moved from any one device, new place first, old place emptied last. Broken off, an old account that is gone, and a new account that is taken are all covered.
- **What did not travel yet:** notes on schoolwork, bookmarks, GPA setup, availability, course sections, estimates and "done when handed in" (protocol 5). The extension has Recently deleted. A project that is put back finds its tasks.
- Tests: Shared 692; `drive.mjs` 5; `ring.test.mjs` 23; `keep.test.mjs` 4; the extension's suites 1,924; two real Chromes through the stand-in 21. Mac and iPhone build, Android compiles, the Windows interface passes its check. None of this was seen on real devices yet.
- **Google Calendar** beside Apple's, in the extension and all apps: read only, own sign-in, own choice of calendars, only changes are asked for, nothing drawn twice (`calendar.md`, "Other calendars"). Hidden until the Google project may ask for calendars, which is the owner's to allow. Seen on the Mac, in the iPhone simulator, in the Android emulator (`DriveFlowTests`, which now signs in there too) and in Chrome, against the stand-in. Not seen on a screen: Windows (it compiles, and the engine behind it is tested).
- **Losing the shared place:** a new test empties it, fills it with garbage, cuts, swaps and ages its files and makes it unreachable. Both devices keep everything each time and share again afterwards.
- Tests for these: Shared 694 in a plain run with 9 skipped for want of the stand-in; the stand-in's own run passes; `days.test.mjs` 3; the extension's suites; a real Chrome 25.
- **Google's side of the calendar (2027-01-02, allowed by the owner):** Calendar API on, `calendar.calendarlist.readonly` and `calendar.events.readonly` added, still Testing mode. Google takes the sign-in request with them. Test copies for the phone and Windows with a brought Google file show Google Calendar. No real calendar was read yet.
- **First try on a real Windows laptop (2027-01-02):** Smart App Control blocks the unsigned app and offers no way past it, so a public Windows version has to be signed (Microsoft Store or a signing service) and tried on a computer that has it on. The first screen had no way to Google Drive; it has one now on Windows and Android, as the iPhone had (built, not yet seen on a screen).
- **Letting a device in, after the owner tried it:** one of the devices had to be found and both pressed. Now every open device asks on any screen, in the extension too, and one press is enough when the new device is empty. One that already has work is asked as well, because otherwise it could hand that work to somebody who got into the Google account.
- **The empty laptop:** Windows and Android waited for a press on "Your other Schoology accounts". A single kept account opens by itself now. A new part of the Drive page says which account is which. Windows finds the Google file in Downloads, without a restart.
- Seen: in Chrome (28 checks, two browsers), in the Android emulator (a browser let in with one press), and the Mac and iPhone card drawn by a test. Mac and iPhone build; the Windows interface passes its check. Shared 695 with 9 skipped; `drive.mjs` 7 with the stand-in; the extension's suites 1,924. Not seen: the card inside the running Mac, iPhone and Windows apps, and any of it with the real Google.
- Found on the way: an emulator run without `scripts/android-app.sh core` tests the old engine. `package.sh` could say at random that a file was missing; it reads the list in another way now.

### 2027-01-02, Nexus Desk as a place for Schoology   (agent: Claude Code, Claude Opus 5.6)

Prompt: bring sync and calendars as near to done as possible, then make Desk do nearly everything a student opens Schoology for, reusable on the other platforms, without a redesign. The owner was away.

- **One Schoology engine for iPhone and Mac.** Session, page reading, copies, school search and readers moved from NexusMobile to `Shared/School/`. Both compile the same files; Android takes its readers from there too.
- **Desk signs in by itself:** materials with nested folders, files and links, assignments with text, attachments, what was handed in, feedback, rubric and comments, grades by period with what-if, updates, members, discussions, Inbox, search in materials and updates. Handing in and everything else that changes something opens Schoology's own page.
- **Found while building:** each snapshot of the extension replaces `Grades/grades.json` whole, so Desk's own readings would have been lost there. They have a folder for each account and are merged for showing, sharing and backup. A test of it: `testWhatTheMacReadItselfStandsBesideTheExtensions`.
- **Windows signing looked into, nothing bought:** the Microsoft Store signs for free (`windows.md`).
- Not seen: a real school in Desk, and the calendar export against the real Google.
- **Checked:** Desk against the invented school 28 of 28, with a picture of each screen; Shared 749 (744 passed, 5 skipped, none failed), Desk's own 5; the service 155; the page readers in Chrome; iPhone unit tests 62, course screens 11, sign-in screens 7. Android builds with all readers in it; its screens were not run again. The iPhone app was built, put on the owner's phone over the one before and opened there; it went on running and left no crash report. **Nothing was touched on the phone:** it asks for its passcode first, and Device Hub needed the owner's permission.
- A calendar drag test stood still in one run, because XCTest missed the end of a keyboard's animation (known, `HANDOFF.md`, "Checking"). Run again by itself it passed, as did the schoolwork going into Apple Calendar and out again. Nexus One and Enhanced Schoology build with the moved files.

### 2027-01-02, the ecosystem looked at as one product, and the first new design of the native apps   (agent: Claude Code, Claude Opus 5.6)

Prompt: review everything across the platforms as one connected product, then begin the first overhaul of all native apps, the extension being the identity. A first pass; the owner reviews it next.

- **From the review:** a device that waits to let others in asked Google Drive every 8 seconds all day; now 2, 8 or 24 by what is going on. Desk's first screen was unlike all the others; it asks the same things now, in the same words. "Connect Schoology" is "Sign in to Schoology" everywhere. No new gap in how sessions and student data are kept.
- **The design:** `DESIGN.md`, "The native apps". Today opens with a sentence, courses are moving covers, work is cards with the course's edge, and Customize is Studio on the live page on all six (Mac, Windows, iPhone, iPad, Android phone and tablet), from one draft in Shared. `DashboardCustomizer` went; what it did is Studio's Home.
- **Found while looking:** the iPad's Today was cut off beside Studio, because it went by the kind of device and not by its width; Android kept the old picture when a theme changed it; the day to scale had no room for words on Windows, so it is a list there; Android's tests lost their stopped clock when the calendar test ran first in the same process.
- On an iPad held sideways the day's list was pulled apart by its own line; seen in a picture, not by a test.
- **Checked:** Shared 755 (750 passed, 5 skipped, none failed), Desk's own 5, Desk against the invented school, the service 155. iPhone screens: 72 passed in three runs, after one test was brought to the new grade (one decimal). iPad simulator 2. Android emulator 28 (26 passed, 2 skipped); one earlier run ended in a crash inside Android's own web view (`raw_ptr` check in libwebviewchromium, seen in the system's crash record), not in Nexus. Windows: the interface's check on this Mac and its pictures, no Windows computer.
- On the owner's iPhone: Today, Studio, trying a theme and Cancel, through Device Hub. The phone had no courses, so covers and films were not seen there.
- Not done: no Windows package (the owner says when); a real school in Desk; films on a real Windows or Android device; battery measured anywhere.

### 2027-01-02, one design for every native app, second pass after the owner's review   (agent: Claude Code, Claude Opus 5.6)

Prompt: the direction is good, on the Mac above all, but the apps feel like several people's versions of Nexus. One system from the extension and the Mac, each platform's own points fixed, Windows without needing Chrome, and an honest look at whether the Schoology milestone was really done.

- **The system** is written down in `DESIGN.md`, "The Nexus system": how a page begins, sizes, surfaces, controls, the course card, work, the day, progress, the side bar, Studio, the first screen, movement. It replaces "first pass" there.
- **Shared:** `HomeBlock` and `ProgressLook`, so Today's order and the kind of progress are the student's and travel. The engine answers what Windows and Android need for it.
- **Mac:** every page begins like Today, controls and cards are one family in every theme, side bar in groups, courses large, small or as a list. In a narrow window the tools go under the page's name; Courses and Schedule were cut off there, in all versions so far.
- **Windows:** the Mac's pages and side bar, all seven Studio subjects, dragging. Signs in to Schoology on the school's own page by itself, with materials, folders, people, updates, discussions, messages and feedback.
- **iPhone:** the day is one strip with picture and minutes, so the first assignments stand on the first screen. The add button shrinks when scrolling. Progress as rings, bars or a line. **iPad:** a side bar by the window's width, more columns.
- **Android:** the same pages and steps of type, a light theme whose cards can be seen, the same Studio; tablets with the side bar.
- **The Schoology milestone had a hole:** Windows had none of it. Closed now. The table in `schoology-coverage.md` was gone through cell by cell against the code; three cells were wrong in the other direction (iPhone rubrics, discussions and messages are drawn by Nexus).
- **Found while checking:** the phone's small line over the class's picture was too faint on light pictures (Apple's own check said so). Android's wide add button had no name for a screen reader. The invented school was used by two tests at once and one failed for it: `windows-app.sh school` refuses now.
- **Not done:** no Windows package; no real school on Windows or the Mac; nothing touched the owner's phone, and no physical device was used.

### 2027-01-02, Nexus for School 1.5.0 is public   (agent: Claude Code, Claude Opus 5.6)

The owner said the review is passed. The listing opens without an account and Chrome's update server hands out 1.5.0. Website (install buttons, which parts are out), README and the dashboard's store section have the listing; website and dashboard deployed, feedback service and extension untouched. Checked: 31 checks of the site, every link inside and outside, each live page. The store's numbers wait for a key only the owner can make (`launch.md`).

### 2027-01-02, the store's numbers in the dashboard   (agent: Claude Code, Claude Opus 5.6)

Analytics has a part for each source: people with the extension (the store), visits (Web Analytics), requests (Workers). Each says what it counts and when it last answered, also when it does not answer now. New from the store: impressions, opened store pages, installs of seven days, number and average of written reviews (no names, no words). `npm run store-key` sets the key up without anybody seeing it. Deployed; waits for the owner's key. Checked: 34 tests of the service, the page with invented numbers in three states, the command with no key and with a key Google does not know. Not checked: a real answer of the store.

### 2027-01-02, the second design pass checked   (agent: Claude Code, Claude Opus 5.6)

iPhone simulator: everything one iPhone can show, 136 passed, none failed (the test of two phones was not run). iPad simulator: its tests passed. Android emulator: 26 tests, one button without a name for screen readers found and fixed, its class run again; phone and tablet looked at again. Shared 709, none failed. The service 155. Desk: its tests and the invented school. Windows: the interface's own check and pictures on a Mac; the sign-in against the invented school, 20 things. Not run: GitHub's Windows, a real Windows computer, a real Android device, the owner's iPhone, a real school.
The website's visits equalled its opened pages: `Referrer-Policy: no-referrer` in the header beat the pages' own `same-origin`. Seen in a browser, corrected.

### 2027-01-02, visits put right   (agent: Claude Code, Claude Opus 5.6)

The website is live with the corrected header (10:26 UTC). A real click still said nothing: browsers keep the host's step from `/downloads.html` to `/downloads` for good, with the old header. So the released pages now point at the last address at once; a click then names the site (looked at in a browser that had been there before). The dashboard keeps the old counts under "Old visit count", dashed, without a comparison; "Visits" begins on 2027-01-03, the first whole day. 31 checks of the website, 34 of the service.

### 2027-01-02, the native apps, third pass: inside a course, one set of choices   (agent: Claude Code, Claude Opus 5.6)

Prompt: the direction is good, refine it. Finish the course pages, the differences in customizing, the wording, the rings, floating buttons; bring the pages inside a course up to Today and Grades; prepare for real use. The extension stays as it is.

- **Inside a course:** the cover with name, next class, what is open and the grade; folders, discussions and assignments begin the same way. Two columns where there is room, with To do and Grade changes beside. Materials first and People last on every device. The Mac's grade panel with its curve stands in Grades only.
- **Customizing:** the same six parts of Today and four of the to-do list on every device, one column, "Back to the usual layout". The Mac's twelve sections became these; an older order and what was hidden there are kept. Events and Projects are new on Today of the phone, tablet, Windows and Android.
- **Rings** are wider, their rest is stronger, and a ring with nothing done has a dot. **Nothing floats** over a list. **Words** are the same in every app.
- **Found while looking:** the Mac drew a long dash where a grade has no letter, and "All courses" in black on a dark cover. An iPad stretched Mark done over the whole page.
- **Not done:** no Windows package, as agreed. No physical device and no real school was used.
- **Checked:** Shared 710 (10 skipped), none failed. iPhone simulator: appearance, courses, work, tour, focus, calendar, projects, states, school and accessibility; the last found that the grade on the cover said only a number to a screen reader, corrected and run again. iPad simulator, now with a folder, a wide assignment and Studio. Android emulator: 28 tests, 26 passed and 2 skipped, phone and tablet looked at. Desk: its tests and the invented school. Windows: its own check, and the invented school, on a Mac. Not run: the tests of two phones, GitHub's Windows.

## 2027-01-02: Nexus Community, the foundation (private)

Asked for by the owner, who was away. Built on what was there (gallery, service, dashboard, `SchoolPlan`); nothing deployed, production stays `CLOSED`, 1.5.0 untouched. What it is: `community.md`.

**Decided without the owner, all of it can be changed:** publishing without an account, by a creator pass; everything is looked at before it shows; no uploaded pictures; 13 fixed styles instead of free words; schedules never name who sent them; uses are shown on schedules only, rounded; badges in words, never numbers; four reports (two for something private) hide an entry; three strikes pause a creator; 5,000 entries and 300 a day at most.

- **Replaced:** publishing through the Nexus account, in the service and in every app. It was never open, so nobody has anything to move.
- **Found by testing:** a parenthesis too many kept the whole dashboard blank, and no test read its scripts (one does now); a search for a sign alone returned everything; on the iPhone, Publish sat in a menu that another menu covered, so it could not be reached. It is on the theme's large view now.
- **Checked:** service 166; extension suites all; `service.py` 45 and `community.py` 25 (student and dashboard through a browser); Shared 712 (10 skipped) and the seven against the real service with a browser on the other side; iPhone simulator 2; Android emulator 2; Windows' screens drawn on a Mac; the Mac app built, its views drawn beside it.
- **Not done:** no real device, no load test, no outside review, no rules or removal page. Changing an entry that is already out works in the service and has no button yet. A schedule cannot be put over one's own existing times in the Windows and Android apps, it is added.

## 2027-01-02: hardening and release preparation   (agent: Claude Code)

Prompt: stop adding, go after everything that could be wrong, starting from an outside review of `b7a702b`; working fixes and no roadmap. Nothing deployed, published or opened. The list of findings, fixes and open things is [hardening.md](hardening.md); this is only how it went.

- **Keys and sync:** a claim before every change of keys, one file for each school account, and three devices that do random things against a folder that fails in every way, in Swift and JavaScript.
- **Community:** a database, a budget and switches of its own; approving exactly what was read; the published extension 1.5.0 is run against the new service, before and after its tables change.
- **Calendars:** the order in which things are stopped, and what is written down when it breaks off.
- **Looked at with the eyes:** Windows in wide and narrow, Android with letters 1.6 times as large, the extension's screens, Studio on the iPhone. Android's large letters were the one place that was bad.
- **Phone:** a reminder came, stored things compared with a copy from before: nothing gone.
- **Learned:** a test that asks the system for permission waits for ever on GitHub, and because every push replaces the run before, nobody saw that the iPhone job had not finished for two days. After a series of pushes, look at every workflow on the last commit. A test that waits a fixed time says something about the Mac; wait for the thing itself.
