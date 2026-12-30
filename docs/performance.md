# Performance

## 2026-12-30, late: painted covers, and the figures of this milestone

**A cliff at the seventh course, found and removed.** With the painted covers a new student has, seven courses took 22 to 28 % of one core for as long as Home was in sight; six took 7 %. Chrome keeps the frames of
what plays, and seven films of 60 frames at 560 x 224 (211 MB) no longer fit: it decoded all of them again at every step (525 decoded frames in five seconds against 98, read from a trace). 1.4.50 just stayed under it; every
build since the first 1.5.0 did not. The films are now 480 x 192, and at most eight play at once (`seat` in `ui/picture.js`); a ninth waits as a still. `tests/perf/live.py <package> out.json films`, `COURSES=16` for more:

| Share of one core, Home in sight | Before | After |
|---|---|---|
| 7 courses | 22 to 28 % | 8.2 % |
| 8 courses / 16 courses, 12 in sight | not measured | 8.9 % / 10.1 % |
| Covers still, or the tab hidden | 0.3 % / 0.8 % | the same |

Where the store ends on a computer with less memory was not measured. "Under 10 % with moving covers" (below) is met for painted covers up to eight courses, not for the drawn ones of the living themes.

**The rest** (`scripts/perf-baseline.py`, this MacBook Air, the owner's Chrome running beside it):

| | |
|---|---|
| Extension: 7 courses shown / everything due soon, new student | 1.8 s / 2.9 s |
| Workspace drawn after a page is opened; search | 22 ms; 1 ms, once 13 |
| The page's script memory; left after 320 changes of screen | 3.4 MB; 0.3 MB |
| A tick with ring and confetti | 60 frames a second, worst frame 27 ms; nothing runs three seconds later |
| Desk: start with 400 assignments; import; memory | 1.2 s; 0.1 s; 53 to 91 MB |
| Desk at rest | 0.25 % of a core, 0.35 wake-ups a second (the script gave the total since the start instead, 4.9; corrected) |
| Desk app / extension package / iPhone and Mac's shared pictures | 67 MB / 15 MB / 23 MB |
| Android 0.7.1 / Windows installer | 103 MB (0.5.0: 89) / 104 MB (64) |
| Service on this computer: a question with no news / 200 KB up / 5 MB up | 0.6 / 2.6 / 27 ms, without a network between |

A change reaches the other device after: 4 s until it is sent, then up to 5 min on an open computer app at rest (1 min in use), at once when its window is opened; up to 15 min in Chrome, at once when Nexus is opened (at most one look a minute).
Not measured: the iPhone and Android on real hardware, sharing over a real network, a computer with little memory.

## 2026-12-30: the Covers gallery, Extension 1.7.0

The cause of the increase noted below: pointing at a collection played its three pictures, each at twice the page's rate, and the earlier measurement had its pointer there. The gallery at rest was never the problem.
Now only the large one plays, at the rate it has on a page. `tests/perf/live.py <folder> out.json covers`, Pop-up, share of one core, quiet Mac, four seconds each:

| | Before (two runs) | 1.7.0 (one run) |
|---|---|---|
| Home, no drawer | 14.3, 13.2 | 13.9 |
| Covers, pointer away | 15.0, 15.3 | 16.5, 18.3 |
| Covers, pointed at | 25.2, 24.0 | 20.5 |

The pointer-away figures differ between runs by about three points with nothing changed there. Skipping the drawing of cards out of sight (`content-visibility`) was tried and made no difference, so it was not kept.
Just after the drawer opens, Themes costs about five points more than Home for some seconds; that was not looked into.

## 2026-12-30: Extension 1.6.0 against the living artwork of 1.5.0

Same script and window as below. The Mac was **not quiet**: a game was being played on it, so every figure is less certain than those below. The first table sets this
run beside the quiet one and shows only that nothing is far off; the second has both versions one after the other. "Before" is commit `dde614b`.

| Share of one core | Baseline (quiet Mac) | 1.6.0 |
|---|---|---|
| Plain, still; Pop-up, still | 0.4; 0.9 | 0.4; 1.0 |
| Pop-up, Nocturne, Marbled | 17.2, 15.7, 13.8 | 18.3, 16.7, 11.1 |
| Overprint, Observatory, Stained glass, Neon Alley | 15.9, 14.9, 10.6, 17.9 | 14.5, 14.0, 10.4, 19.5 |
| Pop-up with 4, 8, 16 courses | 14.8, 17.6, 27.9 | 11.2, 13.7, 22.7 |
| Hidden tab; still and untouched for 20 s | 2.2; 0.4 | 2.6; 1.2, no layout, no request |

| Before and after in turn, twice (share of one core unless said) | Before | 1.6.0 |
|---|---|---|
| Settings open | 6.1, 6.5 | 6.8, 6.9 |
| Drawer open on Themes | 23.4, 22.9 | 23.7, 24.7 |
| Drawer open on Covers | 24.5, 24.5 | 26.1, 31.6 |
| Drawer opens, ms | 190, 162 | 105, 112 |
| Scrolling the drawer, median frame, ms | 16.6, 16.7 | 16.6, 16.7 |
| Drawer grows to Studio, ms | none | 49, 49 |
| Studio open on Themes; on Home | none | 19.2, 19.6; 19.2, 19.5 |
| Home drawn, ms, once (plain, Neon Alley, Pop-up, Nocturne) | 166, 165, 199, 386 | 161, 170, 185, 397 |

Covers is somewhat heavier than before; the cause was not looked for. The rest is the same within what the busy Mac allows. Home took 48 to 82 ms on the quiet Mac; that was not measured again.

Memory after the same round of screens and themes: 5.4 MB of script, 512 MB in the graphics process (5.2 to 5.7 and 494 to 654 before). Studio costs about what the drawer costs:
the page on its stage is the only page there is, not a second one.

**A trap:** single pairs taken while the game ran said that Home had become three to six times slower, and Settings and Covers twice as heavy. Repeated in turn, neither held. Measure old and new in turn, at least twice.

## 2026-12-30: the living artwork of Extension 1.5.0, before and after

MacBook Air (M5, 10 cores, 16 GB), Chrome 159, a window of 1470 by 800 at double density, seven invented courses, `NexusExtension/tests/perf/live.py`, one part at a time.
"Before" is commit `662bd28`. Processor figures are the share of ONE core over 6 s, all Chrome processes together. A visible window gave the same figures as a hidden one
(Pop-up 29.4 and 28.3 before). The Mac was a little busier during "after" (load 3 to 4) than "before" (2 to 3).

| Home, all covers playing | Before | After |
|---|---|---|
| Plain theme, nothing playing | 0.6 | 0.4 |
| Pop-up, still | 0.9 | 0.9 |
| Pop-up | 28.3 | 17.2 (14.4 in a second run) |
| Nocturne | 32.8 | 15.7 |
| Marbled | 29.1 | 13.8 |
| Overprint | 28.4 | 15.9 |
| Observatory | 26.9 | 14.9 |
| Stained glass | 30.7 | 10.6 |
| Neon Alley (films, not drawn) | 18.3 | 17.9 |
| Pop-up with 4, 8, 16 courses in sight | 17.7, 27.5, 39.7 | 14.8, 17.6, 27.9 |

| Elsewhere | Before | After |
|---|---|---|
| Assignments, Grades, Calendar | 0.5 to 0.8 | 0.6 to 0.8 |
| Drawer open on Themes | 29.6 | 20.8 |
| Drawer open on Covers | 42.7 | 22.5 |
| Drawer scrolling: slowest 5 % of frames, worst | 23.4, 75.9 ms | 17.5, 42.1 ms |
| Drawer opens | 186 ms | 142 ms |
| Settings opens | 337 to 512 ms | 38 to 70 ms |
| Home drawn; other pages | 40 to 61 ms; 8 to 57 ms | 48 to 82 ms; 12 to 50 ms (the Mac was busier) |
| Hidden tab, artwork on | 1.8 | 2.2 (within the noise) |
| Open, still, untouched for 20 s | 0.4, no layout, no request | 0.4, no layout, no request |
| Graphics process after opening the drawer's Covers | 867 MB | 484 MB |
| Same, after 48 screens and 6 themes | 656 MB | 506 MB |

Frames: 60 a second in every case before and after, also with the page slowed 4 and 6 times, without a long task. (Chrome slows a page by keeping the core busy, so its
processor figure then says nothing.) Memory does not creep: after 56, 112 and 168 screens and up to 21 themes, script memory stayed at 5.2 to 5.7 MB, listeners at 486 to 491
and the graphics process between 494 and 654 MB.

**The targets.** Under 2 % with still covers: met. Nothing needless in the background: met. Under 10 % with moving covers: **not met**, 10.6 to 17. One single small picture
drawn 20 times a second takes 10.6 % by itself, because Chrome puts the screen together again each time. Below 10 % means about eight updates a second for everything,
and in the lively pictures that is a visible stutter.

### Where the time went, largest first

1. **Every moment at which the screen changes** costs about half a percent for each one a second, however little changes. Pictures now move at the same moments, and no frame is asked for in between.
2. **Handing each picture over** costs almost as much as drawing it. All 48 were measured: at 10 a second most change less than 0.4 % of their pixels a step. Twelve lively ones are drawn 16 times a second, the others 8.
3. **The drawer's gallery** played 24 films and 15 drawn pictures at once. They play under the pointer or on focus; covers wholly behind the drawer wait.
4. **Settings** drew the pictures of all its themes before showing anything. They follow one after another.
5. **Kept picture parts**: 48 MB instead of 110; let go after a minute in a hidden tab, the drawer's own half a minute after it closes.

### Ways of showing the same moving picture

The same three scenes, 484 by 264 pixels, 6 s at 20 a second, eight on the page. Size is for one picture.

| Way | % of a core | Size | Remarks |
|---|---|---|---|
| Drawn, 30 a second (1.5.0) | 34.4 | none | sharp at any size, colors follow the theme |
| Drawn, 20 / 12 a second, all together | 20.3 / 10.2 | none | chosen, with 16 and 8 |
| Drawn at a quarter of the pixels, 30 a second | 33.8 | none | pixels are not the cost |
| Eight pictures on one shared canvas, 20 a second | 12.6 | none | cheapest way to draw; needs every cover to be a hole in the page |
| Sheet of frames moved by CSS | 9.1 | 1.0 to 2.9 MB | about 61 MB of memory for each cover: out |
| CSS moving 12 plain layers a cover, 60 a second | 11.3 | none | only for simple shapes, not these scenes |
| GIF | 10.6 | 5 to 10 MB | 128 colors, visible banding, far too large |
| MP4 (H.264) | 12.8 | 370 KB | decoded by the graphics chip here; a cheap Chromebook may not |
| AVIF, animated | 16.1 | 106 to 130 KB | **smallest by far**; no pause without swapping the file |
| WebP, animated | 18.5 | 420 to 720 KB | no advantage over AVIF |
| WebM (VP9) | 32.1 | 530 to 590 KB | decoded by the processor here: the worst |

MP4 and WebM were made by Chrome's own recorder at 1.5 Mbit/s, not by a careful encoder. **Conclusion:** keep the drawn pictures drawn. For bought or commissioned art use AVIF
up to cover size (as the films do now) and MP4 for one large background. WebP, GIF and WebM bring nothing.

### What remains

- Film themes cost 18 %: they run 15 times a second and Chrome moves each by itself. Starting them together was tried and changed nothing. A shared canvas would help and is the next step if it matters.
- No Chromebook, no older laptop and no battery over a school day were measured. The share of the graphics chip could not be read apart from other programs.
- The owner's daily Chrome was not measured: it holds real school data, and its figures cannot be told apart from other tabs.
- Trying many themes in a row still takes the graphics process to about 500 MB for a while: Chrome keeps decoded pictures until it needs the room.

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
