# Shared changes between Nexus Desk and Nexus Extension

This page is the contract for **your own changes** (version 1: whether an assignment is done). Schoology's
information still travels as described in [import-format.md](import-format.md); the transport and the request
types are in [integration.md](integration.md). The reasoning behind this design is in
[sync-design.md](sync-design.md). Test cases both products must answer the same way are in
[sync-vectors.json](sync-vectors.json).

## What is shared and what is not

| | Schoology information | Your changes |
|---|---|---|
| Examples | title, due date, description, grade, handed in | done (later: notes, events, schedules) |
| Direction | Extension to Desk | both ways |
| Rule | per-source reconciler in Desk | the newer stamp wins, per value |
| Can change the other kind | no | no |

Not shared: grades and grade history, Desk's delete and "Earlier", hand-typed Desk assignments, preferences, course
colours, names and pictures, backups.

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
- **Refused:** a key for another school, a field name that is not letters, a `done` that is not true or false, a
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

## Adding a field later (events, notes, schedules)

1. Choose a `field` name and the rule: *newer wins* (a value) or *keep both* (free text: store a conflict copy).
2. Capture it where the data changes (`capture`), apply it where it is shown (`project`).
3. Add cases to `sync-vectors.json` and to both test suites.
4. Add it to the complete backup and restore in the same change.

The transport, the paging, the link and the status do not change. A field must be small; large items (pictures) are
not sent this way.

## Limits

50,000 values; 1,500 per message; each message under the bridge's 5 MB, each reply under Chrome's 1 MB.

## Not done in this version

Sync works only while Chrome is running on the same Mac as Nexus Desk. Several Schoology accounts in one Desk, an iPhone
transport, and any server are not built; the values, keys and rules above do not depend on the transport.
