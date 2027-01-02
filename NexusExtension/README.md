# Nexus Extension

This is the Chrome extension. It changes how Schoology looks and puts your classes, homework and grades on one page. It works by itself, you don't need any of the other apps.

It doesn't read anything until you agree to it, and what it reads stays in your browser. You can link it to the [Nexus Desk](../NexusDesk/README.md) Mac app if you want, and then it shares with that app and the devices you pair with it.

It's on the [Chrome Web Store](https://chromewebstore.google.com/detail/nexus-for-school/cphfmoobaampjomiiijookdnjihgghif). What's in this folder is the next version, so it can be ahead of the one in the store. The version number is in [../version.json](../version.json) ([how versions work](../docs/versioning.md)). It's not made by Schoology or PowerSchool.

## What it does

| | |
|---|---|
| Home | Your classes today, what's due, your courses and your grades. If you haven't put in a timetable it shows your week. You can move or hide any part of it |
| How much it changes | **Classic** leaves Schoology alone and adds a button. **Enhanced** puts your theme on the normal pages. **Redesigned** gives you the new home page. You can switch whenever and you don't lose anything |
| Turning it off | There's a switch for everything, and you can go back to the original page on any tab |
| Themes | 55 of them. You can change the colors, fonts, covers, background and layout in **Customize**, and save your own as a file ([more](docs/appearance.md)) |
| Covers | 193 pictures for your classes, and you can use your own or paste a link |
| Assignments | What's coming up, due today, overdue, turned in and graded. You can check things off, but that's only for you and doesn't turn anything in |
| Courses | Change the name, color, icon and order. It only changes in Nexus |
| Search | Searches everything it's read so far. Ctrl/⌘ K on Schoology pages |
| Bookmarks and notes | Only saved in your browser |
| Grades | Your real grades and categories from the grade report, and a calculator for what-if scores. Letter grades stay letters. Anything it calculates is marked as an estimate |
| Grade history | A graph of your grades over time. It only has grades it actually saw |
| GPA | You set the scale, credits and levels. Not official |
| Nexus Desk link | Off unless you turn it on ([how it works](../docs/integration.md)) |

Version history: [CHANGELOG.md](CHANGELOG.md).

More: [docs/architecture.md](docs/architecture.md), [docs/security-and-privacy.md](docs/security-and-privacy.md),
[docs/testing.md](docs/testing.md), Chrome Web Store drafts in [store/](store/).

## Layout

```
manifest.json   permissions, content scripts, public key (fixes the ID), version and version_name
src/core/       pure logic with no browser calls: util, grades, gpa, themes, settings, store, scope, ops, assignments, search
src/ui/         the interface as one component (app-core) with views, styles, kit; used by the Nexus page and the in-page overlay
src/page/       page.js, the content script that adds the Nexus button, theme and overlay to Schoology pages
src/app/        the Nexus page (opens in a tab) and the popup (src/popup.*)
src/            parser.js, scanner.js, content.js, offscreen.*, background.js, shared.js: extraction and the service worker (existing)
                desk.html/js, manage.html/js: the optional Nexus Desk sync panel and review page
icons/          icons (source.svg is not packaged)
tests/          headless-Chrome test pages with made-up data
scripts/        check.sh (static/security), test.sh (everything), package.sh (zip; --store for the store upload)
store/          the store's listing, permissions, privacy policy, pictures, migration from a beta, release checklist
```

## Install the unpacked extension (development)

0. If you use **Schoology Plus** or another extension that changes how Schoology looks, turn it off first on
   `chrome://extensions` (its switch; no need to remove it). Having two on will probably look broken.
1. In Chrome open `chrome://extensions`, turn on **Developer mode**, choose **Load unpacked**, and select this
   folder (the one containing `manifest.json`). Only one unpacked copy can be loaded at a time (same ID).
2. Open your Schoology home page, then the toolbar popup, and press **Refresh**. The welcome tour appears on the
   Nexus page the first time (**Open Nexus**).
3. Choose a look in the popup (Classic, Enhanced, Redesigned) or under **Settings › General**.
4. To go back to plain Schoology: popup › "Show Schoology exactly as it is", or **Show original Schoology** in the
   Nexus button on any page, or Classic mode.

Chrome remembers an unpacked extension by its folder; if you loaded it from an older location, remove that entry
and load this folder. The ID comes from `key`, so it does not change. Removing an unpacked extension clears its
storage.

After updating the project, press reload on the extension in `chrome://extensions`. To update an installed copy, see
[docs/updating.md](docs/updating.md); never remove the extension. Backups: [docs/backup.md](docs/backup.md).

## Using the Nexus Desk link (optional)

Install the connection from the Mac app first ([how](../docs/integration.md)), then turn it on in **Settings › Nexus Desk**. The extension doesn't try to contact the app before that. The sync panel is `desk.html` (**Settings › Nexus Desk › Open sync panel**).



1. Sign in to Schoology in Chrome as usual and leave a Schoology tab open for the first sync.
2. In the sync panel press **Sync All Courses**. It reads your course list, each course's folders, the course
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

It uses your normal sign-in and reads a few pages at a time. It never submits or changes anything on Schoology.
It does not read or store your password or cookies, does not use Schoology's developer API, and requests only
pages under `*.schoology.com`. Check that your school allows this before turning on automatic syncing.

## Develop and test

```bash
./scripts/test.sh            # static and security checks, five headless-Chrome test pages, packaging
./scripts/package.sh         # build/nexus-extension-<version>.zip (development: keeps the key)
./scripts/package.sh --store # build/nexus-extension-<version>-store.zip (for the store: no key, no Nexus Desk)
```

`test.sh` needs Google Chrome (set `CHROME` if it is not in `/Applications`) and exits 0 only if everything ran and
passed. Tests use made-up data and do not touch a real Schoology account; see [docs/testing.md](docs/testing.md) for
what is and is not verified. Do not change `key`, host permissions or `nativeMessaging` without a verified need.
