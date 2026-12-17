# Shared synchronization: design proposal (Phase A)

Status: **approved and built.** The contract as built is [sync.md](sync.md). Differences from this proposal: replies are
paged with an `after` cursor instead of `part`/`parts`; there is no `app` field in replies; the stand-in values for
an unlinked preview come from Desk's own done marks; Desk saves a `before-sync` backup before its first link, and the
extension relies on its existing backup button.

## Summary

- Keep the import path for Schoology information. It works, it has receipts, and it only needs to say which
  account it came from.
- Add a second, small channel for **your own changes**. Each is one named value with a time stamp; the newer
  stamp wins. Version 1 has one value: an assignment is done or not done.
- Each side exchanges its **whole set** of those values every round. No change log, no cursors, no acknowledgement
  queue. A lost or repeated message does no harm.
- No server, no background helper, no new browser permission. Native Messaging stays.

## What exists today

| Area | Today | Consequence for sync |
|---|---|---|
| Transport | Extension asks, bridge answers. The app cannot start a conversation | The extension must start every round |
| Bridge | Reads the database, never writes it; queues imports as files | Keep. Desk can be read while it is closed |
| Official data | One way, merged per source, your edits locked against it | Keep as it is |
| Desk identity | Its own UUID, plus Schoology number and sometimes host | Needs one shared key |
| Desk accounts | **None.** The payload does not say whose it is | Must be added before two-way sync |
| Extension identity | Per `host|userId`; `d` prefix keeps discussions apart | Good basis for the shared key |
| Completion, Extension | `completed[id] = time`; unticking removes the entry | An untick cannot be told from "never ticked" |
| Completion, Desk | `completedAt` and how it happened; no time for reopening | Same problem |

Reused: framing, size limits, origin check, inbox files, reconciler, both backup systems, Desk's migration
system, the extension's per-account storage.

## A bug found during the audit

The extension numbers assignments and discussions separately but sends Desk the bare number, and Desk matches on
the number alone. Tested on a copy of the current code: an assignment "Essay" and a discussion "Forum post" with
the same number become **one record**, titled "Forum post". It needs a number collision, so it should be rare.
The fix is in Desk only (treat the two address types as different identifiers) and should ship first,
whatever is decided about sync.

## Alternatives

| Approach | For | Against |
|---|---|---|
| **A. Stamped values, whole set exchanged** (recommended) | Small; repeats and losses are harmless; same rule for any transport and any number of devices | Sends everything each time; merges only simple values |
| B. Desk is the authority and numbers every change | One clear truth | A phone would depend on the Mac; offline changes need their own queue anyway |
| C. Change log with cursors | Sends less | Cursors break when a backup is restored; acknowledgements and pruning to get right |
| D. CRDT library | Handles merged text | A large dependency in two languages for one true/false value |

Size is not a reason for C: 2,000 marks are 195 KB as JSON, and Chrome allows 1 MB per reply.

## Recommended design

### Identity

```
account   school.schoology.com|12345            (never leaves your devices)
key       sgy:school.schoology.com/a/7000000001  assignment or assessment
          sgy:school.schoology.com/d/7000000002  discussion
course    sgy:school.schoology.com/course/900001
```

Titles, dates and order never identify anything. Desk derives the key from its Schoology number, host and address.
A record with no number (typed in by hand, or a feed item without one) stays local. A record whose school cannot
be told, or that shares a key with another record, stays local and is listed so you can merge or ignore it.

### Two kinds of information

| | Schoology facts | Your changes |
|---|---|---|
| Examples | title, due date, description, grade, handed in | done; later notes, events, priorities |
| Direction | Extension to Desk (later to phone) | Both ways |
| Rule | Existing reconciler, per source | Newer stamp wins, per value |
| Can overwrite the other kind | No | No |

"Handed in" is a Schoology fact. "Done" is yours.

### The value and the merge

```json
{ "key": "sgy:school.schoology.com/a/7000000001", "field": "done",
  "value": false, "at": [1797472800000, 0, "desk-3f9a"] }
```

`at` is a hybrid clock: wall time, a counter, and which installation. After reading a peer's stamp, a device's
own clock moves past it, so your next action always beats what it has seen, even if its clock is behind.
Stamps more than a day in the future are refused.

- **Unticking** is a stored `false`, never a removal. Nothing comes back from the dead.
- **Never touched** has no entry, which is not the same as `false`.
- **Conflict** (both changed while apart): the later action wins. Sync activity lists what was overridden.
- A prototype ran 4,000 random histories with offline edits, lost, repeated, reordered and cut-off messages and
  skewed clocks: all converged, and none lost a later edit.

Later features add a new `field` with a declared rule. Free text must never use "newer wins": a note changed on
both sides keeps both copies. A side that receives a field it does not know stores it and passes it on unchanged.

### Where changes are noticed

One place per product, so no button can be missed: Desk's `Store.mutate` and the extension's `mutateData`
compare before and after. Restoring a backup, migrations and applying a peer's changes create no stamps. Desk's
own automatic "done on hand-in" creates none either.

### Who coordinates, and when

Neither app owns the truth. The extension starts each round because Chrome only allows that direction:

- a few seconds after you tick or untick something,
- when a Schoology page or a Nexus page opens,
- every five minutes while the link is on (the existing `alarms` permission).

**No persistent process.** With Desk closed, the bridge still reads its database and queues your changes in one
file per installation, merging into it. So changes made in Desk can take up to five minutes to show in the
extension, or appear at once when you open a page.

### Protocol

`ping` gains `"protocols": {"sync": 1}`. Today's app answers an unknown request with
`{"ok": false, "error": "Unknown request."}` (tested), so a new extension falls back to imports only. An old
extension with a new app keeps importing as now.

```json
{ "type": "sync", "protocol": 1,
  "account": { "host": "school.schoology.com", "userId": "12345" },
  "replica": "ext-81c2", "part": 1, "parts": 1,
  "values": [ { "key": "sgy:school.schoology.com/a/7000000001", "field": "done",
                "value": true, "at": [1797472700000, 0, "ext-81c2"] } ] }
```

```json
{ "ok": true, "protocol": 1, "app": "open", "replica": "desk-3f9a", "part": 1, "parts": 1,
  "values": [ { "key": "sgy:school.schoology.com/a/7000000001", "field": "done",
                "value": false, "at": [1797472800000, 0, "desk-3f9a"] } ] }
```

The reply is Desk's set merged with anything still queued. The extension merges it into its own. A change is
shown as synced only once Desk's own database returns it; until then it says "Waiting for Nexus Desk".

```json
{ "ok": false, "code": "other-account", "error": "Nexus Desk is linked to a different Schoology account." }
```

### Accounts

Desk links to **one** account, chosen on first connection. After that it refuses imports and sync from another,
and says so. Unlinking keeps the records and stops syncing. Several accounts in Desk is not in scope.

### First connection

1. Both sides write a backup.
2. A preview: how many marks each side will gain, and which records could not be matched.
3. You confirm. Only existing "done" marks are stamped, with the time they were made. A missing mark never
   unticks the other side.

### Backups, erasing, downgrades

- Stamped values go into both backup formats. The installation id does not.
- Restoring an older backup does not roll the other side back: its newer stamps win at the next round.
- "Erase everything", removing the extension or a new Desk database never send unticks. That installation
  starts again as a new one and receives the marks back. The confirmation will say so.
- Desk's schema moves to 5, after its usual copy. An older app then refuses the database, as before.
- An older extension would drop the new values. Done marks remain, but an untick made while downgraded could be
  ticked again by Desk.

## Scope of the first version

In: account link, shared keys, assignments Extension to Desk (existing path), done in both directions, status and
recovery.

Changed from the proposed scope:

- **Added:** the discussion fix and the account link, both prerequisites.
- **Not rebuilt:** the import path and its receipts.
- **Left local:** Desk's delete and "Earlier", hand-typed Desk assignments, preferences, course colours and
  names, grades and grade history.

Status has four states: in sync (with time), waiting for Nexus Desk, needs attention (with the reason), off.
"Sync now" repeats a whole round, which is all recovery needs.

## Phases

| Phase | Contents | Done when |
|---|---|---|
| 0 | Discussion/assignment fix in Desk | Test with a colliding number passes |
| 1 | Account in the payload, shared keys, Desk link to one account | Existing data maps to keys; unmatched ones are listed |
| 2 | Stamped values, `sync` request, backups, first-connection preview, status | Shared test cases pass in both languages; upgrade tests compare values |
| 3 | A week of real use with `make desk-dev` and then the installed app | No lost, doubled or returning marks |

Then the calendar overhaul adds events as a new field set on the same engine.

Testing must not touch your installed connection. `make desk-dev` already leaves Chrome's registration alone.
A full browser test needs a throwaway Chrome profile with its own host registration and data folder; whether
Chrome honours both there is **not yet verified** and is the first task of phase 2.

## iPhone later

The values, keys and merge rule carry over unchanged; only the transport differs.

| Transport | Note |
|---|---|
| CloudKit | Best fit. Needs a paid Apple Developer account, which the project does not use today |
| A file in iCloud Drive | No service of ours; each device writes its own file. Slower, more manual |
| Local network to Desk | No account needed; only works with both awake on one network |

A phone cannot read Schoology through this extension. Official information on a phone would arrive from a Mac
that has synced, or from the calendar feed. That limit is worth deciding on before planning an iPhone app.

## Risks and limits

- Sync works only while Chrome is running on the same Mac as Desk.
- "Newer wins" can discard an older offline tick. It is listed, not silent.
- Matching depends on Schoology's numbers. If Schoology changed its addresses, new records would stay local.
- The queue folder and database are protected by file permissions, not by authentication (unchanged).
- Two installations of the extension on one account work, but have not been a tested setup.

## Decisions needed

1. Should Desk's automatic "done when handed in" sync to the extension? Recommended: **no**.
2. Should the extension's "Clear: assignments marked done by me" also untick them in Desk? Recommended: **yes**
   (erasing everything still would not).
3. Is one Schoology account per Desk acceptable? Recommended: **yes**.
