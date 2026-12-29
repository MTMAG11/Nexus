# Performance

## 2026-12-28, evening: the real iPhone, and thousands of screens in eight tabs
**iPhone 18 Pro Max, iOS 27.3, build 65 → 66** (Debug build, Instruments, by cable; the page left behind is the school's own)
| | Before | After |
|---|---|---|
| Wake-ups a second after the Schoology tab was visited, now on another tab | 165 to 185 | 0 to 16 |
| Processor meanwhile | about 1 % | 0.1 to 0.2 % |
| Memory of the app meanwhile (the first after an hour of use, the second after minutes: not a fair comparison) | 155 MB | 80 MB |
| First frame after a cold start | 0.27 to 0.29 s | not measured again |
| Safari's extension; the widgets | 3.8 MB each | |

A page that changed anything after it had left the window made WebKit's display clock run on for ever. It now stays in the window, behind everything and marked as away (`PageHolder` in `SchoolPage.swift`). Schoology's own page process, courses with moving pictures open: 364 to 389 MB, most of it Schoology.
Battery itself was not measured: the phone was charging by the cable that measures it. Wake-ups and processor time stand for it.

**Extension 1.4.17, eight tabs with a moving theme**, screens opened one after another without a pause (`perf-baseline.py soak`)
| Screens opened | first round | 896 | 1,792 | 2,304 | 6,656 (an earlier run) |
|---|---|---|---|---|---|
| Memory of the pages' scripts, all tabs | 20.7 MB | 28.2 | 29.1 | 29.8 | 30.5 |
| Graphics process | 343 MB | 253 | 227 | 185 | 212 |
| At rest: page processes, share of one core | 5.1 % | 2.5 | 1.3 | 3.4 | 1.4 |

Most of the growth comes early: in the longer run (8 minutes) it was 29.7 MB after 2,368 screens and 30.5 after 6,656. Nobody has left it open for a whole day. The page processes' own size (650 to 1,000 MB for eight tabs) goes up and down with Chrome's reserves. The Mac was in use, so read the shape, not the second digit.

**Nexus Desk, build 66, 1,500 changes of screen in a row** (`NEXUSDESK_DEMO=1 NEXUSDESK_ROUNDS=1500`): 109 to 186 MB while it runs, 127 MB once left alone; `leaks` finds nothing lost. What does not come back is about 10 KB for each change, held by AppKit's own record of toolbar items. A day of heavy use is a few hundred changes, so it is left.

## The sweep of 2026-12-28: before and after
Old and new measured on the same Mac, by the same script, with the same invented data.

**Extension 1.4.15 → 1.4.16**, processor slowed six times to stand for a cheap Chromebook. Main-thread work until a page is at rest; in brackets the page without Nexus. `tests/perf/pages.py`
| | Before | After | Without Nexus |
|---|---|---|---|
| Schoology home, where the workspace opens | 330 ms | 318 ms | (34) |
| An assignment | 206 ms | 145 ms | (34 to 36) |
| A small page | 223 ms | 158 ms | (38) |
| A feed of 7,000 elements | 751 ms | 673 ms | (173 to 176) |
| Memory of eight Schoology tabs | 493 MB | 461 MB | (229 to 264) |
| Nexus's code on an ordinary page | 1.0 MB, 50 files | 0.57 MB, 31 files | |

**1.4.50 beside 1.4.20** (same script, 2026-12-29, processor slowed six times): Schoology home 342 and 325 ms, an assignment 157 and 149, a small page 170 and 162, the feed 704 to 712 and 685; eight tabs 479 and 457 MB.
A typeface that joined a page after loading had the whole feed styled again (787 ms): it joins together with the theme now (`type.js`).

**Moving covers on Home** (six in sight, 1280 x 1000 at double density, this MacBook Air): 6 to 7 % of one core for the page and 3 % for the graphics process; 0.2 % with "Never" and when they are scrolled away.
Chrome keeps every decoded frame, so the size of a film decides the memory: the page in the default world took 591 MB with films of 800 x 320 and takes 346 with card copies of 560 x 224; After Hours, drawn in few points, 174 to 215.

A large account (4,000 assignments, `tests/perf/large.py`): home 65 to 70 ms, every other screen under 70, search 2 to 3. Themes with glass or blur (7 of 48) cost the processor no more than the others.

**Desk, build 64 → 65** (Release, 400 assignments)
| | Before | After |
|---|---|---|
| From a file in the inbox to the work on screen | 4.1 s | 0.1 s |
| Processor time in the same 84 s | 0.97 s | 0.45 s |
| Wake-ups for looking into folders | 5 a second | none |
| Memory after an import | 93 to 96 MB | 76 MB |
| Start | 1.1 s | 1.1 s |
| Leaks after 12 more imports | 0 | 0 |

Folders tell Desk when something arrives. The memory was macOS's stored picture of the window, which is also no longer written to the disk (`NexusDesk/docs/security.md`).

**Mobile, build 65**: the five-second look stops in the background. Simulator, Debug, on a busy Mac: start 1.5 s, 36 MB, idle 0 %, in the background 0 % and 34 MB. No difference that can be told from the baseline below; the phone itself is still to be measured.

**Shared core**, optimised, 6,000 assignments and 1,500 tasks (`scripts/perf-core.sh`): first save 70 ms, one edit 7, opening 48, the work list 7, widgets 26, a month 18.

# Baselines

Baselines of 2026-12-28, to compare later versions with. Made by `python3 -I scripts/perf-baseline.py extension|desk|mobile [out.json]`, one at a time on a quiet Mac, with invented data that is the same each time. Before each product ships there is an optimisation sweep of its own; these are what the first one started from.

Processor time is the share of **one** core (this Mac has ten). Apple M5, macOS 27.3, Chrome 159.

## Extension 1.4.14
| | |
|---|---|
| New student: course cards / everything due soon | 1.9 s / 3.6 s |
| New student: every folder of 7 courses read, in the background | 110 s, slow on purpose: few requests at a time, with pauses |
| Workspace drawn after a page is opened | 137 ms |
| Memory of the page's scripts, the site's own included | 2.7 MB; 0.2 MB more after 320 changes of screen |
| Idle, page visible: still theme / picture theme | 0.3 % / 1.1 % |
| Tab hidden | under 1 % |
| Background worker | asleep when nothing is asked of it (12 s after use) |
| Search, from typing to the next frame | 3 ms; the first time up to 92 ms |
| One frame while scrolling, 95 % of them, budget 16.7 ms | still theme 1.9 ms, picture theme 6.6 ms, all 48 themes 7.5 ms; an empty page takes 1.6 ms |
| Stored for 196 assignments | 88 KB |
| A gallery open with 16 pictures playing (1.4.15) | paintings about 15 % of one core with the graphics process, pixel scenes 3 %; stills, or the page hidden, 0 % |
| Code read on every Schoology page | 1.0 MB in 50 files, the workspace included, also when it is never opened |

## Nexus Desk 1.5.0, build 62 (Release)
| | |
|---|---|
| Start until at rest, 400 assignments | 3.5 s |
| Import of 400 assignments | 3.5 s, up to 5 s of it waiting: Desk looks into its inbox every five seconds |
| Memory | 83 MB |
| Idle, window open | 0.1 %, 0.3 wake-ups a second |
| Data folder | 1.0 MB |

## Nexus Mobile 0.8.4 (Debug build in a simulator: compare only with itself)
| | |
|---|---|
| Start until at rest | 2.0 s |
| Memory: Today / in the background | 35 MB / 34 MB |
| Idle: Today / in the background | 0.0 % / 0.0 % |

On the real phone: under 2 % beside moving artwork (build 35, 2026-12-26).

## Nexus for Android 0.3.0 (signed release build in the emulator on a fast Mac: compare only with itself)
| | |
|---|---|
| Cold start to the first picture | 148 to 225 ms, once 465 (3 starts) |
| Memory: Today / Courses with six pictures / the theme gallery | 59 / 89 / 101 MB |
| Processor: Today at rest / Courses / in the background | none measurable / 0.4 % of one core / none measurable |
| Package | 89 MB, 65 of them the Swift core with its runtime and Foundation, not compressed |

In the background the app keeps its memory until Android wants it; dropping the pictures there was tried and changed nothing (94 MB before and after). How smoothly it scrolls is not known: the emulator draws without a graphics chip. 0.1.0 on the same emulator: 48 MB for Today, 119 to 151 ms.

**A very large account** (6,000 assignments, 1,500 tasks): every screen of the shared engine answers within 52 ms in a debug build on this Mac (`testEveryScreenOfAVeryLargeAccount`).

## Sharing between devices
A change on the Mac reaches an open phone in about 15 seconds, one from the phone reaches the Mac in up to 75 (real devices, iCloud Drive, 2026-12-25 and 28). iCloud decides most of that.

## What is left
- **Mobile's size:** about 150 MB on a phone, 92 of them app icons. Every way to make them smaller but having fewer was tried (`app-review.md`).
- **Extension on Schoology's home page:** the whole workspace is needed there, so little was gained.

## Not known yet
- **The graphics chip.** macOS gives one figure for the whole Mac without administrator rights, and another program was drawing at the time. To be measured with nothing else open, or with Instruments.
- **The phone's battery** over a school day, and a Release build on it.
- A slow computer. Many students have a Chromebook; everything here is from a fast Mac.

## Before believing a number
- The script prints the load of the Mac and says when it was too busy.
- A hidden Chrome draws ten frames a second whatever it shows, so the script measures what a frame costs, not how many there were. A page that does not scroll gives 117 ms, which means nothing.
- Idle is only idle when the background reading has finished; the script waits for that.

## Nexus for Windows 0.5.0 (GitHub's Windows Server 2025, four processors, no graphics chip; the real window on its screen)

| | |
|---|---|
| Start until the window is there | 113 and 126 ms |
| Memory, Today with a moving picture | 91 MB of its own, 146 to 147 MB with shared libraries |
| Processor while the picture moves | 12 to 15 % of one core: drawn without a graphics chip, so a laptop should need less. Not measured on one |
| Package | installer 61 MB; ZIP 78 MB, 166 MB unpacked, most of it the Swift core with Foundation |

Measured by `NexusWindows/test.ps1` in every run of "Nexus for Windows", which also compares two pictures of the screen to be sure that something moves. An earlier 0 % meant that nothing did: Windows Server has "Animation effects" off.
