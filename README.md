# Nexus

Nexus is a local-first school and personal organization ecosystem: assignments, tasks, projects, calendar and a
class timetable in one place, kept on your own devices, with no account, server or subscription.

It is developed as separate products that share one repository and can be built, tested and released on their own.

## Products

| Product | What it is | Status |
|---|---|---|
| [**Nexus Desk**](NexusDesk/README.md) | Native macOS app: dashboard, schedule, calendar, tasks, projects, notes and Schoology assignments | In development. Built and installed from source |
| [**Nexus Extension**](NexusExtension/README.md) | Chrome extension that reads your own Schoology courses and sends assignments to Nexus Desk | In development. Not published; loaded unpacked |
| Nexus Mobile | Native iPhone app | Planned. Not started |
| Website | Public product site | Planned. Not started |
| Shared | Code or protocols used by more than one product, only where that proves necessary | Planned. Not started |

Nothing here is published to the Mac App Store, the Chrome Web Store or any other store.

## Principles

- **Local first.** Your data lives on your machine. There is no Nexus server and no cloud sync.
- **Yours to control.** Read-only access to Schoology through your own signed-in session, never your password.
- **Factual, not prescriptive.** Nexus shows what is due and when; it does not score you or tell you what to do.
- **Safe by default.** Atomic saves, undo, automatic backups, and migrations that keep a copy of the old data.
- **Private.** See [security notes](NexusDesk/docs/security.md): no tracking, and calendar feed addresses stay in the Keychain.

## Repository

```
NexusDesk/        Mac app: App/ (SwiftUI + XcodeGen), Sources/ (NexusCore), Tests/, scripts/, docs/
NexusExtension/   Chrome extension: manifest.json, src/, tests/, scripts/
docs/             Cross-product documents: integration.md, import-format.md, development.md
scripts/          Repository-wide checks
.github/          CI: one workflow per product, plus repository checks
```

Future products get their own top-level folder (`NexusMobile/`, `Website/`, `Shared/`) when work on them starts.
Each product has its own version number; they are not synchronized.

## Get started

Requires macOS 14+, Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) and, for the
extension, Google Chrome.

```bash
git clone https://github.com/MTMAG11/Nexus.git
cd Nexus
make test            # everything
make desk-install    # build Nexus Desk and put it in /Applications (quit the app first)
```

Then load the extension (`NexusExtension/`) unpacked in Chrome and press **Install Connection** in Nexus Desk's
settings; the steps are in [NexusExtension/README.md](NexusExtension/README.md). Each product can also be built and
tested on its own from its folder; see [docs/development.md](docs/development.md), which also explains the git
worktree workflow for developing the Mac app and the extension in parallel.

## Documentation

- [Developing Nexus](docs/development.md): build, test, CI, worktrees
- [How the app and extension connect](docs/integration.md) and the [import format](docs/import-format.md)
- Nexus Desk: [architecture](NexusDesk/docs/architecture.md), [timetable](NexusDesk/docs/timetable.md), [security](NexusDesk/docs/security.md), [verification](NexusDesk/docs/verification.md)
