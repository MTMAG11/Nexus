# Performance

Baselines of 2026-12-28, to compare later versions with. Made by `python3 -I scripts/perf-baseline.py extension|desk|mobile [out.json]`, one at a time on a quiet Mac, with invented data that is the same each time. Before each product ships there is an optimisation sweep of its own; this is where it starts.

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

## Sharing between devices
A change on the Mac reaches an open phone in about 15 seconds, one from the phone reaches the Mac in up to 75 (real devices, iCloud Drive, 2026-12-25 and 28). iCloud decides most of that.

## Where the sweep should start
Found by reading the code on 2026-12-28; none of it measured as a problem on this Mac.
- **Extension:** all of the workspace's code is loaded on every Schoology page. The home, calendar, grades and settings screens could be fetched when first opened. Matters most on a slow Chromebook.
- **Desk:** a five-second timer without tolerance looks into two folders, the widget's ticks and the other devices. A folder watcher would answer at once and let the Mac sleep; import would lose its wait of up to five seconds.
- **Mobile:** the same five-second look while the app is open; it stops in the background.
- **Themes with glass or blur** (`backdrop-filter`): the graphics chip's work, not measured yet.

## Not known yet
- **The graphics chip.** macOS gives one figure for the whole Mac without administrator rights, and another program was drawing at the time. To be measured with nothing else open, or with Instruments.
- **The phone itself:** start, memory and battery, with Instruments on a Release build.
- A slow computer. Many students have a Chromebook; everything here is from a fast Mac.

## Before believing a number
- The script prints the load of the Mac and says when it was too busy.
- A hidden Chrome draws ten frames a second whatever it shows, so the script measures what a frame costs, not how many there were. A page that does not scroll gives 117 ms, which means nothing.
- Idle is only idle when the background reading has finished; the script waits for that.
