# Shared changes between Nexus Desk and Nexus Extension

This page is the contract for **your own changes**. Protocols 3 to 5 are further down. Protocol 1 shares whether an assignment is done, and whether it is prioritized; protocol 2 adds your
own events and school schedules (see "Events and schedules" below). Schoology's
information still travels as described in [import-format.md](import-format.md); the transport and the request
types are in [integration.md](integration.md). The reasoning behind this design is in
[sync-design.md](sync-design.md). Test cases both products must answer the same way are in
[sync-vectors.json](../Contracts/sync-vectors.json).

## What is shared and what is not

| | Schoology information | Your changes |
|---|---|---|
| Examples | title, due date, description, grade, handed in | done, prioritized, your own events, school schedules, courses' looks, themes, tasks, notes, bookmarks, GPA setup |
| Direction | Extension to Desk | both ways |
| Rule | per-source reconciler in Desk | the newer stamp wins, per value |
| Can change the other kind | no | no |

Not shared: grades and grade history (between a student's own devices they have a switch of their own: [device-ring.md](device-ring.md)), Desk's delete and "Earlier", hand-typed Desk assignments, grades typed in by hand, what-ifs, backups, and how one
device is set up (notifications, layout of Home, calendar view). What each protocol added is below. Never shared from Desk: events read from a calendar feed or Apple Calendar.

## Identity

```
account   school.schoology.com|12345                   host|userId, never sent anywhere but to the linked app
key       sgy:school.schoology.com/a/7000000001         assignment or assessment
          sgy:school.schoology.com/d/7000000002         discussion
```

Schoology numbers discussions apart from assignments, so the space (`a` or `d`) is part of the key. Titles, dates
and order never identify anything. In the extension an item's stored id is its number, with `d` in front for a
discussion. In Desk the key comes from the Schoology number, the school's host and the address. A Desk record with
no number or school, or that shares a key with another, stays local until it is merged or given one.

## A value

```json
{ "key": "sgy:school.schoology.com/a/7000000001", "field": "done", "value": true,
  "at": [1797472800000, 0, "ext-81c2"] }
```

`at` is a hybrid clock reading: milliseconds, a counter, and the installation that wrote it
(`^[a-z0-9-]{1,40}$`). Order is by milliseconds, then counter, then name.

- **Merge:** keep the value with the larger `at`. Order and repetition of what arrives do not matter.
- **Next stamp:** the current time, or, if something already seen is that late or later, that reading with the counter
  raised by one. A later action therefore always beats anything the writer has seen, even if its clock is behind.
- **Untick** is a stored `false`. Values are never removed. A mark that was never made has no value, which is not
  `false`.
- **`star`** (since 2026-12-29) is a second value of the same assignment, true or false: prioritized. It merges by itself, so done on one
  device and starred on another keep both. A side that does not know it stores it and passes it on. It stays with done work, which only
  leaves the Prioritized section, so an undo brings both back. Desk and the apps keep it as `priorityDay`; a star set before that date was
  for one day only, has run out, and is not shared.
- **Refused:** a key for another school, a field name that is not letters, a `done` or `star` that is not true or false, a
  value over 20,000 characters, a stamp more than a day ahead of the receiver's clock.
- **A field a version does not know** is stored and passed on unchanged.
- **Conflict** (both changed since they last agreed): the later action wins. The extension keeps a short list of what
  was overridden and shows it.

## Requests

`ping` replies with `"protocols": {"sync": 1}` as well as `ok` and `lastImport`. An app that does not know `sync`
answers `{"ok": false, "error": "Unknown request."}`, and the extension then offers nothing beyond imports.

```json
{ "type": "sync", "protocol": 1,
  "account": { "host": "school.schoology.com", "userId": "12345" },
  "replica": "ext-81c2", "link": false, "preview": false,
  "values": [ { "key": "…", "field": "done", "value": true, "at": [1797472700000, 0, "ext-81c2"] } ],
  "after": "sgy:school.schoology.com/a/7000000001|done" }
```

```json
{ "ok": true, "linked": true,
  "values": [ { "key": "…", "field": "done", "value": false, "at": [1797472800000, 0, "desk-3f9a"] } ],
  "next": "sgy:school.schoology.com/a/7000000040|done", "unmatched": 0 }
```

- Each round sends the extension's **whole set** of values and receives the app's. Values go out 1,500 at a time; the
  app answers with the next page of its own set after `after` (sorted by `key|field`), and `next` is set while there is
  more. Nothing else is needed to recover from an interrupted, repeated or lost round: send everything again.
- `preview: true` changes nothing. An unlinked app answers with the marks it would contribute, stamped as of when they
  were made, and `unmatched`, the number of its assignments that would stay local.
- `link: true` asks the app to link to this account if it is not linked yet. The app never links on anything else.
- `linked` is whether the app has **saved** the link. Until it has, the extension shows "waiting".
- The bridge only reads the database. It queues what the extension sent in `Inbox/Sync/<replica>.json` (merged with
  what is already waiting from that installation), and the app applies it within seconds if it is open, or when it is
  next opened. The reply carries what the app has **saved**, so "in sync" means the app's own database returned the
  change.

Refusals carry a `code`: `other-account` (the app is linked to someone else), `not-linked` (set up again), `version`
(`protocol` is not 1). `import` and `preview` also answer `other-account` when the payload's `account` is not the
linked one.

## Accounts

The import payload gains an optional `account` (`host`, `userId`), sent over the direct connection only and never
written to export files. Nexus Desk links to **one** Schoology account, chosen by pressing *Turn on* in the
extension's Settings, Nexus Desk, after a preview. A linked app refuses imports and sync from any other account;
older extensions that name no account are refused only if their items name a different school. Unlinking in Desk
keeps assignments and marks and stops the exchange. Values are filed by account, and marks made under another account
are never copied into a new link.

In the extension the values live with the account's other data, so switching accounts never mixes them. A round that
was started under one account stores nothing if the account changed while the app was answering.

## What stamps, and what does not

Exactly one place per product compares before and after a change, so no button can be missed:
Desk's `Store.mutate` and the extension's `mutateData`.

| Change | Stamped |
|---|---|
| Tick or untick anywhere, undo, bulk actions, merging two records | yes |
| The extension's "Clear: marked done by me" | yes, as unticks |
| Applying the other side's values | no |
| Restoring a backup, migrations, moving ids | no |
| Desk's "done when handed in" | no, and it is not sent |
| Erasing an account's data, removing the extension, a new Desk database | no. That installation starts again and receives the marks back |

First connection: both sides' existing done marks are stamped with the time they were made. A missing mark never
unticks the other side. Desk saves a backup (`before-sync-…`) before it links for the first time.

## Events and schedules (protocol 2)

Protocol 2 is requested with `protocol: 2` and `calendar: true` on a `sync` request; the app answers `ping` with
`protocols.sync: 2`. An app or extension that only knows protocol 1 never sees these values (a v1 request is never sent
`ev:` or `tt:` keys) and keeps working. Turning calendar sharing on is its own choice, after the link above exists.
It shows how many events and schedules would be added each way, changes nothing until confirmed, and never deletes.

**Keys.** `ev:<uuid>` for an event, `tt:<uuid>` for a schedule; UUIDs are lower case on the wire. Anything else is
refused. (`crs:<host>/<course number>` is reserved for course colours and is not sent yet.)

**Events** merge per field (title, start, end, all-day, location, notes, category, repeat rule). Wall-clock times are
*floating*: a timed event is `YYYY-MM-DDTHH:mm`, an all-day event `YYYY-MM-DD` with an inclusive last day. Both sides keep
that text as the truth (Desk since V1.4.4, see [calendar.md](calendar.md)), so travelling changes nothing that is sent. A repeat rule is one value (`frequency`, `interval`, `weekdays`,
`weekStart`, `until`); month and year steps clamp (31 Jan + 1 month = 28 Feb) and count from the first date.
*Delete this one* is its own register `skip:<occurrence start>`, matched by its date; *delete the event* is the register `deleted`.
A delete beats an edit made before either side had heard of the other; restoring needs a later stamp, and the edits made in
between are kept, so undo returns them. Saving a change in an editor that was open while the deletion arrived is a later word: it
brings the event back. Saving without a change does not, and moving something deleted does nothing. Changing "this and later" ends the old series the day before and starts a new
event, so no rule needs to describe an exception.

The event made from one repeat, or from this and later ones, has an id that follows from the series and the day (`EventSeries.name`,
`nameOf` in `events.js`, `names` in `event-edit-vectors.json`). Two devices that change the same repeat while apart therefore mean one
event and both changes are kept. What such an event took over unchanged keeps the stamp it had in the series, so an untouched title
never wins over one that was changed. An editor writes only what was changed in it.

**Schedules** merge per element so two people editing different classes never overwrite each other: `class:<id>`,
`activity:<id>`, `template:<id>` (a day type with its blocks), `period:<label>`, `exception:<id>` (a day off or special
day), plus the scalar fields and the whole lists that only make sense together (`weekdays`, `rotation`, `weekly`,
`anchors`, `removedIDs`, `removedPeriods`). The JSON is the same in both products (`schedule-vectors.json` holds days
both engines must answer identically). Dates are `YYYY-MM-DD`, times minutes after midnight, weekday 1 = Sunday.

**Who shares what.** Only events Desk's person made themselves (`source == manual`, no feed key) leave Desk. Apple
Calendar events are read live from EventKit and never stored, so nothing is written back to Apple Calendar and there is
no loop. Deadlines from Schoology are not events and never travel this way; moving your own event cannot change one.

**Conflicts while apart.** Same field changed on both sides: the later stamp wins; different fields both survive.
Both sides edited an event and one deleted it: the delete wins. Both sides added events: both exist (ids never clash; the same repeat changed on both is one event).
The two sides never see each other's clock: stamps are `[ms, counter, replica]`, so equal times are still ordered.
Nothing is hard-deleted; a removed event or schedule stays as a marker so the removal can travel and be undone.

**Not shared.** Calendar view choices (view, filters, week start). Sharing itself is never in a backup and a restore never
switches it on; a restored event joins sharing already switched on, stamped with the time it was last edited.

Test cases: `calendar-sync-vectors.json` (events to values and back, incomplete and refused values), run by both
products, and `event-vectors.json` / `schedule-vectors.json` for the engines.

## Looks and presets (protocol 3)

Protocol 3 shares how things look, not what they contain. The two products keep their own layouts (dashboard, navigation,
window) and only agree on these. Contract: `Contracts/look-sync-vectors.json`, run by both
(`NexusExtension/src/core/looksync.js`, `Shared/Sources/NexusCore/Sync/AppearanceValues.swift`).

| Key | Fields |
|---|---|
| `crs:<school host>/<course number>` | `color`, `nickname`, `icon`, `pinned`, `hidden`, `order`, `cover`, `coverStyle`, `coverHeight` |
| `app:look` | `theme`, `accent`, `density`, `fontScale`, `backgroundArt`, `starred` (artwork ids, and themes as `theme:<id>`; at most 200), `tweaks:<theme id>`, `zone` (the school's time zone, an identifier; only when chosen, never the guess) |
| `pre:<theme id>` | `name`, `theme` (the shared `nexus-theme` object), `deleted` |

- Unset is `null`, so clearing a nickname or a cover travels like any change. A theme is the exception: "Automatic" is sent as `system`, since 0.7.6. The extension reads a `null` theme as `system` only when a theme had been shared before (Desk up to 1.4.4 sends that). A preset is never hard-deleted: `deleted: true`.
- A course that only just appeared (imported, restored) is not a decision and is not stamped. A value that arrives is
  applied without a stamp of the receiver's own, and only where it just won, so a restored backup is never undone.
- First connection: the extension is authoritative for course looks and the active theme; Desk offers only its saved presets.
- A peer that speaks protocol 2 is never sent these values, and what a protocol 2 request sends of this kind is refused.
- Layout and navigation preferences, grades, history, notes and anything private are not part of this and never travel.
- Pictures: a cover is `lib:<id>`, an `https://` address, or `asset:<24 hex>`: the first 12 bytes of the SHA-256 of the
  picture's data URL, so the same picture is the same asset in both products and every transfer is checked against its
  name. The `asset` request (`list`, `get`, `put`) moves a picture in parts of at most 400,000 characters, a few per round.
  Chunks are staged by the bridge (it still writes no database); Nexus Desk checks the picture and files it, up to 64 MB.
  When the extension's picture budget (5 million characters) or Desk's is full, the side that cannot keep a picture says so
  and removes nothing.

### Account scoping, defaults, pages and the background (1.4.3 audit)

- **Every request that moves grades or pictures names its account** (`account: {host, userId}`). The bridge answers `not-linked` when
  Desk is linked to nobody and `other-account` when the requester is not the linked account, before anything is staged. Only a grades
  *clear* is also accepted from the account that owns the held grades while unlinked, so consent withdrawn is always honoured.
  A refused request changes nothing. A stale tab or another account cannot overwrite or leak the current account's data.
- **Facts the page works out** (official grades, default colours and covers, school time zone) are stored per account scope
  (`nx:deskFacts`); the page sends its own scope and the background rejects a mismatch.
- **Defaults** (a course's colour) are sent as ordinary values at stamp 0, so a choice made anywhere beats them. The snapshot file and live sync use the same resolver
  (`NexusLookSync.defaultValues`). **Pictures nobody chose are not sent any more** (extension 1.4.50, build 70): every device works them out from its world. One that an older version sent
  still stands in `Course.cover` and is still nobody's choice: ask `AppData.hasOwnCover`, not whether `cover` is empty.
- **Each device its own look.** Two switches on every device: theme (`theme`, `accent`, `density`, `fontScale`, `backgroundArt`, `tweaks:*`) and course pictures (`cover`, `coverStyle`,
  `coverHeight`). Switched off, a device still stores and passes on what the others say, does not show it, and stamps nothing of its own in that part. Switched on again, it asks whose look counts
  only when they differ: *take* shows what the others have, *give* stamps this device's look as a new choice. The switch is the device's own: never sent, and a backup from elsewhere does not change it.
  Extension: `settings.share`, message `nxShare`; Shared: `Preferences.themeApart`, `artApart`, `AppData.lookTogether(taking:)`.
- **`backgroundArt`** (`asset:<24 hex>`) is the extension's own page background (a picture, or a packaged scene read from the
  extension's files so it stays animated). Desk draws it behind its pages with the theme's opacity, blur, fit and position and never
  sends it back. It is **not** a stamp-0 default: it travels with a real, strictly rising stamp (the time it changed) so replacing it,
  removing it (`null`) and returning to an earlier picture are never refused as equal or older; only the latest state is sent after
  an offline period. The extension keeps the copy only while it is the active background.
- **Whose pictures:** the shared asset store is by content, so each picture carries a record (`<id>.owners`) that says one of three
  things, never guessed: *shared* (chosen in Desk, marked on purpose), *owned* (a list of the accounts whose extension sent it) or
  *unknown* (no record, or one that cannot be read: an older build, an interrupted write, damage). `list`/`get` serve shared pictures
  and the requesting account's own; unknown pictures are kept and shown in Desk but offered to nobody until an account proves it holds
  one by sending it again, which makes it that account's. A picture is never kept without its record (a failed record write refuses
  or keeps it staged for the next round); an unlabelled staged picture is dropped, since the extension still has its copy. Unlinking and linking another account therefore never exposes the first account's pictures, and nothing is deleted.
- **Saved themes:** at most 60 live themes on both sides (`Contracts/theme-tokens.json`). A theme deleted before it ever arrived
  leaves no record in Desk (the deletion is a value); one that does not fit waits as a value, is shown as "N waiting" in Desk's
  Appearance settings and appears when there is room. The extension keeps arrivals beyond 60 as values, counts them ("N saved themes from Nexus Desk are waiting" in Settings › Nexus Desk), and
  takes them in when there is room. A deleted theme is only a stamped value: Desk removes its record once the deletion is stamped, so creating
  and deleting themes never piles records up (a backup holds at most 2000 records of this kind); an older live value for a deleted id
  never brings it back, a later one does.
- **Grades consent:** the extension records an upload as possible before sending it, so a lost reply is still cleared when consent is
  withdrawn. Withdrawal does not depend on a linked exchange: a durable request (`nx:deskGradesClear`, one per account) is made as soon as
  sharing is turned off, the Nexus Desk link is switched off, the account is unlinked, settings are reset or everything is erased (the
  request survives the erase), and it is delivered on the next round, on a 5-minute retry alarm, at browser start and after a restore. A new
  upload never overtakes an undelivered withdrawal; Desk keeps a clear request until the erase really happened; a snapshot staged before a withdrawal never comes back;
  one staged after (sharing turned on again) is kept.
- **Pages** of values are cut by bytes as well as by count: at most 700,000 bytes from Desk, 1.5 million characters from the
  extension, never empty, every value exactly once.
- **Snapshot import** validates everything first, applies on a working copy and commits once; it refuses another linked account and
  never replaces newer held grades with older ones.
- **Status** (overdue and the rest) has one written meaning and `Contracts/status-vectors.json`, run by both products.


## Your own tasks (protocol 4)
A task that you added by hand is `tk:<uuid>` with one value a field: `title`, `notes`, `due`, `end`, `priority`, `category`, `rule`, `minutes`, `star`, `course` (a Schoology course id), `project`, `done`, `deleted`.
Each field is merged by itself, like every other value: a new title here and a new date there both stay. `deleted` is a value too and stays, so an old copy cannot bring a task back. These are the values the paired devices have always used (`TaskValues.swift`);
new is that the extension takes part.
- Before this, a task added in the extension stayed in that browser. Both ways now: over the bridge to Nexus Desk, and through a Nexus account ([accounts.md](accounts.md)).
- The extension shows and changes title, date, course, done and deleted. The other fields stay as they came and travel on.
- A repeating task ticked in the extension is continued by the core (`TaskSync.continueRepeats`), once, by whichever device sees it first; the next one's id comes from the first one's, so two devices make the same one.
- A peer that speaks protocol 3 is never sent these values.

## Notes, bookmarks, GPA setup and preferences (protocol 5)

Since 2027-01-02, between all of a student's devices and with Nexus Desk. Code: `KeptValues.swift`, `core/keepsync.js`; cases for both in [keep-vectors.json](../Contracts/keep-vectors.json).

| Key | Field | What |
|---|---|---|
| `me:note/<a, c or d>/<number>` | `text`, `from` | the student's own note on an assignment, a course or a discussion |
| `me:mark/<32 hex>` | `mark` | a bookmark, `null` once it is gone. The name follows from the page, so the same page is one bookmark everywhere |
| `me:gpa/<course>` | `setup` | level, credits, whether it counts. **Never a grade** |
| `me:prefs` | `availability`, `sections`, `estimates`, `handedIn` | how the student works. Only the apps use them; the extension passes them on |

- Two devices that wrote in one note apart: both texts stay. In the apps the older one becomes a note of its own, in the extension it is put under the newer one.
- An assignment or course that is missing on a device says nothing about its note or setup. They are there again when it is.
- A protocol 4 side never sees these. A note longer than one value may be (20,000 bytes) stays on its device.
- **Deliberately not shared:** grades typed in by hand and what-ifs (a guess on one device must not look like a grade on another; shared grades have their own switch), notifications, and the arrangement of Home, which differs by screen.
- **Recently deleted** in the extension (Bookmarks, third tab): `data.gone`, tasks for 60 days, also without any sync, and in the backup. Events keep `deletedAt`.

## Adding a field later (notes, course colours)

1. Choose a `field` name and the rule: *newer wins* (a value) or *keep both* (free text: store a conflict copy).
2. Capture it where the data changes (`capture`), apply it where it is shown (`project`).
3. Add cases to `sync-vectors.json` and to both test suites.
4. Add it to the complete backup and restore in the same change.

- Library and web covers: a course's `cover` stays `lib:<id>` or `https://…`; the extension also sends `coverArt`, an `asset:<id>` copy Desk can show. A packaged animated GIF is copied byte for byte (animated); a drawn library scene is rendered to a still; a web picture is copied as a still only when the student already allows pictures from the internet and the site lets it be read (otherwise Desk draws the course colour). Made once per cover by an extension page (`ui/coverart.js`) or the background, checked like any picture, deduplicated by content, never fetched by Desk. Desk never writes `coverArt`.
- Snapshot file (`nexus-desk-snapshot`, v1): the extension's Settings › Nexus Desk › Test copy saves what the link would send (import payloads, every look/done/calendar value, pictures, optionally grades) for a Desk using its own test data (`Import Snapshot…`, refused otherwise). One time, read only, links nothing.
- Grades (optional, one way): not a synced value, so no stamps or merging. When the student turns on `deskShare.grades` in the extension, each sync round sends a `grades` snapshot (`put`) if it changed (digest kept in `nx:deskGradesSent`); turning it off sends `clear`. Desk replaces its copy wholesale and never sends grades back.

The transport, the paging, the link and the status do not change. A field must be small; pictures use the asset request above.

## Between a person's own devices

The same values travel in each device's sealed file ([mobile.md](mobile.md), "Devices"). Some kinds are only for these files: the extension is never sent them and may not send them
(`SharedSync.isBetweenDevices`).

| Key | Fields |
|---|---|
| `tk:<uuid>` | a task: its fields, `steps`, `project`, `deleted`, and `from`: the stamp of the text its notes were written over |
| `pj:<uuid>` | a project: `name`, `details`, `color`, `icon`, `deadline`, `archived`, `notes`, one field per milestone (`m<uuid>`), `deleted` |
| `nt:<uuid>` | a note: `title`, `body` (at most 100,000 bytes; a longer one stays where it is and is not cut), `project`, `deleted` |

- **A note's text, or the notes of a task or a project, written on two devices while apart:** the later text stands, and the other one is kept as a note of its own, named "(other version)". Every device makes the same copy, so there is one and not three.
- **What was deleted** is offered back for 60 days on every device (`Deleted`). Nothing extra is stored for it: `deleted` is a value like any other.
- **Deadlines** travel as the school wrote them (day and clock time), never as a worked-out moment, with the school's time zone, whether it is known or guessed, and when it was chosen. A guess never beats knowledge.
  Moments made by a phone that took its own place for the school's moved 230 of 241 deadlines on 2026-12-25; that is why.
- **Course looks from before two devices met** are offered with the time they were made, so the other side's later choice stands.

Two more kinds travel only here, never to the extension (`DeviceValues.swift`):

| key | field | value |
|---|---|---|
| `ws:<id>` | `session` | a planned or finished stretch of work: start, end, title, notes, `work` (schoolwork by its Schoology key, a task by id), done, minutes; null once deleted |
| `al:<device>` | `kinds` | which reminders that device gives, so another need not give them too. Said again daily, believed for three days |

## Where the folder can be

The sealed files need a place all devices reach. Nobody has to have an account with Nexus, pay, or run a server.

| Place | Good for | Transport |
|---|---|---|
| A folder a cloud program keeps (iCloud Drive, OneDrive, Dropbox, Syncthing) | Mac, iPhone, Windows | `FolderTransport` |
| The Windows program itself (`windows.md`, "The shared folder at home") | an Android phone or iPhone at home | `HomeTransport` |
| A server of one's own by WebDAV (Nextcloud, a NAS, Apache) | everything, everywhere | `WebDAVTransport` |
| The student's own Google Drive ([device-ring.md](device-ring.md); not offered yet) | everything, everywhere, with an account they have already | `GoogleDrive` |

- `SyncTransport` is the only thing the exchange knows; another place is another transport.
- The student's own computer (Windows, over the home network) is asked without a password: each visit is signed and holds once. Both sides need a Nexus from 2026-12-31 or later; an older one says that the other cannot be reached.
- A server is asked for by https, or by http inside a private network only; then its password can be read in that network, and the screen says so. Certificates are always checked. The password is kept where the system keeps secrets.
- **The setup code can say where the folder is** (`SetupCode.place`), so the other device needs nothing typed. A Nexus from before 2026-12-29 calls such a code damaged.
- Whoever runs the place sees file names made of random letters, sizes and times, and nothing else.

## The extension on a phone

There is no Mac and no native host on a phone, so Nexus Mobile takes Desk's place, with Desk's code (`BridgeHost`) and the same requests. It is the only place the data is kept; no second engine and no second truth.
- **Inside one of our apps** the request is answered in the app (`ExtensionHub`, used by the proof of concept in [mobile-one-app.md](mobile-one-app.md)).
- **In Safari, and in Enhanced Schoology,** the extension runs without Nexus Mobile. It reads a copy the app leaves for it and queues what it says (`ExtensionShelf`). Nexus Mobile files the queue when it is next opened or
  left, so a mark made in Safari reaches the Mac after that, not before. Losing the copy loses nothing: the extension says everything again.
- `phone-link.js` turns the link on by itself, only for the same Schoology account; turning it off in the extension is remembered.
- It needs an App Group. On a real phone that is one step in Xcode (Signing & Capabilities), done once per Apple account; without it everything else works and nothing is shared with Safari.

## Limits

50,000 values; 1,500 per message; each message under the bridge's 5 MB, each reply under Chrome's 1 MB.

## Not done in this version

Sync works only while Chrome is running on the same computer as Nexus Desk. Several Schoology accounts in one Desk are not built; the values, keys and rules above do not depend on the transport. Between a person's own devices the same values travel as sealed files:
[mobile.md](mobile.md), "Devices" (`DeviceExchange`, `tk:` values for tasks, which the extension is never sent).
