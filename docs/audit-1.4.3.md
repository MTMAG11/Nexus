# Audit of V1.4.3: findings, resolutions and regression tests

Written 2026-12-18 by Claude Sonnet 5.5 (Claude Code), after Phase 7. It answers `docs/review-1.4.3-assessment.md`, which traced each
finding of the independent review of `feature/v1.4.3` at `cab7534`. Every row names the test that fails if the fix is removed.
Test locations: `Shared/Tests/NexusCoreTests/` (Swift), `NexusExtension/tests/*.test.html` (extension), `NexusExtension/tests/e2e/` (real Chrome and the real Desk app).

## Priority 1: data integrity and sync

| # | Finding | Resolution | Regression tests |
|---|---|---|---|
| 1 | Grades facts stored once, unscoped (`nx:deskOfficial`) | Facts are per account scope (`nx:deskFacts {scope, …}`); the page names its scope and the background rejects a page whose scope is not the current one; the grades round is keyed by scope and digest | look.test.html "grades plan" and "facts"; `GradeAccountTests` |
| 1b | Consent, unlink, relink, account change | Turning sharing off, or a different linked account, withdraws grades (a clear request that carries the account); Desk hides and erases grades of another account; an old same-account snapshot never replaces a newer one | `GradeAccountTests` (4), look.test.html "grades plan" |
| 2 | `grades` checked "any link", not the requester | Requests carry the account; `BridgeHost.refusal` answers `not-linked` or `other-account` before anything is staged; a clear is accepted for the grades' own account only | `GradeAccountTests`, `testPicturesAreOnlyExchangedWithTheLinkedAccount` |
| 3 | Asset list/get/put had no account check | Same refusal for `list`, `get`, `put`; nothing is staged on refusal | `testPicturesAreOnlyExchangedWithTheLinkedAccount` |
| 4 | Two overdue implementations | One written semantic (`docs/sync.md`, "Status") and `Contracts/status-vectors.json` run by both products. **Behaviour change:** handed-in work is no longer overdue in Desk (it was in 1.4.2.x); work Schoology lists as late, an empty drop box seen after the deadline, or a "Missing" report stays overdue; unverified past-due work is not counted | `testStatusVectorsMatchTheExtension`, core.test.html status vectors |
| 5 | Snapshot had defaults that live sync lacked | One resolver, `NexusLookSync.defaultValues` (stamp 0, loses to any real choice), used by live sync and the snapshot; the school time zone travels in both and fills only an empty Desk choice | look.test.html "defaults", `testADefaultFromTheExtensionFillsTheLookButLosesToAnyChoice`, `testTheSchoolTimeZoneFromTheExtensionFillsAnEmptyChoiceOnly` |
| 6 | Snapshot import not atomic, not account-checked, stale grades | Validates and applies on a working copy and commits once; refuses another linked account; grades are filed with the account and kept if newer; pictures are stored only after the commit | `DeskSnapshotTests` (other account, all-or-nothing, grades staleness) |
| 7 | Pagination by count | Pages are cut by bytes (700,000 in Desk, 1.5 M characters in the extension) and by count, never empty, every value exactly once | `testRepliesArePagedBySizeAndEveryValueArrivesOnce`, look.test.html "pages" |
| 8 | Asset staging, interruption, stale references | Interrupted transfers are not held, resume and expire; a corrupted transfer is refused whole; a course whose picture never arrived falls back to its drawn cover; the page background copy is kept by the sweep | `testAnInterruptedTransferIsNotHeldCanResumeAndExpires`, `testACorruptedTransferIsRefusedWholeAndLeavesNothing`, `Course.coverAssetIDs` tests |

## Priority 2: appearance architecture

| Finding | Resolution | Regression tests |
|---|---|---|
| Desk used a fraction of the tokens | Desk now draws skins (panel, title and selected-row styles), textures, surface opacity and blur, body weight, heading weight, typefaces, sidebar and content widths, card size, control size, shadows and borders, and the page background (colour, gradient, the extension's picture or library scene, opacity, blur, fit, position, animation). Reduced motion and an inactive app stop animation. | `ThemeStyleTests` (skin treatments differ; square skins stay square; sizes and weights clamp; background decoding), visual check of all 16 themes |
| Numeric validation only when saving | Every theme is clamped when resolved (synced, stored, per-theme tweaks) and on decode | `testResolveClampsPresetsAndTweaks`, `testEveryBuiltInThemeIsInsideTheRanges` |
| Range mismatch | One table, `Contracts/theme-tokens.json`, read by both products' tests | `testTokensMatchTheSharedContract`, look.test.html shared-token checks |
| Preset limits (30 vs 60) | One limit, 60, in both | same tests |
| Legibility | Quiet sidebar text no longer used the page's quiet colour on a coloured sidebar (Y2K); Retro's quiet text on its teal page was below 3:1. Both fixed; every built-in theme is now checked for text, quiet text and sidebar text contrast | `ThemeContrastTests` |
| Edit, delete, reset, sync predictability | Exercised in real Chrome against the real app: rename, delete and no resurrection of a saved theme | `appearance_sync.py` |

## Priority 3: scope completed

- Projects and Needs attention use the shared surface, empty-state and title components; no placeholder text for missing data; the
  Needs attention subtitle says what the sidebar count is made of.
- Real Chrome to Desk, both ways, on throwaway profiles and data: `tests/e2e/desk_sync.py` (done marks, offline, account refusal) and the
  new `tests/e2e/appearance_sync.py` (course names, colours and pins, accent and density, saved themes, page background picture,
  offline edits on either side with the later edit winning, reconnection, another account in both directions, deletion).
- Resource use: sampled with `top` over six seconds, idle Desk uses 0.0 to 0.6% CPU and 80 to 117 MB under Nexus Light, Blueprint (texture) and Glass (material); animated pictures (course covers and the background)
  pause while the app is in the background and when the Mac asks for reduced motion.

## Not done, or to know

- **Verified by me, not by a person:** Today was looked at in 14 of the 16 themes (Rose, Ocean and Nexus Dark, which share palette-only treatment with Forest and Lights Out, were judged from those and the contrast test), Projects and Needs attention in Retro, and a narrow window (940 px) in Retro. The remaining combinations are covered by the shared layout code rather than by looking at each. A person should still look at their own data in Xcode.
- **Desk cannot yet edit a background picture.** It shows the extension's picture or scene and honours colour and gradient backgrounds
  from any preset; choosing a picture inside Desk is part of the later appearance library work.
- **Real Schoology** pages were not driven (the harness serves a local copy); `docs/verification.md` keeps the manual check.
- The curated appearance library and collections remain deferred (`docs/theme-packs.md`).
- History was rewritten once on 2026-12-18 with the owner's approval (`docs/history-rewrite-2026-12-18.md`); it was not rewritten again.

## Test battery of 2026-12-18 (all passing)

`tests/e2e/all.sh` (new: live progress, per-script timing and limit). run 61, first_run 21, grades 16, history 8, links 11, backup 5, calendar_sync 19, desk_sync 20, appearance_sync 22, whatif_layout, and the upgrade test (30 checks each) from every beta 1.4.0 to 1.4.2.5. Shared 405+ Swift tests, extension suites, `make check`.
A 47-minute silence during the run was not a stall: the battery had finished; the foreground rerun of one script had its output filtered. The runner now shows each check as it happens.

## Second independent review (of 9d6ef97)

| Finding | Resolution | Regression tests |
|---|---|---|
| `backgroundArt` at stamp 0 (equal-stamp rejection, no removal) | Real, strictly rising stamp (time of change); removal is a stamped `null`; every change, including returning to an earlier picture, is later than the last; only the latest state is sent after offline changes | `testTheBackgroundCanBeReplacedRemovedAndRestoredWithoutBeingRefused`, look.test.html "background:" (6), `appearance_sync.py` (replace, remove, restore, theme switch, offline) |
| `Themes.resolve` applied a subset of per-theme overrides | One generic overlay mirroring the extension's `tweaks()`: every contract number in range, density, both typefaces, texture, any valid colour, every background field; out-of-range values ignored (not half-applied); the skin is never a tweak | `ThemeTweakTests` (4: every number, colour, list and background field; out-of-range; reaches `ThemeStyle`) |
| Global asset store, account only checked at the door | Pictures are owned by the sending account (`<id>.owners`); list/get serve only own or Desk-chosen pictures; snapshot pictures are owned by the snapshot's account; nothing is deleted on unlink | `testAPictureOfOneAccountIsNeverOfferedToAnotherLinkedLater`, `testAPictureChosenInDeskHasNoOwnerAndIsSharedWithTheLinkedAccount` |
| 200-record preset limit | Live themes limited to 60 on both sides; deleted-before-arrival themes need no record; surplus waits as a value and is reported in Desk | `testDeskKeepsTheSameNumberOfLiveThemesAsTheExtensionAndReportsTheRest`, `testDeletedThemesNeedNoRecordsAndNeverFillTheCapacity` |
| Grade consent while disconnected, failed clear, relink | Upload marked "maybe" before sending, so a lost reply is cleared on withdrawal; clear kept until the erase worked; staged upload older than a clear is dropped, newer kept; late clear for another account is refused | `testAWithdrawalAfterAStagedUploadLeavesNoGradesBehind`, `testSharingTurnedBackOnAfterAWithdrawalIsKept`, `testAFailedEraseKeepsTheRequestUntilItWorks`, `testGradesOfTheFirstAccountDoNotSurviveRelinking…`, look.test.html "grades plan" (2 new) |
| Snapshot grades and partial commit | `prepare` changes only the database copy; `commit` (pictures, grades) runs after the save succeeded; another account's held grades are erased even when the snapshot has none; same account's newer grades are kept | `testNothingOutsideTheDatabaseChangesUntilTheCallerSaysTheSaveWorked`, `testASnapshotWithoutGradesErasesAnotherAccountsHeldGrades`, `testASnapshotWithoutGradesKeepsTheSameAccountsNewerGrades` |

Also: a scrim (the page colour at 40%) sits over any picture or scene behind the pages so text stays readable at any opacity.

### Resources (animated covers and background, measured with `top` on the test copy)

Foreground, course page (large animated cover) with an animated background: 0.9 to 1.5% CPU, 92 MB. The same screen with the app hidden:
0.0 to 0.1% CPU. Nothing animated, foreground: 0.0 to 0.1%. Course tiles in the Courses overview and the sidebar are always still;
only a course's own page animates its cover. Window Server load could not be separated from other activity on the machine (it
moved between 20 and 40% regardless), so GPU use is not measured; the animation stops completely when the app is in the background or the Mac asks for reduced motion.
(An earlier reading of 0% for "foreground" was taken while another app was in front; the pause worked, the label was wrong.)

### Unresolved

- The extension drops arriving themes beyond 60 without telling the person; Desk does tell.
- Pictures that Desk filed before this change (development builds only) have no owner and stay shared.

## Third independent review (of e3ee7a0)

| Finding | Resolution | Tests |
|---|---|---|
| `live-test.sh` hid build failures (`\|\| true`) | Build failure stops with the log tail; the opened build must be newer than every source file; the bridge registration, script, build and data folder are checked and the bridge pinged (protocol 3); every bridge call is logged and `live-test.sh verify` proves the test Chrome reached the isolated bridge | manual run of the script (build current, bridge check) |
| Grade withdrawal only after a linked exchange | `withdrawGrades`: durable per-account request made when sharing is off, the Desk link is off, the account is unlinked, settings are reset or all is erased; delivered every round, on a retry alarm, at start and after a restore; uploads never overtake it | look.test.html `withdrawal` (10); `appearance_sync.py` section 8: Desk unreachable (setting off, reset, unlink), app closed, re-enable, grades never return |
| Deletion records piled up in `AppData.presets`; backup rejected over 200 | A stamped deletion is a value, so the record is removed (`LookSync.pruneDeletionRecords`, run on every store mutation); backup accepts up to 2000 preset records; extension counts, reports and later takes in themes beyond 60 | `PresetLifecycleTests` (260 create/delete cycles, backup export/restore, offline replica older/newer values, limit and room), look.test.html `capacity` (5) |
| Missing or unreadable ownership meant "shared" | Explicit *shared* / *owned* / *unknown*; unknown is kept but offered to nobody until an account sends it again; no picture without its record; interrupted and corrupted cases; the retry of an unlabelled staged file; staged labels no longer removed by the drain loop | `AssetOwnershipTests` (10) |

Known limits: the extension's value registers keep one entry per deleted theme (bounded at 50 000 values); a Desk database holding deletion
records nobody ever stamped (only from an imported backup) keeps them until stamped; pictures filed by development builds before this
version have no record and are *unknown* (kept, shown in Desk, re-claimed when an extension sends them again).
