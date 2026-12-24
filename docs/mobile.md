# Nexus Mobile

A native iPhone app (SwiftUI, iOS 17 and later) on the same core as Nexus Desk. **Alpha, on `feature/mobile-alpha`; first run on
the owner's iPhone with real Schoology on 2026-12-24, never yet with iCloud.** Planning that led here: `docs/planning-1.4.4/`. Design rules: `DESIGN.md`, "Nexus Mobile".

## Run it

```bash
make mobile-run         # build, open in the iPhone 18 Pro simulator with an invented student ("scripts/run.sh fresh" for a new phone)
make mobile-test        # everything, on three simulators at once; logs and screenshots in NexusMobile/out/
make mobile-open        # the Xcode project (generated from project.yml; needs XcodeGen: brew install xcodegen)
make mobile-phone       # build and install on your own iPhone, after the steps below
```

The simulator shows in Device Hub (Xcode 27) or Simulator (older). Choose the phone there if it is not in front.

One device or a few tests: `NexusMobile/scripts/sim-test.sh only "iPhone 17e" WorkTests/testEditDeadlines`.

## How it is made

| Part | Where | What it does |
|---|---|---|
| Rules and storage | `Shared/` (NexusCore) | The same models, calendar rules, database, undo, import and sync as Desk. `WorkList` is the one list of tasks and schoolwork |
| `App/Accounts.swift` | app | One folder, database, web session and set of keychain items **per account**; `accounts.json` lists them |
| `App/MobileModel.swift` | app | What the screens read; every change goes through `change`, which can be undone |
| `School/SchoolSource.swift` | app | One protocol, three ways of reading: signed-in page, calendar link, invented data. An official API would be a fourth |
| `School/SchoolSession.swift` | app | The web session: sign-in, reading in a script world the page cannot see, the school's own pages, attachments |
| `App/Readers/reader.js` | app | Runs the **extension's own** page readers, bundled unchanged from `NexusExtension/src` |
| `Sync/` | app, core | `DeviceExchange` over a `SyncTransport`: a folder now; `CloudTransport` is a placeholder that says it is unavailable |
| `Screens/`, `Look/` | app | Today, Tasks, Calendar, Courses, settings; themes come from the shared theme list, artwork from the extension |

## Schoology

- Sign-in happens on the school's own page inside the app. Nexus never sees the password, does not read or copy cookies, and does not disguise the app
  as a browser. **If Google or a school refuses sign-in inside apps, the app says so** and offers the calendar link instead.
- **The sign-in lasts until the app is fully closed** (seen on a real phone): Schoology's own session ends with it. Google remembers the account, so signing in again was
  a tap there. What was read stays. Copying or keeping cookies to avoid this is not allowed.
- A first reading comes in steps: what is coming up from the calendars, then every folder in up to four rounds, each saved. One long reading ran out of time on a real school.
- The grade report numbers most courses differently from the course list; the extension's own matching (`report.js`) decides which is which. `scripts/reader-check.py` tries the reader in seconds.
- Before anything is saved, the page's own user number must be the account's. A different one changes nothing and is reported.
- Handing in, discussions, tests and messages open on Schoology's own page. Links to other sites open in the browser.
- The calendar link (Schoology › Calendar › export) needs no sign-in and gives titles and due dates only. It is kept in the keychain.
- A failed, expired or offline reading leaves everything read before in place.

## Devices

Each device writes only its own sealed file (AES-GCM; the key is the pairing code, the account is bound into it) and reads the others'. So files can arrive
late, twice, out of order or half-written: a half-written one is left for next time. Shared: marks, priorities, notes, tasks, events and skipped repeats, timetable,
course looks, pictures, themes, presets, and Schoology's readings (an older one never undoes a newer). Grades only with consent; withdrawing asks the others to
erase them. For each field the newer edit wins. The bridge between the extension and Desk is unchanged, and tasks never go to the extension.

Desk takes part: Settings › Other Devices, the same code and the same folder. A grade history from another device is kept beside your own, never over it. iCloud
needs a paid Apple membership and a container in the owner's account.

## Kept on the phone, and backups

Every grade the phone reads is added to `Grades/history.jsonl`, which is only ever added to; the short series the screens draw and devices share is separate. A backup
(Settings › Backups, with or without a password) holds the data, the grades and their history, and the pictures in use. Restoring first keeps a copy of what was there, only
adds to grade history, and refuses a backup of another Schoology account. Desk opens these backups too, and passes over the parts it does not keep.

- **Reminders** are planned on the phone by Desk's rules and planned again after every change. Only the open account's.
- **GPA and what if** run the extension's own `gpa.js`. Level, credits and "counts" are stored; tried letters are not.
- **Class times** make and edit the same timetables as Desk.
- **Background refresh** is asked for at most hourly. iOS decides whether it ever happens; it has not been seen to.

## Put it on your iPhone

Passwords, trust and Apple's prompts are the owner's. `make mobile-check` says at any time what is ready and what is missing.

1. Xcode › Settings › Accounts › **+** › Apple Account. A "Personal Team" appears; free is enough.
2. Connect the iPhone by cable, unlock it, tap **Trust**. Then Settings › Privacy & Security › **Developer Mode** › on; it restarts.
3. In `NexusMobile/device.local` (ignored by Git) write `TEAM=…` (Xcode, Accounts) and `PHONE=…` (`xcrun devicectl list devices`).
4. `make mobile-phone`. If iOS will not open it the first time: Settings › General › VPN & Device Management › trust yourself.

The copy is called **Nexus Dev** and has its own identity, so a later real Nexus never meets its data. Installing again keeps its data; deleting the app erases it. On a free account it stops
opening after 7 days until step 4 is done again, and at most three such apps fit on a phone.

### The first session, in this order

Steps 1 to 3 and 5 were done on 2026-12-24, 4 only by a quick look. Open: the attachment, airplane mode, 6, and 7 except the reminder.

| | Do | Learn |
|---|---|---|
| 1 | `scripts/device.sh mobile sample` | It opens; scrolling, keyboard, turning, dark, largest text by hand |
| 2 | `scripts/device.sh test` (type yes) | The touch tests on real hardware. Erases this copy's data, so before any sign-in |
| 3 | Connect Schoology, the owner signs in | **The question everything waits on.** If refused: note the exact words, use the calendar link |
| 4 | Compare courses, dates, grades, one attachment with Schoology | Whether the readers understand the real pages on a phone. Change and hand in nothing. Then airplane mode by hand: the work is still there |
| 5 | `scripts/device.sh schoology`, then the same extension in Safari | Whether the prototype deserves to go on, and in which form (`docs/mobile-schoology.md`) |
| 6 | Settings › Other devices: a folder in iCloud Drive, the same in `make desk-dev` | Whether the free folder is good enough, before paying for anything |
| | `scripts/device.sh own` | On the app as it is, resetting nothing: a theme is kept, a real reminder arrives. The person allows notifications |
| 7 | Lock the phone, come back in an hour | Reminders, a session that lasts, background refresh |

## Tests

Tests use invented data, a fixed time and a fixed zone. `lab/server.py` is an invented Schoology on this Mac; passing against it shows that the parts work together, **not
that any real school's sign-in does**. Launch options for tests (`Launch.swift`) exist in debug builds only.
