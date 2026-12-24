# What has and hasn't been verified

## Automated
`NexusDesk/scripts/test.sh` (Mac app) and `NexusExtension/scripts/test.sh` (extension); `make test` at the repository root runs both.
- Static checks: script syntax, committed private data and secrets, nested repositories (Desk); JavaScript syntax, extension permissions, unsafe DOM APIs (extension).
- Swift tests: reconciliation and ambiguous matches, partial and empty feeds, historical work from both
  sources, undo and redo, bulk changes, list grouping, time zones, message framing, acknowledgements, limits,
  encrypted backups (tampering, wrong password, converting old copies), database recovery, the schema upgrade,
  Keychain failures, URL and redirect rules, persistence, quick capture, recurrence, agenda, search,
  notifications, reminders.
- Extension tests in headless Chrome (run from `NexusExtension`): parsers, course scanning (login, locked and failing pages, throttling,
  cancelling, redirects, quick sync), merge rules and the service worker with a stand-in app, on made-up pages
  that copy the observed structure. **Synthetic tests**: no real Schoology or app.
- One pipeline test takes the payload the extension tests produce through the bridge, inbox, database and
  the app's assignment lists.

## Checked against a real account (1.2 development)

Read-only, by running the parser and scanner code inside a signed-in Schoology page in a test browser. This is
**not** the installed extension.

- Full scan of 7 courses: 337 requests, 77 MB, 207 s, 241 items; 230 whole descriptions, 230 categories.
  10 assignment pages were script-drawn and could not be read.
- A later quick scan: 76 requests, 13 MB, 40 s.
- The result was imported into a copy of an existing 1.1.1 database: one assignment added, the rest matched,
  none left without a course, and a second import changed nothing. The copy was deleted afterwards.
- The scans ran before the last fixes to grades and the listed due text; those are covered by tests only.

## Checked by hand (1.2)

The popup, the review page, the service worker and the scanning page wired together with stand-in Chrome
APIs. In a separate copy of the app with made-up data: dashboard, School list, assignment details and
Schoology settings.

## Checked by hand (1.1.1)
In a separate copy of the app with made-up data: dashboard time-zone suggestion and accepting it, overdue
link, School filters and row selection, completing with Undo and Redo, Data settings, and restoring over a
deliberately broken database.

Not clicked through: selecting several rows and the bar that appears, typing a backup password, the Set
Course and New Course menus, right-click menus, the backup picker on the recovery screen.

## Real-world checklist (needs your account)

Before starting: export a backup, install the current app, reload the extension (Chrome asks you to allow its
new permission), click **Install Connection** and set the school time zone.

| # | Do | Expect |
|---|---|---|
| 1 | Sign in to Schoology, open the popup | "Connected to Nexus Desk" and your school's address |
| 2 | **Sync All Courses**, close the popup, reopen it | Progress carries on; finishes with counts |
| 3 | **Review Changes** | Every current course; folders and categories on the entries |
| 4 | Compare three descriptions and three due dates, one near midnight | Same as Schoology in the school's time zone |
| 5 | Compare a handed-in, a late and a missing assignment | The same status, or none |
| 6 | **Send**, with the app open | queued, then in the app; no duplicates in School |
| 7 | **Quick Sync**, then **Send** | Little or nothing new |
| 8 | Start a sync and **Cancel** | Stops; nothing removed |
| 9 | Sign out of Schoology, then sync | Asks you to sign in |
| 10 | **This Course** on a course page | Only that course is read |
| 11 | Turn on a 3-hour automatic sync, leave Chrome open | It runs; no overlapping runs |
| 12 | **Send** with the app quit, then open it | Stays queued, then imported |
| 13 | **Settings › Schoology › Sync Now** (feed) afterwards | One record per assignment |

## Still unverified
- The 1.2 extension installed in real Chrome: the offscreen page, alarms, and whether its requests carry your
  sign-in without an open Schoology tab (it falls back to asking an open tab).
- Real locked pages, throttling and sign-out; past or archived courses (none were visible).
- Whether the real feed repeats identifiers (which would make every feed sync "partial").
- Apple Calendar, Reminders, notifications, global shortcut, open at login, the encrypted export dialog.

## Known limitations and risks
- The app and extension are not sandboxed or notarised; the app is signed ad hoc.
- The database, its pre-upgrade copy and the extension's collected list are not encrypted by the app. Automatic
  backups are only when you set a password.
- Submission status is read only where the assignment page shows it. A resubmission isn't detected.
- Script-drawn assignment pages are not read in the background; rubrics and teacher comments are not collected.
- Automatic syncing needs Chrome open.
- The keychain item asks for device-only access, but the login keychain used by an ad-hoc app doesn't enforce
  that attribute. It is not synced to iCloud.
- An unpacked extension that copies this one's public `key` gets the same ID and could talk to the bridge.
  Don't load extensions you don't trust.
- The parser trusts the structure of your Schoology pages. Content that imitates that structure could add a
  wrong entry; nothing is imported without your review unless automatic updates are on.
- A server name that changes its answer between check and connection could receive one request before the
  response is discarded. Proxied connections are checked by name only.
- Times display in the Mac's zone. Zones beyond UTC±11 can shift all-day dates by a day.
- A time skipped or repeated by daylight saving is moved forward, or read as the first occurrence.
- Quiz and discussion pages are not opened; they appear with what the folder or calendar lists. Discussions
  without a date are left out, as are documents and pages that aren't work to do.
- Only `*.schoology.com` pages and assignment links.
- Repeating local events are edited as a series. No undo. Attachments are links.

## 1.3 checks that need a real Chrome and Schoology
1. Install the extension, run a Full Sync, then a Quick Sync: the second reads far fewer assignment pages.
2. Edit an assignment's instructions as a teacher (or ask one), wait for the age limit (6 h for work due soon)
   or press **Force Refresh** in the extension's Settings: the change reaches Nexus Desk.
3. Remove an attachment on a test assignment: after the next read it disappears in Nexus Desk, and an
   assignment whose notes you wrote yourself keeps them.
4. Close Chrome in the middle of a sync: the next open shows "was interrupted"; sync again continues.
5. In Nexus Desk: Calendar › Planning shows the week; add estimates; Suggest Time; accept; sessions appear in
   Calendar and the menu bar item (Settings › Planning) shows the next session.
6. Settings › Data › Restore from a backup: Check each backup, then restore one and confirm a copy of your
   current data was saved first.

## 1.4.3 automated checks against real Chrome

`NexusExtension/tests/e2e/desk_sync.py` and `appearance_sync.py` run headless Chrome (temporary profile and native-host registration)
against a Release build of Desk on a throwaway data folder: done marks, course names, colours and pins, accent and density, saved
themes (rename, delete, no resurrection), the page background picture, edits made on either side while the other is closed (the later
edit wins on both), reconnection, and another account in both directions. Build first with `xcodebuild … -configuration Release`.

## 1.4 checks in the app
1. Schedule › Set Up Timetable…: create a 3-day rotation, Monday as Day 1. The preview shows Day 1, 2, 3, 1, 2 then
   nothing on the weekend, and Monday after is Day 3.
2. Timetable › Remove This School Day… on a Monday. Pause lists Tuesday as Day 1; Keep going leaves Tuesday as Day 2.
   ⌘Z restores the original days.
3. Add a winter break as a range, then remove it with "Undo" from the Timetable menu; later days return to normal.
4. Timetable › Use a Special Schedule… on one day; Calendar shows the different times and no other day changes.
5. Change your Mac's time zone: class times stay on school time. Wake the Mac from sleep: the Now tile is correct.
6. Dashboard: no workload card, no "What to do next". "Today: N finished" counts only work you ticked yourself.
7. Settings › Menu bar: choose "Current or next class"; the icon shows the class and minutes left.
8. Settings › Classes: turn on class notifications; remove a school day and check that its alerts are gone.
9. New Event repeating on Mon/Wed/Fri; edit one occurrence: only that one changes. Edit "This and following".
10. Backup, then restore: the timetable returns. Open a V1.3 database copy: sessions and events are all there.

## 1.4.1 checks in the app
1. Schedule › Set Up Timetable…: type classes for 7 periods; step 4 with Day 2 set to `6-3` shows "5 periods for
   7 class slots" and the preview shows the periods in that order with lunch unchanged. Close the window and reopen:
   the draft is still there. Weekday chips and step buttons are readable in light and dark mode, and selected
   ones show a tick.
2. Edit Day › Edit the Recurring Day 1 Schedule…: reorder with drag and with the arrows; "Times stay in place" vs
   "Times move with the entry"; Copy From… another day; type `6 7 1 2 3` and Apply Sequence: only class slots change.
3. Same editor with "Only <date>": the other Day 1 dates are unchanged and the rotation does not move.
4. Edit Day › Use a Special Schedule…: from nothing, from a copy of a day, from a saved one; Apply and Edit.
5. Edit Timetable: rename a period's class once; every day using the period follows. Custom entries list.
6. Calendar shows the same times as Schedule; personal events and assignments are unchanged.
7. Backup and restore keep periods and custom entries. A database made by 1.4 opens unchanged.

## 1.4.2 checks in the app
1. Schedule day view: hour axis, entries sized by length, gaps visible, red now-line only on today, status strip
   under the title. Resize the window: the hours refit; Timeline › Zoom In and Jump to Now (⌘J) work and the view
   does not scroll by itself afterwards.
2. Week view: day columns with rotation labels, weekends dimmed, today highlighted, same colours as the day view.
3. Set the Mac's time zone different from the school's: the "School time" badge appears, the axis and countdown
   follow the school's clock, and so does Calendar, which offers local time as well.
4. Settings › Schoology › Timetable › Academic Periods…: divide the year into two semesters, then one semester
   into quarters; the day's subtitle shows "Semester 1"; edit Semester 2 and change period 4's class: Semester 1
   and the year are unchanged. Turn "Start again at the first day" on and check the rotation day at the boundary.
5. New custom entry: only name, colour, length, location, notes. Existing entries still show in Schedule and Calendar.
6. Setup step 1 › Divide the year (optional) creates the periods; skipping it changes nothing for a one-timetable year.
7. Undo (⌘Z) after dividing a year removes the new periods; backup and restore keep them.

## 1.4.3 checks in the app
1. Schedule: press on empty time, a block appears, drag to stretch it, release: the form opens beside it. Add an Event
   and a To-do; both show on the timeline. The to-do is on the Dashboard under To-dos due today.
2. To-do linked to an assignment: the row shows "for <assignment>"; completing the to-do leaves the assignment open.
3. Dashboard › Customize: move To-dos to the top, hide a section, switch to one column, Reset. Right-click a card to
   move or hide it. Quit and reopen: the layout is kept.
