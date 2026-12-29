# Security and privacy notes (1.3)

What the app and extension do, what they do not, and where the limits are.

## Authentication
Syncing uses the signed-in Chrome session. The extension never reads, stores or sends cookies, passwords,
tokens or the hidden form tokens on pages. It only issues read-only GET requests and never submits or changes
anything on Schoology. Signing out, a login redirect or a 401 stops the sync.

## Redirects
A browser reveals where a redirect went only after the request is made, so redirects can be detected, not
prevented. Requests are first made with `redirect: "manual"`; if the page redirects, the request is repeated
once with redirects followed and the answer is checked: the final address must be on the signed-in Schoology origin and
be the same page that was asked for. **Remaining limit:** if Schoology itself redirected to another site, that
site would receive one GET with only its own cookies; nothing from it is read. Chrome gives an extension no
way to see the destination before the request.

## Untrusted pages
Teacher-written descriptions can contain anything. The deadline, category, period and submission state are read
from the page with the description removed, text inside scripts and styles is never read as content, only
`http(s)` attachment links are kept, and the sign-in token field is never read. Tests cover misleading markup.

## Permissions
The extension asks for `https://*.schoology.com/*` (hosted Schoology), `storage`, `alarms`, `offscreen` and
`nativeMessaging` (optional from extension 1.5.2: requested when the Desk link is turned on). Narrowing this to one school's address through optional permissions was considered; it
changes how Chrome installs and updates the extension and cannot be checked without a real installation, so it
is not part of 1.3. The extension only requests the single host it has seen you use.

## Native messaging
The bridge helper accepts messages only from the extension ID registered in its manifest, reads at most the
framed size limit, validates every field, and hands data to the app through a queue in the private data folder.
An extension ID is not cryptographic authentication: another extension cannot claim this ID, but a program
running as you could write to the queue folder. Everything imported is validated the same way as a file import,
and unusual removals are held back (see ../docs/import-format.md).

Looks, presets and pictures (1.4.3, sync protocol 3) are validated by shape and size like every other value (`LookSync.isValid`).
A picture is accepted only if its bytes are a real PNG, JPEG, GIF or WebP and its content matches the 24-digit name it arrived
under; it is staged by the bridge and checked again before the app files it. Desk keeps at most 64 MB of pictures and refuses
more rather than removing any. Themes carry no scripts or remote fonts. 

A snapshot file (1.4.3) is applied only while Desk is using its own test data folder (`NEXUSDESK_HOME`/"Test data"), never the real one; it is size-bounded (40 MB), depth-checked, applied through the same checks as the live link, its pictures must match their content names, and nothing is sent back. The extension saves it only when asked and it is never uploaded.

Grades (1.4.3) are a separate, opt-in channel (`grades` request, `GradeShare.swift`). Nothing is built or sent unless the student
turns on "Share my grades with Nexus Desk" in the extension (`settings.deskShare.grades`, off by default and not part of any look
or preset). The flow is one way, extension to Desk: the bridge refuses it unless the account is linked, validates the snapshot
(shape, ≤600 KB, ≤60 courses, ≤120 readings and ≤8 changes per course, numeric course ids only) and only stages it; the app files it
as `Grades/grades.json` (mode 0600), kept apart from the database, replaced whole by each newer snapshot and excluded from Desk
backups and exports. It holds a course's current letter and percentage, the reading history and recent changes, never assignment
scores, notes or names beyond the course number. Turning sharing off in the extension sends `clear`, and Settings → Data in Desk
has "Erase Grades from Nexus Desk". Desk never sends grades anywhere. `Contracts/grade-share-vectors.json` is run by both products.

Third review (1.4.3): pictures are *shared*, *owned* or *unknown* and unknown ones are offered to nobody; a picture is never kept without its record; grade withdrawal is a durable request that does not need an ordinary exchange; deleted saved themes need no record once the deletion is stamped.

Second review (1.4.3): pictures are filed per sending account and served only to it (see `../../docs/sync.md`); snapshot import is split into `prepare` (database copy only) and `commit` (pictures, grades, erasing another account's grades), and commit runs only after the database save succeeded; grade clear requests survive a failed erase.

Account checks (1.4.3 audit): `grades` and `asset` requests carry the requester's account and the bridge compares it with the link
before staging anything (`not-linked`, `other-account`); a grades `clear` is honoured for the account that owns the held grades even
after unlinking. Desk shows held grades only for the linked account and erases grades of another account. Snapshot import is
all-or-nothing and refuses another linked account. Regression tests are listed in `../../docs/audit-1.4.3.md`.

## The window's picture
macOS keeps a picture of every open window on the disk, to show while apps reopen after a restart. Since build 65 Desk's windows are left out (`disableSnapshotRestoration`), so no picture of grades is written. The window still returns to its place.

## Stored data
The database is an ordinary SQLite file in your private Application Support folder (permissions 0700/0600).
**It is not encrypted by Nexus Desk**; FileVault protects it at rest. Backups can be encrypted with a password
(AES-256-GCM). The extension keeps a bounded list of collected assignments in Chrome's extension storage,
which is not encrypted either. The Schoology feed address is kept in the Keychain and is never written to
backups, logs or the repository.

## Distribution
The app is ad-hoc signed and not notarized, so macOS asks you to approve it on first launch. Notarizing needs a
paid Apple Developer account. What is prepared for it: `docs/release.md`.

## Opening links in a Chrome profile
With a profile chosen (Settings › Browser & Links), Desk reads Chrome's `Local State` file for the profile list only: folder, shown name, account
display name (to tell equal names apart) and a SHA-256 of the account id (to recognise the profile again). It does not read cookies, history,
passwords or tokens and needs no Google sign-in or new permission. Only `http`/`https` addresses are passed, as arguments to Chrome
(`--profile-directory`). Chrome would create a profile for an unknown folder, so only listed, existing folders are passed. The choice is kept in the
app's preferences on this Mac (not in the database, backups or sync).


## The iPhone apps (alpha, 2026-12-24)
- **Signing in** happens on the school's own page in a web view that says what it is. Neither app reads, copies, exports or prolongs cookies or passwords. Each account has a WebKit store
  of its own; signing out empties it. Page readers run in a script world the page cannot reach.
- **School search** asks `app.schoology.com` for what was typed (three letters or more), without cookies and without following redirects. The answer is treated as untrusted: only addresses
  under `schoology.com` are ever opened, and plain `http` ones are changed to `https`.
- **The Mac's setup code** holds the school, the account's number and a secret that works once. **The key the devices share is not in it.** The phone answers in the shared folder, sealed with that secret; the device
  that shows the code hands over the key, sealed for that phone alone, to one asker, and only while it still remembers the code: 30 minutes, since signing in and iCloud take time, and less when Desk
  is closed. A picture of an older code opens nothing. A picture taken in that time, by somebody who can also write in the shared folder, could still be used first; then the student's own phone is refused and Desk names the device that joined.
  Nothing is joined before the person has signed in on the phone and is the one the code names. The code is not a link another app could claim, is marked confidential on the clipboard and removed when it expires.
- **Removing the other devices** shuts out all of them at once: the shared files go, this device takes a new key, and each device still wanted joins again with a new code. What a removed device has
  already copied stays on it. It says that it may have been removed, and does not go on in silence.
- **The extension on a phone** reaches Nexus through a folder only our own apps may open (an App Group). It holds a copy of what the extension may ask about: marks, looks, titles. Never grades, notes, tasks,
  projects, keys or anything of a session. Every request names its account, and one for another account gets nothing.
- **Attachments** are kept in a temporary folder of the app, emptied at every start. File names from a server are reduced to a plain name.
- **Forms** are never sent a second time by the app after a lost connection.
- **Camera:** for the two kinds of code, and in Enhanced Schoology for pictures to hand in. A page may ask for it only on schoology.com.
- **Debug builds** take launch options for tests. Those that erase work only in a simulator or in the separate Nexus Test app; release builds have none.
