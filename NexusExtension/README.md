# Nexus Extension

Tools for the Schoology site you already use: a clearer home page, universal search, assignment views, private
notes and bookmarks, grade and GPA calculators, and a customizable look, with three appearance modes. It works on
its own, on any computer that runs Chrome. It reads nothing before you agree, and keeps what it reads in your browser; there is no
Nexus server. Linking it to the [Nexus Desk](../NexusDesk/README.md) Mac app is optional and shares data with that app and the devices you pair with it.

**Version:** see [../version.json](../version.json): the public version (`version_name`) and the technical manifest version, which
Chrome requires to keep increasing, are separate numbers. See [../docs/versioning.md](../docs/versioning.md).

**Status:** in development on the `main` branch, **not published**, not submitted to the Chrome Web Store.
Not affiliated with, endorsed by or sponsored by Schoology or PowerSchool.

## What it does

| Area | Notes |
|---|---|
| Home | Today's schedule as one line with the class that is on and the time left; To do with ticks, stars and overdue work; courses, grades and, if wanted, GPA. Without a timetable, the week. The student moves, hides and configures every part, and orders the side bar. See [../DESIGN.md](../DESIGN.md). |
| Appearance modes | **Classic** (Schoology unchanged, plus a Nexus button), **Enhanced** (your theme and fonts applied to the page, a side menu of pinned and recent courses), **Redesigned** (the Schoology home page is replaced by the Nexus dashboard, drawn on top, one click from the original). Switching never deletes data. |
| Safety | Master off switch, safe mode, "show original" per tab, per-page-kind off. Native content is never removed or edited. |
| Themes | 55 themes, six of them with living artwork drawn by the browser. **Customize** changes themes, colors, fonts, covers, backgrounds, motion, Home, cards and the side bar on the page itself, as a drawer or as **Studio**, the whole window with the page beside the tools; earlier looks are kept; saved themes and palettes, contrast warnings and data-only theme files. See [docs/appearance.md](docs/appearance.md). |
| Covers | 193 pictures packaged or drawn by the extension: living scenes, animated films, pixel art and patterns; public-domain works online (only with your permission), or your own file or link. |
| Assignments | Upcoming, due today, missing or overdue (confirmed only), check status (old and unconfirmed), submitted (as Schoology reports it), "done by me" (a private local tick, never shown as submitted), graded, no due date, all; filters, sort, agenda, calendar month. |
| Courses | Local nicknames, colours, icons, order, pin, hide. Schoology is not changed. |
| Search | Local index of what has been collected (assignments, courses, folders, files, bookmarks, notes), with a coverage line. Ctrl/⌘ K palette on Schoology pages. No network requests. |
| Bookmarks, notes | Private, per account and school, stable ids. |
| History chart | One course or all courses at once, in each course's colour, as percentages or letters, with a readings table. Recorded readings only. |
| Grades | Official course and grading-period grades, categories, weights and assessments from Schoology's grade report, letter-only grades kept as letters. Calculator: total points or weighted categories, dropped lowest, extra credit, exempt/missing handling, rounding, letters, final-exam math, what-if scenarios (saved, never touching the real record), target-grade calculator. Calculations are labelled as estimates. |
| GPA | Configurable scale, level bonuses, credits, terms, manual entry; clearly labelled hypothetical. |
| Optional | Grade-change history (observed changes only) and notifications (optional permission, values hidden by default), both off. |
| Nexus Desk link | Off by default. See [docs/integration.md](../docs/integration.md). |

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
store/          draft listing, permission justifications, privacy policy, release checklist
```

## Install the unpacked extension (development)

0. If you use **Schoology Plus** or another extension that changes how Schoology looks, turn it off first on
   `chrome://extensions` (its switch; no need to remove it). Two of them on the same pages overlap.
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

Turn it on under **Settings › Nexus Desk**. Install the connection from the Mac app first (see [../docs/integration.md](../docs/integration.md)). Until then the extension makes no attempt to contact the app. The sync panel is `desk.html` (**Settings › Nexus Desk › Open sync panel**).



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

It reads with your normal sign-in, a few pages at a time, and never submits or changes anything on Schoology.
It does not read or store your password or cookies, does not use Schoology's developer API, and requests only
pages under `*.schoology.com`. Check that your school allows this before turning on automatic syncing.

## Develop and test

```bash
./scripts/test.sh            # static and security checks, five headless-Chrome test pages, packaging
./scripts/package.sh         # build/nexus-extension-<version>.zip (development: keeps the key)
./scripts/package.sh --store # build/nexus-extension-<version>-store.zip (no key; for a future store upload)
```

`test.sh` needs Google Chrome (set `CHROME` if it is not in `/Applications`) and exits 0 only if everything ran and
passed. Tests use made-up data and do not touch a real Schoology account; see [docs/testing.md](docs/testing.md) for
what is and is not verified. Do not change `key`, host permissions or `nativeMessaging` without a verified need.
