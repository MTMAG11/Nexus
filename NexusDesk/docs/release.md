# Giving Nexus Desk to others

Nothing has been given away or sent to Apple. State of 2026-12-29.

| | State |
|---|---|
| Package | `scripts/package.sh`: Release for Apple silicon and Intel (35 MB zipped), signed from the inside out, hardened runtime, checked, zipped. Without a certificate it is a rehearsal |
| Hardened runtime | Tried with a signed copy on data of its own: starts, stays up, runs its scripts (JavaScriptCore needs no exception) |
| Permission to be debugged (`get-task-allow`) | Xcode puts it into a Release build made like ours, and Apple refuses it. The script takes it out and checks |
| Calendar, Reminders | Need an entitlement of their own once the runtime is hardened: `App/Nexus.entitlements`. **To be tried with a real certificate:** macOS ties the permission to the signature, so whoever used an unsigned Desk is asked again |
| Widget | Sandboxed, may touch one folder. With a real team it can use an App Group instead |
| Certificate | **Missing.** Developer ID, part of the paid Apple membership (owner) |
| Notarization | `IDENTITY=… PROFILE=… scripts/package.sh --notarize`, by the owner: it uploads the app to Apple |
| Updates | **None built in.** Version, build and data are safe over an older copy; a student downloads the new one. Sparkle or the Mac App Store are the choices; Sparkle needs a public address for its list, the store a sandbox, in which the connection to Chrome as it is would not work |
| Extension | The store's copy has an ID of its own that Desk has to know first (`NexusExtension/store/release-checklist.md`) |

A first try on a second Mac, or a new user on this one, before anybody gets it: open the ZIP as downloaded, first start, connect the extension, allow Calendar.
