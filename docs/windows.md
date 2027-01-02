# Nexus for Windows

Begun 2026-12-29; what each version holds: `versioning.md`. C# with Avalonia 12, compiled ahead of time, over the shared Swift core. Windows 10 (19041) and later, x64.

## What was checked where
Three different things, never to be mixed up:
1. **Compiled:** on GitHub's Windows Server 2025, and for a syntax check on a Mac.
2. **Run by a machine:** on the same server: the program's own checks, every page, the real window, the installer.
3. **Seen:** pictures taken on that server, and the same interface on a Mac (`scripts/windows-app.sh`).

**Nobody has used it on a physical Windows computer.** Touch, several screens, scaling, sleep and a reminder that appears are untested. The real Chrome and Edge with the extension are tested on that server (`browser-test.py`), without a window.

## How it is made

```
NexusWindows/Nexus/Ui  →  Core/Engine.cs  →  NexusHost.dll (Swift)  →  NexusCore
                          Core/Host.cs    ←  secrets, sealed by Windows for this user (DPAPI)
Platform/                 the browser's bridge, registry, reminders, browser profiles, moving pictures
```

| | |
|---|---|
| Build into `dist/Nexus` and a ZIP (Windows) | `NexusWindows/build.ps1`: Swift 6.4, .NET 11, Visual Studio's C++ tools |
| Test what was built (Windows) | `NexusWindows/test.ps1` |
| Installer (Windows, Inno Setup) | `NexusWindows/installer.ps1` |
| Look at the interface on a Mac | `scripts/windows-app.sh run`, `check`, `pictures folder` |
| Artwork and icon | `Artwork/windows.swift`, `Artwork/mark.py` |

**The core on Windows** is tested by `portable.yml` (`scripts/core-tests-by-class.sh`). Peculiar to Windows, and handled in `Shared/Sources/NexusCore/Platform`: no `inet_aton` (`OldAddress`), `NSTimeZone.default` may not be set (`SystemZone`), and a `DateFormatter` given one of 115 time zones ends the program, so the core makes them all in `ZonedFormatter`. `experiments/swift-on-windows` asks Swift there a small question in five minutes.

## Which framework, and why
The same small window made four ways and measured twice on GitHub's Windows Server (`experiments/windows-frameworks`):

| | First / second start | Memory | On disk |
|---|---|---|---|
| **Avalonia, compiled ahead** | 211-266 / 123-141 ms | 34 MB | **35 MB** |
| WinUI 3 | 259 / 207 ms | 33 MB | 284 MB |
| WPF | 577-659 / 379-466 ms | 33-35 MB | 146 MB |
| WebView2 | 5,979-8,943 / 544-570 ms | 100 MB in 7 processes | 127 MB |

- **Avalonia** starts first, is smallest, speaks Windows' accessibility interface, and runs on the Mac this is written on, so that its pages can be looked at.
- **WinUI 3** is Microsoft's own look. Compiled ahead of time it showed no window (0xC000027B); otherwise it is eight times the size. If the owner's laptop shows that Avalonia does not feel right, only `Ui/` would be written again.
- **WebView2** would reuse the extension's pages, at three times the memory.

A server without a graphics chip is not a laptop: compare the rows with each other only.

## On the computer
- **For one person, without an administrator:** program in `%LOCALAPPDATA%\Programs\Nexus`, the student's work in `%LOCALAPPDATA%\Nexus`. Uninstalling removes the program and its registry entries and **keeps the work**.
- **Not signed.** SmartScreen warns. A certificate or the Microsoft Store costs money and is the owner's decision.
- **Schoology without a browser (2027-01-02):** the student signs in on the school's own page in Windows' own web view (`Platform/SchoolWeb.cs`; package `Avalonia.Controls.WebView`, MIT). Nexus never sees the password; the session stays in that web view's folder, on this computer, and goes with Sign out. Everything that hands something in opens Schoology's own page. Checked against the invented school: `scripts/windows-app.sh school <folder>` on a Mac, and a step of `windows.yml`.
- **The extension** (Chrome and Edge) finds Nexus through the registry (`NativeMessagingHosts\com.nexusdesk.bridge`); the browser starts the same program, which answers and ends without a window. Only the known extension ID is answered.
- **School links** open in a chosen browser profile, read from the browser's own list of profiles; no cookies or passwords are touched.
- **Tray, start with Windows, reminders** (scheduled with Windows, so they come while Nexus is closed), `nexus:` links, one running copy.
- **Moving pictures** are played by Windows' own Media Foundation. A Windows "N" edition lacks it: pictures stand still there.
- **Widgets: decided against for now.** The Widgets board takes only packaged programs (MSIX) with a provider registered through COM (read). A package must be signed with a certificate the computer trusts, so a tester would have to install a certificate as administrator, or it has to come from the Store. The tray menu shows the class that is on and the next five things due.
- **The extension comes with the program** (`Extension/` beside it) until it is in the store. The page "Chrome or Edge" shows how to load it. An update of Nexus replaces the folder; the browser takes the new files at its next start.
- **Updating and removing:** the installer asks an open Nexus to end (`--quit`), replaces the program and touches nothing in `%LOCALAPPDATA%\Nexus`. `installer.ps1` does this in every CI run: install, update while open, remove while open.

## The shared folder at home
A Windows computer and an Android phone have no folder in common: OneDrive and Drive do not offer their folders to other Android apps. So the program can keep the folder itself and give it to the phone over the home network (`Platform/HomeServer.cs`).

- **Off until switched on** (Settings, Devices, Keep it on this computer). Port 47615, or the next one.
- It speaks the seven words of WebDAV that `WebDAVTransport` uses. It answers private addresses only, one folder per account, with a key of 160 random bits that nobody types: it travels inside the setup code. Names are letters, numbers, dots and hyphens, so there is no way out of the folder.
- **Nothing readable goes over the network, the key neither** (since 2026-12-31). The computer proves itself first, then every request and every answer is signed and holds once (`HomePass`, `HomeServer.cs`). Somebody on the same Wi-Fi sees that sealed files go by, and can hold them up. Phone and computer have to be updated together.
- The code carries every address of the computer and its name. The phone uses the first that proves to be this computer (`HomeTransport`), without sending the password to a machine that only has the number now.
- Windows asks once whether private networks may reach Nexus. Without that yes the phone finds nothing.

## Packages
Kept in `beta-builds/` (not in Git), made by GitHub from commit `84dcae7`, run 52411258864. Not signed, not distributed.

| Nexus for Windows 0.1.0, build 1 | Bytes | SHA-256 |
|---|---|---|
| `Nexus-Windows-0.1.0-alpha-setup.exe` | 55,860,154 | `2cdda40fb83423ad5b13428f9575c0eafd8f79a43aa1369005be9b55f7085daf` |
| `Nexus-Windows-0.1.0-alpha.zip` | 72,729,204 | `00df7c3c45c8859b9d531f01bb7986c037d141373aaeae4a4acf34c018c8483e` |

## Signing and giving it out (looked up 2027-01-02, nothing bought)
Smart App Control stops an unsigned program with no way past, and switching it off is not something a student should be told to do. So the public gets a signed one or none.

| Way | Cost | What it asks for | What it gives |
|---|---|---|---|
| **Microsoft Store, packed as MSIX** | an individual account is free | a personal Microsoft account, a government ID and a selfie, a privacy page, a working way in for the reviewers | Microsoft signs it. Updates by itself |
| The installer (EXE) in the Store | the same account | **already signed by us**, silent install, a fixed https address | only a place to be found |
| Azure Artifact Signing | about $10 a month, by Microsoft's guide (its price page showed no number) | individuals only in the US and Canada, a government ID, a paid Azure account | our own signed installer. Trust in SmartScreen still has to grow |
| A certificate from a company | yearly; not looked up | identity papers | the same as above |

**Recommended: the Store with an MSIX.** It is the only free one. No page says how old somebody has to be, and both want a government ID, so this is a question for the owner and a parent.

Before that, two things have to be tried with a package on the real laptop:
1. **The browser's bridge.** The extension finds Nexus through the registry, and a packed program's own registry entries may not be seen by other programs. Microsoft has a permission for that which has to be asked for with a reason; its pages did not settle it. If it is refused, Windows goes on with Google Drive and reads Schoology by itself, without the bridge.
2. Reminders, start with Windows and the `nexus:` links, which a package declares and does not write itself.

Until then testers use the unsigned installer on a computer where Smart App Control is already off. Nobody is asked to switch it off.

Read: Microsoft's [signing options](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/code-signing-options), [Artifact Signing](https://learn.microsoft.com/en-us/azure/artifact-signing/quickstart), [developer accounts](https://learn.microsoft.com/en-us/windows/apps/publish/partner-center/opening-a-developer-account), [installer rules](https://learn.microsoft.com/en-us/windows/apps/publish/publish-your-app/msi/app-package-requirements), [Store policies](https://learn.microsoft.com/en-us/legal/windows/agreements/store-policies), [Smart App Control](https://support.microsoft.com/en-us/topic/what-is-smart-app-control-285ea03d-fa88-4d56-882e-6698afdb7003).

## First time on a real computer
1. Copy `beta-builds/Nexus-Windows-0.1.0-alpha-setup.exe` to the laptop (or fetch `Nexus-for-Windows` from the newest green run on GitHub, signed in). Start it; at SmartScreen: More info, Run anyway. Without installing: unpack the inner ZIP and start `Nexus.exe`.
2. Choose the sample student. Look at Today, Tasks, Calendar, Courses, Appearance; change the theme; make the window narrow and wide; try 125 % and 150 % scaling.
3. Type a task ("Print poem friday 4pm"), tick it, undo with Ctrl+Z. Drag a task and an event in the calendar.
4. Turn reminders on, add a task due soon, close the window: the tray icon stays, the reminder should appear.
5. Save a backup with a password; add an account; restore the backup into it.
6. The extension: load `NexusExtension` unpacked in a **separate browser profile**, with Nexus open once before. It should say it is connected.
7. In Task Manager after five quiet minutes: memory and processor time of Nexus.
