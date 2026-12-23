# Synchronization

**Recommendation: keep the present protocol and give it a new carrier. Mac and iPhone exchange through the student's own iCloud (CloudKit private
database, `CKSyncEngine`). The extension keeps talking to Desk only.** Fallback, and the way to start without a paid membership: encrypted files in a folder the student picks.

## Compared

| | iCloud (CloudKit) | Folder, one file per device | Direct Mac link | Our own server |
|---|---|---|---|---|
| Mac must run | No, phone to cloud. Yes, for the extension's part | Same | Yes, same network | No |
| Cost | 99 USD a year, membership | None | None | Hosting, for ever |
| Who holds the data | The student's iCloud | The folder's provider, encrypted by us | Nobody else | **Us**, with students' data |
| Offline | Full copy on each device | Same | Same | Same |
| Background | Yes, when iOS allows | Not dependable | No | Needs push anyway |
| Extension directly | No (remote script, needs token) | No | Through Desk | Yes |
| Verdict | **Production** | **Alpha and fallback** | Later, for large pictures | Rejected |

A server would only add Windows, Android or extension-to-phone without a Mac. If one of those becomes a goal, the same encrypted batches can go
through it without a protocol change. It should not be built for hypothetical users.

Facts: iCloud is not in the free account's capabilities, and Developer ID Mac apps may use CloudKit
([iOS](https://developer.apple.com/help/account/reference/supported-capabilities-ios/), [macOS](https://developer.apple.com/help/account/reference/supported-capabilities-macos/)).
Apple allows an app to keep access to a picked folder ([docs](https://developer.apple.com/documentation/uikit/providing-access-to-directories.md)). How well that works in the background is unknown.

## Why the protocol stays

It already names each value, stamps it with a hybrid clock and an installation, and merges newer-wins in any order. Tonight three simulated devices made 1,459 edits
over 60 random runs, with one slow clock, files overwritten unread, half-arrived files (148 refused) and repeats. All 60 ended identical. A batch for another account, or with
the wrong key, changed nothing.

It is newer-wins per field: two people-sized edits to the same field keep the later one, and the earlier is gone. That suits done marks, titles and times.
It does not suit long notes, which should stay on one device until they have a better rule.

## Rules for the new carrier

- `SyncTransport`: send a batch, receive batches, report state. Merge stays in `SharedSync`. Each device writes only its own data.
- CloudKit: one zone per account, one record per value, encrypted fields; a record's name is a hash of the key. Pictures are assets by content name.
- Folder: one file per device, AES-GCM, account bound in, written whole. The key passes by QR code from Desk to phone, never through the folder.
- Every device keeps everything, so losing the cloud loses nothing. Local backups remain the recovery path; sync is not a backup, because it also spreads deletions.
- Account isolation as now: a device refuses a batch for an account it is not linked to.
- A new kind of value needs the protocol number raised and older products told apart, as before.

## What travels

| Data | Alpha | Production |
|---|---|---|
| Done marks, own events, schedule, course looks, theme | Yes (protocol 3) | Yes |
| Tasks, projects, notes | No, not shared today | New kinds, after tasks are designed |
| Assignments read from Schoology | Each device reads its own | Optional, as cache |
| Student's pictures | On demand | On demand, thumbnails first |
| Curated art | Never: bundled, only its id | Same |
| Sign-in, feed address, API key | **Never** | **Never** |

## Grades

Off by default, and separate consent on each pair of devices. Existing rules stay: turning it off withdraws what was shared, durably.
The phone records its own history first. Merging histories needs a design of its own, because newer-wins would destroy readings: keep the union of observations,
identified by account, course, period, time and value; a withdrawal is a stamped value per account; importing a union twice adds nothing. Do not enable it before that design is tested.
