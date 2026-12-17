# Audit and decisions, 1.4.2

What was found, what was changed, and what was not done. Made-up data only; nothing here comes from a real account.

## Fixed, with root causes

| Problem | Root cause | Fix |
|---|---|---|
| Settings (Desk): a large opaque rectangle covered the top of every Settings tab | `PageHeader` shared one row with a six-segment picker sized to its full width (about 950 pt). The title was squeezed to almost no width and wrapped letter by letter, making an invisible column about 250 pt tall. Found by removing the header: the gap disappeared. | The title never wraps or shrinks (`fixedSize`), the picker sits in its own row and falls back to a menu when it does not fit. |
| Eight Xcode warnings | Seven deprecated `Text` interpolations of `LocalDate`, one unused binding. | `Text(verbatim:)` and `if t != nil`. A build note about AppIntents is benign. |
| Grading scale preset menu ignored the preset in use | The select always had "Start from a preset…" selected. | It shows the matching preset, or "Custom scale" when the rows differ from every preset. Tested to fail without the fix. |
| Calendar events leaked between Schoology accounts on one Chrome profile | `nx:cal` was one calendar per profile. | Each confirmed account has `nx:cal:<scope>`. See below. |
| "Today" wrong for a traveller | Home, Calendar, Schedule and the Day Line read the browser's clock; deadlines already used the school's. | All screens read today from the school clock (`ctx.offset`). Tested across the New York and Sydney daylight-saving changes. |
| Past grades "missing" | Not one cause. A course or grading period that left Schoology's report was replaced away on the next reading; report courses that matched no known course showed only a total; rows that could not be placed were dropped without a trace; the item cap was 1500. | The previous reading is merged with the new one: a course or period that is no longer on the page is kept whole as an earlier record with the date it was last seen (read-only, not counted in the GPA, in the backup and restore). Unlinked report courses list their recorded rows. Dropped rows are counted by reason. The cap is 5000. |

## Calendar and accounts

* A confirmed account reads and writes `nx:cal:<scope>`. Nothing is assumed about the older `nx:cal`: it is never modified by an account.
  The calendar offers to copy its events and schedules into the account ("Add them to this account"), or to dismiss the offer. Copying twice duplicates nothing.
* A browser that has never confirmed a Schoology account keeps using `nx:cal` (calendar-only use works as before).
* While an account is unconfirmed or locked and other accounts exist, the calendar is not shown rather than guessed.
* Sharing a calendar with Nexus Desk is per account and starts off for an account's new calendar; turn it on again in Settings, Nexus Desk.
* Backup and restore carry each account's calendar with that account and the unclaimed one at the top level. Older backups restore into the unclaimed calendar.

## Reviewed, no change needed

* Native messaging: origins are exact (no wildcards); messages are validated in `NexusCore`.
* Calendar events are stored as floating wall-clock times; the school schedule is read in the school's zone; deadlines are instants. Existing data is never reinterpreted.
* `ical.js`: provenance, hash and licence are in `Shared/ThirdParty/ical.js.md`. Its version string is not in the file and could not be established offline; that is recorded, not guessed.

## Not done in 1.4.2

* Appearance sharing between the extension and Desk, and the preset system (save, edit, duplicate, import and export). Desk has no theme system yet; this needs a sync capability on both sides.
* Calendar redesign beyond the fixes above (overlap handling, drag and resize, event type distinctions in Desk).
* A full Desk redesign. Sections are now headed lists without decorative colour; sidebar, course views and settings are unchanged.
* Historical grade reconstruction, letter-grade insights and multi-year GPA (planned 1.4.3). `NexusReport.rowsOf` and the kept earlier records are the foundation: every row is marked recorded and no number is calculated.
* Anything that needs a real Schoology account was not tested: only made-up fixtures in the observed shape.
