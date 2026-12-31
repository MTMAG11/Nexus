# What to enter under "Privacy practices" (ready to paste)

**Single purpose:** Show a student their own Schoology courses, assignments and grades more clearly, on the Schoology pages they already use.

| Permission | Justification |
|---|---|
| Host `https://*.schoology.com/*` | Nexus adds its interface to the student's own Schoology pages and, after they agree, reads their courses, assignments and grade report there. Every school has its own address under schoology.com, so one fixed address is not possible. No other site is accessed. |
| `storage` | Keeps the student's settings, notes, bookmarks, calendar, and the courses, assignments and grades that were read, on this device. |
| `unlimitedStorage` | Course pictures the student adds and years of grade history can pass Chrome's usual limit of 10 MB. Without it Chrome would refuse to save, and the student would lose what they wrote. Nothing is stored that the row above does not name. |
| `alarms` | Continues a slow read of older course pages in small steps, notices a read that was interrupted, and runs the refresh timer if the student sets one. |
| `scripting` | Loads parts of the extension's own packaged code into a Schoology page when they are first needed there, so that ordinary pages load less. Only files inside the package, only on the host above. |
| `offscreen` | Reads the student's own Schoology pages in a hidden document (reason DOM_PARSER), because a service worker cannot parse HTML. |
| `notifications` (optional) | Tells the student that a grade changed. Off at first; Chrome asks when they switch it on. |

**Remote code:** No, I am not using remote code. Every script is in the package; the content security policy allows scripts from `'self'` only, and connections to the extension itself, schoology.com, and one address of ours, `https://nexus-api.nexusdesk-dev.workers.dev`, which receives feedback when the student presses Send. That address needs no host permission: it allows the request itself.

**Data at rest:** what is read from Schoology and what the student adds is encrypted in the extension's storage with AES-256-GCM (`src/core/atrest.js`), as the user data FAQ asks (question 9). The key is made on the device and kept in the same browser profile.

The store's copy does not ask for `nativeMessaging`. The betas have it as an optional permission for Nexus Desk, which is not public and would not answer the store's copy; asking for what cannot work yet is against the store's rules (`store/manifest.json`, `src/core/util.js`).

**Web-accessible files, if the reviewer asks:** pictures, typefaces and one frame (`src/app/frame.html`), for schoology.com pages only. The frame holds the extension's screens. It shows nothing unless the extension itself opened it.

## Data usage
Tick what is handled, also what stays on the device: the store counts data that is only kept locally as well (user data FAQ, question 3). Only feedback is ever sent to us.

| Kind of data | Answer | Why |
|---|---|---|
| Personally identifiable information | **Yes** | the Schoology account number, which keeps people who share a browser apart and stays on the device; an email address, only if the student adds one to feedback and ticks that it may be sent |
| Health information | No | |
| Financial and payment information | No | |
| Authentication information | No | passwords, cookies and tokens are never read; requests use the browser's own sign-in |
| Personal communications | No | messages and teachers' comments are not read. Feedback to us is written in our own form |
| Location | No | |
| Web history | **Yes** | the list of Schoology pages the student opened recently, kept on the device and shown to them as "Recent". No other site is seen. The listing names it, as the rule on browsing activity asks |
| User activity | No | no clicks, keys, mouse or scrolling are recorded. A bug report names the last error inside Nexus by kind and place in our program |
| Website content | **Yes** | courses, assignments, due dates, descriptions, names and links of files, grades |

The three certifications below it are true of this version: data is not sold or passed to third parties outside the approved uses; not used for anything unrelated to the single purpose; not used for creditworthiness or lending. **The owner certifies them, after reading the live wording.**

The exact wording of the form can only be seen in the developer dashboard; this follows the categories of the public FAQ.

## Where the student agrees
The first page of the welcome names the data, the use and where it goes, before anything is read, and has to be pressed ("Agree and continue"); "Not now" reads nothing. Settings › Data and privacy shows the answer and takes it back. Feedback has an agreement of its own each time: the form shows all that would be sent, the email address and the set-up each need a tick, pictures cannot be sent, and nothing goes before Send. If what Nexus reads or shares changes, raise `NexusUtil.TERMS` (`src/core/util.js`): everyone is asked again. Checked in a real Chrome by `tests/e2e/first_run.py` and, for the store's own words, `tests/e2e/migrate.py`.
