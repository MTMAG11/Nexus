# Versioning

**One public version for the whole ecosystem**, kept in [`version.json`](../version.json). Nexus Extension and Nexus Desk
both show it.

| Public | Meaning | Example |
|---|---|---|
| `1.x` | major development milestone | 1.4 |
| `1.x.x` | significant feature, architectural change or improvement | 1.4.1 |
| `1.x.x.x` | small fix or refinement to the preceding release | 1.4.1.1 |

## What each platform is given

Platforms do not all accept that shape, so each has its own number. `scripts/version.py` derives or checks them.

| Where | Value | Rule |
|---|---|---|
| Extension `version_name`, About page, backups | the public version | shown to people |
| Chrome `manifest.json` `version` | `extension.manifest` in `version.json` (1.9.1 for 1.4.1) | 1 to 4 integers up to 65535; **must rise every release** or Chrome will not treat it as an upgrade; recorded, not derived, because it was already ahead of the public number |
| Desk `CFBundleShortVersionString` | the first three public components (1.4.1; 1.4.1.1 also gives 1.4.1) | Apple allows at most three |
| Desk `CFBundleVersion` | `desk.build` (13) | one integer, **must rise every release**, never reset (12 became 13) |
| Sync protocol | `SharedSync.protocolVersion` / `sync.js PROTOCOL` | capability number; see sync.md |
| Database schema | `Migration.all.count` | numbered migrations |
| Import format | `formatVersion` | see import-format.md |

Sync compatibility depends only on the protocol numbers: an extension and an app with different public versions work
together if they share a protocol. Nothing compares public versions.

## Releasing a version

1. Edit `version.json`: set `ecosystem`, raise `extension.manifest` and `desk.build`; move the previous release into `history`.
2. `python3 -I scripts/version.py sync` writes `NexusExtension/manifest.json` and `NexusDesk/Config/Version.xcconfig`.
3. `make check` (the version check fails if a file is stale, a number went backwards, or a build was reset).

Desk's marketing version went from 1.5.0 to 1.4.1 when the numbers were unified. That is not a problem for a copy
dragged into /Applications (the app compares nothing), and CFBundleVersion still rose. It would matter for the Mac App
Store, which requires a rising marketing version: before the first submission, raise the ecosystem version past 1.5.0.

## Proposed: two tracks (written 2026-12-23, not adopted)

Nothing below is in force. `version.json`, `scripts/version.py`, manifests and build numbers are unchanged until the owner decides.

**Direction from the owner:** the extension keeps its own version history; Nexus Desk and Nexus Mobile share a native-app track that begins with
Mobile's first finished release.

| Track | Products | Public number | What must only ever rise |
|---|---|---|---|
| Web | Nexus Extension (and a Safari build of it, if there is one) | continues from 1.4.x | `manifest.json` `version` (next after 1.9.9 is 1.9.10 or 1.10.0) |
| Native | Nexus Desk and Nexus Mobile | one number for both | `CFBundleVersion`, **one counter for both apps**, continuing from Desk's 21 |

**Why one build counter.** Two builds made from the same source then carry the same number, a bug report's build names one commit, and neither app
ever goes backwards. Mobile's alpha is build 1, so joining at 22 or later is a rise for it too. Skipped numbers cost nothing.

**What does not depend on any of this.** Upgrades and sharing compare schema numbers, the sync protocol and the exchange envelope's `v`, never a
public version. Backups are the same: their schema decides. So the split cannot strand anyone's data, and an extension and an app of any two
versions keep working together while they share a protocol. That must stay true: no code may compare public versions across products.

### The open question: what the first shared native number is

The two instructions of 2026-12-23 name different ones: "V1.5.0 for the mobile release" and "Mobile's first finished 1.0 release".

| First shared number | Mobile | Desk (1.4.3 today) | Consequence |
|---|---|---|---|
| **1.5.0 (recommended)** | first public release is called 1.5.0 | rises | Desk never appears to go backwards; the first App Store submission of either is free to use it |
| 1.0 | reads naturally as a first release | **falls** from 1.4.3 to 1.0 | works for a copy dragged into Applications (only the build number matters there), but people and backups labelled 1.4.3 look newer than 1.0, and "1.4" would mean two different Desks |
| 1.0 for Mobile only, joining Desk's number later | 1.0, then a jump | rises | two numbers in the meantime, which is what the shared track is meant to end |

Until then Mobile stays `0.x` (now 0.1.0): not finished, not on either track.

### How it would be done, once decided

1. `version.json` becomes `{ "extension": { "public", "manifest" }, "native": { "public", "build" }, "history": […] }`. `history` is kept as it is; the
   entry for the release that splits the tracks says so.
2. `scripts/version.py` writes three files instead of two (the manifest, Desk's xcconfig and a new one for Mobile) and refuses a manifest or a build
   that does not rise, or a native build used twice.
3. Upgrade tests as for every release: the extension from every beta, Desk from the previous build with a copy of real-shaped data, Mobile from its
   last alpha.
4. Tags name the track: `extension-v1.4.5`, `native-v1.5.0`. Old tags stay.

V1.4.4 is unaffected: it is one ecosystem release under today's rules (manifest 1.9.10, Desk build 22), if and when it is approved.
