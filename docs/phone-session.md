# One session on the real iPhone

**Next time: start with "The next session" at the end.** It puts what is left, and the move to one app, in one order.

Everything that only the owner's phone can answer, in one order. About an hour; stop after any part and go on another day. Tick as you go. ✓ = seen on 2026-12-25, 26 (build 35) or 27 (builds 36 to 46); it need not be done again.

**Bring:** the iPhone with a cable, this Mac, ten minutes near the Mac for part 1. **Nothing here** hands in work, sends a message, removes either older app or changes their data.
The agent runs the commands and can look and touch for itself: Xcode's Device Hub (View Screen) shows the unlocked phone, and takes taps and drags while its window is on the desktop in use. The owner does every password, permission, Apple prompt and switch in iOS Settings.

**The one rule:** Nexus Dev and Enhanced Schoology stay as they are until the owner says the combined app has replaced them.

## 1. Set up (10 min)

| | Do | Right when |
|---|---|---|
| ✓ 1.1 | Cable in, phone unlocked. `scripts/device.sh check` | Every line says ready |
| ✓ 1.2 | `scripts/device.sh groups` opens Xcode. Target **NexusOne** › Signing & Capabilities › App Groups: press ↻, tick the one group listed. The same for **OneSafari** and **OneWidgets** | No red line under Signing. If Apple refuses, go on without: only 5, 6 and 7 need it |
| ✓ 1.3 | `GROUPS_ON=1 scripts/device.sh one` | Nexus One Dev opens on the phone, updated, with anything it already held |
| 1.4 | In both older apps: Settings › Backups › make a file each, saved to Files | Two files in Files |

## 2. Sign in (5 min)

| | Do | Right when |
|---|---|---|
| ✓ 2.1 | Nexus One: Connect Schoology, find the school, sign in | Work, courses and calendar appear |
| ✓ 2.2 | Answer the question about grades | Yes: grades appear. It is asked once, not again in the Schoology tab |
| ✓ 2.3 | Open the **Schoology** tab | No second sign-in; the redesigned page fits |
| ✓ 2.4 | Swipe the app closed, open it, Settings › Read Schoology now | Reads with one touch at most (a Google school) |

## 3. Bring the old data over (10 min)

| | Do | Right when |
|---|---|---|
| ✓ 3.1 | Settings › Backups › Restore from a backup: Nexus Dev's file. It replaces what the new app holds, keeps a copy of that first, and only adds to grade history | Marks, own tasks, notes, looks and grade history are there; compare five things with Nexus Dev |
| ✓ 3.2 | The same with Enhanced Schoology's file, "Add" | Its bookmarks, notes and grade history are in the Schoology tab |
| ✓ 3.3 | Restore the same file again | Nothing is doubled |

This is a copy. The final move is an update in place that copies nothing (`NEXUS_ONE_AS=mobile`), on another day, when the owner says so.

## 4. Ordinary use (10 min)

| | Do | Right when |
|---|---|---|
| (✓) 4.1 | Open an assignment with a file, a course, Messages, Notifications, a discussion. **Change and hand in nothing** | Pages open and fit; back leads back (✓ assignment, file, course, messages, groups, 2026-12-27; notifications and a course's own settings for them, build 43; a discussion not opened) |
| ✓ 4.2 | Mark something of your own done, in the native list; look in the Schoology tab. Then the other way round | Follows within seconds |
| ✓ 4.3 | Appearance: scroll all the artwork, try two themes, put one on | Smooth (✓), not warm (for the owner to feel) |
| 4.4 | *Owner's own hand, if wanted:* airplane mode on, open the app, look around, add a task, off again | What was read is there; it goes on by itself |

The agent notes the app's memory with the Schoology tab open (Xcode › Debug › Attach). It has only been measured in a simulator.

## 5. Safari (5 min)

| | Do | Right when |
|---|---|---|
| ✓ 5.1 | iOS Settings › Apps › Safari › Extensions: the one from Nexus One on, allowed for the school's address | Schoology in Safari has the new look |
| ✓ 5.2 | Sign in there (Safari keeps its own sign-in) | Marks and look from the app arrive |
| ✓ 5.3 | Mark something in Safari, open Nexus One | It is marked; another Safari tab left open has it too, and taking it back in Nexus reaches Safari |

Seen on 2026-12-27, build 45, on the real Schoology. The extension had been switched off in Safari; the owner agreed to it being on, always, for the school's own address and no other.

## 6. Widgets (5 min)

| | Do | Right when |
|---|---|---|
| (✓) 6.1 | Hold the icon, touch a widget size (or Edit › Add Widget › Nexus One): a small one and a medium one | Real classes and work, not "Open Nexus once" (✓ small, 2026-12-28; medium only in the simulator: the page on the phone was full) |
| 6.2 | Tick an item in the widget | Done in the app too |
| 6.3 | One on the lock screen, then lock the phone | Readable; no grades |

## 7. Dynamic Island, reminders, Shortcuts (10 min)

| | Do | Right when |
|---|---|---|
| ✓ 7.1 | Start a focus timer, leave the app | The island counts (✓); it can be stopped from there |
| (✓) 7.2 | On a school day: classes in the island, Settings › Reminders | The current class and when it ends (✓ with an invented class, small and held, 2026-12-28; a real school day not yet) |
| ✓ 7.3 | Settings › Reminders on, allow. A task due in a few minutes | The reminder comes once, on time (✓ to the second, 2026-12-27, app in the background) |
| ✓ 7.4 | **Swipe the app closed first**, then hold the next reminder and touch **Mark done** | Done, and the app has not crashed. (It did until 2026-12-25. ✓ 2026-12-28, build 62: the app not running at all) |
| ✓ 7.5 | The same with "In an hour", then open and close the app | It still comes in an hour (✓ still planned for the hour after opening and closing twice, and gone once its task was, 2026-12-28; the hour itself was not waited for) |
| (✓) 7.6 | Shortcuts app › Nexus One: What's Due, Next Class, Add a Task, Focus. Say one to Siri | Each answers (✓ all offered; What's Due and Next Class answered, 2026-12-27; not Siri) |

## 8. The phone and the Mac (10 min)

With **Nexus Desk Dev**, not the released Desk.

| | Do | Right when |
|---|---|---|
| 8.1 | Desk Dev › Settings › Other Devices › Set Up an iPhone. Phone: scan with the camera | Joined (✓ with the code copied; the camera not) |
| ✓ 8.2 | Phone: mark a task, change the theme. Watch the Mac | There within a minute or so |
| ✓ 8.3 | Mac: mark another, change the theme back. **Phone open the whole time** | There within half a minute |
| ✓ 8.4 | Grade sharing on, look, then off | Grades come, and go again from the other device |
| ✓ 8.5 | Edit the same task's title on one and its date on the other, while the first still has it open | Both changes survive (✓ 2026-12-28, title on the Mac, date on the phone) |

## 9. Leave it

Overnight, plugged in: does the app read Schoology by itself? iOS decides when; it has never been seen to. In the morning, Settings says when it last read.

## 10. App icons (5 min)

| | Do | Right when |
|---|---|---|
| ✓ 10.1 | Settings › Appearance › Icons: one from each of three shelves | iOS says it changed; the home screen shows it (seen with Aurora, 2026-12-26) |
| 10.2 | Hold the home screen › Edit › Customize: Default, Dark, Clear, Tinted | It stays readable in each |
| ✓ 10.3 | "Match the theme" on, then another theme | The icon goes along (✓ switched on; not followed through several themes) |
| 10.4 | Restart the phone | The icon stays |
| ✓ 10.5 | Reset | The Nexus icon is back |

## Afterwards

- What failed goes into `docs/audit-mobile-alpha.md`; pictures and logs from the phone are not kept or committed.
- The owner decides: use Nexus One every day beside the others for a week, or go back. Only after that: the update in place, and removing Enhanced Schoology.

# The next session

About 45 minutes, in this order. It replaces walking through the list above: everything still open there is here. **No app is removed before part C, and only when the owner says so then.**

**Bring:** the iPhone, its cable, this Mac awake. **By 2027-01-01**, or the two older apps no longer open (their data stays; installing again opens them).

## A. Update and compare (15 min, the agent does it)
| | Do | Right when |
|---|---|---|
| A1 | Cable in, unlock, `scripts/device.sh check` | Every line says ready |
| A2 | *Owner:* in **Nexus Dev** and **Enhanced Schoology**, Settings › Backups › make a file each, in Files. In **Nexus One Dev** the same | Three files in Files |
| A3 | `GROUPS_ON=1 scripts/device.sh one` installs build 65 over Nexus One Dev | It opens with everything it held. *Owner:* one touch on the Google account if it asks |
| A4 | Restore Nexus Dev's file, then add Enhanced Schoology's | Anything added in the older apps since 28 December arrives; nothing doubled |
| A5 | Compare by value: marks, own tasks, notes, bookmarks, looks, every grade reading | Nothing missing in Nexus One. Otherwise stop here |

## B. What only the real phone can say (20 min)
| | Do | Who | Right when |
|---|---|---|---|
| B1 | Instruments on a Release build: start, memory with the Schoology tab open, five minutes in the background | agent | Numbers in `performance.md` |
| B2 | Scroll Today, Courses and the artwork; put on a theme with glass | owner | Smooth, the phone not warm |
| B3 | Medium widget; tick an item in it. One on the Lock Screen | both | Ticked in the app too; no grades on the Lock Screen |
| B4 | Icons on the Home Screen in Dark, Clear, Tinted. Restart the phone | owner | Readable; the chosen icon stays |
| B5 | Join the Mac with the camera (Nexus Desk Dev, Other Devices) | owner | Joined |
| B6 | "Hey Siri, what's due in Nexus One" | owner | It answers |
| B7 | If wanted: airplane mode on, look around, add a task, off again | owner's own hand | Everything read is there; it goes on by itself |
| B8 | On the first school day: the class in the Dynamic Island | owner | Right class, right end |

## C. One app (10 min, only if A5 and B went well)
Two ways. **1 is recommended**, because Nexus One already holds everything and has been used.

1. **Keep Nexus One Dev, remove the two older ones.** The owner says so, the agent checks the three backup files and the private copy on the Mac once more, and the **owner** removes Enhanced Schoology first, uses Nexus One for some days, then Nexus Dev. Widgets of the removed apps are placed again.
2. **Put the combined app over Nexus Dev** (`NEXUS_ONE_AS=mobile`): same place on the Home Screen, sign-in kept, nothing copied. But then Nexus One Dev's own newer changes have to be restored into it from its file, and it has to go before a third app fits.

Afterwards: Safari's extension is the one inside Nexus One; switch the older one off in Safari if it is still listed.

**Back out at any time:** the backup files restore into any of the three apps; the older apps can be installed again from this repository.
