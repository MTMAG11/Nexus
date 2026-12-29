# Nexus for Android

Begun 2026-12-29; what each version holds: `versioning.md`. Kotlin with Jetpack Compose over the shared Swift core. Android 12 and later, 64-bit ARM. Never installed on a physical phone; everything below was seen in the emulator.

## How it is made

```
Compose screens (NexusAndroid/app/.../ui)  →  Core.kt  →  jni.c  →  NexusHost (Swift)  →  NexusCore
                                              Host.kt  ←  what only Android can do: keystore, shared folder, pictures
```
The engine answers with finished screens as JSON (`architecture.md`, "The other platforms"). Kotlin draws; it calculates no due date, grade or repetition.

| | |
|---|---|
| Install the tools (about 13 GB, once) | `scripts/android-tools.sh` (`size`, `remove`). It accepts Google's SDK licences |
| Build | `scripts/android-app.sh debug` or `release` |
| Emulator, one, without a window | `scripts/android-emulator.sh start`, `stop` |
| A student's ways through the app | `scripts/android-app.sh test` (`FlowTests`) |
| The core's own tests on Android | `scripts/android-core-tests.sh` |
| A Mac and an Android device meeting through a server | `scripts/meet.sh` |

GitHub builds the app (`android.yml`) and keeps the APK; it runs no emulator. Its key is made anew for every run, so an APK from there cannot update another one.

**Betas have one key** (`scripts/android-app.sh beta`), made once in `~/.nexus-signing`, outside the repository. Its fingerprint is `signer` in `version.properties`; the command refuses to sign with another. **If that folder is lost, no beta can be updated any more**, only removed with its data: keep a copy.

**`__hash_memory` in `jni.c`:** Swift 6.4's runtime asks for a function that NDK 28's C++ library does not have yet. A stand-in is supplied, weak, so a newer library's own wins. Remove it with the next NDK. The core is linked with `--no-undefined`, so a missing function stops the build and not the phone.

## Why not something else
Kotlin Multiplatform would mean writing the rules a second time. Flutter and React Native would bring an engine of their own and still need the bridge. Swift has no supported interface toolkit on Android.

## Schoology
The app reads Schoology itself, with the page readers of the extension and the iPhone (the same files, copied in while building).

- **Signing in** is the school's own page in an ordinary Android `WebView`, with its honest name. Nexus sees neither password nor cookies. Each account has a web profile of its own (`ProfileStore`); where the phone's WebView is too old for that, only one account can be signed in at a time and the others say so.
- **Schoology's own form and single sign-on (SAML)** work, against the invented school in `NexusMobile/lab`. **Google** is unproven: its first page appears in the WebView, and Google's published rule is to refuse sign-in in embedded web views. If it refuses, Nexus notices, says so, and offers what remains: Schoology's password if the student has one, the calendar link, or another device of theirs. It never pretends to be a browser. ([Google's announcement](https://developers.googleblog.com/en/upcoming-security-changes-to-googles-oauth-20-authorization-endpoint-in-embedded-webviews/))
- A tab of the real browser (Custom Tabs) would be allowed by Google, but an app can neither read its pages nor its session, so it serves for opening only.
- **Reading** happens in an empty page at the school's address that is never shown (`SchoolWeb.kt`, `Reader`): the school's own scripts cannot see the readers there. It asks only for what the student may open. Whole readings, pages, permission for grades, a session that ended, another student at the same sign-in and a reading that broke off follow the iPhone's rules, which moved into the shared core (`SchoolReading.swift`, `Schoology.swift`).
- **Handing in, tests, posting:** Schoology's own page inside the app. Handing in was never tried with real work.
- **Files** are fetched with the session, which goes to the school's own address only, and opened by the phone's apps.

## What Android offers
- **Widget:** Today, drawn from the core; put on the home screen from Settings.
- **Reminders:** planned as alarms, planned again after a restart, with Done, In an hour and Tomorrow.
- **In the background:** a reading and an exchange about once an hour, when there is a network (WorkManager; Android may delay it).
- **Icon choices** (four), app shortcuts, links, tablets with two columns.
- **Folder:** Android's own folder picker, so Drive or OneDrive serve only if their app offers folders there; not every one does. A WebDAV server always works.
- Secrets are sealed with the phone's keystore. Nothing goes into Android's cloud backup or to a new phone by itself: the school session stays on its device, and two phones with one identity would undo each other's changes. A new phone is added like any device, or gets Nexus's own backup.

## Adding a computer
"Scan a code" reads the code Nexus for Windows shows (`windows.md`, "The shared folder at home"). The camera is used for that alone and the picture stays on the phone (ZXing, no Google service).

## Not there yet
See the comparison in [windows-and-android.md](windows-and-android.md).
