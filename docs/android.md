# Nexus for Android

An alpha, 0.1.0 (code 1), begun 2026-12-29. Kotlin with Jetpack Compose over the shared Swift core. Android 12 and later, 64-bit ARM. Never installed on a physical phone; everything below was seen in the emulator.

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

GitHub builds the app (`android.yml`) and keeps the APK; it runs no emulator. The release build is signed with the development key: good for trying, not for a store. GitHub makes a new development key for every run, so an APK from there cannot update another one and would have to be removed first, with its data. **Packages to keep are therefore built on this Mac** (`scripts/android-app.sh release`).

Kept: `beta-builds/Nexus-Android-0.1.0-alpha.apk`, 0.1.0 (1), 88,108,754 bytes, commit `84dcae7`, SHA-256 `544c7533e685e4ae32536a7f25aa5f3c579d6da74e03e6ef9db11806d81efa12`. Installed, started and installed over itself in the emulator. Android 12 and later, ARM.

**`__hash_memory` in `jni.c`:** Swift 6.4's runtime asks for a function that NDK 28's C++ library does not have yet. A stand-in is supplied, weak, so a newer library's own wins. Remove it with the next NDK. The core is linked with `--no-undefined`, so a missing function stops the build and not the phone.

## Why not something else
Kotlin Multiplatform would mean writing the rules a second time. Flutter and React Native would bring an engine of their own and still need the bridge. Swift has no supported interface toolkit on Android.

## Schoology
**The app does not sign in to Schoology.** It shows what a computer or iPhone read, through the encrypted shared folder, and says so at the start.
- Google refuses its sign-in in an app's embedded `WebView` (read, Google's own statements). Nexus will not pretend to be another browser. Schools with SAML or Schoology's own form may work; that needs a real account and was not tried.
- Opening work goes to the browser, or to the Schoology app where it claims the link. Handing in happens there. An app can neither read a browser's page nor its session, so nothing is read back from it.
- Next: a plain `WebView` on the school's own address, with the owner signing in.

## What Android offers
- **Widget:** Today, drawn from the core; put on the home screen from Settings.
- **Reminders:** planned as alarms, planned again after a restart, with a Done button.
- **In the background:** one exchange an hour, when there is a network (WorkManager; Android may delay it).
- **Icon choices** (four), app shortcuts, links, tablets with two columns.
- **Folder:** Android's own folder picker, so Drive or OneDrive serve only if their app offers folders there; not every one does. A WebDAV server always works.
- Secrets are sealed with the phone's keystore. Android's cloud backup leaves out the database and secrets.

## Not there yet
See the comparison in [windows-and-android.md](windows-and-android.md).
