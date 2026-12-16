# Permission justifications (DRAFT for the dashboard "Privacy practices" tab)

| Permission | Why |
|---|---|
| Host access `https://*.schoology.com/*` | The extension's purpose is to add tools to the user's own Schoology pages and to read their assignments there. No other site is accessed. |
| `storage` | Saves settings, themes, notes, bookmarks and the collected assignment list on the device. |
| `alarms` | Optional automatic refresh on a timer the user chooses. Off by default. |
| `offscreen` | Reads the user's course pages in a hidden page during a refresh, so it can proceed without a visible tab. |
| `nativeMessaging` (optional) | Only for the optional link to the Nexus Desk Mac app. Requested only when the user turns the link on. |
| `notifications` (optional) | Requested only if the user turns on grade-change notifications. |
| Content security policy | Restricts the extension's own requests to itself and `*.schoology.com`. It adds no access. |
| Remote code | None. All code is in the package. |

**Data usage disclosures (draft answers):** collects *website content* (assignment titles, due dates, grades the user sees) and *personally identifiable / authentication data*: no. Stored locally only; not sold, not transferred, not used for unrelated purposes, not used for creditworthiness. Certify limited-use compliance only after the final review of live policy text. Disclosure and consent must also appear in the extension UI (the welcome tour and Settings › Data and privacy do this); review before submission.
