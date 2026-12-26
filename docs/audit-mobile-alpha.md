# Audit of Nexus Mobile and Enhanced Schoology, 2026-12-24

What was looked at: everything `feature/mobile-alpha` adds to 1.4.4, with most care for shared code that Desk also gets. Every defect below was confirmed in code or by a failing
test first, then fixed, with a test unless it says otherwise. Checked in simulators on invented data, then partly on the owner's phone on 2026-12-25 (`docs/HANDOFF.md`). What still needs a real phone: `docs/phone-session.md`.

## Data

| Defect | What could happen | Now | Test |
|---|---|---|---|
| A restore put the database back first, then grades and pictures | Ended in the middle: a phone half old, half new | All or nothing: a copy, a mark saved with the data, and finished or undone on the next start (`FullRestore`) | `RestoreAndProvenanceTests` |
| A backup without an account could be restored into a linked one | One person's grades filed under another | The accounts inside are compared; another person's is refused, in Desk too | same |
| A second safety copy replaced the first | The one good copy lost | Numbered, never replaced | same |
| Values restored without sync stamps | Not shared until changed again | Enrolled after restoring | same |
| Alpha files did not say who had read a score | A passed-on grade counted as one's own | Scores of an unknown device are moved aside and never sent; nothing is sent if they cannot be moved. Can stop at any point and go on | same, `DeviceExchangeTests` |
| Consent for grades was asked once per reading | Taking it back during a long reading had no effect | Asked before every round and told to the running page | `SessionTests` |
| A reading in part was reported as whole | "Read just now" with courses missing | Says it is not finished, or that grades failed | `SessionTests` |
| Connecting could write into the account that was open | Two people's work mixed | The signed-in person decides the account | `SchoolTests` |
| A real file's name came twice in one, with a second line "VIEW" for the same file | Unreadable list of files | One line, one name, also for what was read before (`ResourceLink.tidy`; Desk too) | `ImportTests`, `OwnPhoneTests.testAttachment` |
| Downloads shared one "current file" | A file shown under another's name, or one account's in another | Each download on its own; leaving ends all | `SessionTests`, `AppTests` |
| `device.sh mobile sample` started the owner's copy with `-reset` | Everything in it erased | A separate app, Nexus Test. The script cannot pass a reset to another, and the apps refuse one | `test-device.py`, `SessionTests` |
| Phone tests tidied up only when they passed | A task, a theme or reminders left behind | Put back after a failure too, and by a second run if the first was cut off | `testPutBack` |

## Signing in

| Defect | Now | Test |
|---|---|---|
| Every sign-in made a new web store, so the school's sign-in service had forgotten the person each time | One store per account, kept | `SchoolTests.testClosingTheApp` |
| **Every page that closed took Schoology's session with it** (found on the real phone, 2026-12-25; the invented school's tests had passed). The reading after signing in was signed out again, and nothing was saved. Same when changing accounts in Enhanced Schoology | Each account's store is held while the app runs (`WebStores`) | `SessionTests.testASessionOutlivesThePageThatMadeIt`, `OwnPhoneTests.testSignInLasts` |
| A page on the way through a sign-in service was taken for "signed out" | Waits until the page rests or asks for something | same |
| WebKit never answers for a script whose page was replaced, so the time limit waited too | Every question is answered by whoever ends it | `SessionTests.testStoppingReachesThePage` |
| The used code of a setup could not be written down and ended the app (found while testing, never committed) | Fixed | `testSetUpFromTheMac` |
| Signing in again renamed the school to its address in "Used before" | The found name stays | `SchoolAndSetupTests` |

## Enhanced Schoology

| Defect | Now |
|---|---|
| Schoology's page showed below Nexus: the phone's styles outweighed the extension's own hiding | Hidden stays hidden |
| One school, one account; signing out was the only way to change | Accounts apart, each with its own session and its own extension data. The first keeps the store it had |
| School search: results vanished with every further letter, and a search cancelled by leaving the page left its wheel turning behind the next one. (Test runs that waited a minute were once blamed on this; it was XCTest, see the development log of 2026-12-25) | Results stay until newer ones; the wheel stops however a search ends; a test chooses a school while the next search is going |
| Somebody else signing in where an account was took over its name (found in review, never released) | Asked: sign in as the first one, or add another account |
| A failed download or page replaced the page one was on | A line at the bottom; the page stays |
| "Try again" always went home | Goes to the page that failed. **A form is never sent again by the app** |
| Account menu cut off, pages as wide as a desk | Header wraps, menus and dialogs take the phone's width, wide tables scroll on their own |

Tests: `AppTests` (three), `SafariTests`.

## Third round, 2026-12-25

Findings of an independent review, checked one by one, and what turned up beside them.

| Defect | Now | Test |
|---|---|---|
| **Deadlines moved on the other device** (230 of 241, found with real data): a phone that signed in abroad took that place for the school's zone and sent worked-out moments | Times travel as the school wrote them; a guessed zone never beats a known one; the phone asks once when nobody can tell | `DeviceExchangeTests`, real data compared one by one |
| The setup code held the key all devices share, for good | A secret that works once; the key is handed over sealed, to one asker | `JoiningTests` |
| Setup said "connected" when *any* device was in the folder | Names the very device that used the code | `PairTests`, `JoiningTests` |
| Phone tests of the sign-in passed when nothing had been read | A fresh reading with its time is asserted | `testSignInLasts` |
| School search could be led to another host by a redirect | No redirect is followed | `SchoolAndSetupTests` |
| Work marked missing in Schoology vanished after seven days in some lists and counted differently in others | One rule everywhere: missing stays until it is dealt with; old work whose state nobody knows is not called missing | `SchoologySyncTests`, extension core tests, `status-vectors.json` |
| **While Nexus Mobile was open it never looked for the Mac's changes** (found on the real phone; the simulator tests opened the app again and so hid it) | Looks at names and times every ten seconds, exchanges when something differs, and every minute in any case | `testNewsIsNoticedWithoutReading`, `PairTests` |
| A change made just before leaving the app waited for the next opening | Sent before iOS puts the app to sleep | `testAChangeThatWaitsIsKnownToBeDue`, `PairTests` |
| Every exchange wrote and uploaded the whole file, changed or not: about 200 KB every two minutes with Desk open | Written only when it says something new, or when the file in the folder is damaged or gone | `testWritesOnlyWhatIsNew` |
| **Choosing a course picture did nothing** when tapped | The picture has a shape to be touched on | `testAnyPictureCanBeChosen` |
| Safari, Enhanced Schoology and Nexus Mobile knew nothing of each other | One store, asked by all (`docs/sync.md`) | `ExtensionShelfTests`, `testSharesWithNexus`, `testSafariHearsAndTells` |
| The test script called a run in which no test ran "passed" | It fails | itself |

Reviewed and left as it is: the attachment lines (a link goes only when it is Schoology's viewer for a file that is itself in the list, and a name is shortened only when it says the same file name twice; other sites' links are never touched), and `WebStores` (one small object per account used since the
app opened; signing out or deleting an account ends its session and lets go of the store).

## 2026-12-25, late: trouble on purpose, and looking at every theme

| Defect | What could happen | Now | Test |
|---|---|---|---|
| **Answering a reminder while the app was closed ended it** | "Mark done" from the lock screen: a crash | Answers finish on the main thread | `testAnsweredWhileClosed` |
| Starting the app took away reminders put off for an hour, and the end of a running timer | Neither came | Only a change of account clears them | `testWhatWasAskedForLaterOutlivesTheApp` |
| No room left while adding or changing an account | Locked out of the work already there | Goes back to the account that was open, and says so | `testNoRoomForAnotherAccount` |
| A reading that could only partly be saved | What was saved did not show | It shows | `StressTests` |
| Shortcut "Add a Task" said "Added" when it was not | A task lost | Says that it could not be saved | none |
| Signing in again in the Schoology tab went back to its first page | Lost one's place | Returns to the page one was on | `testSignedOutInTheMiddle` |
| Dark retro, glass on light, terminal and blueprint themes: fields, lists or pressed buttons in the wrong colours | Text that could hardly be read, in the browser | Derived from the theme's own colours | `ui.test.html`, every built-in theme |
| Desk's calendar and Today set small text straight on the picture | Hard to read with a busy one | A quieter picture on those pages | looked at |
| Themes, Artwork and My Library scrolled away with the pictures | All the way up to change | They stay | `testTheWholeLibraryScrolls` |

Measured with invented data, debug builds: a year of work (1,500 assignments, 500 tasks) opens in 0.1 s and a mark takes 0.02 s; the phone app holds 38 to 51 MB and at most 125 MB in the artwork; put aside it does nothing. Desk 75 to 92 MB and
no measurable processor time; the extension's pages about 3 MB of script memory and none.

## 2026-12-26, morning

| Defect | What could happen | Now | Test |
|---|---|---|---|
| The page before was asked who is signed in, when the next one was slow | "Signed out" after a sign-in that passes through another site, on a slow connection | Waits until the page has come | `testASlowFirstPageIsNotSignedOut` |
| Signing out was said only when the session had been erased | Seconds of "Not connected"; the next account opened was called signed out | Said at once, of the right account | `testTwoPeopleAndSigningOut` |

## Looked at and left

- Schoology's school search is the one behind its own sign-in page, not a documented interface. It is asked only for what a student types. If it stops, Schoology's page and a typed address remain.
- "Set up on iPhone" in the Chrome extension: possible (a code may come without a pairing key) but the extension is no party to the device exchange, so it could hand over
  only the school's name. That saves one search and needs a QR generator there. Not built.
- `WKWebsiteDataStore` can export and import its data since iOS 17. That is copying session cookies, so it is not used.
- Schoology's own QR sign-in is opened as Schoology's page. Nothing in it is read by Nexus.
