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
