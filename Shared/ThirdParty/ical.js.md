# ical.js (vendored)

| | |
|---|---|
| Project | ical.js by Philipp Kewisch and contributors, https://github.com/kewisch/ical.js |
| Licence | Mozilla Public License 2.0 (`Shared/Sources/NexusCore/Resources/ical.js-LICENSE.txt`) |
| File | `Shared/Sources/NexusCore/Resources/ical.min.js`, 91,724 bytes |
| SHA-256 | `74b6aa16936daa102ca216a29c8c25b53468762dd793bd9b106074aaa7961c65` |
| Added | Nexus Desk V1.0 (2026-12-15); unchanged since |
| Version | **Not stamped in the file** (the minified build does not export `ICAL.version`). It is the single-file `ICAL` global build; the exact release was not recorded when it was added. |
| Used for | parsing Schoology's iCal feed in `ICal/ICalParser.swift`, inside JavaScriptCore with no network access |

To record the exact version: download the candidate release from the project's npm package or GitHub releases, compare its
`dist/ical.min.js` SHA-256 with the one above, and write the matching version here. When updating, replace both files,
update the hash and date, and run the whole Swift suite (`ICalTests`, recurrence and Schoology feed cases).
Nothing else in the repository executes third-party JavaScript, and ical.js is never given a network.
