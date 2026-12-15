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
