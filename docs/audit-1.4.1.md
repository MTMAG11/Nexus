# Repository audit for 1.4.1

What was reviewed, what was changed and what was left, so the next version starts from facts. Behaviour was not changed
except where stated.

## Changed

| Finding | Change |
|---|---|
| Two product version numbers that had drifted (extension 1.4.0 / manifest 1.9.0, Desk 1.5.0) and values repeated in four places | `version.json`, generated manifest and xcconfig, a check in `make check` and in packaging |
| The Swift core lived inside the Mac app folder and its package also built the bridge | `Shared/` (platform-neutral core) and `NexusDesk/Package.swift` (Mac transport); portability enforced by a check and an iOS compile in CI |
| Chrome's native messaging framing, caller check and manifest install were inside the core | moved to `NexusNativeMessaging`; the request handler (`BridgeHost.handle`) stays in the core so another host can reuse it |
| XcodeGen output was ignored by git, so Xcode edits were lost and a second tool was required | committed Xcode project and workspace; XcodeGen retired; CI no longer installs it |
| Test vectors lived in `docs/` among prose | `Contracts/` |
| A development build used the real app's bundle ID, so it shared permissions with the installed app, and its Install Connection button could re-register Chrome's native messaging host to the dev build | Debug builds are "Nexus Desk Dev" (`com.nexusdesk.app.dev`), run on separate data in Xcode and `make desk-dev`; Install Connection is refused while on test data |
| The reply-size limit was defined in the transport layer but asserted by core tests | one constant, `BridgeHost.maxReplyBytes` |

## Reviewed and found sound

- **Native messaging:** the host starts only for our extension's origin (exact match, no wildcard); framing refuses oversized
  and truncated frames without allocating the claimed size; JSON depth is limited; replies are paged below Chrome's 1 MB.
  The host never writes the database; approved changes are queued as private (0600) files.
- **Account isolation (Desk):** a link records one Schoology account; a different account is refused when requested and
  again when the queued batch is applied.
- **Persistence:** every write is one transaction; numbered migrations copy the database first; a newer database is
  refused; backups are authenticated (AES-GCM) so a changed file is rejected before anything is restored.
- **Extension permissions:** `storage`, `offscreen`, `alarms`; optional `nativeMessaging`, `notifications`; Schoology host only;
  a static check fails the build if that grows.

## Known limitations and risks (not changed)

1. **Extension calendar data is not separated by Schoology account.** Grades, history and notes are per account; `nx:cal`
   (your own events and schedules) is one calendar per Chrome profile. On a profile shared by two students, both see the
   same personal events. Sharing with Desk is still account-checked. Separating it needs a data migration and belongs in 1.4.2.
2. **Signing:** builds are ad-hoc signed (`-`), without the hardened runtime or notarization. Distribution outside this
   Mac needs a Developer ID certificate, hardened runtime (check that JavaScriptCore still works without JIT) and notarization.
   A Chrome Web Store copy gets its own extension ID, which the app must be taught to allow (see store/release-checklist.md).
3. **`xcode-select` still points at the Command Line Tools** on this Mac. The scripts use the installed Xcode for the run
   (`scripts/xcode-env.sh`); `sudo xcode-select -s /Applications/Xcode-27.3.0.app/Contents/Developer` makes plain `xcodebuild` work everywhere.
4. **Vendored ical.js** (MPL-2.0) has no version recorded in the repository. Record it next time it is updated.
5. **Real Chrome and Schoology integration** can only be exercised by the owner (docs/verification.md).
6. Desk's SwiftUI views are large single files (several 500 to 770 lines) and `AppModel` holds much of the logic. Splitting
   them is cosmetic until the 1.4.2 redesign touches them, so it was left.
7. `SWIFT_VERSION = 5.0` language mode; moving to Swift 6 strict concurrency is a separate project.
