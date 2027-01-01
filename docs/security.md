# Security

What protects a student's data in every Nexus, and the rules that keep it so. Written 2026-12-31 after a review of the whole. Details of one product: `NexusExtension/docs/security-and-privacy.md`, `NexusDesk/docs/security.md`, `accounts.md`, `updates.md`.
Faults are not described here, or in commits, tests or the changelog, in a way that helps somebody use them against a version students still have.

## Who is not trusted
Every page of a school's site and every script on it; words, files and pictures from teachers, classmates and strangers; imported files; the network; our own service; a device that was lost; a program that only says it is Nexus. Trusted: the computer's own user account, the browser, the system's key store.

## The extension
| Place | May |
|---|---|
| A script of Schoology's page | nothing. It sees that Nexus is there, and no more |
| Our script on that page (`content.js`, `page/page.js`) | look at the page; ask the worker for what `PAGE_MESSAGES`, `PAGE_OPS` and `PAGE_SETTINGS` in `guard.js` list. No storage, no notes, no grade history. What it draws itself (side bar, course header, button) lies in closed roots and holds no private text |
| A frame of ours on that page (`app/frame.html`) | the screens. Another origin, so the page cannot read it. The worker lets a frame in by a ticket that works once, in one tab, for one account |
| Our own pages | everything they ask the worker for; it never answers with a credential |
| The worker | everything. Credentials are in `core/vault.js`: a database of the extension's own origin, not `chrome.storage`, in no backup and no diagnostics. Every value there is sealed with AES-256-GCM, the feedback list with its receipts too |

- **Rules:** a new message from a page is refused until it is named in `guard.js`. A new screen is drawn in the frame, never in the page. No script that runs on a page opens `chrome.storage`. `check.sh` refuses the last and open shadow roots.
- **Whose account it is** is what the school's server says to a request of the worker's own. The page's word is only a hint: when both differ, or the school does not answer, nothing is shown and nothing is written. An answer counts for five minutes and for one browser session; there is no older answer to fall back on. **Having been let in before counts for nothing:** once the answer is over, an open page of ours is covered and can neither read nor save until the school has named the same student again. What was being written stays in that page only; it is saved for the same student and thrown away for any other (`ui/stand.js`). A sign-in or sign-out page in any tab ends the answer at once.
- **Stored data that cannot be opened** (damaged, or without its key) stops Nexus with a page that says so. It is never read as empty, never written over, and moved aside only when the student says so, unchanged.
- **An answer that does not come** is asked for again (`askFor` in `page.js`); it is never read as "nothing is there".
- **Questions** ("Are you sure?") in a frame are Nexus's own (`act.confirm`, always awaited), since browsers may refuse a frame theirs.
- **Files and downloads** are data: checked by shape, size and content, drawn by us, never run. A backup can be locked with a password (`core/locked.js`: PBKDF2 with 600,000 rounds, AES-256-GCM).

## The service (not deployed)
- **It holds sealed files** and cannot open them. It does learn sizes, times, how many devices there are and what they are called.
- **A device's token** is replaced every 30 days and stops after 180 days without use. It lets a device exchange files. **Letting a device in, taking one out, a new recovery code, new keys and deleting the account ask for the recovery code as well**, so a computer that was left open is not enough.
- **Change the keys** is for a lost device: every other device is out, what the service held is thrown away and sealed anew with a key the lost one does not have. Removing a device only stops it; what it had, it has.
- **An account nobody used for 400 days** is deleted, with everything in it.
- **Everything is off** (`feature flags` in the dashboard) until the owner turns it on. Without its secrets and limits a service that is not on a developer's computer answers nothing.
- **Limits:** by address, by account, by day and in all, for requests, accounts, storage and what is moved (`Cloud/api/wrangler.jsonc`). They are the brake on cost, not a promise: Cloudflare's own count is by place and approximate, and a flood of refused requests still counts as requests. On the free plan that means an outage and no bill; on the paid one, set a spending notice first.
- **Schoology's passwords, cookies, pages and handed-in work have no way there.** No program of ours reads or keeps them.

## Feedback
`Contracts/scrub-vectors.json` holds what has to be taken out before a word leaves: Nexus's own codes and keys in their real shapes, sign-ins, cookies, private addresses. The extension, the shared core and the service run the same cases. On top of that, email, school addresses, telephone and long numbers are taken out of the words, before sending and again on arrival. What is sent along by itself is listed under "Sent with it"; an email address and the set-up each need a tick. Pictures are not taken. The last error is kept in memory only, as its kind and a place in our own files, never its words (`core/trouble.js`). The way to reach somebody goes within 90 days of sending, whatever became of the report, and the dashboard shows none older than that even if the cleaning did not run; the words a year after it is closed and two years in all; spam after 30 days (`tidy` in `updates.js`). The dashboard opens with a passkey only, shows text as text, can stand behind Cloudflare Access as well, ends a session after an hour without use, asks for the passkey again before anything that cannot be undone, and writes down what was done in it. Each report has a random number and a receipt; without the receipt nobody can ask about it. Two students in one browser see only what was sent under their own account.
**A program's name proves nothing:** limits do not depend on which product somebody says it is.
**Room for everybody on a bad day** (`room` in `feedback.js`): only a report about to be kept is counted. The website, where Turnstile says a person is there (for our address and this form only), and the programs have a share each. A share opens over the day. One connection may send 150 a day and its neighborhood of addresses twice that, enough for a school; once half of what is open is used, 20, and near the end 5. Networks are codes of the day, never addresses, and no student is told apart. This makes a flood dear, not impossible: somebody with very many networks can still use up a share for some hours.

**In the first public release** feedback is the only open part. The extension's manifest allows one address beside the school's, and nothing asks it before the student presses Send or Check for answers.

## The apps
- Keys and passwords lie in the system's own store (Keychain, Windows' DPAPI, Android Keystore).
- Files shared **over the student's own computer** on the home network: neither side sends a password. Each visit is signed and answered once, so what was overheard cannot be used again. Both devices need a Nexus from this day or later.
- **A server of the student's own over plain `http`** still gets its password readably; only private addresses are accepted, and the screen says what it means. Use `https`.
- Web views open the school's addresses; what else a page wants to open goes to the browser. Updates are accepted only with our signature (`updates.md`); the key for that is not made yet, so nothing updates itself.

## Google Drive (built, not offered yet)
How it works and why: [device-ring.md](device-ring.md). In short: the Drive is not trusted. It may be read, changed, emptied or filled by somebody else, and everything that counts is sealed with keys only the devices have. Nexus asks Google for its own hidden folder and nothing else. A device is let in by comparing six digits on both screens, and taken off by new keys for all others. The pass for Google lies with the other secrets and is in no backup.

## Limits we know
- Whoever has the student's Google account can delete what is in the hidden folder, or put an old copy of a file back. They cannot read it, and the devices keep everything.
- The store's copy of the extension encrypts what it keeps (`core/atrest.js`), with a key in the same browser profile: a copied file says nothing by itself, an open profile does.
- Whoever can use the unlocked computer or browser profile can read what Nexus keeps there. FileVault, BitLocker and a screen lock are the answer to that.
- A page can cover our frame, draw something that looks like it, or remove it. It cannot read it.
- What a removed device already had stays on it. A lost recovery code cannot be replaced: leave, and make a new account; nothing on the devices is lost.
- Desk is not notarized and the Windows program is not signed. Both need certificates. Until then only the SHA-256 in the changelog says whether a package is ours.
- Reviewed and tested by those who wrote it, on invented accounts and one computer. **A review by somebody else comes before the service is opened**, and nothing was ever tried on Cloudflare itself.

## Tests that guard this
| What | Where |
|---|---|
| A hostile page, two students, sign-out, a page that lies about who it is, a school that is silent, hostile files | `NexusExtension/tests/e2e/boundary.py` |
| Two browsers through the whole account, with codes, removal, new keys | `NexusExtension/tests/e2e/service.py` |
| Feedback from both forms to the dashboard: failures, repeats, hostile words, strangers | `NexusExtension/tests/e2e/feedback.py`, `Cloud/test/inbox.test.mjs` |
| Encryption at rest, damaged records, a lost key, a write cut off | `NexusExtension/tests/e2e/atrest.py` |
| Shares, networks, retention, Turnstile, Access | `Cloud/test/limits.test.mjs` |
| Tokens, limits, other people's accounts, races, storage, what an upload may hold | `Cloud/test/security.test.mjs`, `account`, `admin`, `public`, `devices` |
| The Mac's and phone's side against the real service | `Cloud/test/apps.mjs` |
| Google Drive: lost devices, keys changed at once, a place that lies or is emptied, two browsers through the whole | `Cloud/test/ring.test.mjs`, `DeviceRingTests`, `Cloud/test/drive.mjs`, `NexusExtension/tests/e2e/drive.py` |
| Signed visits on the home network | `Shared` (`SchoolAndSetupTests`), `NexusWindows` own check |
| Secrets, private data, workflow rights, pinned actions | `scripts/check-repo.sh` |

## Saying that something is wrong
In private, not in a public issue: [report a vulnerability on GitHub](https://github.com/MTMAG11/Nexus/security/advisories/new). Private reports and dependency alerts are on since 2026-12-31.
