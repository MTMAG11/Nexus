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
pictures of it go to a scratch folder, not into the repository. All data is invented.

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

## Real-Chrome test of the packaged extension (V1.0.2)

`tests/e2e/run.py` loads the **packaged** extension into a real Chrome through the DevTools protocol
(`Extensions.loadUnpacked`, Chrome 136 or newer) with a throwaway profile, and drives it against a synthetic
Schoology-like site served from `127.0.0.1` over a temporary self-signed certificate (so the real `*.schoology.com`
content-script match applies). It touches no real Schoology account and no real data.

```bash
./scripts/package.sh && rm -rf /tmp/nx-ext && mkdir /tmp/nx-ext && unzip -q build/nexus-extension-*.zip -d /tmp/nx-ext
python3 tests/e2e/run.py /tmp/nx-ext /tmp/nx-shots
# update from the previous package, in place (needs the old ZIP):
python3 tests/e2e/update.py <old>.zip build/nexus-extension-1.6.0.zip /tmp/nx-shots
```

It checks install and extension ID, granted permissions, that Native Messaging is unavailable, first-run onboarding,
the popup, Classic / Enhanced / Redesigned, theme switching, course cards and GIF pictures, the side rail and Activity tab,
Original and "bring Nexus back", assignment pages with a native submission form, a test page that must stay untouched,
the extension pages, Refresh against a page with no courses, settings persistence, the Desk page with the link off, and
account switching. It is not part of CI (it needs a desktop Chrome). It does **not** test a real school's Schoology.

## V1.1.0: first-run and extraction tests
- `scripts/test.sh` adds scanner checks for the staged modes (discovery reports courses first and walks no folders; slices resume
  from a saved frontier and together reach every folder once; a course that never answers does not stop the others; deadline;
  no address requested twice; full scan semantics unchanged), service-worker checks (automatic first discovery, one run for
  several tabs, courses saved while running, results of another account discarded, resumable walk, sign-out pauses it, silent
  worker recorded as interrupted, account change forgets the walk) and UI checks for the honest status wording.
- `tests/e2e/first_run.py <package-folder> <screenshots> [port]`: a real Chrome, fresh profile, no Nexus Desk, against a synthetic
  school (`tests/perf/synth.py`). Covers a slow site, a course that never answers, a signed-out session, three tabs at once, a
  reload in the middle of a scan, and Cancel.
- `tests/perf/perf.py <package-folder> <small|typical|large> <latency-s> [--click] [cap=N] [port=N] [index=1]` prints one JSON line:
  time to the interface, first card, all cards, first and upcoming assignments, scan end, index end, request counts and duplicates.
  `--click` presses Refresh the way a V1.0.x user would. **Synthetic only**: it does not measure real Schoology.

## V1.2.0
- `core.test.html`: grade parsing (numeric, letter, both, unknown), scale validation, GPA (unweighted, weighted, custom scale/levels,
  credits, periods, incomplete), history (observe, dedupe, gaps, series, caps), store sanitizing and the new ops.
- `ui.test.html`: Grades tabs, GPA inside Grades with weighting off by default, scales, three-dot menu position and size, cover height
  (global and per course), card tasks synced with To Do, undo, hidden codes.
- Fixtures are synthetic. None is a recording of real Schoology.
- Packaged checks: `tests/e2e/run.py`, `first_run.py`, and `update.py <1.1.0 zip> <new zip>` (data survives an update).

## Official grades in the packaged extension (V1.3.0)
`tests/e2e/grades.py <extracted-package> <screenshots>`: one request for the report, what is shown and stored, a redirect
to another site, a sign-in page, the account lock and a second account. Synthetic data only.

`tests/e2e/links.py <package> <screenshots>`: grade report numbers that differ from the course list, and the dashboard GPA panel.

`tests/e2e/history.py <extracted-package> <shots>` (1.3.3): 200 past items in the packaged extension, and the navigation layouts.

## Backup and restore (V1.3.5)
- `python3 tests/e2e/backup.py <extracted-package> <shots>`: choose a file on the Settings screen, read it, restore it.
- `tests/e2e/update.py` also exports the upgraded install and restores it into a clean profile, comparing values.

## Security (2026-12-31)
- `tests/e2e/boundary.py <package> <out>`: a school page that is not on our side, two students, sign-out in one of two tabs, a school that does not answer, files made to do harm. Run it with every change to `page/`, `guard.js`, `background.js`, `app/frame.*` or `vault.js`.
- `tests/page.test.html` also loses answers of the worker (`__nexusLose` in `tests/frames.js`): Nexus has to stay and ask again.
- `tests/e2e/backup.py`: a locked backup, a wrong password, a changed file.
