# Experiments, 2026-12-22

All with invented data, outside the repository: `~/NexusArchive/experiments/2026-12-22-mobile-groundwork/` (moved there on 2026-12-27 without its build output).
Built from a copy of `feature/v1.4.3.1` at `cd9c44e`. No production file changed.

| # | Question | Result |
|---|---|---|
| 1 | Does NexusCore work on iOS? | 463 tests on an iPhone 18 Pro simulator (iOS 27.3), 0 failures, 1 skipped (keychain, which needs a signed app); 15 s. 458 are the normal tests, 5 are probes |
| 2 | Do own events survive travel? | No, on Desk. Three faults, listed in calendar-spec.md |
| 3 | Is the grid right on clock-change days? | No, one hour off on Desk |
| 4 | Is the extension's drag right at the edges? | No, three faults |
| 5 | Do the extension's readers run in an iPhone app? | Yes, 11 files unmodified, private script world, also with a page policy forbidding connections. 5 assignments and 3 course grades read and saved through the normal import. "Partial", correctly: the invented school has a locked folder |
| 6 | Are two accounts separate? | Yes: sign-in, database, relaunch, expiry, forgetting one |
| 7 | Can an iPhone app be tested automatically here? | Yes: XCUITest with taps, typing, screenshots, largest text, accessibility audit (one nearly empty screen) |
| 8 | Do the grade engines run in JavaScriptCore? | Yes, 38 ms load, 0.15 ms per 200-item course (Mac) |
| 9 | Do three devices converge? | Yes, 60 of 60 random runs, 1,459 edits, 148 half-arrived files refused. Simulated in one process, not over iCloud |
| 10 | Can the extension be packaged for iPhone Safari? | It packages and builds. Not enabled or run |

Not tested: a real phone, a real Schoology page or sign-in, CloudKit, iCloud Drive, background refresh, battery, Device Hub control.

## V1.4.3.1 checks at `cd9c44e`

Core 458 and Desk 4 pass; extension suites pass; Release build and `make check` pass; browser routing 9 of 9. Chrome battery and upgrades from all 22 betas: 915 checks, 0 failures.
**Not done, awaiting approval:** merge to main, CI, beta package with checksum, removing the branch and worktree. The two last commits are only on this Mac.

**Correction to an earlier report:** at `fd00244` the core tests were said to pass with the Mac on Seattle time. One failed
(`LogicTests.testOverdueDistinguishesDateOnly`), hidden by how the output was filtered. The test itself built an old-style value. It was fixed in `7094589`, and all 458 now pass in 8 zones.

# Experiments, 2026-12-23

`~/NexusArchive/experiments/2026-12-23-mobile-calendar/`, invented data only, built on `feature/v1.4.4`. One command, `./mobile-sim.sh`, builds, runs three simulators at
once, then two phones in turn, then the core's own tests on iOS (about 4 minutes; keep the Mac's lid open).

| Question | Result |
|---|---|
| Do calendar parts written for reuse work on a phone? | Yes: hold-and-drag, scrolling, week swipe, one repeat moved or deleted, school and local time, India to Auckland, largest text, landscape week |
| Two phones through a folder? | Yes: Los Angeles and India agree, a repeat deleted on one goes on the other, another account's file is refused |
| Sign-in check screen | Works against the invented school: signed in, readers run hidden from the page, survives relaunch, forgets. **Real Schoology: not tried** |
| Shared core on iOS | 478 tests, 0 failures, 1 skipped |
| CloudKit without a membership or account | The app builds and `CKSyncEngine` starts. Account status "none"; sending fails with "not authenticated" and **the unsent change stays queued**. Sync itself: not shown |

What went wrong and was fixed: the day opened at midnight; a gesture on the week strip never fired over its buttons; a question could not open while a sheet was
closing; one test passed without showing what it claimed (the week on a folded Duo) and now checks for it.
