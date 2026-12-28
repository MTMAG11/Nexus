# What to enter under "Privacy practices" (draft)

**Single purpose:** see `listing.md`.

| Permission | Justification |
|---|---|
| Host `https://*.schoology.com/*` | Nexus adds its tools to the student's own Schoology pages and reads their courses, assignments and grade report there, after they agree. Every school has its own address under schoology.com. No other site is accessed. |
| `storage` | Keeps settings, notes, bookmarks, collected assignments and grades on the device. |
| `alarms` | Continues a slow read of older course pages, retries an unfinished request, and the optional refresh on a timer. |
| `scripting` | Loads the extension's own packaged screens into a Schoology page when the student first opens one there, so that ordinary pages load less. Only files named in the manifest; no code from anywhere else, no other site. |
| `offscreen` | Parses the student's own Schoology course pages in a hidden document, since a service worker has no DOM parser. |
| `nativeMessaging` (optional) | The optional link to the Nexus Desk app on the student's own Mac. Asked for only when they press Connect. |
| `notifications` (optional) | Grade notifications. Asked for only when they turn them on. |

**Remote code:** no. Every script is in the package; the content security policy allows only `'self'`.

## Data usage
Tick what is handled, although it stays on the device: the store counts data that is only stored locally as well.

| Kind of data | Answer | Why |
|---|---|---|
| Personally identifiable information | **Yes** | the Schoology account number, used to keep accounts on one browser apart |
| Website content | **Yes** | courses, assignments, due dates, descriptions, files' names and links, grades |
| Personal communications | No | messages and comments are not read |
| Authentication information | No | passwords, cookies and tokens are never read; requests use the browser's own session |
| User activity, web history | No* | *the list of recently opened Schoology pages is kept on the device for the student ("Recent"); if the form's wording covers it, answer Yes |
| Health, financial, location | No | |

Certify only after reading the live wording: not sold or passed to third parties; not used for anything but the single purpose; not used for creditworthiness or lending.

The wording of these fields can only be seen in the developer dashboard; this table follows the categories in the store's user data FAQ.

## Where the student agrees
The welcome's first page names the data, the use and where it goes, before anything is read, and has to be pressed ("Agree and continue"); "Not now" reads nothing. Settings › Data and privacy shows the answer and takes it back.
If what Nexus reads or shares changes, raise `NexusUtil.TERMS` (src/core/util.js): everyone is asked again. Checked in a real Chrome by `tests/e2e/first_run.py`.
