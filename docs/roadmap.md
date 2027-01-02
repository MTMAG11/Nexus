# Roadmap

The agreed order of work. Nothing here is started until the owner says so; details live in each release's plan and the changelogs.

## V1.4.4 (done, 2026-12-24)
- Calendar overhaul.

## Priorities (kept up to date; 2026-12-31)
1. **Testers move to the hardened extension.** The owner hands out the newest package; older ones are no longer used.
2. **An outside security review** of extension, accounts and service. Nobody has looked who did not write it.
3. **A protected copy of the service at Cloudflare,** free plan, behind its key, invented data only (`cloudflare.md`, "Before the first copy"). Needs the owner's yes.
4. **Chrome Web Store: comes first now** (owner, 2026-12-31). Package, listing, policy, pictures, website and the way from a beta are ready. What is left is the owner's: `NexusExtension/store/release-checklist.md`, "Needs the owner".
5. **Certificates:** Apple's membership (notarized Desk, TestFlight) and one for Windows. Until then every download is unsigned for its system.
6. **The update key** (`updates.md`), then an end date in signed update lists and a warning when a list is older than it should be.
7. **Phone and home network:** try the new signed visits between a real Windows computer and a real phone; both need the new build.
8. Performance scripts adapted to the frame; the measured cost of the frame on a real school page.

## One Nexus on every device (foundation built 2027-01-01, offered nowhere)
Without an account, through the student's own Google Drive, or through Nexus Cloud: [device-ring.md](device-ring.md). In order:
1. Done: the owner's Google Cloud project, in Testing mode. Still to make there: the clients for Windows and Android. The Calendar API is on (2027-01-02; `calendar.md`, "Other calendars").
2. **A real Drive:** a Mac and an iPhone did it. Left: a Windows computer, an Android device, the extension, and two real devices for a week. School accounts are often blocked.
3. Done: Google Calendar beside Apple's (hidden), Recently deleted in the extension, moving to another Google account, and notes, bookmarks and GPA setup on every device.
4. Somebody else looks at the keys and the digits.
5. What is left to try with real accounts and devices: [real-world-tests.md](real-world-tests.md). Windows needs a signature first; the Microsoft Store gives one for free (`windows.md`, "Signing").
6. Privacy page, the store's data form, the store's manifest; then the owner decides on the version it is offered in.
7. Nexus Cloud stays shut until its own list is done (`accounts.md`).

## Nexus Desk as a place for Schoology (built 2027-01-02)
Everything a course has, read on the Mac itself: `schoology-coverage.md`. In order: a real school; what the owner finds; the look, together with the owner; then the same for Windows.

## The native apps' look (first pass built 2027-01-02)
`DESIGN.md`, "The native apps". In order: the owner's review on real devices; then the pages that only got new colors so far (a course, Grades, Calendar, Settings); dragging the parts of Today on Windows and Android; the picture wall of Desk's first screen on the others; real frame rates and battery on a Windows laptop and an Android phone.

## To the first release (order proposed 2026-12-28, for the owner to confirm)
1. **One app on the owner's phone.** Done on 2026-12-28. What only the owner can still try there: the end of `phone-session.md`. A free account's apps stop opening after seven days (next: 2027-01-05).
2. **Extension 1.5.0 in the Chrome Web Store.** Its look is being designed again (`HANDOFF.md`); 1.4.50 goes to no tester. What is left is the owner's: `NexusExtension/store/release-checklist.md`, the name and the licence in `licensing.md`, a public address for the privacy policy (`Website/`, built, not deployed).
3. **Desk 1.5.0.** The sweep is done (build 65). `NexusDesk/scripts/package.sh` makes the copy to give away and was rehearsed without a certificate (`NexusDesk/docs/release.md`). Missing: a paid membership with a Developer ID certificate, Apple's notarization, the store's extension ID. It looks for updates once the service has an address and the owner has made the release key (`updates.md`); until then a new version is downloaded by hand.
4. **Mobile in TestFlight, then the App Store.** A paid membership; **Schoology's terms** (`licensing.md`) and the reviewers' way in (`app-review.md`); a week of the owner's daily use; a second school. The iPad was only tried in the simulator.

## Windows and Android (private beta since 2026-12-29)
1. **A tester on both,** for a school week: a real school's sign-in on Android, a physical Windows computer, reminders, sleep, a second screen.
2. What the tester finds. Then 0.9.0, when `versioning.md`'s condition is met.
3. Overlap warnings and classes linked to courses, as the extension has them; bookmarks; dragging in Android's calendar.
4. **Before the public, Windows has to be signed:** Smart App Control blocks it otherwise, with no way past (seen on a real laptop, 2027-01-02). The Microsoft Store signs it for us; prices and rules still to be checked. Also a Play account, and the same open questions about terms and the name as the others.

## Online services (Cloudflare; built 2026-12-30, not deployed)
Website, feedback and dashboard are live; community, updates, accounts and sync work on a developer's computer (`Cloud/`, `cloudflare.md`). Next: a development copy at Cloudflare behind its key (needs the owner's sign-in), then a security
review by somebody else, then the points at the end of `accounts.md`, and only then the public.

## After it
- Historical grade reconstruction, letter-grade insights and multi-year GPA. Recorded grade history is never replaced by reconstructed values.

## Later, each only when the owner asks
- Linux: the extension in Chrome; an app is not planned.
- iCloud's own database instead of a shared folder (needs a paid Apple membership).
