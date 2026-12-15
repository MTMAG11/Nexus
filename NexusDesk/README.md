# Nexus Desk

Part of the [Nexus](../README.md) repository. A local-first macOS app for assignments, tasks, projects, calendar and notes, with a Chrome extension
that syncs assignments from your own Schoology courses. No account, server or subscription.

## What it does

| Area | Summary |
|---|---|
| Dashboard | Today's classes with the current and next one, warnings for a failing feed or conflicts, overdue, today's priorities, due today, this week's assignments, events, deadlines, project progress |
| Schedule | Your school timetable for any day: rotation day, classes, lunch and breaks, time left, personal events. Any rotation length, weekly and alternating-week patterns, holidays that pause or keep the rotation, special schedules, terms ([docs/timetable.md](docs/timetable.md)) |
| Calendar | Day, week and month views; classes, assignments, tasks, events, milestones; filter by category; create and edit; selected Apple calendars; optional planning (estimates, work sessions) |
| Tasks | Priority, category, project, course, recurrence, estimate, filtering, sorting, completed history, rescheduling |
| School | Open, Overdue, Earlier and Completed views, search, multi-select changes, course assignment, conflict review, merge duplicates |
| Projects | Icon, colour, deadline, milestones, tasks, notes, progress |
| Capture & search | Quick capture (⌃⌥Space) with simple date phrases; search across everything (⌘K) |
| Schoology | One-click sync of every course, iCal feed importer, one record per assignment across both |
| Safety | Undo and redo, atomic saves, daily backups with optional password encryption, restore and recovery, recently deleted |

## Requirements

macOS 14 or later (built and tested on macOS 27.2 with Xcode 27.2 only), [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`), Google Chrome for the extension.

## Install the app

```bash
cd NexusDesk
./scripts/build.sh --install
```

This builds a release copy and puts it in `/Applications`. The app is signed for this Mac only
(no Apple developer account), so build it on the Mac that will run it.

## Connect the Chrome extension

The extension that reads your Schoology courses lives in [`../NexusExtension`](../NexusExtension/README.md) and is
loaded unpacked from that folder. To pair it with this app:

1. In Nexus Desk: **Settings › Schoology › Install Connection** (registers the native messaging host for Chrome).
2. Load or reload the extension: see [NexusExtension/README.md](../NexusExtension/README.md#install-the-unpacked-extension).

The two are versioned independently but are meant to be used as a pair: after updating either, reload the extension
in `chrome://extensions` and, if the app moved or was rebuilt, press **Install Connection** again.
The connection is described in [../docs/integration.md](../docs/integration.md).

### What the app does with it

- Shows the course, folder, category, grading period, submission status and score when Schoology gives them.
- **Handed in** is only a label. Handing something in doesn't finish it, so it stays open, and overdue if it
  is late, until you tick it off. To change that, turn on **Mark work done when Schoology first shows it as
  handed in**; reopening an assignment afterwards sticks.
- Work in a test, quiz or assessment category is marked as an assessment; you can change it per assignment.

## Set your school's time zone

**Settings › Schoology › School time zone**: pick the zone your school's Schoology shows (not necessarily
where you are). Deadlines then stay at the same moment wherever the Mac is. Until it is set, a deadline the
extension reads as text keeps only its day, and the dashboard says so. Changing the setting recalculates them.
All-day deadlines are calendar days and don't move with time zones.

## Connect the Schoology iCal feed

1. In Schoology open **Calendar** and find the export / iCal link for your calendar.
2. In Nexus Desk: **Settings › Schoology**, paste it, **Connect**.

The address is stored only in your login keychain and is never logged or backed up. It refreshes on the
interval you choose. A feed entry that links to a Schoology assignment becomes an assignment; anything else
becomes a school event, and you can reclassify either one.

Work that was already more than two weeks past due when Nexus Desk first recorded it goes to
**School › Earlier**, however it arrived. It is not marked completed (nothing says whether you did it) and
doesn't show as overdue. Work you were already tracking stays overdue, anything Schoology lists as overdue
stays open, and **Move to Open** is remembered.

The feed doesn't name courses. Syncing with the extension fills them in.

## Changing things

Click to select in School, double-click to open. Select several (⌘-click, ⇧-click, ⌘A) to mark them done,
set a course, move them to Earlier or delete them. **⌘Z** undoes what you did; syncing is never undone, and a
field a sync changed since keeps the newer value.

If any entry can't be read, the sync is reported as partial and nothing is marked as removed.
Only public `https` servers are contacted.

## Apple Calendar, Reminders, notifications

Settings › **Calendar & Reminders**: allow access, then switch on only the calendars and reminder lists you want.
Calendar events are read live and never copied. Reminders are linked by identifier, so they can't loop.
Settings › **Notifications**: off until you turn them on.

After rebuilding the app, macOS may ask again for calendar or keychain access, because the local signature changes.
The feed address is read once per launch; if asked for your keychain password, choose **Always Allow**.

## Backup and recovery

- Data: `~/Library/Application Support/NexusDesk/nexus.sqlite`, readable only by your user account. It is not
  encrypted by the app; FileVault protects it when the Mac is off.
- **Settings › Data** exports or restores. An export can be **password protected** (AES-256-GCM, key from
  PBKDF2-SHA256). Without a password it is readable JSON.
- The daily backup in `…/NexusDesk/Backups` (14 kept) and the copy made before a restore are readable unless
  you turn on **Automatic backups › Protect with a Password**. You are asked for the password only when
  restoring. Turning it on also encrypts the automatic copies already there.
- **A forgotten password cannot be recovered**, for exports or automatic backups.
- A backup holds your tasks, assignments, events, notes, projects, courses, sync history and settings.
  It does not hold the feed address.
- Deleted tasks, assignments and events can be restored under **Settings › Data › Recently deleted**. Projects and notes are deleted permanently.
- Before a database upgrade, a copy is kept beside it as `nexus.pre-migration-v*.sqlite`.
- If the database won't open, the app changes nothing and offers to restore the newest backup. The unreadable file is renamed `nexus.damaged-…sqlite` and kept.
- Imports from the extension are kept in `…/NexusDesk/Inbox/Processed` (last 30) and `Inbox/Failed`; either can be re-imported.

## Development

From the `NexusDesk` folder:

```bash
./scripts/test.sh     # static checks and the Swift tests (NexusCore)
./scripts/build.sh    # release build in build/DerivedData
```

`test.sh` exits 0 only if everything ran and passed, 1 on failure, and 2 if something could not run. GitHub Actions
runs the same script and builds the app on macOS. Neither covers real Chrome or Schoology: see the checklist in
[docs/verification.md](docs/verification.md). The extension's tests are run from `NexusExtension`.

Set `NEXUSDESK_HOME=/some/folder` when launching to use throwaway data (the sidebar shows "Test data"). Use it
when developing in a worktree so a development build never touches the data of the installed app.
See [docs/architecture.md](docs/architecture.md), [../docs/import-format.md](../docs/import-format.md) and [docs/verification.md](docs/verification.md).
