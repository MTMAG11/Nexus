# Before the first store submission

Nothing has been submitted. Store rules read on 2026-12-28; read the live pages again in the week of submission.

## Done, and how it is checked
| | Check |
|---|---|
| Nothing is read before the student agrees, also for data that stays local | `tests/e2e/first_run.py` in a real Chrome |
| The manifest's description, listing, privacy policy and permissions table say that data can go to devices the student connects | read together; change them together |
| Package without `key`, no development files, no remote code | `scripts/package.sh --store` |
| Pictures from an invented school | `tests/store_shots.py store/images` |
| Every screen, all built-in themes, three widths, every kind of control | `tests/e2e/audit.py` |
| Upgrades from every archived beta, values compared | `tests/e2e/all.sh` |
| Third-party material: none in the package. Artwork is the project's own (made with AI help, see the root README). Online library pictures are not packaged; each shows its author and licence | reviewed 2026-12-28 |

## Known limits, said in the listing
- Only addresses under `schoology.com`. A few districts run Schoology under an address of their own; Nexus does nothing there, and asking for more sites would mean a wider permission.
- Written dates are read in US English only. In another language the calendar's exact times still count; a date that is only written is reported as not read, never guessed (`parser.test.html`).
- Tried for real at one school. Other shapes (several grading periods, letters only, points only, hidden grades, sections under a district, several accounts in one browser) are covered by invented pages in `tests/fixtures`, not by another real school.

## The store's ID
Chrome derives an extension's ID from its key. The development copy has the `key` in `manifest.json`; the store gives its own. So:

- **Nexus Desk** answers only the IDs in `BridgeHost.callers`: the development ID and, once known, `storeExtensionID` (now `nil`). A store copy cannot reach Desk until a Desk build with that ID is installed and its connection is reinstalled. Exact IDs only, never a wildcard.
- **Stored data belongs to an ID.** A tester who changes from a beta to the store's copy starts empty. They save a complete backup in the beta, install the store's copy, agree, restore the backup, compare, and only then remove the beta. Removing it first deletes the data, grade history included.
- **Both at once:** one copy dresses a page and the other stays away, saying why in its popup.

Order: 1. upload the store package as a draft, without submitting; 2. copy the item ID; 3. set `storeExtensionID`, run Desk's tests, build Desk; 4. try the store package with that ID against that Desk build; 5. submit. The extension works without Desk, so a missing Desk release does not hold it back: only the Connect button does not work yet.

## Needs the owner
1. Developer account: the registration fee, two-step verification, a contact address that is read.
2. A support address, and public pages for the privacy policy and the homepage.
3. The statement about age and schools in the privacy policy, and a review of the whole policy.
4. The dashboard's certifications: read the live wording first (`permissions.md` has the proposed answers).
5. Uploading the draft, then submitting. Each is a separate decision.

## At each release
The version set in `version.json` (`docs/versioning.md`): one number, which only rises, and in the store can never go back. All of `scripts/test.sh` and `tests/e2e/all.sh` on the committed source. If what is read or shared changed: raise `NexusUtil.TERMS`, change the policy first.
