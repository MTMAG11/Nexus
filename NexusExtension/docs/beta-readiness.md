# V1.0.2 beta readiness record

Version: Nexus Extension **V1.0.2** (manifest `1.5.2`). Distribution: a ZIP loaded unpacked by invited testers. Nothing is
published and nothing is on the Chrome Web Store. Store preparation is postponed.

## CI failures: root cause

Three consecutive `Nexus Extension` runs (`349ed41`, `1521fdc`, `8193309`) ended "cancelled" after about 15 minutes.
Their job had **zero steps**: GitHub reported "The job was not acquired by Runner of type hosted even after multiple
attempts" and "Due to capacity constraints, jobs targeting macOS arm64 runners may experience longer queue times".
No test ever started, so no test failed. A run that did get a runner (`3b5325d`) finished its tests in seconds after
waiting about 10 minutes in the queue.

The tests need Chrome and a shell, not macOS. Fix: the extension workflow now runs on `ubuntu-latest` (Chrome is
preinstalled; `CHROME_FLAGS=--no-sandbox`), `scripts/test.sh` finds Chrome on the PATH, limits each test page to 5 minutes of
real time (a hung browser is reported as a failure, not a stall), and `scripts/check.sh` uses `node --check` where
`jsc` (macOS only) is missing. Timeouts were not raised and no test was removed. The first Linux run exposed one real gap
(the syntax check silently "not run"), which that change fixes.

## Defects found and fixed while verifying

- **Course pictures never appeared on the cards.** Pictures were saved but the course view dropped the field, so neither
  uploaded images nor GIFs showed. Found by the real-Chrome test; fixed in `core/assignments.js` with a unit test that
  checks the card itself, not only storage.
- **Native Messaging is now an optional permission**, so a standalone install does not show Chrome's native-application
  warning and the API does not exist until the student turns the Nexus Desk link on (see `security-and-privacy.md`).
- The onboarding no longer offers a Nexus Desk switch that could not work from a Schoology page.
- Welcome-tour and popup wording corrected after the interface changes.

## Verification (actual, this machine)

Automated suite (`./scripts/test.sh`): static checks pass; parser 65, sync 140, core 162, UI 78, page 98 checks, 0 failures;
packaging passes (48 files).

Real Chrome 159 test of the **packaged** extension (`tests/e2e/run.py`, a throwaway profile, a synthetic Schoology-like
site on `127.0.0.1`, no Nexus Desk host registered): 37 checks. Verified: it installs with the expected ID; granted
permissions are exactly `storage`, `offscreen`, `alarms` and Schoology; `chrome.runtime.sendNativeMessage` does not exist;
first run shows the tour and the default Enhanced look; onboarding completes and is remembered; popup logo and controls;
Classic, Enhanced and Redesigned switch live; theme switching; course cards; choosing a GIF picture saves and shows it;
side rail, Activity (native feed untouched), Assignments; Original restores the page exactly and "bring Nexus back"
works, including through the same message the toolbar popup uses; an assignment page keeps its native submission form
untouched and visible; a test page (`/quiz/.../take`) gets nothing from Nexus; the Open Nexus page; Refresh against a
site with no courses ends cleanly; settings persist across reload; the Desk page opens with the link off; a different
signed-in account sees none of the first account's courses or assignments; the Desk link stays off by default.

## What was not verified

- **No real school's Schoology.** Everything ran on synthetic pages. Real page structure (especially the `#header` element
  the Redesigned layout sits under), real assignment and grade pages, real logout and sign-in flows, school SSO and
  school-specific themes are unverified. Do not claim multi-school compatibility.
- The real toolbar popup window was exercised as a tab plus the same tab message it uses, not as an opened popup.
- The optional-permission prompt for the Nexus Desk link (needs a user click in a desktop Chrome with Nexus Desk
  installed) and the Desk link itself were not exercised.
- Chrome only, 116 or newer. Edge, Firefox and Safari untested. Managed school browsers may block unpacked extensions.
- Only `*.schoology.com`. Schools on other addresses are not supported.
- Official gradebook extraction is not implemented (`gradebook-evidence.md`); grade figures are estimates.
- Parsers are tested on synthetic fixtures only; a real school may expose pages they do not understand. Such pages fall
  back to "nothing found" rather than guessing.
- The betas do not encrypt data at rest; it is in Chrome's extension storage on that device. The store's copy encrypts it.

## Privacy and security review (code inspection plus the real-Chrome test)

- **Network**: no `fetch` outside Schoology (same-origin reads in the content script, same-origin-validated reads in the
  hidden offscreen page). No analytics, beacons, remote code, `eval`, or markup injection (`check.sh` enforces).
- **Credentials**: never read or stored; a login form only makes a refresh stop with "sign in".
- **Account isolation**: data is keyed by school and signed-in account; unknown identity is refused for writes and shown
  as restricted; a verified account change clears the collected list. Tested on the page and in real Chrome. Notes and
  bookmarks stay with their own account.
- **Logout / shared computers**: nothing is cleared at logout. Saved data stays in the browser profile until the student
  erases it (Settings, Data) or removes the extension. On a shared profile this means the next person using that
  Chrome profile could open Nexus pages; they would only see data that matches the account detected on the page. Use a
  separate Chrome profile on shared computers.
- **Schoology HTML** is parsed as data and rendered with text nodes only. **Images** (course pictures, backgrounds) are
  accepted only as validated `data:` URLs of PNG, JPEG, WebP or GIF within size limits; no remote images.
- **Popup** shows a count of saved assignments and the school host, not titles or grades.
- **Permissions** are the minimum above; Manifest V3 service worker; content scripts only on Schoology; no
  web-accessible resources; no `externally_connectable`.

No release-blocking privacy defect was found. The remaining blockers are the unverified items above.

## Extension identity (for later)

The manifest carries a `key`, which fixes the extension ID to `dnbacdgjknkfkiokddeebkfkaeeblbdd` for unpacked installs,
so settings stay put and Nexus Desk's allowed ID keeps matching, whichever folder it is loaded from. A Chrome Web Store
upload would get a different, store-assigned ID: its storage would start empty and Nexus Desk's native-messaging
manifest would have to allow that new ID as well. Do not publish until that is planned.
