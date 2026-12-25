# Nexus Mobile

A native iPhone app (SwiftUI, iOS 18.4 and later) on the same core as Nexus Desk. **Alpha, on `feature/mobile-alpha`; first run on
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
- **Finding the school:** by name, city or ZIP with Schoology's own search (`Shared/…/Sync/School.swift`, `Common/SchoolPicker.swift`, the same in both apps), or on Schoology's page, by the
  school's QR card, or by address. Schools used before are remembered. A school at an address outside schoology.com is listed and said not to work yet.
- **How long a sign-in lasts is the school's choice.** Each account has one web store for good, so whatever the school marks as lasting lasts. Schoology's own session appears to end when
  the app is closed (real phone, 2026-12-24). Then the app asks the school again by itself: a sign-in service that knows the person and asks nothing lets them in; Schoology asks Google to
  show "choose an account" every time, so there it is one touch, no password. `scripts/device.sh signin` shows the dates of the cookies, not their values. Cookies are not copied or prolonged.
- `ASWebAuthenticationSession` is no way out: it hands back an address, not a session, and Schoology has no return for other apps. Its official interface needs a key from the school.
- A first reading comes in steps: what is coming up from the calendars, then every folder in up to four rounds, each saved. One long reading ran out of time on a real school.
- The grade report numbers most courses differently from the course list; the extension's own matching (`report.js`) decides which is which. `scripts/reader-check.py` tries the reader in seconds.
- Before anything is saved, the page's own user number must be the account's. A different one changes nothing and is reported.
- Handing in, discussions, tests and messages open on Schoology's own page. Links to other sites open in the browser.
- The calendar link (Schoology › Calendar › export) needs no sign-in and gives titles and due dates only. It is kept in the keychain.
- A failed, expired or offline reading leaves everything read before in place.

## Set up from the Mac

Desk: Settings › Other Devices › **Set Up an iPhone…** chooses where the two meet (a "Nexus" folder in iCloud Drive, or another), then shows a square code for ten minutes. The phone
scans or pastes it and the student signs in, only once and not at all if that account is on the phone already. If that is the person the code names, the phone answers in the folder, Desk
hands over the key sealed for that phone, and both say so by name. The code holds the school, the account's number and a secret that works once: **no key, no password, no session**. A phone can
show such a code to a Mac too. `SetupCode.swift`, `Joining.swift`, `IPhoneSetup.swift`, `SetupScreen.swift`; how safe it is: `NexusDesk/docs/security.md`.

## Devices

Each device writes only its own sealed file (AES-GCM; the key is the pairing code, the account is bound into it) and reads the others'. So files can arrive
late, twice, out of order or half-written: a half-written one is left for next time. Shared: marks, priorities, notes, tasks, events and skipped repeats, timetable,
course looks, pictures, themes, presets, projects, notes, and Schoology's readings (an older one never undoes a newer). Grades only with consent; withdrawing asks the others to
erase them. For each field the newer edit wins. The bridge between the extension and Desk is unchanged, and tasks never go to the extension.

Desk takes part: Settings › Other Devices, the same code and the same folder. A grade history from another device is kept beside your own, never over it. iCloud
needs a paid Apple membership and a container in the owner's account.

## Kept on the phone, and backups

Every grade the phone reads is added to `Grades/history.jsonl`, which is only ever added to; the short series the screens draw and devices share is separate. A backup
(Settings › Backups, with or without a password) holds the data, the grades and their history, and the pictures in use. Restoring first keeps a copy of what was there, only
adds to grade history, and refuses a backup of another Schoology account. It happens wholly or not at all, also when the phone dies in the middle. Desk opens these backups too, and passes over the parts it does not keep.

- **Reminders** are planned on the phone by Desk's rules and planned again after every change. Only the open account's.
- **GPA and what if** run the extension's own `gpa.js`. Level, credits and "counts" are stored; tried letters are not.
- **Projects and notes** (Tasks, the folder at the top) are Desk's own: tasks, milestones, notes, progress. A change made on both while apart is settled part by part.
- **Search** (Tasks) also finds events, projects, notes and work whose description says it. An event opens its day.
- **Class times** make and edit the same timetables as Desk.
- **Background refresh** is asked for at most hourly. iOS decides whether it ever happens; it has not been seen to.

## Put it on your iPhone

Passwords, trust and Apple's prompts are the owner's. `make mobile-check` says at any time what is ready and what is missing.

1. Xcode › Settings › Accounts › **+** › Apple Account. A "Personal Team" appears; free is enough.
2. Connect the iPhone by cable, unlock it, tap **Trust**. Then Settings › Privacy & Security › **Developer Mode** › on; it restarts.
3. In `NexusMobile/device.local` (ignored by Git) write `TEAM=…` (Xcode, Accounts) and `PHONE=…` (`xcrun devicectl list devices`).
4. `make mobile-phone`. If iOS will not open it the first time: Settings › General › VPN & Device Management › trust yourself.

Your copy is called **Nexus Dev**. **Nexus Test** is another app beside it, for invented data and tests; only that one is ever erased. Each has its own identity, so a later real Nexus never
meets their data. Installing again keeps data; deleting the app erases it. On a free account an app stops opening after 7 days until it is installed again, and three fit on a phone at once, the
test runner included: `scripts/device.sh clean` removes Nexus Test and the runners.

### Next session on the phone

About half an hour. Nothing here switches a setting of the phone, sends anything to Schoology or erases Nexus Dev. The owner does every sign-in, permission and choice of account.

| | Do | Learn |
|---|---|---|
| 1 | `scripts/device.sh` and `scripts/device.sh schoology` | The update keeps what the alpha had: same work, marks, look, still signed in or not |
| 2 | Settings › Read Schoology now. Close the app fully, open it, read again | Whether signing in lasts. If not: `scripts/device.sh signin`, then sign in and count the touches |
| 3 | Accounts › Add: search for the school | The real search finds it |
| 4 | An assignment with a file: open it. Open a second meanwhile | Attachments |
| 5 | Mac: Desk, Settings › Other Devices › Set Up an iPhone. Phone: scan | Camera, folder, first exchange through iCloud Drive. Then tick something on one and look at the other |
| 6 | Grades sharing on, then off | They go from the other device |
| 7 | Enhanced Schoology: More › Schoology home, the account menu, Messages, Notifications, an assignment, a discussion. **Change and hand in nothing** | Whether the real header and pages fit, and whether these addresses are right |
| 8 | `scripts/device.sh own` | Theme kept, a real reminder. Allow notifications when asked |
| 9 | By hand, if the owner likes: airplane mode, then the app, then off again | What was read is still there; it goes on by itself |
| 10 | Leave the phone for an hour or a night | Background refresh |
| | `scripts/device.sh test`, if room for a third app | The touch tests again, after the contrast fix |

## Tests

Tests use invented data, a fixed time and a fixed zone. `lab/server.py` is an invented Schoology on this Mac; passing against it shows that the parts work together, **not
that any real school's sign-in does**. Launch options for tests (`Launch.swift`) exist in debug builds only.
