# Nexus Mobile

A native iPhone app (SwiftUI, iOS 17 and later) on the same core as Nexus Desk. **Alpha, on `feature/mobile-alpha`; never yet run on a real phone, a real
Schoology account or iCloud.** Planning that led here: `docs/planning-1.4.4/`. Design rules: `DESIGN.md`, "Nexus Mobile".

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
- Before anything is saved, the page's own user number must be the account's. A different one changes nothing and is reported.
- Handing in, discussions, tests and messages open on Schoology's own page. Links to other sites open in the browser.
- The calendar link (Schoology › Calendar › export) needs no sign-in and gives titles and due dates only. It is kept in the keychain.
- A failed, expired or offline reading leaves everything read before in place.

## Devices

Each device writes only its own sealed file (AES-GCM; the key is the pairing code, the account is bound into it) and reads the others'. So files can arrive
late, twice, out of order or half-written: a half-written one is left for next time. Shared: marks, priorities, notes, tasks, events and skipped repeats, timetable,
course looks, pictures, themes, presets, and Schoology's readings (an older one never undoes a newer). Grades only with consent; withdrawing asks the others to
erase them. For each field the newer edit wins. The bridge between the extension and Desk is unchanged, and tasks never go to the extension.

**Not there yet:** Desk has no screen for the folder, so today this works between phones. iCloud needs a paid Apple membership and a container in the owner's account.

## Put it on your iPhone

Done once, about 15 minutes, by the owner (passwords and trust prompts are theirs):

1. Xcode › Settings › Accounts › **+** › Apple Account. A "Personal Team" appears. Free is enough to begin.
2. Connect the iPhone by cable, unlock it, tap **Trust**.
3. On the iPhone: Settings › Privacy & Security › **Developer Mode** › on. It restarts and asks again.
4. `xcrun devicectl list devices` shows the phone's identifier. `make mobile-open`, target NexusMobile › Signing & Capabilities shows the team.
5. Write both in `NexusMobile/device.local` (ignored by Git): `TEAM=…` and `PHONE=…`.
6. `make mobile-phone`. If iOS refuses the first launch: Settings › General › VPN & Device Management › trust the developer, then open Nexus.

Installing again keeps the data; **deleting the app erases it**. On a free account the app stops opening after 7 days until `make mobile-phone` is run again. If Apple
says the bundle id is taken, change `com.nexusdesk.mobile` in `project.yml`. `device.sh` has never been run: expect one or two corrections.

**First things to try together:** open the sample student; then Connect Schoology with the school's address and sign in; if that is refused, the calendar link. Watch for:
does the sign-in page load, does "You are signed in" appear, are the courses and dates right against Schoology itself.

## Tests

Tests use invented data, a fixed time and a fixed zone. `lab/server.py` is an invented Schoology on this Mac; passing against it shows that the parts work together, **not
that any real school's sign-in does**. Launch options for tests (`Launch.swift`) exist in debug builds only.
