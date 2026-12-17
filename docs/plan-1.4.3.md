# V1.4.3 plan: Nexus Desk and the ecosystem

Status: **proposed, awaiting the owner's answers to the decisions below.** Nothing is built yet. Scope boundaries: calendar visual
overhaul and widgets are 1.4.4; historical grade reconstruction, letter-grade insights and multi-year GPA are 1.4.5. Foundations
only for those.

## Audit summary (from reading the code and docs, not yet from running Desk)

**Desk today.** Stock SwiftUI: a plain `NavigationSplitView` list of eight sections, accent teal (not the Nexus iris), no Day Line
(the timeline lives in Schedule only), no course covers or GIFs, a 49-line dashboard customizer, few toolbars/inspectors
(58 uses of toolbar, shortcut or context menu in about 7,000 lines of views), Settings as a sidebar page, Inbox as an import queue.
Core logic (`Shared/NexusCore`: store, reconciler, timetable engine, sync, backups) is sound and well tested: keep it.

**Sync today.** Extension-initiated Native Messaging only; no server. Protocol 2 shares: done marks, events, schedules, with
stamped per-field merge (hybrid clock) and unknown-field pass-through, which is the right base for new shared data. Gaps:
- A Desk `Course` has only name, colour, aliases: no nickname, icon, cover, order, pinned or hidden. The extension has all of them.
- Official grades, GPA and history are explicitly "never part of the sync" (`docs/integration.md`).
- Themes, presets, active theme, backgrounds and covers are not shared. The extension stores presets inside settings (max 30),
  with no ids-with-revisions or deletion records, so they cannot yet be merged safely.
- Native Messaging replies are capped at 1 MB; a local GIF cover can be 2 MB and the extension's picture budget is about 5 MB.
- Desk cannot start a conversation: changes made in Desk reach Chrome on its next round (page open or every 5 minutes).
- Desk has no usable state for "Chrome closed" beyond its own database; there is no status surface, reconnection guidance or
  first-run flow beyond Settings > Install Connection.
- The Xcode development build runs on a separate home (`NEXUSDESK_HOME`, "Test data") and cannot reach real extension data;
  the native host is registered to the installed app only.

## Phases (each ends with tests, handoff update and, where marked, an Xcode checkpoint for the owner)

0. **Audit and spec.** `docs/audit-1.4.3.md` (assignment, completion, grade, schedule, course identity, time zone consistency;
   verified by running Desk and the extension on the same made-up data) and a Desk section in DESIGN.md. Decisions resolved.
1. **Shared data foundation (protocol 3).** New stamped fields: course customisation (nickname, colour, icon, order, pinned,
   hidden, cover reference and style); active theme; theme presets as a collection with ids, revisions and deletion records;
   content-addressed picture assets sent in chunks under the 1 MB cap. Desk migration for new course fields. Extension store and
   backup (`backup.js`) updated in the same change. Offline edits, conflicts (per-field newer-wins; presets keep a conflict copy
   when both sides edited), old clients (unknown fields kept and passed on, protocol negotiation), migrations and upgrade tests.
   No UI. Checkpoint: tests only.
2. **Desk shell and design system.** Native theme engine (tokens shared with the extension), sidebar, toolbar, inspector,
   context menus, shortcuts, Settings as a standard Settings scene, status/connection indicator, animations honouring reduce motion.
3. **Today, Schedule, Tasks.** Dashboard around now / next / needs attention with the Day Line, course colours and covers;
   useful customisation (choose and order panels, per-panel options, saved layouts); schedule and tasks redesigned with inspectors
   and keyboard flow. **Xcode checkpoint A.**
4. **School, Projects, Inbox.** Courses with covers and animated GIFs, grades and academic insights from extension data,
   assignment management; Projects and Inbox redesigned; empty, disconnected and populated states for all. **Xcode checkpoint B.**
5. **Connectivity experience.** Guided setup, auto-sync, reconnection, offline use of last synced data, unobtrusive status;
   read-only snapshot import for the development build (below). 
6. **Presets and two-way themes.** Save, edit, duplicate, rename, delete, import, export in both products; live two-way active
   theme; independent layout preferences. Then the regression and usability audit (clipping, resizing, drag, overlays, theme
   rendering, empty states), full battery, beta ZIP. **Xcode checkpoint C.** Not finalized or distributed without approval.

Order reason: covers, colours, grades and themes need their data path before the screens that show them, and the protocol is the
riskiest part (data safety), so it is built and tested first.

## Decisions needed from the owner (with my recommendation)

1. **Grades in Desk.** Docs and code currently forbid grades crossing to Desk. Insights in Desk need them. Recommend: allow
   one-way extension-to-Desk academics (official grades, categories, recorded history), stored only in Desk's local database,
   never sent back to the extension or anywhere else, with an off switch in the extension's Desk link, and update the security
   docs. The alternative (Desk without grades) cannot meet "improve grades and academic insights".
2. **Development build with real data.** Recommend a **read-only snapshot**: the extension offers "Export snapshot for Desk"
   (a file holding the Desk-relevant subset), and the Xcode build's Test-data mode gets "Import snapshot (read only)", clearly
   badged, never writing back and never touching host registration or the real database. This avoids a second native host, a
   second allow-list or any change to the production connection. Refreshing means exporting again.
3. **How far native themes go in 1.4.3.** The extension's skins (Paper, Terminal, Retro) are CSS art. Recommend a shared
   token schema (colour, accent, density, type scale, radius, texture, background) that Desk renders natively for every theme, with
   full native art direction (materials, type, chrome) for Nexus Light/Dark, Midnight and Paper, and token-level adaptation
   (colours, monospace type, texture) for Terminal and Retro now. Say so if you want all five fully art-directed: it adds a
   significant amount of work to the release.
4. **Pictures both ways.** Recommend: course covers and backgrounds sync both ways as content-addressed assets under the
   extension's existing 2 MB GIF / 5 MB budget; Desk can choose packaged, linked or existing pictures and import its own files
   within the same limits; if the extension's budget is full, Desk says so rather than dropping anything.
5. **Navigation.** Recommend: Settings as the standard Settings window (Cmd+,), not a sidebar item; Inbox becomes "Needs
   attention" (import review, conflicts) surfaced on Today with a sidebar badge, keeping its own view; Calendar stays as it is
   until 1.4.4. Sidebar: Today, Schedule, Tasks, Courses (the current School), Projects, Needs attention, Calendar.
6. **Sync cadence.** Chrome can only start a round, so Desk edits reach it after at most 5 minutes (or when a Nexus or Schoology page
   opens). Recommend adding a refresh when a Nexus page gains focus and a 2-minute interval while the Desk link is on, and showing
   "Syncs when Chrome next runs" in Desk rather than building a background process or local server.

## Versioning

Public 1.4.3, extension manifest 1.9.8, Desk build 20 (unchanged rule: only rise). Sync protocol 3, with 2 still accepted.
