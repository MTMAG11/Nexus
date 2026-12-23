# V1.4.4 and Nexus Mobile: planning (2026-12-22)

Status: **proposal, uncommitted, not approved.** Nothing here changes production code. Written by Claude Opus 5.6 (Claude Code).

| Document | What it settles |
|---|---|
| [calendar-spec.md](calendar-spec.md) | V1.4.4: the confirmed calendar faults and what to build |
| [mobile-architecture.md](mobile-architecture.md) | What is shared, what is new, screens, alpha scope, appearance |
| [schoology.md](schoology.md) | Ways to reach Schoology from a phone: verified facts, unknowns, recommendation |
| [sync.md](sync.md) | How three products exchange data, and the fallback |
| [iphone-guide.md](iphone-guide.md) | Setting up a real iPhone, what can be automated |
| [testing.md](testing.md) | What runs while developing, on each commit, before a release |
| [roadmap.md](roadmap.md) | Phases, dependencies, exit conditions |
| [experiments.md](experiments.md) | What was run tonight, and the results |

## In short

1. **The calendar has a data fault, not only a design one.** Nexus Desk stores your own events as moments in time, although the
   agreed format says written clock time. After travel to another zone they move, deleted repeats return, and dragging one sends the wrong
   time to the extension. This is the first thing to fix, and the phone must not be built on top of it.
2. **The Swift core already runs on iOS.** 463 tests, 0 failures, 1 skipped, unmodified, on an iPhone simulator.
3. **The extension's Schoology readers run unchanged in an iPhone app**, against an invented school. Whether your real school's sign-in
   allows an in-app browser is the largest unknown, and only you can test it.
4. **Keep the sync protocol; add a new carrier.** iCloud (CloudKit) between Mac and phone, with the Mac as the extension's gateway.
   Until you have a paid Apple membership: encrypted files in a folder you choose.
5. **Native app with a web fallback**, not a wrapped website, and not a port of the grade engines (they run as they are).

## Decisions only you can make

1. **V1.4.3.1:** go ahead with merge, CI, beta package and clean-up? (All checks pass; see experiments.md.)
2. **Which clock the calendar uses while you travel.** Recommended: the school's clock everywhere, with a small switch to local time that
   appears only when the two differ. It matches the extension and the present roadmap.
3. **Widgets leave V1.4.4.** Recommended: build them once, for Mac and iPhone together, after the shared snapshot exists.
4. **Apple Developer Program, 99 USD a year.** Not needed to start. Needed for iCloud sync, TestFlight and installs that last more than 7 days.
   If you are under the age of majority where you live, a parent or guardian has to enrol.
5. **How you sign in to Schoology:** school page, Google, Microsoft, or email and password. This decides which route is tested first.
6. **Schoology's terms.** Read the PowerSchool/Schoology terms and your school's policy yourself (their page blocks automated reading) and
   decide whether reading your own pages in a personal app is acceptable to you. App Store release needs a clearer permission than that.
7. **Mobile before V1.4.5?** Recommended: yes. The phone alpha is worth more than reconstructed grade history.

## Risks and unknowns, most important first

| # | Risk or unknown | Effect | How it is settled |
|---|---|---|---|
| 1 | School sign-in refuses an in-app browser (Google does, by policy, for its OAuth sign-in) | The main data route fails | 10-minute test on your phone, before any app work |
| 2 | Terms or school policy do not allow it | Personal use questionable; App Store unlikely | You read them; optionally ask Schoology |
| 3 | Existing event data is already shifted, or is migrated in the wrong zone | Wrong event times | Migration rules in calendar-spec.md; database copy kept |
| 4 | Real Schoology pages differ from the invented ones on mobile (different layout for a phone browser) | Readers find nothing | Same phone test. Setting a desktop content mode is allowed; disguising the app is not |
| 5 | iOS gives little background time | "New grade" notices arrive late or not at all | Measured on the phone over a week. Never promise instant alerts |
| 6 | Free signing expires after 7 days | App stops opening until reinstalled | Weekly reinstall script, or the paid membership |
| 7 | Two devices recording grade history | Duplicates or lost readings | Phone keeps its own history in the alpha; union design before merging |
| 8 | CloudKit behaviour (keychain reset, account change) | Sync stops or re-uploads | Every device keeps a full copy; the cloud is never the only one |
| 9 | Free disk space, about 28 GB | Xcode builds fail | Remove tonight's experiment folder (about 0.7 GB) when no longer needed |

## First task tomorrow

Finish V1.4.3.1 (decision 1). Then **V1.4.4 step A1: events keep their written time** ([calendar-spec.md](calendar-spec.md)), starting
with failing tests made from tonight's probes. It is self-contained, protects data, and everything later stands on it.
