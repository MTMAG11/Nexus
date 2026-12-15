# Architecture

```
extension/              Chrome MV3. parser.js holds all knowledge of Schoology's markup.
Sources/NexusCore/      Everything without a UI, covered by tests.
  Models/               Plain value types
  Persistence/          SQLite store, migrations, backup
  Sync/                 Matching and reconciliation, feed and extension importers, bridge
  ICal/                 ical.js in JavaScriptCore
  Logic/                Quick capture, recurrence, agenda, search, notification plan, reminder merge
Sources/NexusBridge/    The native messaging host Chrome launches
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

## How one assignment stays one record

Matching, in order: Schoology ID, feed UID, assignment link, then exact normalised title with compatible
course and same day. Records with different identifiers are never merged, and an ambiguous fallback creates
a new record and says so in the sync history.

Each source's last report is kept beside the merged record:

- Extension text and links beat feed text. A missing value never erases one.
- Due dates: agreement wins. Otherwise the source that most recently *changed* its date wins; if a disagreeing
  source has been checked since, or neither ever changed, the assignment is flagged for review.
- A field you edit is locked. Later source changes are offered, not applied.
- Deleting keeps a marker so imports don't bring it back. Feed removals are flagged, not deleted.
