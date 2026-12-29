# One Nexus app on iPhone, or two?

**Decided by the owner on 2026-12-25: one app.** It is the target `NexusOne` (on `main` since 2026-12-28). The Safari extension stays, usable by itself. **On 2026-12-28 the two older apps were removed from the phone with the owner's yes,** after three private backups and a comparison by value.
Both are still built, as the parts Nexus One is made of.

## What was built

Nexus Mobile with a fifth tab, Schoology, in which the redesigned Schoology runs. About one screen of new code: the rest is the two apps' own code, compiled together.

| File | Does |
|---|---|
| `NexusMobile/One/SchoolTab.swift` | The tab. It uses the account that is open in the app and that account's web session |
| `NexusMobile/App/Sources/Sync/ExtensionHub.swift` | Answers the extension's requests inside the app, with the code that answers Chrome on a Mac (`BridgeHost`) |
| `NexusMobile/Enhanced/Safari/phone-link.js` | Links the extension to Nexus by itself, only when both are the same Schoology account |

`SCHEME=NexusOne NexusMobile/scripts/sim-test.sh` runs its tests.

## What the tests showed

All in simulators with an invented school. On the owner's iPhone it is installed as "Nexus One Dev" and has opened; nothing more has been tried there yet (`phone-session.md`).

| Question | Answer | Test |
|---|---|---|
| One sign-in for both? | Yes. `WKWebExtension` runs in the web session the native screens read with | `testOneSignInAndOneSetOfMarks` |
| One set of marks? | Yes, both ways, within seconds | the same |
| Looks and presets? | Yes, both ways | `testLooksFollowInBothDirections` |
| One eye for grades? | Yes: covered in Nexus is covered in the Schoology tab, and the other way round | `testGradesCoveredInBoth` |
| Accounts kept apart? | Yes: the extension's storage and the session belong to one account; signing out closes both | `testTwoPeopleAndSigningOut` |
| Schoology's own pages, handing in, messages? | The same web view as Enhanced Schoology, with the same ways in. Handing in was tried at the invented school only, never at a real one | Enhanced Schoology's tests |
| Does Safari's extension still work beside it? | Yes, and it shares with the app, with several tabs open too | `testSafariHearsAndTells`, `testSafariWithSeveralTabs` |

## Compared

| | Two apps | One app |
|---|---|---|
| Student | Two icons, two sign-ins, two sets of settings; each asks again after being closed | One of each |
| Data | Meet through a shared folder, when the native app next runs | Meet in memory, at once |
| Free Apple account (three apps on a phone) | Two places | One |
| iOS | 18.4 (Nexus Mobile asked for 17.0 until 25 December) | 18.4: what running the extension inside an app needs. Every iPhone that has iOS 17 can have it; of the iPads, the sixth generation, the 10.5-inch Pro and the second 12.9-inch Pro cannot |
| If the extension's page breaks | Only that app is hurt | Only that tab: web content runs in a process of its own |
| Work | Two of everything around the pages: accounts, first run, settings, tests | Once |

## How it is joined

**One reader.** The app reads Schoology; the extension inside it does not. The app's reader already runs the extension's own scanner, so what it finds is handed over whole (`One/Reading.swift`, `reading.json` in the
account's folder) and the extension files it with its own code, at the time it was really read. A refresh asked for in the extension becomes a reading by the app. In Safari and Chrome the extension reads for itself, as before.
`testReadsOnce` counts the requests at the invented school: opening the Schoology tab, coming back and restarting ask for nothing again. At the first sign-in only, the list of courses and the calendars are asked for twice (a quick
look, then everything).

**One consent for grades.** The app's answer is the extension's. "No" sends no scores across at all; "stop, and erase" erases in both.

**One history.** Readings are added to both sides at their own time, never replaced or made up. What the extension held before stays its own and stays there.

**Two places in the shared folder.** With Nexus Mobile and the combined app both installed, each has its own folder for widgets and Safari (`NexusPart` in the Info.plist).

## Moving over

| From | How | Carries | Does not |
|---|---|---|---|
| Nexus Mobile | **The combined app installed as its update** (built with `NEXUS_ONE_AS=mobile`): same identity, same data, nothing copied | Everything, sign-ins included | |
| Nexus Mobile | Its backup file, restored in the combined app | Work, marks, notes, courses, looks, pictures, recorded grades, focus sessions | Sign-ins, the code shared with other devices, a private calendar link. The question about grades is asked again |
| Enhanced Schoology | The extension's own backup file, under Settings > Backups > Restore: "Add what this file holds?" | Every value the extension backs up, added beside what is there; once, however often it is done | The sign-in |

`scripts/upgrade-check.sh <commit> NexusOne` fills an older Nexus Mobile in a simulator, installs the combined app over it and compares what is stored, value by value. Until the owner says so the combined app keeps an identity
of its own on the phone ("Nexus One Dev") and touches neither of the others.

## Compared on the owner's phone, 2026-12-28

Copied from the phone without changing it, compared by value, before the older apps are given up. Nexus One was at build 62.

| | Older app | In Nexus One |
|---|---|---|
| Nexus Mobile (0.1.0, build 1): assignments, courses, own tasks | 249, 7, 4 | All. Two assignments differ, both changed later in Nexus One |
| its shared values | 146 | All; 8 differ, all newer in Nexus One (colours, theme) |
| its grade readings, timetable | 12, 1 | All 12 at their own times, timetable equal |
| Enhanced Schoology (0.1.0, build 1): course pictures, finished marks | 7, 1 | Equal |
| its settings | | Differ where Nexus One was set later: the link to Nexus and grade history are on |

Not carried, by design: sign-ins, and the code shared with other devices. The copies are in the owner's private backups. **To compare again** on the day of removal, since the older apps may be used until then.

## Still open

1. **Memory** with a web page and its extension beside the native screens: to be measured on a real phone.
2. **App Store review** of an app with a web extension inside is unknown.
3. **On the owner's phone** it still has to be used: `phone-session.md`.
