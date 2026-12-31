# Before the first store submission

Nothing has been submitted or uploaded. Name: **Nexus for School**, version 1.5.0, free, category Education, public. The store's rules were read on 2026-12-31; read the live pages again in the week of submission.

## Ready
| | Where, and how it is checked |
|---|---|
| The package: no `key`, no Nexus Desk, no test address, no remote code, connects to schoology.com and, for feedback, to one address of ours | `scripts/package.sh --store` (it refuses a package that breaks this) |
| Name, summary, description, category, pictures to upload | `listing.md` |
| Single purpose, a reason for each permission, data use | `permissions.md` |
| Privacy policy; the website's page is made from it | `privacy-policy.md`, `Website/build.py` |
| Five pictures, two tiles, the store's icon: invented school, none of Schoology's marks | `images/`, `icon128.png`, `tests/store_shots.py` |
| Website, support, install and update, demo | `Website/` (`build.py`, `check.py`), not published |
| Nothing is read before the student agrees | `tests/e2e/first_run.py` |
| From a beta to the store's copy with every value compared | `migration.md`, `tests/e2e/migrate.py` |
| Two students in one browser, a school that does not answer, a hostile page | `tests/e2e/boundary.py`, also on the store's package |
| What is not open yet is not shown: no Community, no account, no Nexus Desk | `STORE` in `src/core/util.js`; `NexusService.BASE` is empty |
| School information is encrypted where it is kept | `src/core/atrest.js`, `tests/e2e/atrest.py` (also damaged records, a lost key and a write that was cut off) |
| Feedback from both forms to the dashboard, with failures, repeats, hostile words and strangers | `tests/e2e/feedback.py`; the service itself is **not deployed** (`docs/launch.md`) |

## Known limits, said in the listing
- Only addresses under `schoology.com`. A few districts run Schoology under an address of their own; Nexus does nothing there, and asking for more sites would mean a wider permission.
- Written dates are read in US English only. A date that is only written in another language is reported as not read, never guessed.
- Tried for real at one school. Other shapes are covered by invented pages in `tests/fixtures`, not by another real school.

## Needs the owner
**Decide**
1. Support address: `nexusdesk.dev@gmail.com`, chosen by the owner on 2026-12-31. It is shown to everybody. The developer account's own e-mail cannot be changed later, so choose that one with care too.
2. Where the website is hosted, and its address. The store needs a public address for the privacy policy; the homepage and support addresses belong in the listing.
3. The statement about age and schools: chosen by the owner on 2026-12-31, in the policy. The policy's date is the day the website goes up.
4. The licence of the public repository (`docs/licensing.md`).
5. Whether to go on with the name "Nexus", which others use in the same field (`docs/licensing.md`).

**Do**
0. Open the feedback service (`docs/launch.md`) before the store sees the package: until then Send says that the service could not be reached.
1. Open the Chrome Web Store developer account: registration fee, two-step verification, trader or non-trader declaration.
2. Read Schoology's terms and your school's rules. Only the terms for developers were read (`docs/licensing.md`).
3. Use this build on your own Schoology for a few days.
4. Read the privacy policy as a whole, fill in the marked places, run `python3 -I -B Website/build.py --release` (it stops while one is open), then publish the website.
5. In the dashboard: upload the store ZIP, paste from `listing.md` and `permissions.md`, read the certifications in their live wording and tick them yourself.
6. Submit. Uploading a draft and submitting are separate decisions. Choose to publish by hand after the review, so that the day is yours.

**For the reviewer:** Nexus needs a Schoology account. Say so in the test instructions; `listing.md` has the text. Never give a real student's sign-in.

## After it is accepted
1. Put the listing's address into `Website/site.json` (`store`) and build the site again: "Add to Chrome" appears.
2. Testers follow `migration.md`. The betas stay theirs until they remove them.
3. Nexus Desk: the end of `migration.md`.

## At each release
The version set in `version.json` (`docs/versioning.md`): one number, which only rises, and in the store can never go back. The suites, `migrate.py` and an upgrade on the committed source. If what is read or shared changed: raise `NexusUtil.TERMS`, change the policy first.
