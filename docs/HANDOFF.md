# Handoff

The current state of the work, for whichever agent picks it up next. Read it (with [AGENTS.md](../AGENTS.md)) before changing
anything; **rewrite it before ending a session**. This file is current state, not history: history goes, append-only, in
[DEVELOPMENT_LOG.md](DEVELOPMENT_LOG.md). Keep it short. No credentials, tokens or private student data.

Last updated: 2027-01-01, with extension 1.5.1 in progress (1.5.0 is in the store's review), Mobile 0.10.0 and Desk 1.5.0 (build 70; the owner's phone and Mac still have build 69), Windows and Android 0.7.1, on `main`.

## State

- **One Nexus on every device (2027-01-01, foundation built, offered nowhere):** sync through the student's own Google Drive beside "only this device" and Nexus Cloud, in the extension and all apps. **Read [device-ring.md](device-ring.md) first.** It shows itself nowhere because the client IDs are empty (`NexusUtil.GOOGLE`, `NEXUS_GOOGLE_*`) and the store's copy leaves it out. The Google Cloud project exists, in Testing mode; client IDs go into test builds only (`GOOGLE=` in `NexusMobile/device.local`). **A Mac and an iPhone synced through the real Drive on 2027-01-01, with invented work,** also after changes made offline, and removing the iPhone and its recovery by code worked, and so did the digits and leaving. Deleting it all is still to be tried there, then a Windows laptop from scratch. Never revoke the access at Google when a device leaves: that deletes the folder for all. New too: in the apps a text written on two devices while apart (a note, or the notes of a task or project) is kept twice, and they offer back what was deleted for 60 days.

- **Google Calendar (2027-01-01, built, offered nowhere):** read only, in the extension and all apps, with a sign-in of its own. `calendar.md`, "Other calendars". Tried on the stand-in only: the owner has not yet allowed the Calendar API in the Google project.

- **`main` is the only branch**, and holds everything (owner, 2026-12-28). `feature/mobile-alpha` was merged and deleted, its worktree removed. Work that must not reach the owner's daily extension half done gets a short-lived worktree.
- **Nothing is published, tagged or distributed.** The extension will be public before Desk and Mobile and without waiting for them. 1.5.0 is its beta; the public version and its date are the owner's to say.
- **The extension is 1.5.1 now** (`versioning.md`). Everything new goes into the version after the last published one (1.5.1 since 2027-01-01) and stays under that number until the owner publishes it. Then the next begins: 1.5.1.1 for small fixes, 1.5.2 for more (owner, 2027-01-01). The numbers were counted again after 1.7.0, so 1.5.x is newer than those. Builds: `beta-builds/<date>-<commit>/`, made by `NexusExtension/scripts/archive.sh`.
- **Newest package: `beta-builds/2027-01-01-5d77976`,** beta and store ZIP, with `SUBMIT.md` (all that is entered in the store's dashboard) and the pictures beside it. It replaces every earlier one. An upgrade test starts from it.
- **The Chrome Web Store is next (owner, 2026-12-31): "Nexus for School", 1.5.0, free, Education, public.** Everything that needs no owner is ready: `NexusExtension/store/release-checklist.md` says what is and what is left. Website, service and dashboard are live; **the owner submitted the sixth candidate (`a2a2262`) and took it back on 2027-01-01** to change the listing; the seventh (`5d77976`) was uploaded by the owner the same day. Pending review. Once it is public: its address into `Website/site.json` (`store`), build and deploy the website. Later work goes into a later upload; the version stays 1.5.0 until the owner says otherwise.
  One source, two packages: `scripts/package.sh` (beta, with the key, may connect to Desk) and `--store` (overlay `store/manifest.json`, `STORE` true in `util.js`: no key, no Desk, one address for feedback and none for the rest of the service). **Whatever is not open to the public yet has to hide behind `NexusUtil.STORE` or an address.** The store's ID is another one, so data moves by backup: `store/migration.md`, `tests/e2e/migrate.py`.
- **New since the fifth candidate:** in the dashboard Analytics, a calmer inbox and a passkey for every tab (`Cloud/src/analytics.js`, `passkeys.js`, migration `0003_stats.sql`; live since 2026-12-31); in the extension Studio's own light or dark (`studioLook`: with the theme, light or dark; a shared theme carries its `base`) and private covers ([own-covers.md](../NexusExtension/docs/own-covers.md)).
- **Feedback, after the second review (2026-12-31):** an answer belongs to one report; a group shares state and version only. `vault.js` seals every value; change a list there with `NexusVault.update`, never get and set. A report's code is `<id>.<receipt>`; it goes in the `Authorization` header only. The website and every report sent without an open account show it.
- **Beta Program (live since 2027-01-01, first beta published: 1.5.0, build `5d77976`):** the owner writes and publishes betas in the dashboard, the website's `/beta` asks `GET /v1/beta` for the newest. How: [launch.md](launch.md), "Betas on the website". Never publish one without the owner's Drive link. `STORE_ID` in `Cloud/api/wrangler.jsonc` is the listing's ID (`cphfmoobaampjomiiijookdnjihgghif`). The ZIP for Drive is the beta one of the newest package. Test: `Website/check-beta.py` (it builds the site for this computer; build with `--release` before deploying).
- **Search engines:** `Website/root/` is copied to the top of the site unchanged; Google's verification file is there and has to stay. `build.py` writes the sitemap, robots.txt, canonical addresses (without `.html`), structured data and link previews from the pages.
- **Website texts are in the owner's voice:** plain, a bit loose. No slogans, no short sentence with a punch line. Nothing invented about them.
- **Feedback and the dashboard are deployed and open** (2026-12-31). **The website is live** at nexus-for-school.pages.dev, approved by the owner; it counts visits with Cloudflare Web Analytics. [launch.md](launch.md) is the owner's list, `cd Cloud && npm run ready` says what the files lack. The addresses `nexus-api` and `nexus-admin` at `nexusdesk-dev.workers.dev` are built into the extension's manifest, `core/service.js` (`FEEDBACK`), `Website/site.json` and `Cloud/admin/wrangler.jsonc`: change them together, before the store upload. Accounts, sync and publishing are `CLOSED` in production's configuration, above every switch.
  Dashboard: `Cloud/admin/public/` (`app.js` pages, `shelf.js` what is not open yet), `Cloud/src/inbox.js`, `usage.js`. The whole way is `tests/e2e/feedback.py`.
- **The store's copy encrypts what it keeps** (`core/atrest.js`, `STORE` only; the betas do not). It wraps `chrome.storage.local`, so new keys are sealed without further work; `storage.session` and IndexedDB are not covered. What cannot be opened **throws an error with `.atrest`** (`key`, `closed`, `damaged`), and nothing is written over it: never catch that and go on with an empty value. `nxKept` and `damaged()` in `app-core.js` are the way out; what is set aside lies under `nx:aside:`.
- **After the independent review of 2026-12-31:** feedback takes words only (`PICTURES` off in production; the picture code and its tests stay). An unsent message is kept 30 days per account (`nx:draft:`), not in backups. Shares and network limits: `room` in `Cloud/src/feedback.js`. Email addresses go within 90 days. Cloudflare Access is prepared and off, and stays off at launch: passkeys only, the owner's decision of 2026-12-31 (`Cloud/src/access.js`, `launch.md` step 8, the owner's decision). The path to a domain is in `launch.md`.
- **Who is signed in** (`guard.js`, 2026-12-31): the school's answer counts five minutes, nothing older is accepted, and what cannot be proven opens for nobody and writes nothing, **also in a page that was open already**. `ui/stand.js` covers such a page, asks again, keeps unsaved words in it for the same student and drops them for another. Every page of ours needs it; a message of an own page that works on the open account belongs in its `WRITES` or `CLAIMS`.
- **Private vulnerability reports and dependency alerts are on** at GitHub. Automatic pull requests for security fixes are off.
- **Security comes first (2026-12-31).** Read `security.md` before touching anything between Nexus and a page, an account, a file or the service. In short: private screens are drawn in `app/frame.html`, never in the school's page; a page may only ask what `guard.js` lists; who is signed in is what the school's server says; credentials are in `vault.js`; what changes an account asks for the recovery code; the service's switches start off. `act.confirm` and `act.ask` are **awaited** now. The repository is public: no commit, comment or test explains how to use a fault.
  The Chrome tests reach the frame with `cdp.py`'s `frame()` and closed roots with `__nexusRoots` (tests only). `tests/perf/*` and `scripts/perf-baseline.py` were not adapted to the frame yet.
- **Progress and tasks (2026-12-30):** `core/progress.js` says what counts, `ui/views-progress.js` draws ring, confetti and Recent feedback. The owner asked for BetterCampus's exact look there: do not redesign it back. `handedAt` on an item (`shared.js`) is stamped only when an empty drop box was seen to fill; `nx:cheered` is this browser's memory of what was celebrated. Own tasks: `data.tasks`, op `setTask`; not shared with Desk or Mobile.
- **Less text, more fun (2026-12-31):** `k.fold` (`kit.js`) is the one dropdown and `k.popup` the one small menu; `NexusViewsToday.beside` puts the side column by other pages (`dashboard.bar`); `gpaCard` in `views-dashboard.js` (`dashboard.gpaCard`: '', first, last). `--ink` on a card is the class's color made readable.
- **One valley and the what-if (2026-12-31):** `ui/art-valley.js`; `NexusWorlds.wear` (browser) hands it to plain themes, `dress` stays the contract the apps share. The set is marked `web` in `live.js`: **the apps have no films of it**, so their plain themes still wear the painted families, and a valley picture chosen by hand is unknown there. Next: `Artwork/living.py` for `valley`, then the contract. The what-if panel is in `courseTab` (`views-grades.js`), painted in place by `paint()` while typing. `.arrive` (`app-core.js`) marks the first drawing of a screen.
- **Motion, colors, one way in (2026-12-31, third build):** `NexusKit.glider`, `roll` and `still` (`kit.js`) are the small movements and their one guard; use them, do not write new ones. `NexusStyles.shift` blends themes through registered `--nx-*` colors, so those read back as `rgb()` and lose `var()` fallbacks. `dashboard.tint` gives unpicked courses the theme's hues at drawing time, never stored. `quickPanel` (`page.js`) is the old button's panel, in the side bar as This page; the button is only for Classic and Enhanced. **Not in Desk or Mobile; the owner wants no port yet.**
- **Tests (owner, 2026-12-31): small ones.** Run the suites a change touches and one upgrade from the newest package; no full batteries for everyday work, push with `[skip ci]`.
- **Customize is Studio only.** From one of Schoology's pages it goes to Home and back (`nexus-ext-back` in the tab's sessionStorage; `openStudio`, `cameFrom`, `arrive` in `page.js`).
- **The design of the first 1.5.0** (owner, 2026-12-30) carries what the owner approved on 2026-12-29 to every page: first section of `DESIGN.md`. 1.4.50's look was rejected and goes to no tester.
  **The six living themes are on every product** (2026-12-30): in the browser they are drawn, in the apps they are films of the same drawings (`Artwork/living.py`, made anew when a drawing changes). Each app keeps its own system's manners; no extension page is copied into them.
- **Extension 1.6.0 makes Nexus the student's own** (owner's brief, 2026-12-30): product principles at the top of `DESIGN.md`, permanent, for every feature. Parts of Home and the side bar are arranged by the student; Studio is where all of it is customized. For Chrome only: nothing of it is in Desk or on the phone, and the owner wants no port yet.
- **Customizing in code:** `core/settings.js` holds the arrangement and is the only place that changes it (`arrangement` always has three columns: main, side, top; `movePanel`, `showPanel`, `homePatch`, `placeOrder`, `rememberLook`). `ui/views-parts.js` draws the lists, options and ⋯ menus, for Home, Customize and Settings alike. `views-make.js` is the editor: drawer and Studio are one draft (`ctx.ui.studio`) and one state (`ctx.ui.make`, `full` for Studio). `NexusKit.rail` draws the bar on Schoology's pages and on Studio's stage.
  Drafts are merged but not sanitized: a patch has to be whole. In Studio the tools wear plain Nexus and only `.stgpage` wears the theme.
- **Layers on Schoology's page:** Schoology's page is a layer of its own and the workspace is in it, so no `z-index` in there rises above the side bar (a host of its own on `<html>`). Whatever covers the whole window says so through `data-nexus-over` (`page.js`, `afterDraw`), and the bar steps back. The test pages' `#wrapper` is layered the same way.
- **Extension 1.7.0 refines 1.6** (owner, 2026-12-30: "by far the closest we've gotten", refinement and no redesign). Marking work done goes through one function, `NexusViewsToday.finish`, from every screen; use it for any new list of work.
- **Theme files:** `theme-format.md`, with the gallery's interfaces; the service answers them, shut.
- **New artwork:** `docs/artwork-sources.md` recommends sources; nothing is chosen, bought or added. On hold (owner, 2026-12-30).
- **Living artwork:** `core/live.js` (the catalog), `ui/stage.js` (one clock, only what is in sight, each picture at its measured pace), `ui/art-*.js` (one file for each theme). `NexusStage.adopt(host)` after canvases are inserted. `tests/artwork.html` shows them alone.
- **The optional service** (`Cloud/`, 2026-12-30) is built and tested on this computer: feedback, community, notices, updates, accounts with sealed sync, the owner's dashboard. **Only feedback and the dashboard are deployed and open.** Apart from feedback in the extension and on the website, no product shows any of it, because each has an empty address: `NexusService.BASE` (extension), `NexusService.home` (Shared), `"service"` in `Website/site.json`, and `Updates.key`. `Cloud/README.md` says how to run it, `accounts.md` and `updates.md` how it works, `cloudflare.md` limits and cost. The repository must not be connected to a Worker: that publishes every push.
  Next step there: the owner presses Allow after `npx wrangler login` in `Cloud/`; then a development copy behind its key. **Before the public:** the list at the end of `accounts.md`, among them a security review by somebody else.
- **A theme an app does not know** falls back to Nexus light or dark by the system, never to a stranger's look (`ThemeSpec`). Covers called `garden` are the painted gardens; the living night gardens are `nocturne` (files saved before are turned over by `themes.js`).
- **The student's own tasks travel** between extension, Desk and phone since sharing protocol 4; notes, bookmarks and GPA setup since 5 (`sync.md`).
- **Progress rings** in the apps: `WorkProgress.swift` counts, `ProgressRings.swift` and each app draw. No confetti there on purpose.
- **Community gallery:** `core/gallery.js` takes sources; the service is one of them, shut until there is an address.
- **The direction before that was Worlds** (owner, 2026-12-29): read the first section of `DESIGN.md` before changing anything a student sees. No mascot, no gamification.
- **Appearance in code:** `worlds.js` / `Worlds.swift` (which picture a course wears; never stored), `views-make.js` (Studio), `voice.js` (the sentence on Home), `type.js` / `TypeFaces.swift` (typefaces),
  `NexusMedia.card` (films for cards; full films only on a page's one large picture). Artwork: `Artwork/pack.py` (`--cards`), `afterhours.py`, `type.py`, `mark.py`. Windows' copies: `xcrun swift Artwork/windows.swift` after new art.
- **Website** (`Website/`): homepage, downloads, a demo that is the extension's own screens with invented data, themes, schools, help, feedback, changes, privacy, status. Not published: `python3 -I -B Website/build.py`, `python3 -m http.server -d Website/site 8090` for a look. `Website/check.py` opens every page and the demo. The privacy page is made from the store's policy. `store` in `site.json` turns on "Add to Chrome". Five placeholders are the owner's (date, age and schools, host, support address); `--release` stops while one is open.
- **Versions in development:** extension 1.5.1 (held until published); Desk 1.5.0 and Mobile 0.10.0, one build counter (70). Before a build goes on a device: `scripts/version.py build "why"` (installing on the phone ends its sign-in; one touch on the Google account brings it back). `docs/versioning.md`.
- **School timetables to start from** live in `PRESETS` of `src/core/timetable.js`. UPrep's dates are those of 2026-27: ask for the next year's in summer 2027. **The owner will give the schedule of the January intensive** when school is back; until then January 4 to 22 (dates assumed) is a named break without classes.
- **Package for testers:** the newest `beta-builds/<date>-<commit>/Nexus-Extension-1.5.0-beta.zip` (an older file of the same name lies directly in `beta-builds/`); handing it out is the owner's step. Not 1.6.0: on Schoology's page its side bar covers Studio. 1.4.50 is kept for the record and not handed out. 1.4.18 and 1.4.19 lose what is typed into the school schedule on Schoology's own page: do not hand them out.
- **Grades hidden** is a matter of the screen and of one device (`settings.grades.hidden`; `gradesHidden` on Mac and phone): nothing read, kept or shared changes. **The star** is one thing everywhere (`star` in `sync.md`), shown as Prioritized.
- **Apple's Calendar on the phone** is only shown (`AppleCalendar.swift`), chosen per account on this phone, never kept, shared or backed up. **Bookmarks** on the phone are in its data and backups, not shared with the extension's.
- **Windows and Android are in a private beta** (numbers of their own: `versioning.md`). Both draw what the shared engine `NexusHost` answers. Android reads Schoology itself; Windows reads it through the extension it brings along. Android was used in an emulator against an invented school; Windows ran on GitHub's server. **Neither was ever on a physical device, and nobody has signed in to a real school on Android.**
  **On Windows never make a `DateFormatter` except by `DateFormatter.on`** (`ZonedFormatter.swift`). A package for a tester: raise both numbers, `scripts/android-app.sh beta`, push, wait for a green "Nexus for Windows", `scripts/beta.sh <run id>`. The key of the Android betas is in `~/.nexus-signing`, outside the repository: without it no beta can be updated.
- **Before the store:** `NexusExtension/store/release-checklist.md` says what is done and what only the owner can do. The store gives its own extension ID; Desk answers exact IDs only (`BridgeHost.callers`).
- **The owner's machines:** Chrome loads `NexusExtension/` of the main checkout every day: never ask to Remove it; Reload. The daily Desk is **1.5.0 (build 69)** since 2026-12-29, in `/Applications/Nexus Desk.app` on the real data (`NexusDesk`), with the owner's yes; 1.4.3, all three data folders and the phone's data as they were are in `~/NexusBackups` (`before-desk-1.5.0-20261229`, `phone-one-before-linking-20261229`). Nexus Desk Dev stays beside it for trying things (`NexusDesk-Live`, iCloud folder "Nexus Dev"); the phone holds everything that was in it.
  **Linked since 2026-12-29:** Chrome (events, schedules and grades too) and the phone share with this Desk, the phone through the iCloud folder "Nexus". The phone has left Desk Dev's group, so trying things there no longer reaches real data. The schedule of 2026-12-15 is archived, not deleted; the one made in Chrome counts everywhere. Anything between Chrome and the phone passes through Desk, which has to be open; "Open Nexus Desk at login" is **on** since 2026-12-29 (owner). In build 69 its window shows at login; "Stay in the background then" comes with build 70, which is built (Release) and **not installed: ask the owner first**. Copies made for it: `~/NexusBackups/before-desk-build70-20261229`; copy the data again right before installing. After a new build of Desk, macOS may ask once for its keychain entry (ad-hoc signing).
  On the phone: **one Nexus** (Nexus One Dev, build 69 since 2026-12-29) and the official Schoology app; the two older ones were removed on 2026-12-28 with the owner's yes. Its signature ends on **2027-01-05, 13:18 UTC**: install again before. Private copies in `~/NexusBackups`.
- **Stash:** `stash@{0}` (retired `feature/v1.4.2`) is not ours to drop. `beta-builds/` holds every package from 1.0.2.

## What is where

| | Where to read |
|---|---|
| **Nexus One**, the one iPhone app (owner, 2026-12-25): native screens and the redesigned Schoology together, one sign-in, one reader, one answer about grades. Replaces Nexus Mobile and Enhanced Schoology when the owner says so | `mobile-one-app.md` |
| How the phone app is made, run, installed | `mobile.md`; the extension on iPhone: `mobile-schoology.md` |
| Focus timer, widgets, Live Activities and Dynamic Island, Shortcuts, links, reminders with buttons; the timer, widgets, links and reminders on the Mac too | `outside-the-app.md` |
| How the galleries choose, play and load: one gallery in `views-library.js` for the panel, Themes, Artwork, the cover picker and the background; what is in sight plays (`watch`, `moving` in `views-cover.js`; `ArtSurface` in Shared) | `DESIGN.md`, `tests/e2e/gallery.py` |
| 48 moving artworks, 32 themes, My Library, in every product; 40 app icons for iPhone and the Mac's Dock | `appearance-library.md` |
| Breaks, short days, cancelled classes, school calendars | `calendar.md` |
| The school's time zone: one table for all products made by `scripts/gen-time-zones.py` (never edit its two outputs), searched by `ZoneBook` and `NexusZones` with the same answers (`Contracts/time-zone-vectors.json`); shared as `app:look` `zone` | `sync.md` |
| Sharing between a person's own devices through a folder; the extension on a phone through the App Group | `sync.md` |
| The course page (0.7.0): materials, grades, updates, members, the school's own sections; how its pages are read and kept | `schoology-coverage.md`, `DESIGN.md` |
| What a student needs of Schoology: native, inside Nexus, or not here | `schoology-coverage.md` |
| Which folders on this Mac are what, and what may be tidied | `workspace.md` |
| Windows: how it is made, tested and installed | `windows.md` |
| Android: the same, and how it signs in to Schoology | `android.md` |
| What a tester gets, and the guide in it | `beta/guide.md`, `scripts/beta.sh` |
| A server of one's own, or a Windows computer that keeps the folder | `sync.md`, "Where the folder can be" |
| What each product can and cannot do; what was thought before | `windows-and-android.md` |
| The engine for other languages | `architecture.md`, "The other platforms" |
| Defects found and fixed | `audit-mobile-alpha.md` |
| The optional service: how it is run, its limits and cost; accounts; updates | `Cloud/README.md`, `cloudflare.md`, `accounts.md`, `updates.md` |
| What protects a student's data, who is not trusted, the known limits, the tests that guard it | `security.md` |
| How fast and how hungry each product is, and how to measure it again | `performance.md` |
| Agreement before anything is read; two copies in one Chrome; the store's ID | `NexusExtension/store/`, `src/core/util.js` (`agreed`, `TERMS`) |

## Seen on real devices, and not

- **Seen** (18 Pro Max, iOS 27.3, 2026-12-24 and 25, in the two older apps): sign-in, real work, courses, grades, school search, a real PDF, theme kept, a real reminder, Schoology's own header, Messages and Notifications; joining the Mac through iCloud Drive; a change on the phone reaching the Mac within a minute.
- **Nexus One, seen 2026-12-25 and 26, build 35:** App Group signed; sign-in in one touch, no password; every course and assignment, whole descriptions, a PDF; an assignment's page in the Schoology tab with the work first; a reading broken off goes on;
  the move from both older apps by their backups, compared by value, twice, nothing lost or doubled; the focus timer in the Dynamic Island and its end told to the second with the app closed; an app icon; little work for the processor (under 2 %) beside moving artwork.
  With the Mac, through iCloud Drive: joining by code, tasks added, ticked and deleted, themes, grades shared and withdrawn, each way; the Mac's changes reach a phone that lies open in about 15 seconds.
- **Nexus One, seen 2026-12-27 and 28, builds 45 to 47:** course pictures the same everywhere; marks from Nexus to Schoology's page and back; Safari on the real Schoology with several tabs, both ways; themes, also with a page left open; two Shortcuts.
- **Nexus One, seen 2026-12-28, builds 49 to 55** (touches through Device Hub, on the real school): sign-in in one touch; tasks added, filtered, deleted; the focus timer with the Dynamic Island, paused and stopped; a real reminder, "Mark done" with Undo and "In an hour" from its buttons;
  tasks and settings after restarts and reinstalling; nested folders, scores, a teacher's comment, what was handed in, attachments; grades by category; Inbox, Updates, classmates' comments, Groups, Resources; a file found by searching and opened; a task from the phone on the Mac in about 75 seconds and its tick written back; graded work no longer overdue on the Mac.
- **Nexus One, seen 2026-12-28, builds 58 to 62:** a discussion with posts; rubrics and the levels of one; the small widget; an invented class in the Dynamic Island; a reminder and both its buttons with the app not running; one task edited on phone and Mac at once.
- **Nexus One, seen 2026-12-28, build 66, after the consolidation:** sign-in in one touch, every tab, Schoology's pages, Appearance (all tabs, a theme tried), a dark icon, the Dynamic Island with a running timer, a reminder on time.
- **Nexus One, seen 2026-12-29, build 68, over 66 on the real school:** every stored file kept and all grade readings the same; grades covered, still covered after a restart, covered and shown again in the Schoology tab; a star in Prioritized in both places, taken off again; sign-in in one touch.
- **Chrome, Desk and phone together, seen 2026-12-29, build 69:** after linking, all 344 shared values, 252 assignments and 83 done marks were the same on Desk and phone; a theme chosen in Chrome was on both within seconds; an event made on Desk was on the phone in 15 seconds, its change on the phone back on Desk in about 45, its deletion within two and a half minutes (iCloud's time). Winter break shows on both. In Chrome itself the arrival of a phone's change was not looked at, only in the rehearsal on copies.
- **Not seen:** a real school day's classes in the Dynamic Island (school is out), a medium widget and the Lock Screen ones, Siri by voice, a second real account, the camera, app icons on the Home Screen in Clear and Tinted (all 40 rendered with Apple's own tool, readable), offline on the phone (only in the simulator), background refresh, battery over a day, VoiceOver by ear.
  **What is left is one short list at the end of `phone-session.md`;** most of it waits for the owner's passcode (`scripts/device.sh home`).
- **Never tried on a real school, on purpose:** handing in work, posting. At the invented school words and a picture are handed in and arrive whole (`testHandingInWordsAndAFile`).
- A Google school asks for one touch after the app was fully closed. Schoology's session is a cookie without a date; `WebStores` holds each account's store while the app runs. Never make a `WKWebsiteDataStore(forIdentifier:)` elsewhere: letting go of
  the last one signs the student out.
- Over Wi-Fi the phone answers for about a minute at a time, while unlocked. Longer work: a cable.

## Rules that are easy to break

- **In the extension take a field's value before waiting for anything.** On Schoology's page Nexus lives in a shadow root, and there an event forgets its field once it is handled. The extension's own page does not show it, so test forms on Schoology's page too.
- **An ordinary Schoology page does not hold the workspace** (1.4.16). Code in `src/page/` that uses a screen calls `load('screens')` or `load('report')` first; what every page needs lives in `kit.js`, `picture.js`, `settings.js`. The lists are the manifest's own `content_scripts`; `page.js` stays last. `tests/e2e/parts.py`.
- Waiting with a redraw (`NexusUtil.gather`) is never for a change of account: `accountMoved`.
- Desk hears of files through `FolderNews`; there is no timer to fall back on except the slow one in `beat()`.
- **The extension reads nothing before the student agreed** (`NexusUtil.agreed`): every new way of reading goes through `mayRead` in `background.js` or `may()` in `content.js`. If what is read or shared changes, raise `TERMS` and change `store/privacy-policy.md` in the same commit. A backup never carries the answer.
- Say where data goes exactly: "stays in this browser" is only true with "unless you connect Nexus Desk". Grade history goes with shared grades.
- `Course.schoologyIDs` is stored in the order of letters and is a key for pictures and sharing. What is **shown** (pages, grade) goes by `Course.sections`, newest first: a class goes on under a new number in the second semester.
- A course page is a copy (`Pages/`, outside backups). It is shown at once with its age, then asked for again. What a reader does not know it counts in `unread`; a screen that shows the page shows that count.
- Scores belong to the device that read them: one received from another is kept apart (`shared`), never exported or passed on, and goes when that device withdraws.
- Missing work stays visible until dealt with, in every product; old work of unknown state is not called missing.
- Overdue is `Assignment.isOverdue`; `WorkCounts` the one definition of the counts; `DueDate` of a deadline's day.
- `WKWebView.url` is already the next page's while the one before still stands. Never ask a page anything while `isLoading`.
- A reminder carries the account it is for (`Reminders.owner`); one of another account's does nothing. What tells or changes something of the student's asks for an unlocked phone (`authenticationPolicy`).
- Never claim something is gone from a page because it was not found there. At the owner's school an empty element of the same class stands before the one with the description, so the parser takes the first with **text**. When pages are read better, raise `READER` in `scanner.js`: everything is read once more.
- A score without a time is from an earlier version and the device's own, however equal it is to one that is shared. (For two days it was taken for the other device's, and withdrawing emptied it.)
- iOS brings another device's file promptly only to an app that watches the folder (`FolderWatch`, a file presenter, while the app is open). Looking at names and times is not enough: minutes went by.
- Desk names a scheme for every window, also when it follows the Mac (`MacLook`). SwiftUI does not let go of a forced one.
- A Desk row that has buttons of its own gives `rowAction` its name, or VoiceOver's press on "Complete" opens the editor.
- A developer's build writes `Library/Application Support/Nexus/page-shapes.txt` after a reading: how up to six pages without a found description are built, elements and lengths only, no text. `reminders-shown.txt` beside it: kinds and times of reminders.
- Answers to a notification finish on the main thread (`Reminders.swift`): the `async` forms ended the app when it had been closed.
- A value stamped 0 is a default, nobody's choice. What was chosen here before anything was connected has no stamp at all: `LookSync.keepChoices` writes it down before a default arrives. A new kind of look that has defaults must be named there.
- `nx:look` holds only sync stamps; the looks are in the backup. A restore does not push looks until they are changed (intended).
- History was rewritten once (messages only) on 2026-12-18: `history-rewrite-2026-12-18.md`. Never again without the owner.

- Device Hub: letters arrive one at a time as key presses, not as typed text; a switch wants a slow slide, a page a drag. Do not open Notification Center or the app switcher: they show other apps' private things.

## Checking

- Which suites, and how: `development.md` (Mac and extension), `mobile.md` (phone). Invented data everywhere; the invented school is `NexusMobile/lab`. Counts of past runs are in the development log.
- Before any version ships: every `tests/e2e/*.py` in real Chrome, `update.py` from every earlier package, Shared in four time zones, Desk's tests and a Release build, the phone suite, Nexus One's tests, three devices together, both upgrade checks (`NexusMobile/scripts/upgrade-check.sh`).
- GitHub's Mac needs seconds for each step of a web page. The tests wait longer there (`PATIENCE`), for the same things; a limit that ran out there says something about the machine first.
- GitHub has few Macs to give. A grey run there means none was free, not a failure; the Result job says which. Touch tests run on this Mac only.
- One simulator, the iPhone 18 Pro, one test after the other (AGENTS.md, "Disk space and simulators"). With three simulators, builds and Chrome at once this Mac reached a load of 230 and tests failed by time.
- Pairing two phones and the iPad tests need a second simulator and therefore the owner's OK (`SECOND`, `PAD` in `sim-test.sh`). Both last passed or ran on builds 66 and 65.
- Real-Chrome scripts side by side each need a port: `NEXUS_E2E_PORT`. A page read with `--dump-dom` draws no frames, so nothing about playing or loading while scrolling can be tested there.
- Touch tests sometimes wait a minute for nothing: XCTest missed the end of an animation, mostly a keyboard's; the app is at rest (caught with a debugger). Start tests of other things with `-still`.
- Test data for Desk: `NEXUSDESK_DEMO=1`, `NEXUSDESK_HOME`, `NEXUSDESK_LOOK`, `NEXUSDESK_NOW`, pictures with `NEXUSDESK_SHOTS`. New Swift files there: `NexusDesk/scripts/add-source.py`.

## Known bugs and limitations

- History chart text is small at narrow widths (the SVG scales down); the "Point to or focus a reading" line is a readout placeholder.

- What-if: one course's calculated grade differs from the grade Schoology records; this was never reproduced here, and the
  cause needs that account's own report (`docs/audit-1.4.2.3.md`). The panel no longer explains calculation differences on screen (the owner did not want estimate
  captions), so `NexusWhatIf.diagnose` exists but is not shown; the panel's "Calculated" line appears only when it differs.
- What-if: assignments with no maximum in Schoology (ungraded work) still show a small "Out of" field, because a score cannot be
  calculated without one. Rows inside a collapsed category are hidden by Schoology, so they cannot be edited until opened.
  Edits made in a course the owner then collapses stay (and count toward "Reset all") but leave the panel until it is reopened.
  Schoology's own leftover marks (a "–", a file icon) sit beneath some score boxes and are not ours.
- The What-if layout depends on Schoology's markup; its container ids could not be checked against the live site except by the
  owner. The layout verifies itself at run time (`data-nx-wi-layout`) and pins the panel to the window if it is not beside the
  report.
- Native card drag-and-drop cannot be driven by synthetic input in headless Chrome; covered by drop tests only.
- Builds are ad-hoc signed; the copy to give away is prepared by `NexusDesk/scripts/package.sh` and waits for a certificate (`NexusDesk/docs/release.md`); Web Store copy would need its own ID taught to the app
  (`docs/audit-1.4.1.md`, `NexusExtension/store/release-checklist.md`). `SWIFT_VERSION = 5.0`; Desk's large SwiftUI files
  and `AppModel` are unsplit.
- Real Chrome plus a real Schoology account can only be exercised by the owner.
- iPhone: sharing goes through a folder; iCloud's own database is not built (it needs a paid Apple membership).
- In released builds only, fixed on the branch: Desk's Settings > General > "Text beside the icon" freezes Desk. Leave it at none until a Desk with the fix is installed.
- iPhone icons cost about 2 MB each whatever is drawn (Apple stores flattened copies beside the layers): 40 make the app some 90 MB larger. Flat pictures, plain colors and iOS 27 only were tried: no real gain (`app-review.md`). The Mac shows a chosen icon only while Desk is open.
- A free Apple account's signature lasts seven days: counted from the day Xcode made the profile, not from the installing: build 66, put on the phone on 2026-12-28, would have ended on 2027-01-01. `device.sh` prints the date in the app. The data stays.
- The phone accepts three apps of such an account, and the account ten new identities a week (`device.sh home` therefore reuses one).
- Switching accounts drops what was snoozed in the first; its planned reminders come back with it.
- An open browser tab is not reused; the extension drops themes beyond 60 and takes moving pictures up to 2 MB (its storage is 10 MB); a deadline saved before 1.4.3.1 as local midnight is read on the Mac's zone.

## Waiting for the owner

- **Security:** every tester gets the newest package and stops using the older ones. On GitHub: private vulnerability reports and dependency alerts, both off today. A review by somebody else before the service is opened (`security.md`).
- **The service:** `npx wrangler login` in `Cloud/` (one press on Allow), two-step sign-in on Cloudflare, the domain. **Updates:** the yes to make the release key (`updates.md`), once.
- **The beta for Windows and Android:** sending it. **A copy of `~/.nexus-signing`** somewhere safe. The first sign-in on a real Android phone tells whether a school that uses Google can be read there. Then signing for Windows; the Widgets board and a quiet SmartScreen depend on it.
- **The phone:** build 69, then the new things on it (`phone-session.md`, "New in build 68"); the list at the end of `phone-session.md`; the passcode, once, for `scripts/device.sh home`.
- **Before any store:** the name "Nexus", Schoology's terms and a licence for the repository (`licensing.md`); a support address, a statement on age and schools, a place for `Website/` (built, never deployed; `Website/build.py --release` refuses while something is missing).
- Chrome Web Store: `NexusExtension/store/release-checklist.md`. App Store: a paid membership and what reviewers are shown (`app-review.md`).
- Tab-key navigation in Desk with System Settings > Keyboard > Keyboard navigation on.
- What-if: whether changed courses stay listed when collapsed, and whether the hover-revealed "Skip" box stays.
- What comes after: `roadmap.md`.
