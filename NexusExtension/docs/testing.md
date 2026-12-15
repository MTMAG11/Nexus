# Testing: what is verified, and how

`./scripts/test.sh` runs everything below and exits non-zero on failure.

| Level | What | Where |
|---|---|---|
| Static | JS syntax for every file in `src/`; manifest permission/host/CSP/script-reference rules; banned DOM/code APIs; no network calls in interface layers; packaging contents | `scripts/check.sh`, `scripts/package.sh` |
| Automated, headless Chrome, made-up data | Parser against synthetic Schoology pages; sync, background messages, Desk gating, account switching, grade-history hook | `tests/parser.test.html`, `tests/sync.test.html` |
| Automated, headless Chrome, pure logic | Grade engine, GPA, themes (valid/invalid/malicious), settings, storage and migrations, assignments, search, safe DOM building | `tests/core.test.html` |
| Automated, headless Chrome, interface | Every screen drawn with synthetic data and an empty install; clicking, saving, resets, onboarding; what-ifs never change collected data | `tests/ui.test.html` |
| Automated, headless Chrome, in-page | What the page script adds, removes and never touches; failure cleanup; safe mode; palette | `tests/page.test.html` |

**Not covered by automation:** loading the unpacked extension in a real Chrome profile; real Schoology pages (anywhere, any school); the real Chrome storage quota; notifications; the Nexus Desk native bridge end to end; the in-page look on a real Schoology page (dark-mode approximation, overlay on the real home). These need manual checks; see the report's list. Nothing here claims verification against any real school.

## V1.0.1 additions

`tests/page.test.html` clicks through the real page script in headless Chrome against a synthetic Schoology-like page
(header, body, white cards, an image): Open Nexus in every mode, the single fallback, the welcome tour in every mode
(saved step, skip, reset), theme switching with no filter and per-theme identity, listener and element counts after
repeated mode/theme changes, destroy, redesigned dashboard/course/assignment, protected pages, other-account
restriction, failure cleanup and the palette. `tests/sync.test.html` adds account-isolation cases (unknown identity,
stale tab, two accounts, two schools, malformed ids). `tests/core.test.html` adds deadline, offset and identity cases.
`tests/ui.test.html` covers course-card customisation, drag-free reorder, hide/restore, cover validation and literal
`null`/`undefined` text. `scripts/check.sh` forbids `replaceChildren(` in interface code (use `NexusUtil.setChildren`).

`tests/visual.html` renders the synthetic page in any mode and theme (`?theme=&mode=&shot=home|course|native|onboarding`);
`docs/screenshots/` holds the images made from it. All data in them is invented.

What is **not** covered by automation: loading the packed extension into Chrome (Chrome stable ignores
`--load-extension` in headless mode), and any real signed-in Schoology page. Those are manual checks.

### Measured scanner requests (synthetic fixture school: 2 courses, 5 assignments)

| Run | Requests | Bytes | Assignment pages read |
| --- | --- | --- | --- |
| full scan, nothing cached | 12 | 13,090 | 4 |
| full scan, cached an hour ago | 8 | 7,685 | 0 |
| quick refresh, cached an hour ago | 8 | 7,685 | 0 |
| quick refresh, cached 7 hours ago | 10 | 10,664 | 2 |
| forced refresh | 12 | 13,090 | 4 |

These describe the fixture only. The scanning algorithm and its caching are unchanged from V1.0, so no speed-up is claimed.
