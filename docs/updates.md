# Updates

How a newer Nexus reaches a computer. Nothing here is switched on: without a service address and a public key in the apps, no app asks or shows anything.

## Who does what

| Product | Who installs | What Nexus itself does |
|---|---|---|
| Extension | Chrome Web Store (a reload of the folder during the private beta) | nothing; Chrome does not allow a store extension to update itself |
| iPhone, iPad | App Store or TestFlight | nothing |
| Mac | the student: the checked file is shown in Finder | asks, checks the signature and the file, downloads |
| Windows | Nexus' own Inno Setup installer, after a press on Update | the same, then starts the installer, which closes Nexus, replaces it and opens it again |
| Android | Android's own installer, or Play | asks, and opens the address; Android refuses a file with another signing key |

## One check for all

`Shared/Sources/NexusCore/Sync/Updates.swift` does the work on Mac, Windows and Android.

1. Once a day at most, and only when that switch is on, it asks `/v1/updates/<product>/<channel>`. It sends no device number, account or usage.
2. The answer holds a **manifest**: product, channel, version, build, address, size, SHA-256, notes. It is signed with Ed25519. The service passes it on; it cannot make one. Whoever takes over the service or the account at Cloudflare still cannot make an app install anything.
3. A manifest with a wrong signature, for another product, or for an older build is ignored, so nobody can be put back on a version with a known hole.
4. The file is loaded into the app's own data folder, and its size and SHA-256 are compared. Anything else is thrown away.
5. Nothing is installed without a press.

Channels are `stable` and `beta` ("Try new versions early"). A release goes to a part of the devices first (`rollout`, 1 to 100 percent). Each device draws its own lot once and keeps it to itself, so the service does not learn who is in which part.

**Taking a version back.** The dashboard marks it *held*. Devices that do not have it stop being offered it; those that do are told a repaired one is coming. A repair is always a newer build. Going down is never automatic, because an older version may not read newer data.

**Data.** An update replaces the program and never the data folder. A backup made before is offered where the app has one (Mac: daily).

## Signing a release (owner only)

```bash
node Cloud/release.mjs key
```

Once, ever. The private half stays in `~/.nexus-signing/releases.pem`; keep a copy somewhere safe and offline. Losing it means nobody can be updated from inside an app again. The public half goes into `Updates.key` and, as `RELEASE_KEY`, into the service. It has not been made yet.

```bash
node Cloud/release.mjs sign <file> --product windows --channel beta --version 0.7.0 --build 6 --url https://… --notes notes.txt
```

The `.release.json` it writes is pasted into the dashboard under Releases.

## Why not a ready framework everywhere

- **Mac: Sparkle 2** is the right one for replacing the app in place, and it uses the same kind of key. It is worth its weight only once the app is signed with a Developer ID and notarized. Before that macOS stops each new copy at the first opening, and an update that replaces itself would look broken. Until then: a checked download, moved by hand.
- **Windows: WinSparkle, Velopack** would bring a second installer or a second update format. The installer that exists already updates a running copy, which CI tests.
- **Android** allows no silent install outside a store.

## What is needed before the public gets updates

- Mac: an Apple Developer membership (yearly fee), a Developer ID certificate, notarization, then Sparkle.
- Windows: a code-signing certificate or Azure Trusted Signing (both cost money), or the Microsoft Store, which signs packages itself. Unsigned installers show a SmartScreen warning.
- Android: the existing key in `~/.nexus-signing`, or Play App Signing.
- A place for the files. GitHub Releases costs nothing; R2 needs billing details.
- The owner's yes for each of these.

## Tested

`UpdatesTests` (signature, other product, older build, share, held), the service's own tests, and a rehearsal with a throwaway key: the Mac found, loaded and showed a signed file; the engine used by Windows and Android refused a file that was swapped on the way. Not tested: the Windows installer started from inside the app on a real Windows PC (only the installer updating a running copy, in CI), and Android's own installer after the link.
