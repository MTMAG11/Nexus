# Versioning

**Up to and including 1.4.4: one public version for the whole ecosystem.** From the next release there are two tracks: see
"Two tracks" at the end. The version is kept in [`version.json`](../version.json); Nexus Extension and Nexus Desk both show it.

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

## Two tracks (decided by the owner, 2026-12-24)

1.4.4 is the last release under the single number. It is one release of the extension and Desk by the rules above. After it:

| Track | Products | Public number | What must only ever rise |
|---|---|---|---|
| Extension | the Chrome extension and its Safari build | their own, shared, continuing from 1.4.4 | `manifest.json` `version` (next after 1.9.10) |
| Native apps | Nexus Desk and Nexus Mobile | shared, starting at **1.5.0** | `CFBundleVersion`: one counter for both apps, continuing from Desk's 22 |

- **Mobile stays `0.x`** until its first finished release, which joins the native track. 1.5.0 is not to be released early.
- One build counter, so a build number names one commit in either app and neither ever goes backwards. Mobile's alpha is build 1, so joining is a
  rise. Skipped numbers cost nothing.
- 1.5.0 is above every Desk marketing version ever used except Desk's own old 1.5.0 (build 12, before the numbers were unified). Say "1.5.0 (build N)"
  where the two could be confused.
- Nothing already recorded changes: `history` in `version.json`, tags, manifests, build numbers and beta packages stay as they are.
- **Compatibility never depends on these numbers.** Backups go by their schema, sharing by the sync protocol and the exchange's own `v`. An extension and
  an app of any two versions work together while they share a protocol. No code may compare public versions across products.

To be done with the first release after 1.4.4, not before: `version.json` gets `extension: {public, manifest}` and `native: {public, build}` beside the
untouched `history`; `scripts/version.py` writes the manifest, Desk's settings and a new file for Mobile, and refuses a manifest or build that does not
rise; the usual upgrade tests; tags that name their track (`extension-v…`, `native-v…`).
