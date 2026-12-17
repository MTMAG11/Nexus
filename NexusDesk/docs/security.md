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
more rather than removing any. Themes carry no scripts or remote fonts. Grades and academic history are not part of this
channel; if they are ever sent, it will be one way (extension to Desk), only after an explicit opt-in, and stored only in Desk's
local database (planned for the Courses redesign and documented here when built).

## Stored data
The database is an ordinary SQLite file in your private Application Support folder (permissions 0700/0600).
**It is not encrypted by Nexus Desk**; FileVault protects it at rest. Backups can be encrypted with a password
(AES-256-GCM). The extension keeps a bounded list of collected assignments in Chrome's extension storage,
which is not encrypted either. The Schoology feed address is kept in the Keychain and is never written to
backups, logs or the repository.

## Distribution
The app is ad-hoc signed and not notarized, so macOS asks you to approve it on first launch. Notarizing needs a
paid Apple Developer account; nothing in 1.3 requires or purchases one.
