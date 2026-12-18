# Independent review of feature/v1.4.3 (cab7534): assessment

Written 2026-12-18 by Claude Sonnet 5.5 (Claude Code). Each finding was traced in the code at that commit. Nothing below is fixed yet;
this is the assessment and order of work, agreed with the owner before changes. "Corrected" is filled in by `docs/audit-1.4.3.md` as items land.

## Priority 1: data integrity and sync

| # | Finding | Verdict | Evidence |
|---|---|---|---|
| 1 | Grade sharing uses unscoped `nx:deskOfficial` | **Confirmed** | `nxOfficial` stores one map for whatever tab sent it; `userId` is accepted but never used; `gradesRound` merges it into the current account's snapshot. Switching Schoology accounts, or a stale tab, sends account A's grades as account B's. |
| 1b | Consent, unlink, relink, deletion | **Confirmed, partly** | Opt-in is checked on the extension side each round. But Desk's `unlinkSync` does not erase grades, grades carry no account, and the held snapshot survives relinking to another account. Turning sharing off clears only if `nx:deskGradesSent` exists. |
| 2 | `grades` handler checks "any link", not the requester | **Confirmed** | `BridgeHost.grades(request, linked: data.syncLink != nil)`. The request carries no account. |
| 3 | Asset list/get/put have no account or link check | **Confirmed** | `asset()` checks only protocol. Risk is cross-account and unlinked use, not remote attack (the bridge is reachable only from the extension's origin). Same fix: account + link check. |
| 4 | Desk and extension disagree on status/overdue | **Confirmed** | Two independent implementations (`shared.js isOverdue`, `Assignment.isOverdue`); I changed Desk's rule on 2026-12-18 to approach parity with no shared fixtures. Needs a written semantic and `Contracts/` vectors run by both. Counts must agree because rules agree, never by marking work done. |
| 5 | Snapshot has default colours/covers/time zone that live sync lacks | **Confirmed** | Added in `nxSnapshot` only. Live sync sends only explicit looks, so a linked Desk would differ from a snapshot-imported one. Needs one resolver used by both paths. |
| 6 | Snapshot import: ownership, partial import, stale grades | **Confirmed** | `SnapshotImport.apply` applies works first, then checks the link only for values; assets, grades and time zone are applied regardless; a thrown error after works leaves a partial import; grades overwrite with no account or age check. Needs validate-everything-first, then one atomic apply. |
| 7 | Count-based pagination | **Confirmed** | `pageSize = 1500` values; Chrome limits a message from the host to 1 MB, so large presets/nicknames can overflow before 1500. Needs a byte budget per page. |
| 8 | Asset staging, validation, interruption, stale refs | **Partly confirmed** | Validation by content id and type is sound; staged parts expire after 24 h; budget is checked on store. Not yet reproduced: a cover whose asset never arrives (stale `coverArt`/`cover` reference) and a transfer interrupted between parts. Needs tests. |

## Priority 2: appearance architecture

- **Tokens implemented.** Desk uses the 12 colours, radius, cardRadius, borderWidth, shadow, font, headingFont, headingWeight, tracking, fontScale and density. Desk does **not** use skin, texture, surfaceAlpha, blur, bodyWeight, contentWidth, navWidth, cardMin, control or background. The extension uses all. This is the main reason presets change colour but not identity in Desk. Confirmed.
- **Numeric validation.** Extension validates on load and on settings sanitize. Desk's `PresetTools.sanitised` runs only when saving or importing; presets arriving by sync, stored presets and per-theme tweaks are decoded and drawn unclamped. Confirmed.
- **Range mismatch.** Desk clamps shadow to 0..1, the extension allows 0..3 (a Desk-saved preset loses shadow strength); blur 0..60 vs 0..20, surfaceAlpha 0.3 vs 0.55, contentWidth 600 vs 880, navWidth 120 vs 180, weights 300..900 vs 400..800/600. Confirmed. One shared range table is needed, in `Contracts/`.
- **Preset limits.** Extension keeps 30 custom themes, Desk 60. Confirmed. Sync can deliver presets one side cannot keep; the surplus is dropped silently on the extension. Needs one limit (or none beyond storage) and a visible message.
- **Edit/delete/reset/sync predictability.** Deletion is a value and resets keep presets (by design). Not yet exercised across both products with offline edits; part of the sync test plan.

## Proposed implementation order

1. **Contracts first (small, no behaviour change):** one token table (names, ranges, defaults, which product renders each), a preset limit, and shared vectors for overdue/status. Both products' tests read them.
2. **Account scoping:** extension stores officials per account scope and drops them on account change, unlink or consent off; requests for `grades` and `asset` carry the account and Desk checks it against the link; Desk erases grades on unlink and on account mismatch; grades carry the account.
3. **Snapshot = live:** a single resolver (explicit look, else default colour and default art) used by both; snapshot import validates account, schema and every part before changing anything, then applies atomically; stale or foreign grades are refused.
4. **Pagination by bytes**, asset interruption and stale-reference tests.
5. **Desk validation on read:** clamp every spec on resolve (synced, stored, tweaks), shared ranges, consistent limits.
6. **Remaining 1.4.3 scope:** Projects and Needs attention refinements, theme verification, live two-way sync tests (offline, reconnect, account change, deletion, older versions), full regression and upgrade tests.
7. **Desk token support** for what Desk ignores (surfaces, texture, background, nav width, body weight) only to the extent needed for the architecture; the appearance library itself is deferred (below).

## Appearance direction (deferred to a later release)

Target collections: Cyberpunk, Pixel Worlds, Botanical, Retro Computing, Cosmic, Studio: complete experiences with coordinated artwork,
typography, surfaces, backgrounds, course covers and optional animation. Quality over quantity: a few hand-made or properly licensed pieces,
no bulk procedural GIFs, no artwork without redistribution rights (record the licence per asset). Desk may hold a larger curated library
(local storage); the extension stays independently usable (Windows and ChromeOS included) with portable custom presets and no artificial
limits beyond real storage. For 1.4.3 only the architecture is prepared (step 1, 5, 7). See `docs/theme-packs.md`.
