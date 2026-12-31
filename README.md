# Nexus

Nexus is a local-first school and personal organization ecosystem: assignments, tasks, projects, calendar and a
class timetable in one place, kept on your own devices, with no account, server or subscription.

It is developed as separate products that share one repository and can be built, tested and released on their own.

## Products

| Product | What it is | Status |
|---|---|---|
| [**Nexus Desk**](NexusDesk/README.md) | Native macOS app: dashboard, schedule, calendar, tasks, projects, notes and Schoology assignments | In development. Built and installed from source |
| [**Nexus Extension**](NexusExtension/README.md) | Chrome extension that reads your own Schoology courses and sends assignments to Nexus Desk | In development. Not published; loaded unpacked |
| [**Nexus for Windows**](docs/windows.md) | The same core in a program for Windows 10 and 11 | In development. Built and tested on GitHub's Windows; not yet used on a physical computer |
| [**Nexus for Android**](docs/android.md) | The same core in an app for phones and tablets | In development. Reads Schoology itself. Tested in an emulator; not yet used on a physical phone |
| [Nexus Mobile](docs/mobile.md) | Native iPhone app: today, tasks, calendar, courses and grades | Alpha, not released |
| [Website](Website/) | Product, downloads, privacy and support pages | Built locally, not online |
| Shared | Code or protocols used by more than one product, only where that proves necessary | Planned. Not started |

Nothing here is published to the Mac App Store, the Chrome Web Store or any other store.

## Principles

- **Local first.** Your data lives on your machine. There is no Nexus server and no cloud sync.
- **Yours to control.** Read-only access to Schoology through your own signed-in session, never your password.
- **Factual, not prescriptive.** Nexus shows what is due and when; it does not score you or tell you what to do.
- **Safe by default.** Atomic saves, undo, automatic backups, and migrations that keep a copy of the old data.
- **Private.** See [what protects your data](docs/security.md) and [Desk's notes](NexusDesk/docs/security.md): no tracking, and calendar feed addresses stay in the Keychain.

## Repository

```
Shared/           Swift package NexusCore: models, engines, sync, persistence (no UI, no platform transport)
NexusDesk/        Mac app: NexusDesk.xcodeproj, App/, Config/, the Chrome bridge, scripts/, docs/
NexusExtension/   Chrome extension: manifest.json, src/, tests/, scripts/
NexusWindows/     Windows app: C# and Avalonia over the shared core
NexusAndroid/     Android app: Kotlin and Compose over the shared core
NexusMobile/      iPhone app: project.yml (the Xcode project is generated), App/, Tests/, UITests/, lab/, scripts/
Contracts/        Test vectors both languages must answer identically
docs/             architecture.md, versioning.md, integration.md, sync.md, development.md ...
Nexus.xcworkspace Open in Xcode
version.json      The versions: one for the extension, one for the apps
```

`Website/build.py` makes the site from `Website/pages`. Future products get their own top-level folder when work on them starts.
The extension and the apps each have a version of their own, both in `version.json` (see [docs/versioning.md](docs/versioning.md)).

## Get started

Requires macOS 14+, Xcode and, for the extension, Google Chrome. `make xcode` opens the project.

```bash
git clone https://github.com/MTMAG11/Nexus.git
cd Nexus
make test            # everything
make desk-install    # build Nexus Desk and put it in /Applications (quit the app first)
```

Then load the extension (`NexusExtension/`) unpacked in Chrome and press **Install Connection** in Nexus Desk's
settings; the steps are in [NexusExtension/README.md](NexusExtension/README.md). Each product can also be built and
tested on its own from its folder; see [docs/development.md](docs/development.md), which also explains the git
stable-checkout and development-worktree workflow.

## Documentation

- [Developing Nexus](docs/development.md): build, test, CI, the branch workflow
- [AGENTS.md](AGENTS.md): conventions for any coding agent; [docs/HANDOFF.md](docs/HANDOFF.md) (current state) and [docs/DEVELOPMENT_LOG.md](docs/DEVELOPMENT_LOG.md) (history)
- [How the app and extension connect](docs/integration.md) and the [import format](docs/import-format.md)
- Nexus Desk: [architecture](NexusDesk/docs/architecture.md), [timetable](NexusDesk/docs/timetable.md), [security](NexusDesk/docs/security.md), [verification](NexusDesk/docs/verification.md)
