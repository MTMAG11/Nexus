# Nexus Extension

A Chrome (Manifest V3) extension that reads the assignments in your own Schoology courses, using your normal
sign-in, and hands them to [Nexus Desk](../NexusDesk/README.md). It is read-only: it never submits or changes
anything on Schoology.

**Status:** in development and **not published**. It is loaded unpacked from this folder. A future version is
planned to work on its own, without the Mac app; that work has not started and nothing here promises it.

## Layout

```
manifest.json   permissions, content scripts, and the public key that fixes the extension's ID
src/            parser.js (all knowledge of Schoology's markup), scanner.js (walks courses), offscreen.*
                (runs the scan), background.js (service worker: storage, sync, native messaging), popup and manage UI
icons/          toolbar and store icons
tests/          test pages run in headless Chrome, with made-up Schoology pages in tests/fixtures
scripts/        check.sh (static/security), test.sh (everything), package.sh (zip, publishes nothing)
```

## Install the unpacked extension

1. In Nexus Desk: **Settings › Schoology › Install Connection** (see [../docs/integration.md](../docs/integration.md)).
2. In Chrome open `chrome://extensions`, turn on **Developer mode**, choose **Load unpacked**, and select this
   folder: `NexusExtension` (the one containing `manifest.json`).
3. Reload any open Schoology tabs, and pin the extension.

Chrome remembers an unpacked extension by its folder. **If you loaded it from an older location** (for example
the previous `extension` folder, or a differently named clone), that entry now points at a folder that no longer
exists: remove it in `chrome://extensions` and load this folder instead. The extension's ID does not change,
because it comes from the `key` in `manifest.json`, so the native messaging connection keeps working with no change
in the app. Removing an unpacked extension also clears the extension's own Chrome storage (its list of collected
assignments and its settings); anything already sent lives in Nexus Desk, and a sync collects the rest again.
Chrome offers no way to carry that storage across; settings need to be set again.

After updating the project, click reload on the extension in `chrome://extensions`; if the app was rebuilt or moved,
press **Install Connection** again.

## Using it

1. Sign in to Schoology in Chrome as usual and leave a Schoology tab open for the first sync.
2. Open the popup and press **Sync All Courses**. It reads your course list, each course's folders, the course
   calendar and the assignment pages. You can close the popup; **Cancel** stops it.
3. **Review Changes** lists what was found, with filters and search. Nothing reaches the app until you send it.
4. **Send to Nexus Desk**. An entry is **queued** until the app confirms it, then **in the app**. Failed ones
   keep the reason and can be sent again. With the app closed they stay queued until you open it.

- **Quick Sync** skips folders with no recent work. **This Course** reads only the course you are looking at.
  Run a full sync now and then: new work added to an old folder can be missed by the quick one.
- A large account takes a few minutes the first time (one real account: 7 courses, about 240 assignments,
  about 3½ minutes; a quick sync afterwards took 40 seconds).
- Courses can be left out under **Settings** in the extension. Nothing already in the app is removed.
- Optional, off by default: sync every few hours while Chrome is open, send changes without asking, and keep
  already-sent assignments up to date.
- Some newer-style assignment pages are drawn by scripts and can't be read in the background. They keep what
  the folder listed; open one yourself and the extension reads the rest.
- Browsing Schoology normally still collects what you look at.
- If the direct connection fails, use **Export File**, then **Settings › Schoology › Import File…**.

It reads with your normal sign-in, a few pages at a time, and never submits or changes anything on Schoology.
It does not read or store your password or cookies, does not use Schoology's developer API, and requests only
pages under `*.schoology.com`. Check that your school allows this before turning on automatic syncing.

## Develop and test

```bash
./scripts/test.sh      # static and security checks, the two headless-Chrome test pages, packaging
./scripts/package.sh   # NexusExtension/build/nexus-extension-<version>.zip
```

`test.sh` needs Google Chrome (set `CHROME` if it is not in `/Applications`) and exits 0 only if everything ran and
passed. The tests use made-up pages: they do not touch a real Schoology account. Real-account checks are listed in
[../NexusDesk/docs/verification.md](../NexusDesk/docs/verification.md). Security notes:
[../NexusDesk/docs/security.md](../NexusDesk/docs/security.md).

The extension is versioned on its own (`manifest.json`); it is not tied to the Nexus Desk version. Keep the
boundary in [../docs/integration.md](../docs/integration.md) compatible, and do not change `key`, host permissions or
the `nativeMessaging` permission without a verified need.
