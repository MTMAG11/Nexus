# Hardening, 2027-01-02

An outside review of `b7a702b`, and everything found while going after it. Nothing here was ever open to the public unless it says so. This page is the list; how each thing works now is in the page named beside it.

## From the outside review

| | Finding | Now | Checked with |
|---|---|---|---|
| High | Two devices changing keys at once | Fixed: each says so first, one of the two counts for everybody, a removal is never forgotten (`device-ring.md`) | every order of reading and writing, Swift and JavaScript (`RingRaceTests`, `race.test.mjs`) |
| High | A creator's name could change between reading and approving | Fixed: the yes counts only for exactly the words that were read | `community.test.mjs` |
| High | Community shares Cloudflare's limits with feedback | **Made smaller, not gone.** Own database, own part of the day's numbers, own switches. Requests that are turned away still count for the whole account; only a second account or a paid plan ends that (`community.md`) | `community.test.mjs`, a full day simulated |
| High | Report texts could keep private things | Fixed: the same cleaning as feedback, contact shown only when asked for and written in the Record, deleted by date. **No cleaning by rules catches everything**, such as a name written out | `community.test.mjs` |
| High | Commits that skipped CI | Every workflow ran on the later commits, see below | GitHub |
| Medium | Names could be taken twice | Fixed: the database itself lets each be there once | six at once, eight times |
| Medium | A group could hide an entry by reporting it | Fixed as far as it can be: two reasons only, different networks, never a cleared or picked entry, ten a day at most, everything else waits for a person | `community.test.mjs` |
| Medium | A theme taken down was kept for 24 hours | Fixed: five minutes at most | `community.test.mjs` |
| Medium | Blocked creators can come back | **Made harder, not impossible.** Without accounts nobody can rule it out. Their looks, names and that day's network are known again, newcomers get two places, and a person looks at everything | `community.test.mjs` |
| Medium | Remix licenses | Fixed: the license of the revision that was really taken counts | `community.test.mjs` |
| Medium | Two devices adding a school at once | Fixed: a file for each school | `RingRaceTests`, `race.test.mjs` |
| Medium | Windows and Android appended schedules | Fixed: same year replaces after saying so and can be undone, another year goes beside, everywhere the same | `CommunityTests`, `schedule` vectors |
| Medium | Changing what is published had no button | Fixed in every app and the extension | `CommunityTests`, `community.py` |

## Found while looking

**High**
- Turning the calendar export off while something was being written could put events back. Fixed.
- A calendar that failed halfway could make Nexus believe the student had deleted events, and it would never write them again. Fixed.

**Medium**
- Changing the Google account of the calendar export left the old account's events behind. Fixed; if Google no longer lets Nexus in there, they stay.
- One Google calendar with trouble held up all others. Fixed.
- Approving a theme in the moment its maker sent a newer one left an entry that could be seen and not opened. Fixed.
- The apps offered to attach a picture to feedback, which the real service refuses together with the report. Fixed: words only, as in the extension.
- The apps sent how Nexus is set up unless it was unticked. Now only when ticked.
- Apple's privacy file said nothing is collected, although feedback can carry an email address. Fixed, and checked against the code from now on.
- Installing an update on the phone without the App Group emptied the widgets. Fixed in the script.

**Low**
- Android with large letters: cut names, times and tabs, and a bar at the bottom that broke its words. Fixed and looked at.
- Films out of sight went on playing on Windows and Android. Fixed.
- A broken address at the dashboard counted as a fault of ours. Fixed.
- Twelve test pictures in the extension's folder (invented data, in no package). Taken out.
- GitHub never finished the iPhone's tests after 2027-01-02: one asked for the calendar and waited for an answer nobody could give. Access is given beforehand now, and a missing one is a failure and no skip.
- Two tests of the browser with Nexus Desk still expected the sharing protocol before this one. The programs were right.
- Some tests could not be listed or compiled by older tools, one compared colors as text, and an orphaned stand-in could make Drive's test fail. Fixed; the scripts refuse to start then.

## Looked at and found right
Passkeys, sessions and the dashboard's Record; what a page may ask of the extension; where secrets are kept on each system; sign-in at Google; dependencies (`npm audit`: none known); secrets in the repository (none found); the published 1.5.0 against the new service before and after its new tables; the website's privacy page for what is public today. **All of this was looked at by the one who wrote it.** It does not replace the outside review.

## Open
- **One Android test run failed once and never again** (`FlowTests`, five runs after it passed). Which test it was is not known, because the next run wrote over the report. A failure is named from now on.
- An outside security review before sync or Community opens.
- Going back in time and rolling back were never tried on the real service, only written down from Cloudflare's own pages.
- Never on real devices: deleting everything from Drive, moving to another Google account, two devices changing keys at once, Windows from scratch, Android at all. `real-world-tests.md` has the steps.
- Google's reviews, signing for Mac and Windows, Apple's membership: `release-1.6.md`, `app-review.md`, `windows.md`.
