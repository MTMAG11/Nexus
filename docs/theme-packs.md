# Theme packs: architecture assessment (not in 1.4.3)

The theme file as it is now, and the interfaces of a future gallery: [theme-format.md](theme-format.md).

The curated first-party set of step 4 is built in: see [appearance-library.md](appearance-library.md). Files to share and downloads remain as described here.

Status: assessment only. 1.4.3 ships tokens-only presets (colours, type, shape) synced by `pre:<id>` values. This records what it would take
for presets to become complete visual experiences, and what to decide first. Written by Claude Sonnet 5.5, 2026-12-18.

## What a "pack" is
A pack is one signed-off, self-contained folder or file: `manifest` (id, name, version, author, licence, min app versions, content hash),
`theme` (tokens: colours, fonts by name, shape, density, texture), `art` (course-cover set, backgrounds, animated scenes), `layout`
(per-product preferences: sidebar mode, dashboard order, navigation style) and `assets` (pictures by content name). Today's
`nexus-theme` v2 file is the `theme` part only.

## What already works in our favour
- Presets are a shared, versioned value (`pre:<id>`: name, theme, deleted) with per-field newer-wins stamps; deletion is a value, never a hard delete.
- Pictures already travel by content (`asset:<24 hex>`), deduplicated, size-checked, in parts, with budgets on both sides (`AssetStore`, `putAsset`).
- Library covers are `lib:<id>` and now have a local copy (`coverArt`), so a pack can reference artwork both products can show.
- Both products already validate themes (`NexusThemes.validate`, `PresetTools.parse`) and refuse scripts, remote fonts and pictures.

## What is missing
1. **Pack format and versioning.** A manifest, a content hash over all parts, `format: nexus-theme-pack`, `version`, and forward rules (unknown
   keys ignored, unknown required features refuse the pack, never half-apply).
2. **Per-product layout split.** Tokens are shared; layout (navigation, dashboard order, Desk sidebar) must be stored per product in the
   pack and never overwrite the other product's own choices (already the rule for the active look).
3. **Animated artwork.** Packaged GIFs are fine. Drawn SVG scenes need a local frame-by-frame GIF encode (possible with existing permissions);
   web GIFs can only be sampled, not copied, without a connect permission. A pack should therefore ship its own art as files, not links.
4. **Course covers in a pack.** A pack assigns art by role ("cover set"), not by course: courses without their own picture draw from the set
   deterministically (as default pixel art does now). It never overwrites a cover the student chose.
5. **Storage.** Chrome gives the extension about 10 MB with the existing 5 MB picture budget; a pack is limited to what fits, or Desk holds the
   large library and sends only the selected pack's assets. Desk (64 MB asset budget) is the natural library.
6. **Distribution and trust.** A downloadable library means a server, hosting, review, takedown and abuse handling, none of which exists, and
   any download is a new network permission in the extension (`connect-src`, host permission). Recommendation: Desk fetches (it already
   may), verifies the hash and a publisher signature, and hands the pack to the extension through the existing local link. The extension
   itself never downloads. This needs an owner decision on hosting, signing key custody and cost before any code.
7. **Sharing.** Export/import of a pack file (the same validator as the library) needs no server and can come first.
8. **Migration and conflicts.** Pack id + version in the value so an updated pack replaces an older copy once, offline edits keep the student's
   tweaks as a layer on top (`tweaks:<theme>` already exists), and a missing asset degrades to the drawn fallback, never to a broken look.
9. **Privacy.** Packs carry nothing about the student. Export must keep excluding grades, courses, work, notes and accounts.

## Suggested order (after 1.4.3 is approved and released)
1. Pack file format v1 with export/import in both products (no server). 2. Layout split per product. 3. Local GIF encode for drawn scenes.
4. A curated set of first-party packs (Cyberpunk, Retro, Cozy, Terminal, Cosmic, Minimal) shipped inside the apps. 5. Only then decide on
a downloadable library (hosting, signing, review) with the owner.

## Decisions needed from the owner
Hosting and cost of a library; who signs packs; whether user-made packs may be shared publicly (moderation); whether the extension may ever
gain a network permission (recommended: no, Desk does the fetching).
