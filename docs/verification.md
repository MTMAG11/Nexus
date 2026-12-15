# What has and hasn't been verified

## Automated (`./scripts/test.sh`)
- Static checks: script syntax, JavaScript syntax, extension permissions, unsafe DOM APIs, committed secrets.
- Swift tests: reconciliation and ambiguous matches, partial and empty feeds, historical work from both
  sources, undo and redo, bulk changes, list grouping, time zones, message framing, acknowledgements, limits,
  encrypted backups (tampering, wrong password, converting old copies), database recovery, the schema upgrade,
  Keychain failures, URL and redirect rules, persistence, quick capture, recurrence, agenda, search,
  notifications, reminders.
- Extension tests in headless Chrome: parser, merge rules and the service worker with a stand-in app, on
  made-up pages that copy the observed structure. **Synthetic integration tests**: no real Schoology or app.

## Checked by hand (1.1.1)
In a separate copy of the app with made-up data: dashboard time-zone suggestion and accepting it, overdue
link, School filters and row selection, completing with Undo and Redo, Data settings, and restoring over a
deliberately broken database. The popup was driven with stand-in Chrome APIs.

Not clicked through: selecting several rows and the bar that appears, typing a backup password, the Set
Course and New Course menus, right-click menus.

## Real-world checklist (needs your account)

Before starting: install the current app, reload the extension, click **Install Connection**, set the school
time zone, and export a backup.

| # | Do | Expect |
|---|---|---|
| 1 | Open your Schoology home page in Chrome, then the popup | "Connected to Nexus Desk" and a count |
| 2 | Open a course's Assignments filter, **Scan page** | The course name; every row found |
| 3 | Compare three assignments' descriptions | They match Schoology |
| 4 | Compare their due dates, one near midnight | Same as Schoology in the school's time zone |
| 5 | Scan a course with a "more" link | All pages loaded, no "more remain" |
| 6 | **Get missing details** | Dates fill in; unreadable pages are reported, not guessed |
| 7 | **Send**, with the app open | queued, then imported |
| 8 | **Send** with the app quit, then open it | Stays queued, then imported; no duplicates |
| 9 | Scan and send again | Nothing new; School shows no duplicates |
| 10 | Find an assignment whose deadline your teacher changed (or edit nothing and wait for one) | "changed", then the new date, or a conflict to review |
| 11 | Open a locked or removed assignment | No wrong data; a warning at most |
| 12 | **Settings › Schoology › Sync Now** | Success. "Partial" means some entries were unreadable |
| 13 | Compare feed and extension records for the same work | One record each |
| 14 | Change the Mac's time zone, reopen the app | Deadlines are the same instants; all-day ones keep their day |
| 15 | Restart Chrome, then the Mac | Popup list survives; app syncs; nothing doubled |
| 16 | With an item in Schoology's Overdue box, open the home page and send | It is under School › Overdue, not Earlier |
| 17 | After step 7, before choosing a time zone | The dashboard suggests the school's zone |

## Still unverified
- The current extension in real Chrome, including its reduced permissions.
- Real pages with attachments, locked pages and long paginated lists.
- Whether the real feed repeats identifiers (which would make every sync "partial").
- Apple Calendar, Reminders, notifications, global shortcut, open at login, the encrypted export dialog.

## Known limitations and risks
- The app and extension are not sandboxed or notarised; the app is signed ad hoc.
- The database, its pre-upgrade copy and the extension's collected list are not encrypted by the app. Automatic
  backups are only when you set a password.
- The overdue mark comes from the Upcoming and Overdue boxes; work you hand in disappears from them, and the
  mark is ignored after a week without being seen again.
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
- Course folders, quiz and discussion pages are not parsed; the course Assignments list shows no due dates.
- Only `*.schoology.com` pages and assignment links.
- Repeating local events are edited as a series. No undo. Attachments are links.
