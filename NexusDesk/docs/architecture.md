# Architecture

```
(the Chrome extension is a separate product: ../NexusExtension. parser.js holds all knowledge of Schoology's
 markup, scanner.js walks the courses, offscreen.html runs it, background.js keeps the results. The boundary
 between the two is described in ../docs/integration.md.)

../Shared/Sources/NexusCore/  Everything without a UI, covered by tests (see ../../docs/architecture.md)
  Models/               Plain value types
  Persistence/          SQLite store, migrations, backup
  Sync/                 Matching and reconciliation, feed and extension importers, bridge
  ICal/                 ical.js in JavaScriptCore
  Logic/                Quick capture, recurrence, agenda, search, notification plan, reminder merge
  Timetable/            School timetables: dates, rotation engine, exceptions, terms (no UI, see timetable.md)
Sources/NexusNativeMessaging/ + Sources/nexus-bridge/   Chrome's transport and the host program Chrome launches
App/Sources/            SwiftUI views, EventKit, notifications, keychain, hot key
```

## Decisions

**SQLite, one JSON row per record.** The app holds the data in memory as value types. Every write goes through
`Store.mutate`, which saves changed records in one transaction or changes nothing. Schema changes are numbered
migrations; a copy of the database is made before one runs, and a newer database is refused. A new non-optional
field needs a migration that fills it in existing rows.

**ical.js for calendar parsing** (MPL-2.0, vendored, run in macOS's JavaScriptCore). Folding, escaping,
recurrence and exceptions are left to a maintained parser.

**Native messaging, not a local server.** No open port, and Chrome only lets this extension's ID start the host.
The host never writes the database: it compares against a read-only snapshot and queues approved imports as files.

**Apple Calendar is never copied**, so it cannot create duplicates of itself.

## Syncing all courses

The course list, then per course the materials folders and the calendar, then the pages of the assignments
that need them, nearest deadline first. It runs in an offscreen document, because a service worker has no
HTML parser and may be stopped mid-run; partial results are saved as it goes.

The scanner can request only a fixed set of paths on the school's own origin, two at a time with a pause,
with limits on pages, depth, size and time. Signing out or repeated throttling stops the run. A page that
can't be read is reported and nothing already known is removed. Quick sync visits folders with recent work
and folders it hasn't seen; a full one visits all of them.

Where sources disagree about the same assignment, a whole description beats a listing's preview, and a
calendar timestamp is trusted only when it is consistent with the time printed beside it.

## How one assignment stays one record

Matching, in order: Schoology ID, feed UID, a link to the item itself (not a course page or document), then a
cautious fallback. The fallback needs the same title and the same day, plus either the same course or, when one
side doesn't know the course, the same exact time. It gives up when two records, or two incoming reports, fit:
a duplicate can be merged by hand, a wrong merge can't easily be undone. Records with different identifiers are
never merged.

Each source's last report is kept beside the merged record:

- Extension text and links beat feed text. A missing value never erases one.
- Due dates: agreement wins. Otherwise the source that most recently *changed* its date wins; if a disagreeing
  source has been checked since, or neither ever changed, the assignment is flagged for review.
- A field you edit is locked. Later source changes are offered, not applied.
- Deleting keeps a marker so imports don't bring it back. Feed removals are flagged, not deleted, and only
  when the whole feed was read.

## Time

A timed deadline is stored as an instant. When a source gives a written time, that text is stored too
(`SourceState.wall`) and converted with the school's IANA zone, never the Mac's. Sources are compared by the
written time, so changing the setting is not mistaken for a new deadline. An all-day deadline is anchored at
noon UTC so it stays on its day from UTC−11 to UTC+11.

## Trust boundaries

Page content, the feed, import files and backups are untrusted. Each is size-limited before it is read, and
links are kept only if they are plain http(s). The bridge reads the database but never writes it, serves only
this extension's ID, and accepts only batch names it generated. The extension's content script can report
what it saw and nothing else.

## Appearance engine (1.4.3)

`ThemeStyle` (shared, `Shared/Sources/NexusCore/Theme/ThemeStyle.swift`, tested) turns a clamped theme into what a screen needs: the
skin's panel (card, rule, window, bracket), title (plain, uppercase, small caps, command, titlebar) and selected-row style (pill,
bar, inverse), corners, lines, shadows, fill opacity, blur, sizes and weights. `DeskTheme.style` hands it to the views;
`DeskSurface`, `SectionTitle`, the sidebar row, `RootView` (nav and content widths), the course and project grids and `deskFont` read
it. `DeskBackdrop` draws the page: ground colour, texture (drawn once, never animated) and the background (colour, gradient or the
synced picture). Animated pictures pause when the app is in the background or the Mac asks for reduced motion. Quiet text in the
sidebar comes from the sidebar's own colours, and every built-in theme is contrast-tested. Contract: `Contracts/theme-tokens.json`.

## History, undo and backups

Whether work is history is decided in one place (`Reconciler.classify`) for every import, new record or old,
measured from when the record was made. `keptOpen` records the person's own answer and overrides it.

Undo stores the data before and after one user action and reverts field by field, only where the field still
holds what that action gave it, so a sync in between is not rolled back. Sync, reminders and imports don't
register undo steps.

Automatic backups use public-key encryption so no password or keychain item is needed to write them: a
one-time X25519 key agreement per file, HKDF-SHA256, AES-256-GCM. The private key is stored only locked by a
key derived from the password (PBKDF2-SHA256, 600,000 rounds). Anyone who can write to the data folder could
also forge such a file; they could equally edit the database.

## Schema

Version 2 added historical ("Earlier") assignments. Its migration reverses version 1's automatic completion of
old feed assignments and anchors synced all-day dates.
1.1.1 and 1.2 add only optional fields, so they need no migration. An older version can still open the
database, though it drops those fields from records it rewrites.
