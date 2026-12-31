# Nexus Extension architecture

No framework and no build step: classic scripts attach one `Nexus*` global each, so the loaded files are the
files in the repository.

| Layer | Files | Rule |
|---|---|---|
| Extraction (existing, unchanged logic) | `parser.js`, `scanner.js`, `content.js`, `offscreen.*` | Only code that knows Schoology's markup. Read-only. |
| Worker | `background.js`, `shared.js` | The only writer of collected data and settings. Applies changes one at a time through a queue. The only code that talks to Nexus Desk, and only if the link is on. |
| Core logic | `core/*.js` | Pure functions over plain data; no DOM or browser calls except `store.js` (takes a storage object). Heavily unit-tested. |
| Interface | `ui/*.js` | One component (`app-core.js`) mounted by the Nexus page and by the in-page overlay. Views build DOM with `NexusUtil.h` (text nodes only, no markup strings). |
| Page layer | `page/page.js` | Adds the launcher, theme variables and overlay to Schoology pages inside shadow roots. Removes everything on any error. |

## Storage
- `nx:settings` – validated settings (`NexusSettings.sanitize` on every read and write). `nx:schema` – schema version; migrations run in `NexusStore.init`.
- `nx:data:<host>|<userId>` – per-account personal data (notes, bookmarks, completion, course appearance, scenarios, GPA rows, history). Limits are enforced on write.
- `nx:scope` – the account last seen. When the signed-in account changes, the collected Schoology items are cleared so one person's courses are never shown as another's; the first account's notes stay under their own key.
- Legacy keys (`items`, `sent`, `pending`, `failed`, `courses`, …) belong to the extraction/Desk code and are untouched by migration.
- Upgrade from the integration-only build: an existing install with sent/collected data gets `features.desk = true` and mode `classic`, so nothing changes until the student chooses.

## Messages
`guard.js` lists what may be asked and by whom (`PAGE_MESSAGES`, `PAGE_OPS`, `PAGE_SETTINGS`, `FRAME_MESSAGES`); a page's list is short and holds nothing private. The workspace, palette, notes and welcome on a Schoology page are `app/frame.html`, a frame of the extension's own (`docs/security.md`). Everything else (erase, background picture, custom sync, Desk calls) is accepted only from the extension's own pages. Operations are named, validated again and re-sanitised in `NexusStore.sanitizeData`.

## Failure handling
`page.js` wraps setup in try/catch and removes every node, attribute, variable and stylesheet it added on any exception. The redesigned home is made visible only after the first successful draw and is discarded after 6 s if that never happens. It never hides native elements: it covers them.

## Grade engine
`core/grades.js`. Models: total points, weighted categories. Weighted periods and final-exam weighting are engine functions (`computePeriods`, `withFinal`, `neededOnFinal`) covered by tests but have no screen (the final-exam helper is not exposed in the UI either). The official course grade is not extracted (see limitations), so the baseline is compared with a grade the student types in.

## Extraction stages (V1.1.0)
`scanner.js` has four bounded modes besides the Desk-oriented `full`: `discover` (courses, then one calendar per course, a few detail
pages for imminent work), `quick` (bounded refresh), `index` (background slices over a persisted frontier, `nx:index`, per account)
and the on-demand `details`. The scanner reports courses (`onCourses`) and items (`onItems`) as it goes; the worker stores them at
once, so the screens fill in progressively. Each run records the account that started it and is discarded if the account changed.
A one-minute watchdog alarm and the startup / reload hooks turn a run whose worker vanished into an `interrupted` result.
Details and measurements: `docs/v1.1.0.md`.
