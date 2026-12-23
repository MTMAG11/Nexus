# Nexus Mobile: architecture

**Recommendation: a native SwiftUI app over the existing NexusCore, with the extension's Schoology readers and grade engines run as they are, and
the web page itself as fallback.** No rewrite of the core, of Desk or of the extension.

## What can be shared

| Part | Now | On iPhone |
|---|---|---|
| NexusCore: models, SQLite store, migrations, schedule, agenda, planner, search, themes, import, sync rules | Swift, 9,400 lines | As it is. Tested tonight |
| Pages readers (`parser`, `scanner`, `report`, `scope`, `shared`) | JavaScript, no Chrome calls | As they are, in a web view's private script world. Tested tonight |
| Grades, GPA, what-if, insights | JavaScript only | As they are, in JavaScriptCore: 38 ms to load once, 0.15 ms for a 200-item course (Mac, debug) |
| `CalendarService` (EventKit), `NotificationService` | In Desk's app target | Nearly portable; only a colour helper is Mac-only |
| Contracts vectors | Run by both | Run by all three |
| Desk's views and `AppModel` | 824-line model tied to panels, menus and Mac services | **Not shared.** Own screens and a small model |
| `BridgeHost`, `ChromeProfiles`, Chrome messaging, hot key, menu bar | Mac only | Not used |

Keeping one JavaScript grade engine is deliberate: porting it to Swift would create a second set of grade rules that can disagree. It also lets Desk
show what-if later without a port.

## Boundaries

```
Screens (SwiftUI, per product)
  MobileModel / AppModel            state for the screen, nothing else
    NexusCore                       rules, storage, merge (no UI, no network policy)
      SchoologySource               feed | web session | official API
      SyncTransport                 Chrome link | folder | CloudKit
      GradeEngine                   the shared JavaScript
    NexusAppleKit (new, small)      EventKit, notifications, image frames
```

**Debt worth paying, and when**
- *With V1.4.4:* written event times (see calendar-spec.md). One day layout.
- *With the first Mobile build:* `AppPaths` folder name and `Store.replicaName`'s `desk-` prefix become parameters; user-facing "Nexus Desk"
  wording moves out of core errors; tests read fixtures as bundled resources (they use source paths, which fails on a real device).
- *When the phone needs it:* move the two Apple services into `NexusAppleKit`.
- *Not now:* splitting `AppModel`, changing `Store` to load less than everything, Swift 6 mode. No measured problem justifies them.

**New on iOS:** file protection until first unlock, session and keys in the keychain (this-device-only), one database per account, large pictures outside
the device backup but the database inside it.

## Screens

Four tabs and a profile button. Not Desk's sidebar, not the extension's page.

| Tab | One job |
|---|---|
| **Today** | What is on, what is due. The Day Line, vertical, with the class now and next |
| **Work** | Assignments and tasks together; swipe to finish, pull to refresh, quick add within thumb reach |
| **Calendar** | A week strip over one day; month on pull-down; agenda. A week grid only in landscape or on iPad |
| **Courses** | Covers. Inside each: work, materials, grades, updates |

The profile button holds account, sync, appearance and settings. Grades have a summary at the top of Courses, not a fifth tab.
Landscape, large text and iPhone Duo's inner screen are layouts of the same views, not separate ones.

## What comes when

| | Alpha 1 | Alpha 2 | Beta | Later |
|---|---|---|---|---|
| Sign-in, reading, offline copy, account separation | x | | | |
| Today, Work, Calendar, schedule | x | | | |
| Marking done, tasks, own events | x | | | |
| Reminders for deadlines (made on the phone) | x | | | |
| Assignment details, links, open in Schoology | x | | | |
| Grades, history recorded on the phone, what-if | | x | | |
| Sync with Desk through a folder, course looks | | x | | |
| Materials and folders, attachments saved offline | | x | | |
| iCloud sync, widgets, covers with motion | | | x | |
| Submissions, discussions, messages: **in Schoology's own page inside the app** | x | x | x | Native only through the official API |
| Announcements, change notices | | | x, when refreshed | |

Hand-in stays on Schoology's page. A mistake there costs a student a grade, and nothing about it can be safely tested on a real account.

Offline: everything read stays readable, done marks and events can be changed, and the screen says when it was last read. An expired sign-in never clears data.

## Appearance and collections

- Keep the rule in `docs/theme-packs.md`: a look refers to artwork by content name; the bytes travel once and only when shown.
- A **collection** is a small list: id, version, licence and source per picture, a role for each, and three sizes (still thumbnail, still cover, moving cover).
- The curated art is bundled as one shared source folder and packed into each product at build time, so it is never synced. Only the id is.
  The student's own pictures sync by content name, on demand, thumbnails first.
- Phone: moving covers play only when visible, one or two at a time, never in Low Power Mode or with Reduce Motion. Use HEIC stills and short video
  rather than GIF in the native apps; the extension keeps GIF or WebP. Measure before setting budgets.
- Start with one original collection of about 12 pictures, with its licence recorded, before any library. No hosting.
