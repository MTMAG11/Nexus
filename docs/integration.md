# How Nexus Desk and Nexus Extension talk to each other

The two products are developed and versioned independently. This page is the contract between them: change
either side without keeping it true and the other stops working. The payload itself is specified in
[import-format.md](import-format.md); your own changes, in [sync.md](sync.md).

## Transport: Chrome Native Messaging

There is no server and no open port. The extension calls `chrome.runtime.sendNativeMessage` with the host name
`com.nexusdesk.bridge`. Chrome starts the helper program `nexus-bridge`, which is built into the app at
`Nexus Desk.app/Contents/Helpers/nexus-bridge`, and exchanges length-prefixed JSON messages over stdin/stdout.

| Piece | Where | Defined in |
|---|---|---|
| Host name `com.nexusdesk.bridge` | both | `NexusExtension/src/background.js` (`HOST`), `Shared/Sources/NexusCore/Sync/BridgeHost.swift` (`hostName`) |
| Extension ID | both | derived from the public `key` in `NexusExtension/manifest.json`; copied to `BridgeHost.extensionID` |
| Host manifest | `~/Library/Application Support/Google/Chrome/NativeMessagingHosts/com.nexusdesk.bridge.json` | written by the app: **Settings › Schoology › Install Connection** |
| Message framing, size limits | app | `NexusDesk/Sources/NexusNativeMessaging/` (`NativeMessaging`, `BridgeTransport`), `Shared/Sources/NexusCore/Sync/` (`ExtensionImport.maxBytes`, `BridgeHost.maxReplyBytes`) |

## Requests and replies

Every request is `{ "type": ..., ... }` and every reply has `ok` plus, on failure, an `error` string. Messages
over the size limit, nested more than nine levels, or that do not decode are refused.

| `type` | Sends | Reply |
|---|---|---|
| `ping` | nothing | `ok`, `lastImport` (time of the last successful import from the extension) |
| `preview` | `payload` (import format) | `statuses` (what each assignment would do), `conflicts`, `conflicted`, `lastImport`. Changes nothing |
| `import` | `payload` | `queued` (count), `batch` (a name), `lastImport`. The payload is validated and **queued**, not yet applied |
| `grades` | `action` `put` (with `grades`, the snapshot in `Contracts/grade-share-vectors.json`) or `clear`, and `account`; protocol 3, linked account only (`not-linked` or `other-account` otherwise) | `ok`. Opt-in, one way, local; staged by the bridge, filed by the app. See NexusDesk/docs/security.md |
| `status` | `batches` (up to 200 names the app issued) | `receipts`: for each batch, what the app did with it |
| `sync` | `protocol`, `account`, `replica`, `values`, … | the app's saved `values`, `linked`. Your own changes both ways: see [sync.md](sync.md) |
| `asset` | `protocol` (3), `account`, `action` (`list`, `get`, `put`), `asset` (`id`, `part`, `parts`, `data`) | `assets` (ids held), or one `part`. Course pictures by content: see [sync.md](sync.md) |

`ping` also reports `protocols` (`{"sync": 4}`). `import` and `preview` answer `code: "other-account"` when Desk is
linked to a different Schoology account than the payload's `account`.

**Acknowledgements.** `import` only queues. The app applies a batch when it is running and later reports it through
`status`. The extension shows an assignment as *queued* until a receipt says otherwise, then *in the app* or
*failed* with the reason. A reply without `batch` means an app too old to acknowledge, and the extension reports
that instead of assuming success. With the app closed, batches stay queued in the app's inbox.

**Errors.** `unavailable` on the extension side means the host could not be started (not installed, app moved,
Chrome not restarted). Everything else is an `ok: false` reply with a plain-language `error`.

## Versions

- The Nexus Desk link is an optional module of Nexus Extension (off by default, `features.desk`). With it off the extension never calls `sendNativeMessage`. Existing installs that had synced data keep it on.
- Nexus Extension V1.0.1 uses manifest `version` 1.5.1 (`version_name` 1.0.1) so Chrome's version ordering stays monotonic; nothing in this protocol depends on it.
- The Chrome Web Store assigns its own extension ID; a store-installed copy needs a deliberate allowlist change in the app. See `NexusExtension/store/release-checklist.md`.
- One public version for both products (`version.json`, see versioning.md). Both show the same public version; Chrome's manifest `version` and Apple's build number are separate, rising numbers derived from it.
- Shared changes have their own version, `protocol` in `sync` requests (currently 4: your own tasks; 3 looks, 2 events and schedules, 1 done marks only, and each is still accepted); a different number is refused with `code: "version"`. An app without it answers `Unknown request.` and the extension offers imports only.
- Compatibility is carried by the import format (`formatVersion`, currently 1) and by the request types above.
  New optional fields may be added; changing or removing a field, a request type or a reply field needs a new
  `formatVersion` and an app that still understands the old one.
- `parserVersion` in the payload records which extension parser produced it; it is information, not a gate.

## Security requirements

- The host manifest lists exactly one `allowed_origins` entry, the extension's ID, and the bridge checks the
  calling origin again. Do not widen either to make something connect. A start with no calling origin is refused
  (app builds after 1.0.0; Chrome always passes one). Tests call the handler directly and do not launch the helper.
- A Chrome Web Store build gets a new extension ID unless it is published with the same key. Before listing: create the
  draft item, read its assigned ID (do not guess it), then either keep this key or add the store ID to
  `BridgeHost.extensionID` and the host manifest, and ship the app update first. Never use a wildcard origin.
- The extension sends assignment data to the app only for a confirmed Schoology account. Official grades, GPA and
  grade history are never part of the sync.
- Changing the manifest `key` changes the extension ID and breaks the connection until the app's
  `BridgeHost.extensionID` is changed to match, the app is rebuilt, and **Install Connection** is pressed.
  The ID does **not** depend on the folder the extension is loaded from.
- An extension ID is identity by convention, not authentication; see [NexusDesk/docs/security.md](../NexusDesk/docs/security.md).
- The extension asks only for Schoology and `storage`, `offscreen`, `alarms`; `nativeMessaging` and `notifications` are
  optional permissions requested only when the student turns the Desk link or notifications on (extension 1.5.2 and later).
  Both product check scripts fail if that changes.
- No cookies, passwords, tokens or raw Schoology responses cross the boundary or are stored by the app. Shared changes carry assignment keys and done marks only; the account id is sent to the app only to tell accounts apart.

## Tests that guard the boundary

- `NexusExtension/tests/fixtures/sync-payload.js` is produced by the extension's own test from made-up pages. The
  Swift test `testWholePipelineFromTheExtensionsPayload` reads it from `Shared/Tests/NexusCoreTests/SchoologySyncTests.swift`
  and runs it through the bridge, inbox, database and lists. This is the one deliberate file dependency from the
  app on the extension; both CI workflows watch it.
- `NexusDesk/Tests/NexusNativeMessagingTests/BridgeTests.swift` covers framing, limits and the allowed origin; `Shared/Tests/NexusCoreTests/BridgeAcknowledgementTests.swift` covers queuing and acknowledgements.
- Real Chrome with a signed-in Schoology account is not automated: [NexusDesk/docs/verification.md](../NexusDesk/docs/verification.md).
