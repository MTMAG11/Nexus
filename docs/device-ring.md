# Syncing through the student's own Google Drive

Built and tested on 2027-01-01, and offered to nobody yet: the Google project is in Testing mode and its client IDs go into test builds only ("Google", below). The store's copy of the extension leaves it out altogether.

## What it is for
Nexus works the same without any of this. A student who wants the same Nexus on several devices has three ways, and none is pushed: **only this device**, **Google Drive**, and **Nexus Cloud** ([accounts.md](accounts.md), not open). A folder or a server of one's own stays under the same choice for those who have one ([sync.md](sync.md)). What is shared, and how two changes become one, is the same for all of them (`DeviceExchange`, `core/devices.js`); only the place differs.

- **The Google account has nothing to do with Schoology.** It may be a personal one, and it is best one the student will keep. Every Schoology account they ever had is a sealed space of its own in there, so their work is still theirs after they change schools or graduate: a new device offers "Your other Schoology accounts" and opens them without a Schoology sign-in.
- **Everything is on every device.** The Drive is where they meet, not where the work is. If it is emptied, each device says so and one press puts it back.

## What a student does
1. First device: Google Drive, Sign in with Google. It shows a recovery code, once.
2. Another device: the same, with the same Google account. It shows a number.
3. Every device that is already in and open, the extension too, asks "Is this you?" with the same number on whatever screen it shows. The student presses "Yes, let it in" on any one of them.
4. Only a new device that already holds work is asked as well ("Yes, it's the same"). An empty one goes on by itself, and a kept Schoology account opens without being asked for.

"Which account is which" on the same page says what this device syncs with, which Schoology account is open and which Google Calendar is shown.

Nobody types or sends a code. The recovery code is for somebody who has lost every device. Without a device and without the code what is in the Drive cannot be read by anybody; then the student can start over from whatever device they have.

## What the place holds
A hidden folder that Google gives each app (`appDataFolder`). Nexus cannot see one other file in the Drive. Google sees the number, sizes and times of the files, and that they are Nexus's. It cannot read names of devices, schools, courses or any work.

| File | What |
| --- | --- |
| `ring-<id>` | which keys count now: their number (epoch), the master key boxed for the recovery code, a seal only the master key makes |
| `m-<tag>-<device>` | a device, sealed: its name and its public key |
| `k-<id>-<epoch>-<to>-<from>` | new keys for one device, boxed by another |
| `c-<id>-<epoch>-<device>` | a device says that it is making this epoch, before it does |
| `l-<tag>-<space>` | one Schoology account there is, sealed: a file each, so that two devices adding one at the same moment overwrite nothing. Before 2027-01-02 it was one list, `l-<tag>`, which is still read |
| `s-<space>-…` | the sealed files of one Schoology account |
| `j-<number>-ask, offer, open, give, no` | a device that is joining; gone after ten minutes |
| `gone-<id>` | everything here was deleted on purpose |
| `moved-<id>` | the devices went to another Google account; sealed, it says which |

## Keys
- One random master key for each epoch. From it, by HKDF, one key for each Schoology account and one for the lists. AES-256-GCM, every seal bound to what it is for.
- Every device has a P-256 key of its own that never leaves it. What one device gives another is boxed to that key.
- The recovery code is random and becomes a P-256 key. Only its public half is in the Drive, so changing the keys needs no code.
- **Every change of keys makes a new recovery code**, when a device is removed and when a new code is asked for. The old one opens nothing that is written from then on. The device that made the change shows the new code until the student says it is kept.
- **A device takes new keys only from a device it knows.** Who let in whom is written down, sealed, by the one that did it, so that devices that were asleep meanwhile know the newcomer too.
- Kept with the app's other secrets: the keychain on Apple's systems, DPAPI on Windows, the Keystore on Android, `vault.js` in the extension. Never in a backup.

## The six digits
They are compared, never typed, as with Bluetooth. Whoever can write in the Drive could try to stand between two devices. So the new device first publishes a promise (a hash) of its keys, the other answers with its own, and only then are the promised keys shown. The digits are worked out from everything both have said. Somebody in between has to choose before they can know the digits: one guess in a million each time, and a wrong one shows as two different numbers. Nothing secret is given before the student has said yes on the device that gives it, and a new device that has work of its own gives and takes nothing before its own yes. An empty device has nothing to give, so it waits for no yes of its own. A question is answered for ten minutes.

A new device asks up to three times at once (`group` in the ask), so that several devices can answer, each with its own number; it shows all of them by name. Answering by itself gives away only a key for this one question. "No" refuses the whole group. On Schoology's own pages the extension says only that a device is asking; the number is on Nexus's page. Copies from before this still understand the files.

## When things go wrong
- **A lost device:** Remove on any other. A new epoch is made, the others get the new keys boxed to them and go on by themselves, and the lost one gets nothing from then on. What it already had stays on it, which the button says; its Google sign-in is ended in the Google account, and Nexus says to do that. Nothing written after the change can be opened with what the lost device holds: old keys, old files or an old recovery code (`ring.test.mjs`, `testARemovedDeviceOpensNothingNew`).
- **Two devices change the keys at once:** each says so first (`c-…`), and the same one of the two counts for everybody, by a fixed rule. The other goes over to the keys that count, and a removal it made is done again with them. A recovery code that did not come to count is not shown as if it did: the device says that it has to be made again. Broken off in the middle, the next device that looks finishes it or starts it over. Tried in every order of reading and writing (`RingRaceTests`, `race.test.mjs`).
- **Everything deleted in Google's settings, or the folder emptied:** the devices stop, keep everything, and say so. "Put it back" writes it again from what a device has.
- **Deleted on purpose by the student** ("Delete it from Google Drive"): a note stays behind, so the others stop instead of putting it back.
- **To another Google account** (leaving a school, a new address): "Use another Google account" on any one device. Everything is written in the new place first and the old one emptied last, so breaking off in between loses nothing and it can be done again. A sealed note in the old place tells the other devices, which ask the student to sign in to the new account once. Nobody compares digits again. If the old account is closed already, the new place is filled from the device itself, and the others come in with the digits or the code. An account that holds other Nexus devices is refused.
- **Offline:** changes are kept and merged field by field later. The text of a note, or the notes of a task or a project, changed on two devices at once: the later one counts, and the other text is kept as a note of its own, "(other version)". In the extension that text is put under the newer one, in the same note. Short fields, such as a title, have no second copy: the later one counts.
- **Deleted by mistake, on any device:** "Recently deleted" in the apps, for 60 days (`Deleted`), and in the extension under Bookmarks (tasks and events). A project that is put back has its tasks and notes again.
- **Grade history outlives the device that read it** (2027-01-02). While grades are shared, the whole recorded history goes along and not only the line for the graph, and every device passes on what it was given (`GradeRecord`, `NexusGradeShare.records`). So a laptop that broke after graduation took nothing with it. It stays marked with the device that read it, and is never mixed into another's own record. Turning sharing off there takes it back everywhere, also where it came by way of a third device. In the extension it is taken only while grade history is on, and what was cleared there does not come back. Grades typed in by hand stay where they are.
- **Drive full, slow, refusing:** the change stays here and is tried again. Two files of one name, which Drive allows, are settled by the newest.
- **A newer Nexus wrote it:** the device says it has to be updated and changes nothing.

## Google
- One permission: `drive.appdata`. Google counts it as not sensitive, so no review of the app is needed for it.
- **Nexus never ends its access at Google by itself.** Google deletes the hidden folder with the access, for all devices. "Stop on this device" only forgets the sign-in there.
- A school may block it for students under 18 until an administrator allows Nexus. The student is told, and can use a personal account or another way.
- Extension: `identity` is asked for when the student presses the button, never before; it gets a pass for an hour and no lasting key. Mac and iPhone: the system's own sign-in window, PKCE, no secret. Windows: the student's own browser and a door on 127.0.0.1 that is open only meanwhile. Android: the system asks and hands out passes.

### What the owner sets up (free, about 20 minutes)
Nothing here costs money, and no billing account is needed.
1. [console.cloud.google.com](https://console.cloud.google.com), signed in with the Google account that should own it. New project: Nexus for School.
2. APIs and services, Library: switch on **Google Drive API**.
3. Google Auth Platform. Branding: Nexus for School, the support address, the website and its privacy page. Audience: **External**. Data access: add the one scope `https://www.googleapis.com/auth/drive.appdata`.
4. Audience: press **Publish app**, so it says "In production". While it says "Testing", every sign-in ends after seven days.
5. Clients, one for each:
   - **Web application** for the extension. Redirect addresses `https://<extension ID>.chromiumapp.org/google`, one for the beta's ID and one for the store's.
   - **iOS**, twice: `com.nexusdesk.mobile` and the Mac app's bundle ID.
   - **Desktop app** for Windows.
   - **Android**, `app.nexus.student`, with the SHA-1 of the key its packages are signed with.
6. The client IDs go into the code; they are not secrets. The one "secret" of the desktop client goes into the build of Windows only, never into the repository.

Where they go: `GOOGLE` in `NexusExtension/src/core/util.js`; `NEXUS_GOOGLE_APPLE` when a Mac or iPhone app is built (`GOOGLE` in `NexusMobile/device.local` for the test copy on a phone); `NEXUS_GOOGLE_CLIENT` and `NEXUS_GOOGLE_SECRET` when Windows is built (a build from GitHub has none, because anybody can load it: for a test, Google's own `client_secret….json` goes into `%LOCALAPPDATA%\Nexus`, and Nexus is started again); `NEXUS_GOOGLE_ANDROID` when Android is built. Google Calendar has a switch of its own (`calendar.md`, "Other calendars").

### Before it is opened
The privacy page and the store's data form have to say it. The store's manifest gets `identity` (optional) and `https://www.googleapis.com` in its policy, and `NexusDrive.app` no longer leaves the store's copy out. Somebody else should review the keys and the digits. A real school account and a real personal one have to be tried: until then only the stand-in has been.

## Code and tests
- Apps: `DeviceRing`, `RingMeeting`, `GoogleDrive`, `DriveDevices` (what the apps use) in `Shared/Sources/NexusCore/Sync/`; screens in `NexusArt/DriveViews.swift`; Windows and Android through `NexusHost/Drive.swift`, `Ui/Drive.cs`, `ui/Drive.kt`.
- Extension: `core/ring.js`, `core/drive.js`, `nxRing` in `cloud.js`, `driveParts` in `views-service.js`.
- `Contracts/ring-vectors.json` holds both to the same bytes.
- `Cloud/test/google.mjs` stands in for Google. `ring.test.mjs` tries lost devices, two changes of keys at once, a place that lies, an emptied folder; `drive.mjs` lets the Swift side and a browser meet; `NexusExtension/tests/e2e/drive.py` is the whole way in two real Chromes.
- To try an app: `node Cloud/test/google.mjs 8899`, then `NEXUS_GOOGLE=http://127.0.0.1:8899` for the app, or `nx:google` in the extension's storage.

## Seen on real devices (2027-01-01)
A Mac and an iPhone (iOS 27.3) with the real Google Drive, test copies and invented work: signing in, the six digits, tasks, schedule and projects arriving, a tick going each way in under 30 seconds, and both going on after a restart. Without a connection on the phone: a tick, a new task and a new title were kept and arrived once it was back; a title changed on both became the later one on both. An iPhone removed on the Mac: about half a minute for the new keys, the phone stopped by itself and kept its work, and the Mac went on. The phone came back with a new recovery code. A removed phone came back with the digits, with one request. Two texts in one task's notes were both kept. "Stop on this device" on the phone left the Mac working. The request stayed gone after the digits. **Not yet seen there:** deleting it all, moving to another Google account, and the extension, Windows and Android.

- **School accounts are often blocked.** Google shows `access_not_configured` on its own page and the app never hears of it, so the words have to be there before the button is pressed.
- **Supervised accounts (Family Link)** ask a parent first. Whether Google then lets them use Nexus is not known.
- **Google's page can break by itself** on going from one account to another (400 at `accounts.youtube.com/accounts/SetSID`). Why is not proven. After a sign-in that did not finish, the Mac and the iPhone offer a clean window without the accounts that are already there.
- **One question for one device:** asking again goes on with the question that is open, and a device that has said yes goes on when its screen is left. If the app is closed in between, its old question is still shown on the others for up to ten minutes.

## Known limits
- In the browser extension, joining goes on only while its page is open. Opening the page again goes on with the same question.
- A device that writes in the very moment the keys change can leave one file nobody reads any more. It harms nothing and is small.
- A device that was off cannot tell which of the others removed one. It says that it was removed on another device.
- Projects deleted before 2027-01-02 do not find their tasks when they are put back.
- A Mac has one Schoology account at a time, so it opens an earlier school's work only while it has no account yet. The phone, Windows and Android keep them side by side.
- The extension shows the Schoology account that is signed in, and no earlier school's work. That is a decision: everything in it hangs on who the school says is there. The apps open earlier work.
- Devices of one student that use different ways do not meet. Moving from one way to another is pressing it on each device.
