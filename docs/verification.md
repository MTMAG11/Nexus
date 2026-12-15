# What has and hasn't been verified (V1.0)

## Automated (`./scripts/test.sh`)
- 44 Swift tests: reconciliation scenarios, idempotence, conflicts, protected edits, feed parsing and removal,
  payload validation, persistence, migrations, backup/restore, bridge, retries, quick capture, recurrence, agenda,
  search, notification planning, reminder merge.
- 35 parser, merge and auto-send checks in headless Chrome, on made-up pages that copy the observed structure.

## Checked by hand
- Release build passes `codesign --verify` and launches.
- With sample data: dashboard, calendar week and month, School, assignment editing (change persisted),
  project page, Settings, quick capture panel (opened from the menu) saving a parsed task.
- Bridge program inside the built app: preview, import, app applies it, second preview reports "synced".
- Popup and service worker with stubbed Chrome APIs.
- Parser selectors against a real Schoology account (December 2026): home Upcoming/Overdue boxes, a course
  Assignments filter, one classic and one newer assignment page.

## Not verified
- **The extension has not been loaded into Chrome**, so the real popup, content script, "more" loading,
  "Get missing details" and Chrome-to-bridge launch are untested.
- **No real iCal feed has been imported.** How your feed marks assignments, and whether its IDs match the
  extension's, is unknown. Check the first sync for events that should be assignments, and for duplicates.
- Attachments: no real assignment page with attachments was seen.
- Apple Calendar, Reminders, notifications, the global shortcut, open at login, and saving a feed address
  need permissions or input only you can give.

## Known limitations
- Course materials folders, quiz and discussion pages are not parsed (their entries in Upcoming/Overdue are
  read when they link to an assignment or assessment).
- The course Assignments list shows no due dates.
- Only `*.schoology.com` domains.
- Times display in the Mac's time zone, which may differ from your school's.
- Repeating local events are edited as a series; Apple events one occurrence at a time.
- No undo. Attachments are links, not downloaded copies.
