# Roadmap

The agreed order of work. Nothing here is started until the owner says so; details live in each release's plan and the changelogs.

## V1.4.4 (done, 2026-12-24)
- Calendar overhaul.

## To the first release (order proposed 2026-12-28, for the owner to confirm)
1. **One app on the owner's phone.** Done on 2026-12-28. What only the owner can still try there: the end of `phone-session.md`. A free account's apps stop opening after seven days (next: 2027-01-05).
2. **Extension 1.5.0 in the Chrome Web Store.** Its look is being designed again (`HANDOFF.md`); 1.4.50 goes to no tester. What is left is the owner's: `NexusExtension/store/release-checklist.md`, the name and the licence in `licensing.md`, a public address for the privacy policy (`Website/`, built, not deployed).
3. **Desk 1.5.0.** The sweep is done (build 65). `NexusDesk/scripts/package.sh` makes the copy to give away and was rehearsed without a certificate (`NexusDesk/docs/release.md`). Missing: a paid membership with a Developer ID certificate, Apple's notarization, the store's extension ID. It looks for updates once the service has an address and the owner has made the release key (`updates.md`); until then a new version is downloaded by hand.
4. **Mobile in TestFlight, then the App Store.** A paid membership; **Schoology's terms** (`licensing.md`) and the reviewers' way in (`app-review.md`); a week of the owner's daily use; a second school. The iPad was only tried in the simulator.

## Windows and Android (private beta since 2026-12-29)
1. **A tester on both,** for a school week: a real school's sign-in on Android, a physical Windows computer, reminders, sleep, a second screen.
2. What the tester finds. Then 0.9.0, when `versioning.md`'s condition is met.
3. Overlap warnings and classes linked to courses, as the extension has them; bookmarks; dragging in Android's calendar.
4. Before the public: a certificate for Windows, a Play account, and the same open questions about terms and the name as the others.

## Online services (Cloudflare; built 2026-12-30, not deployed)
Website, feedback and dashboard, community, updates, accounts and sync work on a developer's computer (`Cloud/`, `cloudflare.md`). Next: a development copy at Cloudflare behind its key (needs the owner's sign-in), then a security
review by somebody else, then the points at the end of `accounts.md`, and only then the public.

## After it
- Historical grade reconstruction, letter-grade insights and multi-year GPA. Recorded grade history is never replaced by reconstructed values.

## Later, each only when the owner asks
- Linux: the extension in Chrome; an app is not planned.
- iCloud's own database instead of a shared folder (needs a paid Apple membership).
