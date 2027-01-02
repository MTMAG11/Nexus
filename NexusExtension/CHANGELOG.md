# Nexus Extension: version history

Beta packages are built locally, kept in `beta-builds/` (not in Git) and not published.

## 1.5.1, in progress (no package yet)

- **An answer to your feedback** is at the top of Home within a minute of opening it. It could take a quarter of an hour, longer if you had just checked. Reports older than three days are still asked about every quarter of an hour.
- A report that was deleted says "Deleted" and not "No longer kept".
- **Google Drive sync, built and hidden:** devices can meet in a hidden folder of the student's own Drive, sealed, and let each other in by comparing six digits (`docs/device-ring.md`). It is on no screen until there is a Google Cloud project, and never in the store's copy. New optional permission `identity`, asked for only when it is used. Moving to another Google account, and a new recovery code whenever a device is removed.
- **Recently deleted**, next to Bookmarks and Notes: tasks and events you deleted in the last 60 days, to put back.
- **Notes, bookmarks and GPA setup** (level, credits, what counts) are the same on your devices when you sync. Grades you typed in stay where they are.
- A note can be longer, up to 18,000 characters.
- **Letting a device in, easier:** every open device asks "Is this you?" with the number, this browser too, on any page. One press is enough when the new one is empty. Settings says which account is which. Still hidden with the rest of Google Drive.
- **Google Calendar, built and hidden:** your events beside your classes and deadlines, read only, with a sign-in of its own. It is on no screen until the Google project may ask for calendars.
- **Your schoolwork in Google Calendar, built and hidden:** into a calendar of its own, which Nexus makes, with another sign-in. You choose the courses and kinds. Nothing else in your calendars is touched (`docs/calendar.md`).
- **Grade history on your other devices:** while you share grades, the whole history goes to them, so it's still there if this computer is gone. What they have comes here too. Still hidden with Google Drive.
- **Community, built and hidden:** themes from other students in Studio (search, styles, seen large and on your own page before you take one), publishing yours without an account, and school schedules others already typed in. Nothing of it shows without a service, and never in the store's copy (`docs/community.md`).
- **Using a school's schedule again** replaces the one you have only if it's for the same school year, and says so first. Your classes, rooms and your own days off stay. Another year goes beside it. Still hidden with Community.
- **Safer in rare moments, still hidden:** two devices that change the keys or add a school at the same time lose nothing, and turning the Google calendar off in the middle of writing puts nothing back.
- The grade line in Nexus Desk no longer mixes the course's total with a single period.

## 1.5.0, seventh release candidate, 2027-01-01 (not published)

From commit `5d77976`, in `beta-builds/2027-01-01-5d77976/`. It replaces the sixth, which the owner took back from the store's review.
- `Nexus-for-School-1.5.0-store.zip`, for the store: 14,611,439 bytes, SHA-256 `7772994945944bec6dc22cb13025f1f4bdb191f311cd274a669a4e27823794a0`
- `Nexus-Extension-1.5.0-beta.zip`, for testers: 14,624,143 bytes, SHA-256 `8623a7584b8f486cd685b2f19b33e51b723d1b93b044eda48ad95cadc0c4b5d8`

Checked: all eight suites (1,924), and on the packages in a real Chrome the upgrade from `2026-12-31-a2a2262` (39), beta to store (19), the first run (23), encryption (36), a hostile page and two students (62) and feedback to the dashboard (74).

- **Private themes:** the folder `own/` may hold themes beside its covers (`docs/own-covers.md`). They stand first in Studio › Themes, and in the popup. No package has the folder, so nobody else sees a difference.
- **Schoology's top bar has a color of its own** (Studio › Colors › Top bar, `topBar`). Without one it goes with the side bar.
- **A white school bar** is recognized as the bar. It was taken for a card: it wore the Cards color and kept dark icons on dark.
- **Schoology's own pages:** the sheet a whole page is written on, and the strip at its foot, wear the background. Only what is smaller is a card.
- **Nexus's own pages** do the same: the calendar, the grade chart, GPA, Insights, What-if, a course's header and the bookmark form stand on the background. The Cards color is for single things: work, covers, events, fields and menus. Cards you made see-through make these see-through too.
- **The foot of Schoology's pages** (language, Support, Privacy, Terms) is plain words again and not a row of cards, and the frame around a page is gone.
- **Dark icons on Schoology's bar** (search, apps, calendar, mail, bell) are light on a dark bar. They point at a drawing kept once for the page, and the rule for them never reached it.
- **Studio shows the top bar** over your page, and a press on it opens Colors. Its buttons have no boxes any more, and icons whose drawing comes late are light on a dark bar.

## 1.5.0, sixth release candidate of 2026-12-31: the independent review's findings (not submitted, not published)

From commit `a2a2262`, in `beta-builds/2026-12-31-a2a2262/`. It replaces the fifth candidate.
- `Nexus-for-School-1.5.0-store.zip`, for the store: 14,609,088 bytes, SHA-256 `df7a128ec8d34e14232d6ed0bca12490630e445b1a7454f7b044314232e40de5`
- `Nexus-Extension-1.5.0-beta.zip`, for testers: 14,621,753 bytes, SHA-256 `01d91b1a958f1bb45667ff3fbea2b426352c59811eabbf44abac64c2faa66bea`

Checked: the page suite (193), the interface (394), core (626), sync (285), the service (113); in a real Chrome a whole visit (65), the first run (23), parts of the page (27), a hostile page and two students (62), encryption (36), feedback from both forms to the dashboard (74), beta to store (19) and the upgrade from `2026-12-31-cc48c5b` with every value compared (39). The store package itself also sent two invented reports to the real service; both were found and deleted again.

- **The feedback you sent** is encrypted in every build, with its answers and the codes that delete it. Older lists are taken over whole.
- **No report is dropped from the list** any more, however long it is; the oldest go after two years, when the service has deleted them too. Two things at once no longer lose one of them.
- **A code** comes with a report Nexus cannot keep in your list. With it you see the answer or delete the report on the website.
- **The first screen, Settings and the store page** name the list of Schoology pages you opened last.
- **Studio is light or dark with your theme**, or always the one you choose.

## 1.5.0, fifth release candidate of 2026-12-31: answers on Home, whole sets of covers (not submitted, not published)

From commit `cc48c5b`, in `beta-builds/2026-12-31-cc48c5b/`. It replaces the fourth candidate.
- `Nexus-for-School-1.5.0-store.zip`, for the store: 14,605,467 bytes, SHA-256 `042c30d6cc5de3ccf7949791097431c6e7bb5f43c766808f57326d5d7b4c0d50`
- `Nexus-Extension-1.5.0-beta.zip`, for testers: 14,618,140 bytes, SHA-256 `50e869cad780fc8e2261c9c807b9f118954bc53a700f6ffbe2b7c6458945a81d`

Checked: the page suite (193), the interface (394) and themes (178); in a real Chrome a whole visit (65), a hostile page and two students (62), feedback from both forms to the dashboard (66), and the upgrade from `2026-12-31-e68d00a` with every value compared (39). The other suites were not run again.

- **An answer to your feedback** stands at the top of Home until you press Got it.
- **A set of covers** chosen for all classes dresses every one of them in one press. Their own covers can be put back, and pictures you uploaded stay under Yours.
- **Home and Courses** fill a wide window, or a page zoomed far out. Pictures grow with it.
- **Cancel in Feedback** gives the side bar back at once; Check for answers works inside Schoology.

## 1.5.0, fourth release candidate of 2026-12-31: Feedback in the side bar (not submitted, not published)

From commit `e68d00a`, in `beta-builds/2026-12-31-e68d00a/`. It replaces the third candidate.
- `Nexus-for-School-1.5.0-store.zip`, for the store: 14,604,236 bytes, SHA-256 `ab52b46f3a14b55e187a9e6f5ec60f93c9b029f4d5ac47bbd0b7373ef814f5d1`
- `Nexus-Extension-1.5.0-beta.zip`, for testers: 14,616,909 bytes, SHA-256 `7b2bce4db90bae338d29fcb0381bdd9a7105be4ab2209cc6698043779f2cfd52`

Checked: the page suite (193) and a whole visit in a real Chrome (64), on the beta. The other suites were not run again.

- **Feedback** is in the side bar, in the place of Original.
- **Show original Schoology** is in Settings, Appearance, and still in the popup and the search.

## 1.5.0, third release candidate of 2026-12-31: after an independent review (not submitted, not published)

From commit `5ea82ce`, in `beta-builds/2026-12-31-5ea82ce/`. It replaces the second candidate. Manifest key kept in the beta and absent in the store's. No new permission.
- `Nexus-for-School-1.5.0-store.zip`, for the store: 14,604,090 bytes, SHA-256 `afe72cf4d30399e1149e00859b4a74ed57f0c9dfe5b284c467578c95e957e48b`
- `Nexus-Extension-1.5.0-beta.zip`, for testers: 14,616,763 bytes, SHA-256 `603ab0a0aabca3a905341b0f0e27b3e25afddfea3b084240d24624cb5539431d`

Checked: all page suites (1,914 checks), the service (101), the website (29), feedback from both forms to the dashboard (64), and in a real Chrome a hostile page and two students (62 on each package), encryption and recovery (36), first start, backups, Home, a whole visit, the move from the beta, the upgrade from `2026-12-31-b44e0d3` with every value compared (39), grades, history, links, marks, schedule, calendar, gallery, accounts on this computer, and both exchanges with Nexus Desk. Not checked: Cloudflare itself, a real school's page or filter, the store's dashboard.

- **Stored data that cannot be opened** is never taken for empty and never written over. A page says what it is about; try again, or set it aside unchanged and go on.
- **Open Nexus pages follow the sign-in too.** When Schoology cannot say who is signed in, they are covered and save nothing. What you were writing waits there for you, and for nobody else.
- **Feedback takes words only,** no pictures. A message that could not be sent is still there when you come back, for 30 days. A whole school behind one connection has room.
- **An email address given with feedback** is deleted within 90 days.
- **A school network that blocks the service** is named as a likely reason.

## 1.5.0, second release candidate of 2026-12-31: feedback (not submitted, not published)

From commit `b44e0d3`, in `beta-builds/2026-12-31-b44e0d3/`. It replaces the first candidate. Manifest key kept in the beta and absent in the store's.
- `Nexus-for-School-1.5.0-store.zip`, for the store: 14,597,090 bytes, SHA-256 `f746c7754675bb50afa6cfe53912f9e4bbf47d9ef8a0176840900887185d8246`
- `Nexus-Extension-1.5.0-beta.zip`, for testers: 14,609,513 bytes, SHA-256 `f3496199c034e0acae5e5cf6442b5d80449a89b9b17670f37a62409aa7d6a305`

Checked: all page suites (1,914 checks), the service (91), feedback from both forms to the dashboard (54), and in a real Chrome the store's copy (boundary, encryption, first start, backups, Home, a whole visit, the move from the beta) and the beta (upgrade from `2026-12-31-7a4b1ae` with every value compared, boundary, grades, history, links, marks, schedule, calendar, gallery, accounts on this computer, both exchanges with Nexus Desk). Not checked: Cloudflare itself, a real school's page, the store's dashboard.
**Its feedback needs the service, which is not deployed:** until then Send says that Nexus could not be reached and keeps what was written.

- **Send feedback** from Settings › About and feedback, the toolbar menu, or a screen that failed. The form shows everything that goes along; pictures, an email address and the set-up each need a tick. The answer comes to the same place, when the student asks for it.
- **The store's copy encrypts** what it keeps in the browser. The betas do not.
- **Who is signed in** is told apart more strictly when accounts change or the school does not answer.
- **Permissions:** none new. The store's copy may connect to one address of ours, for feedback.

## 1.5.0, release candidate of 2026-12-31: Nexus for School (not submitted, not published)

From commit `7a4b1ae`, in `beta-builds/2026-12-31-7a4b1ae/`. Same source, manifest key kept in the beta and absent in the store's.
- `Nexus-for-School-1.5.0-store.zip`, for the store: 14,589,288 bytes, SHA-256 `0bb94cb8127f26fe23d580fa4e5ce7f9066a2d610dd002aaef545630c1cf5667`
- `Nexus-Extension-1.5.0-beta.zip`, for testers: 14,601,555 bytes, SHA-256 `1460ae1bb84861e8ce337a0570f0da0cf194c95fe0282b31427d50b81dcbaa2a`

Checked: all page suites (`sync` 285, `core` 626, `ui` 394, `page` 193, `look` 178, `schedule` 122, `parser` 67, `cal` 49). On the store's package in a real Chrome: a hostile page and two students (43), first start (23), backups (12), arranging Home (21), a whole visit (63), and the move from the beta `2026-12-31-e62f9ff` with every value compared (19). On the beta: the upgrade from the same package (39), the boundary (43), grades, history, links, and the service on this computer (40). The website and its demo (25). Not checked: a real school's page, the store's dashboard, upgrades from older packages, Desk and the phone.

- **Its name is Nexus for School.** The beta says "Nexus for School (beta)" in Chrome. Inside it is still Nexus.
- **Who is signed in** is believed for a few minutes only and then asked again. Until the school has said it, Nexus shows and changes nothing, and tries again by itself.
- **The store's copy** comes from the same source without what is not open yet: Nexus Desk, Community, accounts, a service. It asks for less: no word to other programs, and connections to schoology.com only.
- **From a beta to the store's copy** by one backup: `store/migration.md`. The beta keeps everything until the student removes it.
- **About** says that Nexus is independent of Schoology and PowerSchool.

## 1.5.0, fourth build of 2026-12-31: security (private beta, not released)

Package: `beta-builds/2026-12-31-e62f9ff/Nexus-Extension-1.5.0-beta.zip` from commit `e62f9ff`, 14,598,525 bytes,
SHA-256 `0fc1d03f9df0cf4fe5734e82d640ef20ab746ee023a603550db812340fe07839`. Manifest key kept, no new permission. Not published or distributed.
Checked: all page suites, the real Chrome scripts for the boundary, accounts, backups, first start, grades, history, schedule, calendar, gallery, marks, links and both exchanges with Desk, 1,398 controls pressed with nothing newly broken, and the upgrade from `2026-12-31-cb2b7fe` with every value compared. Not checked: a real school's page, upgrades from older packages, the speed scripts.
It replaced every earlier one. The look is the same.

- **Your work stays out of the school's page.** On Schoology, Nexus's screens, search and notes are a part of the browser that the page cannot look into.
- **Whose account it is** is asked of the school itself. When that is not certain, Nexus shows nothing and changes nothing. Signing out closes Nexus in every open tab, also in ones left open.
- **Backups can be locked with a password.** Without one the screen says that anybody with the file can read it. Older backups open as before.
- **The keys of a Nexus account** (not open to anybody yet) are kept apart from everything else. Letting a device in, taking one off, new keys and deleting the account ask for the recovery code. A lost device: Change the keys.
- **Feedback** takes out codes, keys and private addresses before anything leaves, and shows what goes along by itself.
- **Questions such as "Delete this?"** on Schoology's page are Nexus's own.

## 1.5.0, third build of 2026-12-31: motion, theme colors, one way in (private beta, not released)

Package: `beta-builds/2026-12-31-cb2b7fe/Nexus-Extension-1.5.0-beta.zip` from commit `cb2b7fe`, 14,578,702 bytes,
SHA-256 `1b5af9c53570ba81b5056ada0bafb1c456ad0e63e775a56ca753665b9d2d1195`. Manifest key kept, no new permission. Not published or distributed.
Checked: the page suites `ui`, `core`, `page` and `look`, two real Chrome scripts (`parts`, `marks`), the upgrade from `2026-12-31-e8229a3`, and what the moving covers cost. Not checked: the other Chrome scripts and older upgrades, a real school's page.

Asked for by the owner: a last polish before the package. Same layout, more life in small things.

- **No floating button beside the side bar.** What it could do with a page (bookmark, mark done, star, note, hide grades, recent pages, look) is in the bar under This page. Classic and Enhanced have no bar and keep the button; Original keeps its way back.
- **What-if on Schoology's report** uses the course names Home uses, without codes or "Course" behind them. Two courses of one name show their section. Which course it is still comes from the report's own number.
- **Small animations,** all under 0.3 seconds, none of them waited for: the chosen place slides in the side bar and in tabs, a finished task leaves its list, a what-if grade rolls up or down, one theme runs into the next, dropdowns and icons answer. None with reduced motion or paused artwork.
- **Class colors that match the theme,** for classes without a color of their own. A picked color never changes. Off in the ⋯ menu of Courses: Colors that match the theme.
- **Grade badges** wear the theme's surface with a little of the class's color, instead of white on every theme.
- **Schoology's top bar** is one frame with the side bar: same color and type, no line beneath, the page set into it with a rounded corner. Its links are untouched, and Schoology's own bar can still be chosen.
- **GPA card:** one poster, with number, count of classes and rings, instead of a cover over an empty half.

## 1.5.0, second build of 2026-12-31: One valley, and the what-if back (private beta, not released)

Package: `beta-builds/2026-12-31-e8229a3/Nexus-Extension-1.5.0-beta.zip` from commit `e8229a3`, 14,574,353 bytes,
SHA-256 `d247c2eb5f53b90d8e0fc4e30cf5a0c8e4f4af6f54c69657a8de90c7a2b6c362`. Manifest key kept, no new permission. Not published or distributed.
Checked: the page suites `ui`, `core`, `page` and `look`, the upgrade from `2026-12-31-3b455f2`, and what the moving covers cost. Not checked: the other Chrome scripts and older upgrades, a real school's page.

Asked for by the owner: the what-if panel in Grades instead of the progress column, less empty space atop Home, covers that belong together, and a page that feels alive.

- **Grades, Courses:** scores are typed over where they stand, and the what-if beside them follows every key: the grade it would come to, the difference, categories before and after, each change with Undo. Made-up scores, a needed score, whole categories and saved what-ifs are in the same panel. The progress column no longer stands in Grades.
- **Home:** date and last check share one line above the headline, and the side column begins beside it. On a break the schedule is one line and the break's days; the next school day's classes open from its name.
- **Covers:** a new original collection, One valley: eight scenes of the same hills, drawn by code in the theme's own colors. Plain themes (Nexus, Midnight, Ocean, Forest and others) and themes a student made wear it. Chosen covers and themes with a collection of their own are untouched; Deep space and the others can still be chosen. The apps have no films of it yet and keep the covers they had.
- **Atmosphere:** a soft light in the theme's color over Home, parts that settle in once when a screen is opened, rings that fill the first time, a card's shadow in its class's color, resting rings and one short line where nothing is due. None of it moves with reduced motion or paused artwork.
- **Fixed:** the GPA card lost its rings in the Midnight and other skins.

## 1.5.0, build of 2026-12-31: less text, more color (private beta, not released)

Package: `beta-builds/2026-12-31-3b455f2/Nexus-Extension-1.5.0-beta.zip` from commit `3b455f2`, 14,564,013 bytes,
SHA-256 `096480b9cd41e17f95b4ebd98f8f47aa3d3c676ee0fef5da3b67010f7e38e886`. Manifest key kept, no new permission. Not published or distributed.
Checked: the page suites `ui`, `core`, `page` and `look`, and the upgrade from `2026-12-30-f48a581`. Not checked: the other Chrome scripts and older upgrades, a real school's page.

Asked for by the owner: too much text everywhere, "what happened to the bar on the right?", the GPA as a card, and the fun back.

- **Home:** the sentence about your day is the headline, the date stands above it. A class is known by its color: name, tick, count. The next thing on a card can be ticked off right there, the grade sits on the cover, and Materials, Work and Grades are icons with this week's count.
- **GPA card:** one number on rings in your classes' colors, first or last among the courses, off until chosen (Grades, or the ⋯ menu of Courses). Hidden grades hide it. Pressing it opens the GPA tab.
- **The side column** (progress, to-do, grades) stands beside Courses, Assignments, Grades, Search and Bookmarks too; it was only ever on Home. An arrow folds it, a switch in Side column keeps it to Home.
- **Dropdowns** for what is only sometimes needed: a class's categories and scores, what-ifs, weighting, history, an assignment's details and note, days of work, and the parts of Settings. They stay as you left them.
- **Fixed:** the side bar kept Home lit after going to another screen.

## 1.5.0, late build of 2026-12-30: Floating World, tasks that travel, the optional service prepared (private beta, not released)

Package: `beta-builds/2026-12-30-f48a581/Nexus-Extension-1.5.0-beta.zip` from commit `f48a581`, 14,559,634 bytes,
SHA-256 `fbbdb38e405cb4e3b2c2d5cfcb3689bf4396eacbb1efed844a2944919b9cf588`. Manifest key kept, no new permission. Not published or distributed.
Two of the same evening, kept for the record: `2026-12-30-504ef79` (15,301,097 bytes, SHA-256 `b24eaf94b211122836ffa9dc1e1d54443596dbfca9941f57a3592415bf3f5b37`), without the cheaper covers, and `2026-12-30-8eec685` (15,300,888 bytes,
SHA-256 `b3517a8581995c2d198a7843ecf6deca5c04718bf3bef633922a053d911553ca`), also without the look for news when Nexus is opened.
Checked: upgrades from all 45 earlier packages with a complete backup restored into a clean profile, eleven real Chrome scripts, the eight page suites (1,881 checks). Not checked: a real school's page, the owner's own Chrome and data.
3 MB more than before: the films of the eight prints.

- **Covers:** the collection Floating World, eight moving woodblock prints by Hokusai and Hiroshige, with the themes Floating World and Moonlit Road. Sources and rights: `docs/artwork-sources.md`.
- **Fixed:** the collections "Gardens" and Nocturne's night gardens had the same name inside, so Gardens, Hanami, Forest, Rose and others wore Nocturne's pictures. Covers a student chose were never touched. Saved looks made from Nocturne keep Nocturne's pictures.
- **Fixed:** with seven courses or more, the moving painted covers took three times the processor time of six. Seven now take 8 % of one core instead of 22 to 28; at most eight play at once.
- **The student's own tasks** are shared with Nexus Desk and through it with the phone (sharing protocol 4): new, changed, done and deleted, both ways, with repeats and what Desk alone knows kept. They were kept in this browser only.
- **Prepared and shown nowhere:** the optional Nexus account with sealed sharing, feedback with pictures, themes and school schedules by others, notices. All of it waits for an address in `NexusService.BASE`, which is empty, and `check.sh` refuses an address
  before the agreement's text says so.
- New stored data (`nx:account`, `nx:feedback`, `nx:service`): the account's key is deliberately not in backups; feedback receipts are only good for asking after a report.

## 1.5.0, build of 2026-12-30: progress, tasks, Studio only (private beta, not released)

Package: `beta-builds/2026-12-30-91a7518/Nexus-Extension-1.5.0-beta.zip` from commit `91a7518`, 11,248,674 bytes,
SHA-256 `dc6850b1b0196ca68966cf74efa3d88a543f6f676c5050bb1dbbf370c087bddb`. Manifest key kept, no new permission. Not published or distributed.
Checked on it: upgrades from all 42 earlier packages, a real Reload over 1.7.0, `parts.py`, the page suites on GitHub's server.

An earlier build of the same evening, with one fault: the confetti for a hand-in could be lost when Home was drawn twice in a row, as on a slow computer.
Package: `beta-builds/2026-12-30-5c329a5/Nexus-Extension-1.5.0-beta.zip` from commit `5c329a5`, 11,248,666 bytes,
SHA-256 `04f4ef7c9b5ff6a5af8744c5f7fe31fde6be917c7f7d22cef371a5de9c6968df`. Manifest key kept, no new permission. Not published or distributed.
Checked (on `4c72c7c`, the same files but for the build stamp): upgrades from all 41 earlier packages, a real Reload over 1.7.0, `audit.py` drawing (1,276 screens, 0 findings). Just before, without the last color change: the eight page suites (1,873 checks), eleven real Chrome scripts, 1,193 controls pressed.
Not checked: the Desk scripts, a real school's page, the owner's own Chrome and data.

The number stays 1.5.0 until the owner approves a public release (`docs/versioning.md`); date and commit tell builds apart, and Settings, About shows them.
1.5.0 is newer than 1.7.0. The numbers were counted again in `40842d6`, without any other change; that commit has no package of its own.

- **Progress on Home:** a ring for each class, one inside the other, with percent and count in the middle; circle, half or off; a week, two weeks or a month, and the arrows go to other periods. The look follows BetterCampus at the owner's
  wish (2026-12-30); code, icons and drawing are ours. Schoology's hand-ins and the student's own marks both count and are told apart when pointed at. Work Schoology calls Missing never counts as done, whatever was ticked.
- **Confetti**, a switch of its own: a little for one thing, more when a period is finished. Only when work is ticked here, or when Nexus saw a drop box empty before and filled after. Not on a refresh, a first reading, a sync, an Undo or a second tick. None with reduced motion.
- **To-do list:** cards with the class's color, groups that fold, a Done tab. **Add task:** the student's own tasks, with class, day and time; new stored data (`tasks`), in the backup and restore. They stay in this browser: Desk and Mobile do not know them yet.
- **The right column is made of parts** that stand, move and hide alone: Progress, To-do list, Upcoming deadlines (7 or 14 days, strip or list), Grades, Recent feedback, GPA. Recent feedback shows new grades and corrections; Nexus does not read teachers' written comments.
- **Customize opens Studio**, everywhere; the drawer is gone. Leaving goes back to the page it was opened from.
- **Cover collections:** choosing one seemed to do nothing when every class had a cover of its own (older versions had stored automatic covers as if chosen). Covers now says so and offers to use the collection for every class, with a way back. An uploaded picture that is replaced is kept under Your pictures; before, its file was deleted.

## 1.7.0, 2026-12-30 (manifest 1.12.0), beta package for private testing, not released

Package: `beta-builds/Nexus-Extension-1.7.0-beta.zip` from commit `eda002b`, 11,231,418 bytes,
SHA-256 `320a055b1185bc132a60735efc8e952a8817a89cb4b79956483ba203eb33d417`. Every file is the commit's. Manifest key kept, no new permission. Not published or distributed.
Checked on that commit: the eight page suites (1,828 checks), `audit.py` (1,276 screens, 1,177 controls pressed, 0 findings), eleven real Chrome scripts, upgrades from all 40 earlier betas with a complete backup restored into a clean profile, 0 failures. Not checked: the Desk scripts, a real school's page, the owner's own Chrome and data.

A refinement of 1.6, nothing rebuilt (owner's brief).

- **Studio has room.** In Themes the gallery takes the whole column; saving, sharing, changes, what to keep and earlier looks fold behind Save or share. The column grows with the window. Descriptions have two lines, collections are chosen from a list and no longer run off the edge, subjects have signs, what is chosen carries a tick.
- **Customizing by pointing:** a part of the page says its name under the pointer, and a line says that it can be pressed.
- **Surprise me** stands with the themes and stays in narrow windows, where Studio used to hide it.
- **Finishing work** (a tester's wish): the control was there, a plain ring with its Undo at the foot of the list, often out of sight. Now a tick shows in the ring when the row is pointed at, the rows below slide up, and a message in sight offers Undo and says that nothing was sent to Schoology. The same on course cards and in Assignments. Marked done lists the latest first, and past work for a week.
- **Assignments, Check status:** Mark all done, for past work Schoology never confirmed, with one Undo.
- **Long names:** two lines on a card, one line in the to-do list, whole when pointed at. The day stays beside the course.
- Grades, Overview: names and grades stand closer together. Empty lists in Assignments say what is empty. The ⋯ of a part and Add bookmark are easier to see.
- **Covers gallery:** pointing at a collection plays one picture, not three (`docs/performance.md`).

## 1.6.1, 2026-12-30 (manifest 1.11.1), beta package for private testing, not released

Package: `beta-builds/Nexus-Extension-1.6.1-beta.zip` from commit `268735e`, 11,228,699 bytes,
SHA-256 `ddd6980893dda9fd31f01d955090eed81e04fd977981fdeda33c1d04b33e67dd`. Every file is the commit's. Manifest key kept, no new permission. Not published or distributed.
Checked: the eight page suites (1,822 checks), five real Chrome scripts (run, parts, gallery, first_run, backup), upgrades from all 39 earlier betas. The one from 1.6.0 failed first: the test expected the
conversion meant for older settings; the stored values were unchanged. Test corrected, that one and two older ones run again. Not run again since 1.6.0: `audit.py`, the Desk scripts, speed. Not seen: a real school's page.

- **The side bar no longer covers Studio** on Schoology's page. It hid the list of subjects and part of the options (reported by the owner). Schoology's page is a layer of its own, and everything of Nexus but the bar stands
  inside it, so nothing there could rise above the bar. The bar now leaves while Studio is open.
- **Two more of the same kind:** the shade of a dialog lies over the bar, and with the bar hidden its Menu button leaves the drawer's corner.
- "Surprise me" stays on one line in a narrow window.
- Tests: the invented pages are layered like Schoology's, and 17 checks ask, pixel by pixel, whether the bar lies on anything of the drawer, Studio or a dialog. Against 1.6.0 they fail.

## 1.6.0, 2026-12-30 (manifest 1.11.0), beta package for private testing, not released

Package: `beta-builds/Nexus-Extension-1.6.0-beta.zip` from commit `2e8ef98`, 11,228,359 bytes,
SHA-256 `2ad0c03c2efd40b500c659ae4403370680ca442366407d72a9b3c2ddc4d0400b`. Every file is the commit's. Manifest key kept, no new permission. Not published or distributed.
Checked on that commit: the eight page suites (1,805 checks), `audit.py` (1,276 screens in 55 themes, 1,160 controls pressed, 0 findings), fourteen real Chrome scripts, three of them with
a Release build of Desk 1.5.0. Upgrades from all 38 earlier betas with this package, 0 failures, each with a complete backup restored into a clean profile. Speed: `docs/performance.md`.
`parity.py`: 27 names of controls changed or not met by its walk, no function gone (`parity-1.6.0.md`). Not checked: the owner's own Chrome and data, a real school's pages, battery, a slow computer, students other than the owner.

**Why:** 1.5.0 looked right and was rigid. A student could dress Nexus but not arrange it: the parts of Home were on or off, the side bar was fixed, and
customizing was sorted by property and not by the place one was looking at. The principles this answers to are now in `DESIGN.md`.

- **Home is arranged by the student.** Six parts (today's schedule, courses, to-do, next 7 days, grades, GPA) stand across the top, in the main column or at the side, in any order, by menu, by list or by dragging. A small ⋯ beside each holds its options, where it can go, and Hide, with Undo in the message. An empty Home says how to bring the parts back.
- **More to choose, out of the way until wanted:** courses as cards or as a list, what stands under a course's name, a narrow or wide side column, the length and grouping of the to-do list and whether it shows overdue, later and finished work, and which buttons stand beside the date.
- **Recommended, Simple and Planner** are three Homes to start from, also in the welcome tour. Choosing one never touches the theme.
- **The side bar is in the student's order.** Places can be put under More; Home, Settings, Customize and Original always stay. Course shortcuts: none, pinned or all. Standard or tight spacing.
- **Studio** is the Customize drawer grown to the whole window: subjects, options and the real page side by side, five screens to look at, whole page or actual size, before and after. The same draft goes back and forth between the two sizes, and nothing is kept until Done.
- **Pressing a part of the page opens that part's options.**
- **Changing one's mind:** each change to a theme can be undone by itself, "Keep when I change theme" carries fonts, colors or covers along, and the last eight looks are kept.
- **Theme files say where they come from** (maker, original, terms, version), and one that needs a newer Nexus is refused with that sentence. Format and the interfaces of a later gallery: `docs/theme-format.md`. No server, no request.
- Settings: lists are no longer as wide as the window; Workspace has the same lists as Customize.

Fixed on the way:

- Customize, Cards, Material did nothing in 1.5.0: the choice was dropped before it was used.
- Hiding "Next 7 days" also hid today's schedule. They are two switches now; whoever had hidden both still sees neither.
- With many course shortcuts or a low window, Customize and Settings were pushed out of the bar.

Data: settings gain a few fields; the step from any earlier version is done once and changes nothing a student chose. All of it is in the complete backup. After a restore, the look worn before it is among the earlier looks.

Also in this version, from the owner's first use of 1.5.0:

- **The Customize drawer stands beside the side bar.** On Schoology's own page its left edge, with the Themes tab, was under the bar. The bar's width is now said once (`--nx-rail-at`) and used by both.
- **It stays closed once closed.** The address kept asking for it, so nearly any press opened it again. It also no longer follows to another page unless something in it is not kept yet.
- **Pointing at a theme no longer changes the page; pressing it does.** A theme with a wider side bar moved the drawer from under the pointer, the preview ended, the drawer came back, and so on: violent flicker over Stained glass.
- **The interface is a size smaller:** text 13 px instead of 14 and spacing a tenth tighter at the standard settings, a tighter drawer with ten themes in sight instead of eight. Text size, density and page size work as before, from this new middle.
- "Export" and "Import" instead of the browser's own "Choose File, No file chosen".

Performance, measured before and after ([docs/performance.md](../docs/performance.md)):

- **Living covers take half the processor time.** Each picture is drawn as often as it visibly changes (16 or 8 times a second, measured for all 48), all at the same moments, and no frame is asked for in between.
- **Gallery pictures in the drawer play under the pointer or on focus**, instead of up to forty at once; covers wholly behind the drawer wait.
- **Settings opens at once:** the pictures of the themes are drawn one after another once the page stands.
- **Less memory:** finished parts of pictures are kept up to 48 MB instead of 110, dropped after a minute in a hidden tab, and the drawer's own pictures half a minute after it closes.

## 1.5.0, 2026-12-30 (manifest 1.10.0), beta package for private testing, not released

Package: `beta-builds/Nexus-Extension-1.5.0-beta.zip` from commit `aeba5d8`, 11,211,726 bytes,
SHA-256 `44984c615b767873323d4e9a6442b395d71dc0538defcb5f5f2a5a99cf9a023c`. Every file is the commit's. Manifest key kept, no new permission. Not published or distributed.
Checked: the eight page suites (1,764 checks), `audit.py` (1,102 screens in 55 themes, 637 controls pressed, 0 findings), all fifteen real Chrome scripts,
three of them with a Release build of Desk 1.5.0. Upgrades from all 37 earlier betas, 0 failures, each with a complete backup restored into a clean profile; those ran one commit earlier, and after the frame rate of the artwork was lowered
again from 1.4.20 and 1.4.50. An open Home in a living theme takes 27 to 37 % of one core of a MacBook Air, in a film theme 23, with animation off 4. Not run: the owner's own Chrome, a real school's pages, battery over a school day.

- **The approved design on every page:** Home, Courses, Assignments, Calendar, Grades, Search, Bookmarks, Settings, the first run, the popup, and Schoology's own pages. Lighter type, few boxes, names under the covers.
- **Home says what is what:** "Today's schedule" above the line of the school day; "To do" with round ticks, stars, prioritized and overdue work and own tasks, and the week above it. The list can stand right, left, first or below.
- **Customize** is a drawer under the page with nine parts: Themes, Colors, Fonts, Covers, Backgrounds, Cards, Navigation, Layout, Motion. Pointing at a theme shows it on the whole dashboard; undo, redo, surprise me, cancel and save.
- **Six themes with living artwork**, 48 pictures drawn by the browser, no film files: Pop-up, Nocturne, Marbled, and new Overprint, Observatory and Stained Glass. They play while in sight; a pause button, speed, "when pointed at", "never" and Reduce Motion stop or slow them.
- **The theme browser** shows pictures first, with search, filters and favorites, and loads as it is scrolled. It can take a second source of themes later; there is no server and nothing is fetched.
- **Everything 1.4.50 could do is kept:** `docs/parity-1.5.0.md`, checked with the new `tests/e2e/parity.py`. Renamed: Make it yours is Customize, worlds are themes. An upgraded install keeps its theme, covers, layout and all data.
- Fixed on the way: Grades could not be moved above the week; pressed buttons in Retro were hard to read; the cover editor showed animated covers as still.
- Known: Desk and the phone do not know the six living themes and show Light in their place; the choice itself is not lost.

## 1.4.50, 2026-12-29 (manifest 1.9.50), beta package, not released

Package: `beta-builds/Nexus-Extension-1.4.50-beta.zip` from commit `0b9c9e3`, 11,136,839 bytes (7.4 MB before: typefaces, new artwork, small copies of the films),
SHA-256 `fe16fc96f730c590f0783cf8ef11f46eaad18bfbaee85345c856b962fa6ad6d6`. Every file is the commit's. Manifest key kept, no new permission; the packaged typefaces are readable for Schoology pages like the pictures. Not published or distributed.
Checked: the eight page suites (1,744 checks), `audit.py` (988 screens in 49 themes, 628 controls pressed, 0 findings), all fourteen real Chrome scripts, three of them with a Release build of Desk 1.5.0 (70), upgrades from all 36 earlier betas, 0 failures. Not run: the owner's own Chrome.

- **Worlds.** A theme has its own pictures, typeface, shapes and material. Every course wears a different picture of it; another world brings others; a cover the student chose stays. New: After Hours, a pixel city at night with six pictures of its own.
- **Make it yours**, beside the page and not in Settings: worlds, covers, colour, type, shape, layout, backdrop, each seen on one's own Home at once, with Undo, Redo, Shuffle, Discard and Save.
- **Home** opens with one honest sentence about today, then the day, the courses and what is due.
- **Course pictures play while they are in sight**; Reduce Motion, "When pointed at" and "Never" are kept. Card-sized copies of the films: the default Home takes 346 MB in Chrome where the large ones took 591.
- **First run** shows six worlds to pick from and says what is read, and that grade history begins with the agreement and where to stop it. Sending grades to other devices stays a question of its own, off.
- **Grade history** in steps, dotted to the last time it was checked, with a range, the course's colour and a word when there is only one reading.
- **Schoology's own pages:** the top bar takes the world's navigation colours (its words were nearly invisible in some), labels in grey-blue are readable on dark.
- **Backgrounds** no longer come with a theme; they are a switch.
- **Each device its own look**, theme and course pictures apart (Settings, Appearance, with Nexus Desk connected).
- **A new mark**, the same in every product.
- Kept: Classic, Enhanced, Redesigned and the original page; every theme, saved theme and choice of the student's.

## 1.4.20, 2026-12-29 (manifest 1.9.27), beta package, not released

Package: `beta-builds/Nexus-Extension-1.4.20-beta.zip` from commit `9286f80`, 7,411,960 bytes,
SHA-256 `07545f97588007a2b9673aa5fc675bc169b22938dfd391e12f685d7a3c0b761b`. Every file is the commit's. Manifest key kept, no new permission. Not published or distributed.
On these files: the suite (1,714 checks), `audit.py` (969 screens, 635 controls pressed, 0 findings), all fourteen real Chrome scripts, three of them with a Release build of Desk 1.5.0 (68), and upgrades from all 35 earlier betas, 0 failures. Not run: the owner's own Chrome.

- **What is typed into the school schedule is kept again.** In Settings opened on Schoology's own page, a class's name, room and colour, the schedule's name, its dates and the rule for days off were lost without a word in 1.4.18 and 1.4.19: the change waits for storage, and by then the browser had let go of the field. The extension's own page was not affected, which is why its test passed. `schedule_edit.py` now does the same on Schoology's page, and a static check refuses that way of writing it.
- In the welcome, in Settings and in the backup's questions, a choice stands beside its words. Longer words had pushed the round buttons onto a line of their own, in the middle. Seen when the second step of the welcome was looked at with and without Schoology Plus.

## 1.4.19, 2026-12-29 (manifest 1.9.26), beta package, not released

Package: `beta-builds/Nexus-Extension-1.4.19-beta.zip` from commit `a902fe3`, 7,411,885 bytes,
SHA-256 `d25069e988e4c426883f67520eb5d7cd92e24b8ece1b821ec47e3dac8f3f4c55`. Manifest key kept, no new permission. Not published or distributed.
On these files: the suite (1,711 checks), all fourteen real Chrome scripts, three of them with a Release build of Desk from the same source, upgrades from all 34 earlier betas and over itself, 0 failures. Not run: `audit.py`; the owner's own Chrome.

From testers' first days with it:

- **Hide grades.** An eye on Home and on Grades (also in the Nexus menu, the toolbar popup, Appearance and Search) covers every grade and GPA in Nexus until it is pressed again, in every open tab and after a restart. Grades are still read, history goes on, and what is shared with Desk does not change. Notifications leave values out while it is on. Schoology's own pages show what Schoology shows.
- **Grades on course cards** can be left out by themselves, in Settings, Workspace, Grade privacy.
- **Home's panels can be moved,** up, down and to the other column, in Settings, Workspace, beside the switches that already hid them. Each layout has places of its own; "Standard places" puts them back.
- **Prioritized.** A star on every assignment row, on an assignment's page and in Search. Starred work leads To do, Assignments and its course's card, once, with its date and Overdue as before, and leaves when it is done or handed in. The star is in backups and goes to the linked apps with the done mark (`docs/sync.md`, field `star`).
- **Schoology Plus:** when it is on as well, Nexus says so once on the page, in the welcome and in the popup, with where to turn it off. It asks for no new permission and switches nothing off. The install instructions begin with it.
- "Original" in the side rail has another icon, so the eye means one thing.
- The UPrep preset no longer guesses at a day of the January intensive: January 4 to 22 has its name and no classes.
- Checked by `tests/e2e/marks.py` in a real Chrome.

## 1.4.18, 2026-12-29 (manifest 1.9.25), beta package, not released

Package: `beta-builds/Nexus-Extension-1.4.18-beta.zip` from commit `3f5f313`, 7,406,939 bytes,
SHA-256 `b67694e70f5d42046ae7bf164c1504a9480f35e6c8dc8c70bd901b04969bcf7f`. Manifest key kept. Not published or distributed.
On these files: the suite (1,688 checks), all thirteen real Chrome scripts, three of them with Desk build 66, upgrades from all 33 earlier betas and over itself, 0 failures. Not run: `audit.py`; the owner's own Chrome.

Setting up a school schedule (Settings, School schedule), from the owner's use of it:

- **Classes are chosen from a list** of the student's courses, names typed before, or "Type a name…". A chosen course is linked: Home, Calendar and the schedule show its present name and colour, and a colour picked in the schedule is the course's. A name typed earlier becomes the course and keeps its room. The link is kept beside the schedule (`prefs.links` of the calendar, in backups), not sent to Nexus Desk.
- **Times are chosen from a list** in steps of five minutes; an end says how long that makes it. "Another time…" takes any minute. Moving a start moves the end with it.
- **Entries at the same time are marked,** with what overlaps and by how many minutes, and on the day's tab.
- **A school's timetable to start from:** UPrep, Upper or Middle School, for a new schedule or over an existing one (classes and days off stay). Days, bells and first day are from the school's website; last day, winter break and start of the second semester from a student. The January intensive is one class all day with lunch at the usual time, because its hours are not published. After June 2027 only days and bells are filled in.
- **A class keeps its colour when the next one is entered.** The page is not drawn again while someone types, and each change was made to the schedule on screen, so it undid the one before. Every change on this page is now made to the stored schedule, in turn.
- A class given another name keeps its colour and room; a new class gets a colour no other class has.
- **"Use these times on every day" copies the times, lunch and so on, and the periods carry on:** 1 2 3 4 5, then 6 7 1 2 3, then 4 5 6 7 1. A day with an order of its own keeps it. The question lists the result first.
- **Times say which class is in each period**, and another period can be chosen there.
- Checked by `tests/e2e/schedule_edit.py` in a real Chrome; it fails on 1.4.17. Stored data and what is shared are unchanged.

## 1.4.17, 2026-12-28 (manifest 1.9.24), beta package, not released

Package: `beta-builds/Nexus-Extension-1.4.17-beta.zip` from commit `60b8bca`, 7,401,575 bytes,
SHA-256 `795fd92083b32b2af7d91c44e3e7fea755aa1c206aacc0b15525876affb66726`. Manifest key kept. Not published or distributed.
On these files: the suite (1,668 checks), all twelve real Chrome scripts, three of them with Desk build 66, upgrades from all 32 earlier betas and over itself, `audit.py` (969 screens, 604 controls), 0 failures.

- **A course's grade page is shorter and does more.** A score without a maximum can be tried too (it said "needs a maximum"); buttons for scenarios appear once there is something to save; "What score do I need?" stands above the setup; how the course was matched moved into "How this course is graded".
- **Settings:** no double line under the tabs; two entries of General that only led to neighbouring tabs are gone; Data and privacy begins with what is kept, its explanation folds; the Nexus Desk tab has its heading above its text.
- The rail takes 52 instead of 84 points in a window under 760 wide, where it shows only icons.
- "World 1–1" is **Fox Run** and "Desktop ’95" is **Beige Box**. Their ids are the same, so saved themes, course pictures and shared looks stay. A test keeps the old ids working and the old names away.
- Moving pictures also rest when the page lies behind another tab of the iPhone app (`data-nexus-away`).
- **The suite's rare "did not finish" is explained.** Chrome's fast test clock runs out while a page waits for another thread; six of the eight pages now run in real time (`tests/page.py`), the two long ones fall back to it. Under load it failed 10 times in 24 before.
- Stored data and what is shared are unchanged.

## 1.4.16, 2026-12-28 (manifest 1.9.23), beta package, not released

Package: `beta-builds/Nexus-Extension-1.4.16-beta.zip` from commit `c1f802f`, 7,401,461 bytes,
SHA-256 `71107a2044205c3be1849a762b6db92a006a3acfcfe4b34e915d7ab6c55e8413`. Manifest key kept. Not published or distributed.
On these files: the suite (1,663 checks), all twelve real Chrome scripts, the three with Desk on its build 65, upgrades from all 31 earlier betas, 0 failures. `audit.py` (969 screens, 602 controls) ran before the last fix, which touches no screen.

- **An ordinary Schoology page carries about half of Nexus** (0.57 MB in 31 files, before 1.0 MB in 50). The workspace's screens are on Schoology's home page, the what-if panel on the grade report; elsewhere they are fetched from the extension itself when something
  first needs them (Appearance, the palette). Work Nexus adds to a page, on a processor slowed six times: an assignment 170 to 110 ms, a small page 185 to 120, a feed of 7,000 elements 577 to 499, home 296 to 284.
- New permission `scripting`, for that only: it brings no warning, and works on no other address than Schoology's. `scripts/check.sh` allows one use of it, with files of the package named in the manifest.
- A tab in the background waits with redrawing until it is looked at (at most six seconds). Signing out or another account is never waited for.
- One style sheet for all of Nexus's parts on a page instead of one each; the diamond on the Nexus button is drawn, since looking for a font with that character took a slow computer 25 ms on every page.
- Themes that recolour Schoology's own pages colour exactly the same elements as before (12 pages compared).
- **Fixed: grades could be missing for ten minutes after the first visit.** A page asks for the grade report and for the coursework at the same moment. Beginning to read coursework cut off every request under way, the grade report too, and a failed attempt is not repeated for ten minutes.
  Grades have a stop of their own now; signing out still stops both. An old fault, found because two Safari tests on the phone failed and the invented school had never been asked for the report. Three checks in `sync.test.html`, two of which failed before.
- Stored data, looks and what is shared are unchanged.
- New: `tests/e2e/parts.py`, `tests/perf/pages.py`, `tests/perf/large.py`.

## 1.4.15, 2026-12-28 (manifest 1.9.22), beta package, not released

Package: `beta-builds/Nexus-Extension-1.4.15-beta.zip` from commit `f6f188c`, 7,398,173 bytes,
SHA-256 `671b69fb8488755f88cc8dbb58bbed91645ea4e19dbb3f389f08a21f4d0be890`. Manifest key kept. Not published or distributed.
On these files: the suite, `audit.py` (969 screens, 602 controls), every real Chrome script (the three with Desk on its build 64), upgrades from all 30 earlier betas, 0 failures.

- **The Appearance panel shows the themes themselves.** It had bars of accent colour with a name, and left out every theme with artwork. Now all 48 stand there as the library's miniatures, the worn one in sight; themes without artwork show their page.
  Accent, when covers move, menu, page size, rounded corners and the school's logo are one line each. The second, hidden gallery ("More themes") is gone from the code.
- **Choosing a course picture is one large gallery.** It opens on the pictures; "Choose from the library / Hide the library", the still 2-column grid, three rows of chips, the picture count and four paragraphs of explanation are gone. Beside it is the course's own
  card, playing; dragging it (or the arrow keys) places the picture. Pictures you uploaded are in the same gallery under "Mine". Choosing one keeps your place, and a refresh in the background is not noticed.
- **Artwork plays while you look for it.** Since 1.4.7 a picture moved only while pointed at, meant for course cards but applied to the galleries too. In galleries every picture in sight plays now; what is scrolled away or in a hidden tab is a still
  (16 pictures playing cost about 15 % of one core in all, stills nothing). Reduce Motion and "Never" hold everything. Course cards are as they were: still until pointed at; "Always" now also moves the scenes nobody chose, and only cards in sight.
- Fixed: after a redraw, pointing at a course card no longer played its picture. In a narrow window the picker ran off the right edge.
- Nothing stored has changed: favourites, recent pictures, uploads, placing, themes and what is shared with Nexus Desk are as they were.
- `tests/e2e/gallery.py`: playing and holding, by scrolling, hidden page, Reduce Motion, "Never", "Always"; keeping the place; four window sizes.

## 1.4.14.1, 2026-12-28 (manifest 1.9.21), beta package, not released

Package: `beta-builds/Nexus-Extension-1.4.14.1-beta.zip` from commit `8d3fc94`, 7,396,581 bytes,
SHA-256 `e3f2c9333d7145ada6fdb521363176f39d9bc66dc53207427883bfa35c83694c`. Manifest key kept. Not published or distributed.
On these files: the suite, `audit.py` (969 screens, 602 controls), every real Chrome script (the three with Desk on its build 63), upgrades from all 29 earlier betas, 0 failures.

- In a narrow window on a day when nothing was due, Home's class list kept the height it has beside each other: later classes lay under the course cards and room numbers were cut. Every class shows now. The same in the theme preview.
- `tests/e2e/audit.py` notices anything that sticks out below its box.

## 1.4.14, 2026-12-28 (manifest 1.9.20), beta package, not released

Package: `beta-builds/Nexus-Extension-1.4.14-beta.zip` from commit `0f14fb7`, 7,396,546 bytes,
SHA-256 `c7377d31eff13eb56879689c0ca70b85f3aee5f8e687456a3edc0ac9d302f505`. Manifest key kept. Every real Chrome script and upgrades from all 28 earlier betas, 0 failures, on the same product files. Not published or distributed.
It holds everything from 1.4.5 to 1.4.14; those in between got no package of their own.

- **Nothing is read before the student agrees.** The welcome's first page names what Nexus reads, why, and where it goes; "Agree and continue" starts the reading, "Not now" leaves the looks and reads nothing, not even whose account it is. Before, reading began as soon
  as Schoology was open, while the welcome was still on screen. The Chrome Web Store asks for this since August 2026, also for data that never leaves the browser. Settings › Data and privacy shows the answer and takes it back.
  New stored value: `agreement` in the settings (`{ v, at }`). Whoever finished the welcome of an earlier version has agreed and notices nothing. A backup never answers for the student, and "Erase everything" takes the answer with it.
- Two copies of Nexus in one Chrome (a test version and the store's) no longer both dress a page: the second stays away and its popup says how to move over.
- Course pictures nobody chose show in every theme; 10 of the skins painted over them. A short screen's background fills the window.
- Hard-to-read small text in 17 themes (found words, class times, week days, one kind of tab) meets 4.5:1. The scales page no longer scrolls sideways on a narrow window.
- The History page said grade history is "never sent anywhere"; readings do go to Nexus Desk when the student shares grades with it. That page, the two consent texts and the privacy policy now say so. What is shared did not change.
- New check: `tests/e2e/audit.py` draws every screen in all 48 themes and at three widths, and presses every kind of control once (602), each from the same stored data. A control it cannot reach is a failure.

## 1.4.13, in development (manifest 1.9.19), not released

- An event editor writes only what was changed in it. What another device changed or added while it was open stays; before, saving put the whole old event back. Dragging does the same.
- One repeat of an event changed on two devices before they had heard of each other is one event with both changes, not two. "This and following" likewise.
- A change saved after the event was deleted on another device is not lost: the event comes back. Closing an editor without a change brings nothing back.
- One repeat takes the time its series has now, when the series moved meanwhile. No stored data changes shape.

## 1.4.12.1, in development (manifest 1.9.18), not released

- Work handed in on paper has an empty drop box on its own page for ever. When the grade report has it graded, excused or waiting for a grade, that fact now goes to Nexus Desk and the phone with the work, and it is not called
  overdue there any more. Only the fact: the score still travels only when the student shares grades. Found on a real account, where a lab graded in October still stood under Overdue on the Mac.

## 1.4.12, in development (manifest 1.9.17), not released

- Every reading has a name of its own. A reading that is only quiet for a while is not written off, and a late answer never counts for the next reading or for another account.
- A backup never answers for the student whether grades may go to Nexus Desk, and grades that were withdrawn stay withdrawn after one is put back.

## 1.4.11, in development (manifest 1.9.16), not released

- Schoology draws the envelope and the bell in its header in dark grey, which a dark theme left on dark. The dark lines of small icons are drawn in light now; their colours, masks and larger drawings stay as they are. Nothing stored changes.
- Going back to "Automatic" in Nexus or Nexus Desk now takes the theme off Schoology too. It arrived as "no theme", which was taken for nothing to say, and the old theme stayed. Where no theme was ever shared, "no theme" still changes nothing.

## 1.4.10, in development (manifest 1.9.15), not released

- The colours, default pictures and time zone that only the dashboard can work out went to the app from the extension's own page alone, never from the dashboard on Schoology's page. Most people only ever open the second, and on a
  phone there is no other, so the app dressed its courses by itself. Both hand them over now (`deskfacts.js` is a page script too, which `scripts/check.sh` asks for).
- Two copies of the extension joined to the same app (a browser and a phone) settle on one default picture for each course. A picture somebody chose is never touched.
- After signing in, reading begins at once. A tab left open from before could try with a sign-in that was over, and that attempt held back the next for two to ten minutes. Safari on a phone brings such tabs back every time.

## 1.4.9, in development (manifest 1.9.14), not released

- On a touch screen a press on a course card or an artwork no longer starts its picture. iOS could take such a press for pointing, and nothing opened.

## 1.4.8, in development (manifest 1.9.13), not released

- With a dark theme the posts on a group's page were dark on dark, and the bands above Messages and Groups stayed white. Schoology draws a thin line and its shading as background pictures, and Nexus took all words
  above them for words on a photograph. Photographs and full-size pictures are still left alone. Nothing stored changes.

## 1.4.7 (manifest 1.9.12), a development milestone, not released

- The school's time zone is found by city, state, country, abbreviation (PST, CST) or offset (GMT+5:30), with the time it is there now; summer time is followed. The choice is shared with Nexus Desk and the phone; a guess is not.
  Nothing new is stored in the extension's own choices.
- Course pictures of your own move when pointed at, as the built-in ones did; Settings, Appearance: When pointed at, Always, Never. Saved choices stay as they are, but "Follow my system" is now "When pointed at".
- A course's icon stands beside its name instead of on its picture. Less empty space below the Day Line.
- Nexus Desk: the same search for time zones; the focus timer is a small quiet window, its moving background a choice; fewer words in Settings.

## 1.4.6 (manifest 1.9.11), a development milestone, not released

Includes what was named 1.4.5 afterwards (`docs/versioning.md`). Lines that begin with Nexus Desk belong to its 1.5.0, also in development.

- Extension: an appearance library (Themes, Artwork, My Library) with 48 drawn, moving artworks and 32 themes; breaks, short days, cancelled classes and school calendars.
  One new, empty field in the stored choices (starred themes); nothing else in stored data changes. Upgrades from 1.4.4, 1.4.3, 1.3.8 and 1.3.6: 0 failures.
- Nexus Desk, fixed: any choice under "Text beside the icon" froze the app at full load.
- Nexus Desk: the same library; focus timer; widgets; `nexus://` links; quiet hours, a second warning, buttons on alerts, no repeat of what the iPhone already says;
  quick add understands repeats ("every monday") and courses ("@bio").
- Extension, fixed: connecting to Nexus Desk for the first time could replace the theme chosen there with the extension's untouched default.
- Six artworks drawn again. Nexus Desk's library: larger pictures in sections by style, arrows to the next one. Large moving pictures are made smaller instead of refused.
- Nexus Desk, fixed: a snoozed alert is neither lost nor doubled; a device whose clock was once ahead is heard again.
- Extension: bookmark the page you are on in Redesigned; search is ready to type in; a preview shows the real scene. Fixed: fields, lists, ticks and pressed buttons that could hardly be read in the retro, glass, terminal and blueprint themes;
  course covers in the midnight ones show their course's colour.
- Extension, fixed: at schools whose pages keep the description where Nexus did not look, a full sync took it for missing and kept only the first words the list shows. It is found by those words now, a page without it proves nothing, and what
  was cut short is read once more. Adds a small number to each saved assignment (`readBy`); nothing else in stored data changes.
- Extension: asked by Schoology to slow down, everything waits together, once, instead of each request giving up.
- Extension, fixed: a description was also missed when an empty element of the same kind stood before it on the page.
- Nexus Desk, fixed: taking back grades shared from another device no longer empties equal scores the Mac had read itself in an earlier version; after a light theme it follows a dark Mac again; with VoiceOver, "Complete" completes.
- Nexus Desk: the Dock icon, 40 to choose from or a picture of your own; it can go along with the theme.
- Nexus Desk: a quieter picture behind the calendar and Today, where small text stands on it; Today's day strip no longer cuts off its words.

## 1.4.4 (manifest 1.9.10; Desk build 22; sync protocol 3)

- Nexus Desk: an event keeps the time it was written with, wherever the Mac is; deleted repeats stay deleted; what is shared is what was typed.
  All-day events keep their last day, and "this and following" no longer doubles the day it splits on. Older data is read once, with a copy saved first;
  an event that could be either of two times is asked about, never guessed.
- Nexus Desk: Calendar rebuilt: day, week, month and list on the school's clock with local time on offer; drag to move, resize or draw; keyboard, menus
  and VoiceOver for the same; course filter; an opened repeat shows its own date.
- Extension calendar: drags keep the grabbed place, cross midnight and stop with Escape; pulling an edge quickly or a notice fading no longer loses the drag;
  dragging empty time draws an event; work due at a time is marked at it; "all events" no longer brings deleted repeats back.
- No change to the extension's stored data, the backup format or the sync protocol. Desk's database becomes version 7.
- Saving to Apple Calendar was checked for real (13 checks). Not checked: VoiceOver by ear.

Package `~/Github/Nexus/beta-builds/Nexus-Extension-1.4.4-beta.zip`, public version 1.4.4, manifest 1.9.10 (Desk build 22), built from commit `04341aa`, 1058888 bytes,
SHA-256 `6c7f3a909599c96802aeb77769cf9b264a3335f56e687313a4ac02b1ce5ae57f`. Manifest key kept. The full Chrome battery (221 checks) and upgrades from all 27 earlier betas, 0 failures,
ran on a package with identical contents; upgrades from 1.4.3.1, 1.4.3 and 1.0.2 were repeated with this file. Not published or distributed.

## 1.4.3.1 (manifest 1.9.9; Desk build 21; sync protocol 3)

- The "?" help marks are now buttons: hover shows the tooltip, and a click or Enter opens the explanation beside them (Escape closes). Before, pressing
  one did nothing.
- Nexus Desk: Settings › Browser & Links opens web links in a chosen Chrome profile, and never in another one without asking.
- Nexus Desk: due dates are worded and grouped on the school's clock. A deadline or reminder with no time stays on its date in every time zone,
  however it was entered.
- Nexus Desk: a stronger sidebar; readable status colours in every theme and panel-backed lists in window themes; rows work from the keyboard;
  Reduce Motion is honoured throughout.
- No change to stored data, the backup format or the sync protocol. Older dates are not rewritten.
- Outstanding manual check: Tab-key navigation in Desk with macOS "Keyboard navigation" turned on has not been verified.
- Known limits: a date saved by an earlier version as local midnight is read on the Mac's zone, so it can show a day off on a Mac elsewhere (and a
  midnight saved exactly at UTC+12 reads as the day before); Calendar screens, event date pickers, all-day events and quick-capture times use the
  Mac's clock; an already open tab is not reused when opening a link.

Package `~/Github/Nexus/beta-builds/Nexus-Extension-1.4.3.1-beta.zip`, public version 1.4.3.1, manifest 1.9.9 (Desk build 21), built from commit `64d05b9`, 1056766 bytes,
SHA-256 `72781261b57e14e4797eba272dbbd8dde3746a758abc5395a3748e70837f9153`. Manifest key kept. The full Chrome battery and upgrades from all 22 earlier betas (915 checks, 0 failures) ran on a
package with identical contents (`cd9c44e`); upgrades from 1.4.3, 1.4.2.5 and 1.0.2 were repeated with this file. Not published or distributed.

## 1.4.3 (manifest 1.9.8; Desk build 20; sync protocol 3)

- Nexus Desk link: one Connect card in Settings › Nexus Desk (permission, link, first sync, optional grades), a connected status card, "Open Nexus settings"
  from the Schoology page. Sync protocol 3: course looks, theme, presets and pictures travel both ways; grades only with explicit opt-in, one way,
  local. Explanatory captions were removed across the extension; the necessary statements live once in Settings › Data and privacy, and the grade
  switch keeps its consent line. No change to stored data or the backup format. Details: `docs/DEVELOPMENT_LOG.md`.
- Grade consent is applied (yes or no) before linking starts any sync; "Erase everything" delivers the withdrawal of shared grades durably (stored,
  retried by alarm, attempted at once). Nexus Desk: new Today (Day Line, course pictures, school-day counts), school-zone day boundaries throughout Today.
- Known limits: date wording ("Today, 11:59 PM") and the Calendar screens use the Mac's clock; the Desk sidebar is plain (future design).

Package `~/Github/Nexus/beta-builds/Nexus-Extension-1.4.3-beta.zip`, public version 1.4.3, manifest 1.9.8 (Desk build 20), built from commit `a6638ab`, 1055996 bytes,
SHA-256 `ddcdc02caa7873265dbf256f45372ccfb18516e728e14a2d98818e1511f51258`. Manifest key kept. Upgrade test passed from all 21 earlier betas. Not published or distributed.

## 1.4.2.5 (manifest 1.9.7)

- Polish of Schedule, Insights, GPA, History and Settings: controls reflow on narrow windows; GPA gets a summary card and aligned
  course/grade columns; Insights a summary strip and two-column tables; History a gridlined chart with a readout line; repeated
  explanatory paragraphs became help icons; Settings sections share one ruled style and a Schedule Times list no longer stretches
  across wide windows. No data, storage or behaviour change.
- Work done by Google Antigravity (model: Gemini 4 Hydrogen High) in an interrupted session, reviewed and corrected by Claude Code:
  a duplicate "Reset all settings" button beside "Erase everything" was removed (with a test), and the picture-host disclosure
  restored. See `docs/DEVELOPMENT_LOG.md`.

Package `~/Github/Nexus/beta-builds/Nexus-Extension-1.4.2.5-beta.zip`, public version 1.4.2.5, manifest 1.9.7 (Desk build 19), built from commit `dbfe12b` (`95bb6cb` before the 2026-12-18 message-only history rewrite, see `docs/history-rewrite-2026-12-18.md`),
1035433 bytes, SHA-256 `745b8b9e6e526954ec1873e222c181255df792c8b20efaf30c8e98536fe1d8e5`. Manifest key and extension ID kept.
Checked before release: extension, Desk (Shared 361, NexusDesk 4) and repository suites; end-to-end suites (run, backup, first_run,
grades, links, history, desk_sync, calendar_sync, whatif_layout); upgrades from every packaged version 1.0.2 to 1.4.2.4 (14 runs).

## 1.4.2.4 (manifest 1.9.6)

- Corrective: V1.4.2.3's What-if inspector depended on Schoology nesting its courses directly in `.gradebook-container` and on no site rule
  hiding an `<aside>`. On a page that differed it was placed below the report or not displayed. Root cause and fix: the panel now sits in a
  workspace element Nexus creates around the report while What-if is on (removed again when off), is not an `<aside>`, releases the
  page's narrow clipped column, and is checked against what is actually rendered: if it is not displayed beside the report it is pinned
  to the window instead (`data-nx-wi-layout` says which). The old tests only checked DOM contents, never geometry.
- What-if has no toggle and is always on. The panel lists every course's grade with nothing changed. Each row has one score box prefilled
  with the posted score (typing the posted score again, or nothing, is no change) over the teacher's fixed maximum as plain text; a maximum
  is a field only where Schoology gives none. No accuracy or estimate captions.
- The panel follows what is open: once any course is expanded it lists only the open courses (all of them when none or all are open).
- Report: 70-75% width, panel 27% (300-400 px) sticky on the right; below 1100 px the panel stacks and a "Show results panel" button opens it.
- Projected grades, category changes, differences, per-assignment Undo, course reset and Reset all are only in the panel; no results
  are repeated under the report's grades; rows keep the compact score fields.
- New rendered-layout test `tests/e2e/whatif_layout.py` with a Schoology-shaped fixture (`tests/whatif-layout.html`): four nestings,
  1280/1440/1920 and narrow widths, off / on / changed, light and dark.

Package `~/Github/Nexus/beta-builds/Nexus-Extension-1.4.2.4-beta.zip`, public version 1.4.2.4, manifest 1.9.6, built from commit `6d66bf7`,
1034101 bytes, SHA-256 `f5e73f2d7b8f84c0789bb0de6877a2b4b357e5c24726d72efda2e9d97d132c25`. Manifest key and extension ID kept.
Checked before release: extension, Desk and repository suites; end-to-end suites; upgrades from every packaged version 1.0.2 to 1.4.2.3;
rendered layout at 1280, 1440 and 1920 px.

## 1.4.2.3 (manifest 1.9.5)

- Grade Report what-if is a two-column workspace: the report moves left and a sticky inspector (collapsible on narrow windows) lists
  each changed course with Recorded, Calculated (only when it differs or cannot be checked), the projected grade and letter, the
  point difference from the calculated baseline, affected categories, changed assignments with original and hypothetical scores, Undo,
  course reset and Reset all. Turning the mode off restores the normal report layout. The recorded grade stays authoritative.
- Calculation differences are measured, not adjusted: `NexusWhatIf.diagnose` reports categories whose own recorded grade already
  disagrees, rubric/letter/text work with no points, and Missing work (with the baseline if counted as zero). Extra credit and dropped
  scores are not visible in the report and are named as such.
- Wording and layout polish: `help()` tooltips replace explanatory paragraphs (Grades, Courses, Assignments, Appearance); compact
  grade status line ("Updated 5 min ago · Schoology's grade report · Refresh"); Schoology grades are no longer labelled official;
  "Percentage and letter" is the default display (Percentage only / Letter only remain explicit choices); day labels are not repeated
  under Today and Tomorrow; redundant "Not available" and footer notes removed.
- Colour picker actions are sticky so Use, Cancel and Reset stay visible in short windows.
- Beta packages are now archived in `beta-builds/` (ignored by Git).

Package `~/Github/Nexus/beta-builds/Nexus-Extension-1.4.2.3-beta.zip`, public version 1.4.2.3, manifest 1.9.5, built from commit `b6c9131`,
1033470 bytes, SHA-256 `998a1cd362bb1b06ebfd18d884fe2e5ff357893ecd0b577b148d0c5434c444a1`. Manifest key and extension ID kept.

## 1.4.2.2 (manifest 1.9.4)

- Grade Report what-if redesigned: the what-if field is in the same row as the real score; theme-aware controls; the maximum is
  an input only when Schoology gives none (or you ask to change it); per-row Reset only after a change; course and global reset;
  a sticky summary of current, projected and point difference per changed course; shorter notes. Engine unchanged. The grade
  report is no longer recorded as a Recent page.
- Colour picker is a floating popover (viewport-clamped, Escape and outside click close it); large spectrum and sliders, hex and
  RGB, current and new previews, recent and preset colours, Use, Cancel and Reset. It no longer changes card layout. Card dragging
  ignores presses on controls.
- Letters: root cause of 1.4.2.1 showing percentages only was that letters needed a confirmed grading scale, which existing users
  never had. A percentage now always gets a letter: from your scale when confirmed, otherwise the standard preset (marked, with a
  "Set your grading scale" link on the dashboard Grades panel).
- Assignment pages: the Nexus summary, completion mark and notes moved below Schoology's own content (they were above it in
  1.4.2.1); notes are collapsed by default and saved notes are unchanged.

Package `~/Desktop/Nexus-Extension-1.4.2.2-beta.zip`, built from commit `734c32c`, 1030444 bytes,
SHA-256 `43ba1cf366722dc17bc9007e238966e89748bd5fa4ad7761331b638c6598b6ef`. Manifest key and extension ID kept.

## 1.4.2.1 (manifest 1.9.3)

- Grade Report what-if mode (`/grades/grades`): a toggle above the report; hypothetical score, maximum and exclude fields on each
  row; live category, period and course results marked "What-if" next to the real ones; per-row, per-course and global reset.
  Reuses the Grades simulator's engine (`core/whatif.js`, also now the source of the simulator's report base). Hypothetical values
  live only in the page: no message, storage or grade history. Results are labelled estimates, and a course with several
  unweighted periods gets no invented total.
- Custom course colour picker (`ui/colorpicker.js`): spectrum, saturation, brightness, hex and RGB, preview, recent colours
  (`courseColors.recent` setting, in backups), reset. Colours are stored as lowercase `#rrggbb`, ready for appearance sync.
- Percentage and letter shown together on course cards, the Grades panel and other summaries; derived letters are marked.
- Time zones: Home's heading and mini calendar used the device clock while Next 7 days and the calendar used the school clock.
  All now use the school clock; a note appears when it differs from the device. Desk's own dashboard heading is not changed yet.

Package `~/Desktop/Nexus-Extension-1.4.2.1-beta.zip`, built from commit `33fc684`, 1027070 bytes,
SHA-256 `fe79b2cc782c149fbff2ea67f8ac39688836395861f74334758dc9040486f7cb`. Manifest key and extension ID kept.

## 1.4.2 (manifest 1.9.2)

- Calendar events now belong to the confirmed Schoology account (`nx:cal:<account>`). The calendar saved before this
  version is never changed or assumed to be anyone's: it is offered to each account to add, and kept either way.
  Backups carry each account's calendar. See `docs/audit-1.4.2.md`.
- Grade report: courses and grading periods that leave Schoology's report are kept as earlier records (with when they were last seen), rows
  that could not be read are counted by reason, unlinked report courses list their recorded rows, the row cap is 5000.
- Grading scale preset menu shows the preset in use or "Custom scale".
- Home, Calendar, Schedule and the Day Line use the school's clock for "today".
- Terminal theme redone as a text-mode screen.

Package `~/Desktop/Nexus-Extension-1.4.2-beta.zip`, built from commit `42d095d`, 1014344 bytes,
SHA-256 `34af908c7d2124e79ff5d49c8768862adbc37515cd850d3d210d61aa10aba7e5`. Manifest key and extension ID kept.

## 1.4.1 (manifest 1.9.1)

Technical release: nothing a student sees changed except the version number. Nexus Extension and Nexus Desk now share one
public version, kept in `version.json` at the repository root (see `docs/versioning.md`); the manifest `version` is
derived from it and still rises with every release so Chrome upgrades in place.

- Repository restructured: the Swift core moved to `Shared/`, shared test vectors to `Contracts/`, Chrome's native
  messaging transport split out of the core, a committed Xcode project and workspace for Nexus Desk. See
  `docs/architecture.md` and `docs/audit-1.4.1.md`.
- Stored data, the sync protocol (2) and the extension ID are unchanged. Upgrade tests from 1.0.2, 1.3.0, 1.3.5, 1.3.6,
  1.3.7, 1.3.8 (beta 4 and 5) and 1.4.0 pass.
- What's new lists the version change.

Package `~/Desktop/Nexus-Extension-1.4.1-beta.zip`, built from commit `1169081`, 1008911 bytes,
SHA-256 `52c92084e2da40fca458a6e873a29d1832b87ff920e2fdff7da2bc29c6a78165`. Manifest key and extension ID kept.

## 1.4.0 (manifest 1.9.0)
- Calendar: month, week, day and agenda views over your Schoology deadlines (read-only), your school day and your own
  events. Events can be timed, all day or several days, and can repeat daily, on weekdays, weekly (chosen days),
  monthly or yearly; change one repeat, this and later ones, or the series. Quick add, a Today button, filters for
  deadlines, school day, own events and each course, drag to move or resize with Undo. Moving your own events never
  changes a Schoology deadline. Works with no Schoology account and without Nexus Desk.
- Settings, School schedule: fixed, weekly, A/B, rotating and alternating-week starters; periods mapped to classes
  (type or paste several, fill from your courses), times per day, lunch and other blocks, days off and special days with
  a choice of whether the rotation waits or moves on, "today is day…" correction, terms (semesters, trimesters,
  quarters) that inherit the year or have their own days. The same engine and JSON as Nexus Desk (`docs/schedule-vectors.json`).
- Home's Day Line and the calendar use your schedule first; an imported calendar file keeps working when no schedule
  covers the day.
- Events and schedules can be shared with Nexus Desk (Settings, Nexus Desk, after the done-mark link is set up): preview
  first, both sides can create, edit and delete, offline edits merge per field, deleting wins over a concurrent edit
  and can be undone, and only events you made yourself are shared. Sync protocol 2 (`docs/sync.md`); an older Desk
  or extension simply ignores it.
- Stored data gains `nx:cal` (events, schedules, calendar choices, sharing link). It is part of the complete backup;
  restoring never switches sharing on and never deletes a live event or schedule.
- Fixed: a schedule date such as 2026-13-40 was read as a real date.

Package `~/Desktop/Nexus-Extension-1.4.0-beta.zip`, built from commit `f58f62e`, 1008868 bytes,
SHA-256 `2337c9a22025af39b744709e0ed2d2447290dac1559e226823d814e9b3453a76`.

## 1.3.8 (manifest 1.8.8)
- Done marks can be shared with Nexus Desk, both ways: Settings, Nexus Desk, Set up sync. It shows what will change
  first, works while either app is closed, keeps the later of two conflicting choices and says so, and is separate for
  each Schoology account. Off until you turn it on. Contract: `docs/sync.md`.
- Stored data gains `shared` (the stamped marks and the link), included in backups; the installation name is not.
- To do is back as one consolidated list on both home screens. Courses First no longer drops work that a course card
  already shows.
- Home rebuilt from panels: facts for today, To do, the next seven days, grades and course cards, with the live school
  day above them when there is a timetable. Course cards are smaller and show the grade and the next two tasks.
- New surfaces and accent for Nexus Light and Dark; grouped sidebar with the number of unfinished items.
- Settings, Workspace: switch tools and Home panels on or off. Command or Control K opens Search.
- Pictures: 58 original pixel-art GIFs (12 new, 3 redrawn). Courses without a picture show one of them.
- Stored data gains two appearance choices (panels switched off, default course art); everything else is unchanged.

Package `~/Desktop/Nexus-Extension-1.3.8-beta.zip`, built from commit `1a64c3d`, 956747 bytes,
SHA-256 `4e0796804c7af4d211fab66040eec936c40f18d81a5999a30687bad3061e7f6e`.

### 1.3.8 correction
- Home runs in two columns of their own length: courses follow straight after To do, however tall Grades is. To do rows
  are one line each where there is room.
- Each course remembers its automatic pixel-art scene, so adding or removing a course no longer changes the others. It
  is part of the backup. Courses that already had one keep it.

Corrected package `~/Desktop/Nexus-Extension-1.3.8-beta-2.zip` (same version numbers), built from commit `da82f8e`,
957774 bytes, SHA-256 `eb1f493831263944c38de33e105c7e827ab90302abd294c87224da5c8ae05595`.

### 1.3.8 shared done marks
Package `~/Desktop/Nexus-Extension-1.3.8-beta-5.zip` (same version numbers), built from commit `0c35a7f`,
965172 bytes, SHA-256 `ad4a6fac0347aa2ea4a9bbfba1768a93cd0ea344eeaab4bc3b09e0db6df465d5`.

### 1.3.8 school logo
- Redesigned hides the school's own logo in Schoology's header; Schoology's logo stays. (Beta 3 hid both; fixed in beta 4.) "Show school logo" keeps it.
  Classic, Enhanced, "Show original" and Nexus switched off leave the header as Schoology made it.

Package `~/Desktop/Nexus-Extension-1.3.8-beta-3.zip` (same version numbers), built from commit `6b45965`,
958735 bytes, SHA-256 `0af378dc87346d67ba56770893a8f52ee01d45defc3def883a0afd37ec154783`.

Corrected package `~/Desktop/Nexus-Extension-1.3.8-beta-4.zip`, built from commit `0817e4d`,
958641 bytes, SHA-256 `8df1ac4f5d40484749cf4fe76432f3e0699f4fffa7bffef487f0dd00adc4035f`.

## 1.3.7 (manifest 1.8.7)
- The Day Line home screen, following the design language now recorded in [DESIGN.md](../DESIGN.md), with a week view
  when there is no school calendar. "Courses First" keeps course cards leading; people who already used Nexus start there.
- Courses, assignments, grades, calendar, settings, navigation and dialogs redrawn. Featured themes art-directed; all
  earlier theme ids, overrides and saved themes kept.
- Pictures: 46 original pixel-art GIFs, 34 patterns (colour versions are now one entry each) and 30 public-domain or CC0
  works on Wikimedia Commons, requested only with permission.
- Rooms from the calendar file are shown when it has them.
- Stored data is unchanged apart from the new home layout choice.

Package `~/Desktop/Nexus-Extension-1.3.7-beta.zip`, built from commit `f13be2f`, 839317 bytes,
SHA-256 `e3765351fc26ed49de5b1c730859e7e368759a65353e863be120e2e7b2feabca`.

## 1.3.6 (manifest 1.8.6)
- Theme engine with sixteen presets (the six earlier themes keep their names and look), and an Appearance Studio:
  preview before apply, colours with hex entry, palettes, type, layout, corners, shadows, transparency, texture,
  background, saved themes, theme files. See [docs/appearance.md](docs/appearance.md).
- A built-in cover library of 170 original pictures (34 designs in 5 colourways, 95 animated), drawn as SVG by the
  extension. Nothing is downloaded.
- Grade history: all courses on one chart in course colours, percentages or letters, date range, period, show/hide,
  and a readings table. Lines are steps between readings.
- A letter worked out from your scale is shown plainly; the course page and the readings table say where it came from.
- New appearance choices are part of the complete backup. Data from 1.3.5 and earlier is unchanged.

Package `~/Desktop/Nexus-Extension-1.3.6-beta.zip`, built from commit `e63b229`, 243150 bytes,
SHA-256 `da3df290dbbd77888c5ad967aafc0a9c7079b3502c5cfc7e7fcc10d6967acd32`.

## 1.3.5 (manifest 1.8.5)
- GPA uses Schoology's official grades ahead of estimates saved by versions before 1.2. A grade you entered stays, shows
  what Schoology has, and can be handed back with "Use Schoology grade".
- Complete local backup and restore, including grade history, pictures and settings. See [docs/backup.md](docs/backup.md).
- Discussions have ids of their own everywhere; earlier records are moved. See [docs/identity.md](docs/identity.md).
- Removing a course link sets the history recorded through it aside instead of deleting it.
- The countdown leaves out entries whose start and end use different zones and hourly repeats, and says when extra
  one-off dates are not read.
- Updating an install: [docs/updating.md](docs/updating.md).

Package `~/Desktop/Nexus-Extension-1.3.5-beta.zip`, built from commit `e61137d`, 217808 bytes,
SHA-256 `e59a716420b9554c1907289cebe4206595dfb6d54fab7f2b2667cfc58f778843`.

## 1.3.4 (manifest 1.8.4)
- Grades has an Insights view, a setting for how grades are shown, and (with history on) a list of what changed between
  readings of the grade report. See [docs/insights.md](docs/insights.md).
- The overview, GPA tab and dashboard use one GPA calculation with your credits, levels, exclusions and period.
- A report entry listed under two courses is no longer used; a matching number or a link you made gives way when clearly
  more shared assessments point to another course. A discussion and an assignment with the same number are kept apart.
- Grade history is never trimmed, and "clear remembered changes" no longer deletes it.
- A page that lost its drop box keeps an earlier hand-in and says so. Older materials can be read again after removal.
- The countdown refuses unknown time zones and handles counted repeats, 23/25-hour days, week starts and 12/24-hour time.

Package `~/Desktop/Nexus-Extension-1.3.4-beta.zip`, built from commit `befdbd1`, 207331 bytes,
SHA-256 `cd7eac6b7249afe21d96f63fbd2c7084033d9032073be24c9136038140eb3436`.

## 1.3.3 (manifest 1.8.3)
- A passed deadline alone no longer counts as past due. Status now comes from evidence, including the grade report's
  submitted-awaiting-grade, exempt and Missing markers. See [docs/assignment-status.md](docs/assignment-status.md).
- Unread pages are named by kind; diagnostic information moved to the top of About; folder links into other courses are
  ignored; conflicting account ids are not guessed between; space trimming is recorded.
- Navigation can be full, icons only or hidden. Covers lost their circle decoration; calmer corners, type and palette.
- Optional class countdown from an imported .ics file. See [docs/class-countdown.md](docs/class-countdown.md).

Package `~/Desktop/Nexus-Extension-1.3.3-beta.zip`, built from commit `4fb0f34`, 198828 bytes,
SHA-256 `6c7dd96f0d539740e0c6e596203189467c9042832f42e7ae8649e417a08235d8`.

## 1.3.2 (manifest 1.8.2)
- Official grades now reach courses whose grade report uses a different number than the course list. Matched by number,
  then Schoology's own name and section, then shared assignments; anything unsafe stays listed under Grades, where you
  can link it yourself and undo it. See [docs/course-matching.md](docs/course-matching.md).
- Matched grades feed the GPA calculator, grade history and category what-ifs.
- Optional GPA panel on the dashboard (off by default).
- Fixed: "Clear collected pages" did nothing when pressed inside a Schoology page.

Package `~/Desktop/Nexus-Extension-1.3.2-beta.zip`, built from commit `b585765`, 188194 bytes,
SHA-256 `c1df9922d56790571d13fb2e858401605fcbbeccfd7652d7bfbfb9b940b6a79d`.

## 1.3.1 (manifest 1.8.1)
Fixes account detection: Schoology's current header has no profile link until the name menu is opened, so 1.3.0 hid
everything. The id is now read from the page's own navigation data.
Package `~/Desktop/Nexus-Extension-1.3.1-beta.zip`, built from commit `1308566`, 183383 bytes,
SHA-256 `3d2c7708b8d4e38ba42fa54da10bd46de29c7ef0ab1bf5fffdda474cfc448a2d`.

## 1.3.0 (manifest 1.8.0)
Academic accuracy, account isolation and reliability. Details: [docs/v1.3.0.md](docs/v1.3.0.md).
Package `~/Desktop/Nexus-Extension-1.3.0-beta.zip`, built from commit `98f3036`, 182829 bytes, 52 files,
SHA-256 `07a4e47c68130e6326f7e2eb32941b73c9a405194aaa8907f94482b372240554`.

## 1.2.0 (manifest 1.7.0)
Grades, GPA and dashboard overhaul. Package `Nexus-Extension-1.2.0-beta.zip`, commit `2dedcbc`, 168260 bytes,
SHA-256 `048929c9af0a947c06b42c2ff18ed74d9d61e135db74167865cf8cc2b863923e`.

## 1.1.0 (manifest 1.6.0)
Faster first start, background reading of older materials. See [docs/v1.1.0.md](docs/v1.1.0.md).

## 1.0.2 and 1.0.3
Optional Native Messaging and course pictures from links. See [docs/v1.0.3.md](docs/v1.0.3.md).
