# Testing

Rule: test each rule once, at the lowest level that can fail, and test the joins end to end. No screenshot-by-screenshot suites of whole screens: they break with
every design change and prove little.

## When

| When | What | Time measured or expected |
|---|---|---|
| While developing | Core tests for the part changed; one simulator | Seconds |
| Every commit (CI) | Core on macOS **and iOS simulator** (now CI only compiles it for iOS); extension suites; vectors in both languages; a fixed list of time zones; Mobile build | Core on iOS took 15 s |
| Merge to main | The above, plus the Mobile main journeys (one device) and Desk's integration scripts | 71 s for tonight's two-account journey |
| Before a release | Full Chrome battery and upgrades from every beta; Mobile on the device matrix; upgrade from every previous Mobile build; real-phone checklist; performance | About 30 min for Chrome tonight |

Split long suites across runners. The upgrade battery does not belong on each commit.

## What covers what

| Area | Test |
|---|---|
| Dates and zones | Core with India, Seattle, Auckland, Pago Pago, UTC; both clock changes; Mac and school in different zones. Run each zone as its own process, and read the failure count from the exit code, not from filtered text |
| Calendar layout and drag | Vectors, both languages |
| Sync and conflicts | Tonight's random three-device test, made permanent with fixed seeds: lost, repeated, reordered, cut files; slow clock |
| Interrupted transfer | Cut files refused; the app killed between write and save |
| Accounts | Two accounts, switch, expire, sign out, wrong user id saves nothing |
| Sign-in, offline | The invented school server from tonight, plus server down, slow, error page, changed markup |
| Real Schoology | You, with a short checklist. Never automated, never recorded |
| Upgrades | A stored database from each released build; compare values, not counts |
| Core tests on a phone | Needs fixtures bundled first |
| Keychain, file protection, background refresh | Real phone only: the simulator skipped the keychain test |
| Notifications | Planning in core tests; one delivery test per release on the phone |
| Accessibility | `performAccessibilityAudit` on every main screen in CI; largest text and VoiceOver by hand before a release; Reduce Motion asserted in code |
| Performance | `XCTMetric` for launch, scroll and memory on the phone; Instruments for energy with moving covers. Record a baseline before setting limits |

**Devices for a release:** smallest supported iPhone, iPhone 18 Pro, Pro Max, iPhone Duo (closed and open), one iPad if it is supported; light and dark; default and largest text.

## To fix in the present suite

- 458 core tests always run on the machine's own zone. Add the zone runs to CI: they found a real fault that a normal run missed.
- Desk's app target has 4 tests. The calendar work should put its rules in the core rather than grow UI tests there.
