# Architecture

Nexus is one repository with products that share contracts, not (yet) a single codebase. Chrome's extension is plain
JavaScript; the Mac app is Swift. Where both need the same answer, the *contract* is shared and each language has its own
implementation.

```
Nexus/
  version.json            the one public version (see versioning.md)
  Nexus.xcworkspace       open this in Xcode: the Mac app project plus the Swift packages
  Shared/                 Swift package NexusShared -> library NexusCore. No UI, no platform transport.
    Sources/NexusCore/      Models, Persistence (SQLite, migrations, backup), Sync (reconciler, shared values, bridge
                            request handler), Timetable + Logic (schedule and recurrence engines), ICal
    Tests/NexusCoreTests/   522 tests; also read the contracts below
  Contracts/              language-independent test vectors both languages must answer identically
  NexusDesk/              the Mac product
    NexusDesk.xcodeproj     the app and the bridge tool (committed; Xcode is the source of truth)
    Config/                 xcconfig: Shared, Debug (Nexus Desk Dev), Release (Nexus Desk), generated Version
    App/Sources/            SwiftUI views, EventKit, notifications, Keychain
    Package.swift           NexusDeskKit: Chrome native messaging transport (NexusNativeMessaging) + nexus-bridge
    Sources/                NexusNativeMessaging (framing, caller check, manifest install), nexus-bridge (main)
  NexusExtension/         the Chrome product: manifest.json, src/, tests/. Loaded unpacked; not an Xcode target.
  NexusMobile/            the iPhone products, Xcode project generated from project.yml
    App/                    Nexus Mobile, on NexusCore
    Enhanced/               Enhanced Schoology: the extension in an app of ours, and in Safari
    Common/                 what both apps use: school picker, attachments, the guard against erasing
  NexusWindows/           the Windows app: C#, Avalonia (windows.md)
  NexusAndroid/           the Android app: Kotlin, Jetpack Compose (android.md)
  docs/                   integration.md, sync.md, import-format.md, calendar.md, versioning.md, development.md ...
  scripts/                repository-wide: check-repo.sh, version.py, xcode-env.sh
```

## Layers and who may depend on whom

```
NexusCore (Shared)  <-  NexusNativeMessaging (Mac)  <-  nexus-bridge (tool)
        ^                         ^
        +------------ NexusDesk app (SwiftUI, EventKit, UserNotifications, Keychain UI)
```
`Shared/` never imports SwiftUI, AppKit, UIKit, EventKit, UserNotifications, WidgetKit or any transport; `make check`
enforces it, and CI compiles it for iOS. A future iPhone app, widget or Safari extension depends on `NexusCore` and adds
its own layer in a new folder; nothing in `NexusCore` needs to move.

**`BridgeHost.handle`** (in `NexusCore`) is the transport-neutral request handler: it takes bytes and returns a reply, so
any host (Chrome native messaging today, Safari later) can use it. Everything specific to Chrome's stdin/stdout framing,
who may start the host, and the host manifest is in `NexusNativeMessaging`.

## The other platforms

```
NexusCore  <-  NexusHost  <-  C interface  <-  Kotlin (Android), C# (Windows)
```
- **One core, unchanged rules.** Off Apple's systems the same sources are built with open replacements, all in `Shared/Sources/NexusCore/Platform/`: swift-crypto for CryptoKit, the Swift project's SQLite, QuickJS for the calendar reader. `CoreActor` stands where the main actor stands on Apple's systems.
- **`NexusHost` answers questions with whole screens.** `nexus_begin`, `nexus_give`, `nexus_call`, `nexus_bridge`, `nexus_free`; a question and its answer are JSON (`{"do":"today"}`). What can be decided is decided there: groups, order, wording of dates, colours of a theme. A program in another language only draws.
  A new question goes into `Replies.swift` with a test in `NexusHostTests`; an answer may gain keys and never loses one.
- **What only the system can do goes the other way:** `nexus_begin` is given functions for secrets and, on Android, for the shared folder and pictures.
- **Sharing needs nothing of Apple's:** the same sealed files in a folder, or on a WebDAV server of the student's own (`WebFolder`). No service of ours stands between.
- The Apple products do not use `NexusHost`; they call the core directly, as before.

## How devices meet
One exchange (`DeviceExchange`, `core/devices.js`), one merge, and a place that only keeps files behind `SyncTransport`: a folder, a WebDAV server, Nexus Cloud or the student's Google Drive. A new place is a new transport and nothing else. Who belongs to the group of devices is decided by the service for Nexus Cloud and by the devices themselves for Drive (`DeviceRing`), because a Drive decides nothing. Nexus is whole without any of them.

## Contracts shared by JavaScript and Swift

| Contract | Swift | JavaScript | Shared fixture |
|---|---|---|---|
| Sync values, keys, merge | `Sync/SharedValues.swift` | `core/sync.js` | `Contracts/sync-vectors.json` |
| Events to values and back | `Sync/CalendarValues.swift` | `core/calsync.js` | `Contracts/calendar-sync-vectors.json` |
| Event recurrence | `Logic/Agenda.swift` | `core/events.js` | `Contracts/event-vectors.json` |
| Changing one, some or all repeats | `Logic/EventSeries.swift` | `core/events.js` | `Contracts/event-edit-vectors.json` |
| Schoolwork into the student's own calendar | `Logic/CalendarExport.swift` | `core/calexport.js` | `Contracts/calendar-export-vectors.json` |
| What a drag means | `Timetable/CalendarDrag.swift` | `core/events.js` | `Contracts/calendar-drag-vectors.json` |
| School schedule engine | `Timetable/` | `core/timetable.js` | `Contracts/schedule-vectors.json` |
| Import payload | `Sync/ExtensionImport.swift` | `core/shared.js` | `NexusExtension/tests/fixtures/sync-payload.js` |

Written rules: [integration.md](integration.md), [sync.md](sync.md), [import-format.md](import-format.md),
[calendar.md](calendar.md). Both products' tests read the same vector files, so a change that breaks one side fails CI.

## Why this shape

- Moving the core out of the Mac app folder is what lets a second Apple platform use it without a copy.
- The Chrome extension is deliberately not shared code: it is JavaScript running in a browser. What is shared is behaviour,
  pinned by vectors.
- The Xcode project is committed and edited in Xcode. XcodeGen was retired; one source of truth beats a generated file that
  Xcode edits would overwrite. Versions and identity come from xcconfig files, so no setting is duplicated.
- Nothing was rewritten. Files moved (history is kept with `git mv`), one file was split, one symbol became public.
