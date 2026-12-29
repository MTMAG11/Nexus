# Nexus on Windows and Android: what it would take

**Since 2026-12-29 both exist: [windows.md](windows.md) and [android.md](android.md).** What was chosen differs from the recommendation below in one place: Windows got a program of its own instead of the extension's pages in a window, because it measured far lighter. The rest is kept as it was written before.

## What each product can do

Updated 2026-12-29, for Windows and Android 0.5.0. "Extension" in a cell: the browser extension does it, on the same computer.

| | Extension | Desk (Mac) | Mobile (iPhone) | Windows | Android |
|---|---|---|---|---|---|
| **School** | | | | | |
| Reads Schoology | yes, in the browser | through the extension | itself | through the extension | itself |
| Ways to sign in | the browser's | the browser's | school's page, Google, single sign-on | the browser's | school's page, single sign-on; **Google unproven** |
| Schoology's calendar link, without signing in | no | yes | no | yes | yes |
| School search | not needed | not needed | yes | not needed | yes |
| Assignment: text, files, links | yes | yes | yes | yes | yes |
| What was handed in, feedback, rubric, comments | Schoology's page | no | yes | in the browser | yes |
| Materials and nested folders | Schoology's page | no | yes | in the browser | yes |
| Updates, messages, notifications, discussions | Schoology's page | no | yes | in the browser | yes |
| Handing in, tests, posting | Schoology's page | in the browser | Schoology's page inside the app | in the browser | Schoology's page inside the app |
| **Grades** | | | | | |
| Course grade, history as a curve, list of changes | yes | yes, received | yes | yes, received | yes |
| Every score by category | yes | extension | yes | extension | yes |
| What-if for one assignment | yes | extension | yes | extension | yes |
| GPA with levels and credits, and trying a grade | yes | yes | yes | yes | yes |
| Hiding every grade on the screen, for a classroom | yes | yes | yes | no | no |
| **Planning** | | | | | |
| Today, tasks, calendar, courses, search | yes | yes | yes | yes | yes |
| Adding by typing a sentence; repeats; events | yes | yes | yes | yes | yes |
| Dragging in the calendar | yes | yes | yes | yes | day by sheet |
| Class times, copied days, terms | yes | yes | yes | yes | yes |
| Overlap warning, a class linked to its course, a school's ready timetable | yes | yes | yes | ready timetable | ready timetable |
| Breaks, short days, a school's published calendar | yes | yes | yes | yes | yes |
| Projects, notes, time set aside | no | yes | yes | yes | yes |
| Focus timer | no | yes | yes | yes | yes |
| Starred work first, under Prioritized; the star shared between devices | yes | yes | yes | yes | yes |
| Apple's Calendar beside one's own | no | yes | yes | no | no |
| Bookmarks | yes | extension | yes | extension | no |
| **Reminders** | | | | | |
| Due work, tasks, events, quiet hours | no | yes | yes | yes | yes |
| Done and later from the reminder | no | yes | yes | yes | yes |
| **Look** | | | | | |
| Themes, artwork, favourites, own pictures and GIFs, accent, text size | yes | yes | yes | yes | yes |
| App icon to choose | no | yes | yes | no | four |
| **Data** | | | | | |
| Backup and restore, one file for all but the extension's | own file | yes | yes | yes | yes |
| Several accounts kept apart | yes | yes | yes | yes | yes |
| Works offline | what was read | yes | yes | yes | yes |
| Sharing through a folder | through Desk or iPhone | yes | yes | yes | yes |
| Sharing through a server (WebDAV) | the same | yes | yes | yes | yes |
| Keeps the shared folder itself, for a phone at home | no | no | no | **yes** | no |
| **Outside the window** | | | | | |
| Widget | no | yes | several | **no** | Today |
| Beside the clock, starting with the system | no | yes | | yes | |
| Report of a problem without private data | no | yes | yes | yes | yes |

**Not proven by anybody:** everything on a physical Windows computer or Android phone; Google's sign-in on Android; a Windows reminder seen appearing; an iPhone reaching the folder a Windows computer keeps (the Android app did, against the same program running on a Mac; the iPhone only reached a server on its own machine).

## Before it was begun

Written 2026-12-28, after an experiment rather than from reading alone. **Tried** means it was run; **read** means a vendor's
documentation says so; **assumed** still has to be tried.

## What was tried

`experiments/portable-core` takes `Shared/Sources/NexusCore` (models, schedule and calendar engines, sync, encryption, joining devices, backup, database: about 12,600 lines) without changing it
and exchanges Apple's frameworks for portable ones. GitHub builds it (`portable-core.yml`):

| | Result |
|---|---|
| Linux, Swift 6.4.3 | All of it compiles. **571 tests pass, none fail** (2026-12-28, build 66) |
| Android (arm64, API 28), Swift's own kit | All of it compiles. Not run on a device |
| Windows | Not tried. Swift supports it; SQLite and swift-crypto do too (read) |

Left out of the tests, and why: reading a calendar feed (`ical.js` needs a JavaScript engine: Apple's is there, elsewhere the web view's or QuickJS), pictures, the keychain, fetching with
redirects (Linux's `URLSession` stops there) and pairing over the local network. Each of those needs its own piece per platform; `stand-ins/StandIns.swift` is the list, and it is short:
CryptoKit → swift-crypto, SQLite3 → SQLite, PBKDF2 (written out, 10 lines), keychain, pictures, JavaScript engine, file coordination, one date formatter, link detection.

**What follows:** the rules that took longest to get right (whose change wins, time zones, repeated events, school days, encryption) need not be written a second time. That was the open question.

The extension's page readers already run in Chrome's engine (`NexusMobile/scripts/reader-check.py`, in headless Chrome), which is the engine of both WebView2 and Android's WebView. The extension itself is plain
MV3 and runs in Edge and Chrome on Windows today (assumed for Windows: nobody has tried it there).

## Windows

| Choice | For | Against |
|---|---|---|
| **A. The extension alone** | Exists. Schoology redesigned, Today, tasks, grades, backup | No tray, widget or reminder with the browser closed |
| **B. A small companion: WebView2 window with the extension's own pages, Swift core behind it** | One interface to keep; WebView2 can load the extension's folder into its profile (`AddBrowserExtensionAsync`, read) | Looks like the extension, not like Windows |
| C. WinUI 3 in C#, Swift core as a library | Truly native | A third interface to build and keep; a C boundary round the core |
| D. WinUI from Swift | One language | Works in one well-known browser, but Microsoft does not support it |
| E. Electron | Well known | Heavy, and brings nothing WebView2 does not |

**Recommended: A first, B when it proves useful.** Desk's bridge (`integration.md`) speaks Chrome's native messaging, which Windows has too; only the registration differs (a registry key instead of a file).

- Notifications and widgets need a packaged app (MSIX; read). An unsigned package cannot simply be installed: a certificate or the Microsoft Store is a cost and the owner's decision.
- Secrets: Credential Manager / DPAPI. Data folder: `%LOCALAPPDATA%\Nexus`.

## Android

| Choice | For | Against |
|---|---|---|
| **A. Kotlin with Jetpack Compose, Swift core as a library** | Native, small, uses what was tried above; swift-java makes the bridge | Two languages; debugging across them |
| B. Kotlin Multiplatform, core written again | Ordinary Android tools | 12,600 lines and every rule a second time, and from then on two truths |
| C. Flutter or React Native | One interface for both | The iPhone app exists and is better native; the core still has to be bridged |
| D. A web app | Quick | No Schoology session, weak background, no widgets |

**Recommended: A**, with a small boundary: JSON in and out of about a dozen functions (`open`, `import`, `today`, `tasks`, `mark`, `exchange`, `backup`), never the whole model.

### The question that decides everything: signing in

The school signs in with Google. Google refuses its sign-in inside an app's embedded web view, naming Android's `WebView` (read: Google's developer blog, 2021 and 2023). Nexus
will not pretend to be another browser. So, before any screen is drawn:

1. **Try it openly**: a page with a plain `WebView`, the school's own address, the owner's own sign-in. Schools sign in through SAML or Schoology's own page as well, and those are not Google's endpoint.
2. If refused: **the browser reads, the app shows**, as Safari does on the iPhone today. Firefox for Android runs extensions (read); Chrome for Android does not.
   Custom Tabs share the browser's session but an app cannot read their pages, so they serve for handing in and tests only.
3. If neither works: the app is a companion that receives everything from a computer or iPhone through the encrypted shared folder, and says so.

Fallback 3 needs no sign-in at all and already has its format. **It is the right first version.**

### The rest

| iPhone | Android | |
|---|---|---|
| Widgets | Jetpack Glance | |
| Live Activity | Live Updates (Android 16) | Meant for things the person started: the focus timer fits, a class countdown perhaps not (read) |
| Reminders with buttons | Notifications with actions; exact times need a permission the person gives | |
| Background reading | WorkManager, every 15 minutes at the soonest and later when the phone sleeps (read) | Better than iOS, still no push |
| Shortcuts, Siri | App Shortcuts, Quick Settings tile | |
| Keychain | Keystore, a key that never leaves the phone | |

## Between all devices

The exchange is a folder of encrypted files (`sync.md`): one per device, whole, AES-GCM, the newest change wins per value. It never needed iCloud, only *a* folder. iCloud Drive has a Windows
program but nothing for Android, so there it needs a second adapter behind the same `FolderTransport`:

| | Cost | Note |
|---|---|---|
| Folder of Google Drive, OneDrive or Dropbox | None | On Android through the system's folder picker; how promptly each updates has to be tried |
| WebDAV or the owner's own server | None | Only encrypted files would lie there. **Not before there is something to test, and with invented data first** |
| Same Wi-Fi, directly | None | Pairing with a code exists; both must be awake |

Never exchanged: passwords, cookies, sessions. Each device signs in for itself.

## The owner's machines (away from home now; nothing depends on them)

- **Ubuntu desktop (Ryzen 5 3600, 32 GB)**: a self-hosted runner for the core's Linux tests, Android builds and the Android emulator (KVM), and later a WebDAV folder with invented data.
  A self-hosted runner must **not** serve a public repository's pull requests: a stranger's change would run at home. Only pushes of the owner, or a private copy.
- **Windows laptop**: the only place to see the extension in Edge, WebView2, tray and notifications for real. The graphics card plays no part.
- Until then GitHub's own Linux, Windows and Android machines do, at no cost for a public repository.

## In which order, and when to stop

| Step | Done when | Stop if |
|---|---|---|
| 1. The extension in Edge and Chrome on Windows | Its checks pass there, Reload keeps data | |
| 2. Core on Windows in GitHub's runner | The same 549 tests pass | Crypto or SQLite do not build |
| 3. Android: core called from Kotlin, one screen with Today, invented data | Runs in an emulator, under 40 MB | The bridge costs more than it saves: then B |
| 4. Android: joining and the encrypted folder | An iPhone's tick arrives and back | |
| 5. Sign-in tried as above | One of the three ways is chosen | |
| 6. Widget, reminders, background | A school day without opening another app | |
| 7. Windows companion | Only if the extension alone is missed | |

Keep `Shared/` free of new Apple-only imports in the meantime; the experiment shows when that slips. It runs only when its own files change: start it by hand before relying on it.

## Read

[Swift's Android kit](https://swift.org/blog/nightly-swift-sdk-for-android/) · [Windows workgroup](https://swift.org/blog/announcing-windows-workgroup/) ·
[Extensions in WebView2](https://github.com/MicrosoftEdge/WebView2Feedback/blob/main/specs/Extensions.md) ·
[Google and embedded web views](https://developers.googleblog.com/en/upcoming-security-changes-to-googles-oauth-20-authorization-endpoint-in-embedded-webviews/) ·
[WorkManager](https://developer.android.com/reference/androidx/work/PeriodicWorkRequest.html) · [Exact alarms](https://developer.android.com/training/scheduling/alarms) ·
[Live Updates](https://developer.android.com/develop/ui/views/notifications/live-update) · [Windows widgets](https://learn.microsoft.com/windows/apps/develop/widgets/widget-provider-manifest) ·
[Packaging](https://learn.microsoft.com/windows/msix/overview)
