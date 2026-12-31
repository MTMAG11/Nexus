# Security and privacy notes (Nexus Extension)

**The rules in force and who may do what: [docs/security.md](../../docs/security.md) (2026-12-31).** Sections below that name a version tell how it was in that version; where they differ from that page, that page is right.

## Permissions
Required: `storage`, `alarms` (optional automatic refresh), `offscreen` (hidden page for background reading), host access only to `https://*.schoology.com/*`. Optional, each requested only when the student turns the matching feature on, from an extension page: `notifications` (grade notifications) and `nativeMessaging` (the Nexus Desk link). No `tabs`, `history`, `cookies`, `webRequest`, `scripting`, `declarativeNetRequest`; no `web_accessible_resources`; no remote code. Since V1.3.0 a content security policy limits the extension pages' own requests to the extension and `*.schoology.com`.

**V1.0.2: `nativeMessaging` is optional.** Chrome therefore no longer shows "communicate with cooperating native applications" at install, and a standalone install never has the API at all (checked in a real Chrome: `chrome.runtime.sendNativeMessage` is undefined until the link is allowed). Turning the link on asks for the permission on an extension page; turning it off gives it back. Someone who already had the link on must switch it on once more in Settings, under Nexus Desk. Without the permission the background reports a plain "not allowed yet" message and never throws.

## Data
Academic data is kept in `chrome.storage.local` on the device. The store's copy encrypts it with AES-256-GCM (`core/atrest.js`; the key is in the same profile, so anyone who can use this browser profile can still use Nexus in it); the betas do not. What cannot be opened again is never taken for nothing: reading stops, nothing is written over it, and the student may try again or have it set aside unchanged (`nx:aside:…`, in no backup). No analytics or ads; nothing is sent to a Nexus service except feedback the student writes and sends (below); the interface layers contain no fetches (checked by `check.sh`). The only network reads are the existing same-origin Schoology reads the sync already did, **and, only if the student turns on “Allow pictures from the internet” and pastes a link, the browser loading that one picture from its host** (see below). Nothing is sent to Nexus Desk unless the link is on and the student sends it.

## The Nexus service (only feedback is open)
`src/core/service.js` is the one place that asks it, and only the background worker calls that (`check.sh`). `FEEDBACK` there is the one built-in address; `BASE`, for everything else, is empty: without a test address entered in Settings › About (betas only) no screen mentions accounts or the community. The store's manifest allows requests to Schoology and that one address, nothing else (`package.sh --store` refuses more).
- **Account and other devices**: [docs/accounts.md](../../docs/accounts.md). Everything is sealed before it leaves; grades only with their own switch. The account's key and token are in this browser's storage, in no backup file and no diagnostic text.
- **Feedback**: the words the student wrote (no pictures in the first public release: neither form has a place for them, and the service refuses them), an email address if they add and tick it, and a list they can read: version, browser, system, part of Nexus, time, and with a bug the kind and place of the last error. Window size, scale, theme, animation and language only with a tick. Never an address, course, grade or account number. A receipt kept here shows the answer and can take it back. What was not sent yet is kept for 30 days under its own account (`nx:draft:…`) and in no backup, since it is a message on its way, not a record.
- **Themes and school schedules of others**: data only, checked here again by the same rules as a file (`NexusThemes.validate`, `NexusSchoolPlan.check`). Looking needs no account and says nothing about who looks. A schedule that is shared has days, bells and the breaks the student ticks; classes, rooms and teachers have no place in the format.
- A Schoology tab may look at the gallery, report something and send feedback. The account, publishing and what was sent belong to Nexus's own pages.

## Untrusted content
Schoology page text is treated as data: DOM is built with `textContent`/text nodes (`innerHTML`, `outerHTML`, `insertAdjacentHTML`, `document.write`, `eval`, `new Function` are banned by `check.sh`); URLs are limited to http(s) and bookmarks to `https://*.schoology.com`; storage reads are re-sanitised; JSON parsing rejects `__proto__`/`constructor`/`prototype` keys and oversize input; settings patches ignore unsafe keys.

## Themes
Import/export format `nexus-theme` v1 contains only validated colours (#rgb/#rrggbb), a font from a fixed list, density, radius, text size and background opacity/blur. Colours are applied as CSS custom properties; no CSS text from a file is ever used. Imported themes always get a new id. Background pictures stay local (resized, ≤ ~1 MB) and are excluded from exports.

## Honest limits
Account separation depends on reading the signed-in user's id from Schoology's page header; without it nothing personal is shown or saved. Dark mode on the original page uses a colour-inversion approximation. An audit the owner had made was checked point by point on 2026-12-31 and its points were worked through; nobody outside has looked at the result yet.

## V1.0.1: account isolation and rendering

- Every data-changing request from a Schoology tab names that tab's account; the background derives the storage scope
  from it (never from a global selection) and refuses requests whose identity is malformed or uncertain.
- If an account id was once readable at a school and is not now, the tab is "restricted": it shows no account data,
  its scans are not stored and its writes are refused until the id is readable again.
- A verified change of account or school drops the collected list for the previous account; notes and per-account
  settings stay under their own key and come back when that account does.
- Interface code builds DOM only through `NexusUtil.h`/`setChildren` (text nodes, no markup strings); `replaceChildren`
  is banned in interface code because passing `null` would print the word "null". Course cover pictures are accepted
  only as small PNG/JPEG/WebP data URLs.
- Pages where Nexus would be risky (tests, submissions, uploads, embedded tools, logins, framed pages) are left untouched.
- The recolour of native elements changes attributes only and is fully reversible; it skips images, media, frames and editors.

## Pictures from the internet (V1.0.3, optional, off by default)
- A course cover can be an `https://` link. Only the address is stored. The browser loads it directly with an `<img>`
  element (`referrerpolicy="no-referrer"`); the extension downloads nothing itself and has no new permission.
- The picture's host can see the student's internet address and browser type. This is the one case where a third party is
  contacted, and only for an address the student chose. Nexus sends it no Schoology page, course, grade or account detail.
- It is off until the student allows it (the first time they check a link, or in Settings › Appearance). Turning it off
  stops all such loads at once and keeps the saved links.
- Accepted: https only; real URL parsing; no embedded login; no IP addresses or private host names; at most 2000
  characters; no quotes, angle brackets or whitespace. The address is never put in CSS text and never in HTML.
- Not accepted or followed: pages (Giphy, Tenor, Imgur, search and social pages are explained, not scraped), redirects
  that the host performs are the browser's own business. No image search service or backend is used.
- Themes never carry picture links: export omits them and import drops unknown fields, so a shared file cannot make
  anyone's browser contact a server. Course covers are per account and not part of a theme.
- Local pictures are checked by their actual bytes (not the file name), limited in size, stored in separate keys per
  account, and unreferenced ones are deleted.
- Verified in Chrome 159 with a synthetic page: a content-script picture was **not** blocked by a page policy of
  `img-src 'self' data:`. That is only a test page; **Schoology's real policy is unverified**, and Chrome could change.
  If a host blocks the picture, the editor says so and suggests using the file instead.

## Automatic reading when Schoology opens (V1.1.0)
When a Schoology page is open, Nexus may read your course list and each course's upcoming-work calendar from your own Schoology,
using your existing sign-in, the same pages and the same address allow-list a manual refresh uses. It runs once for the whole
browser, at most every few hours (the first time as soon as there are no saved courses), and not on tests, submissions or
sign-in pages. A slow background walk of older folders follows, a few pages at a time. Both can be switched off in Settings.
Nothing is sent anywhere else. If you are signed out Nexus stops and says so; it never reads or stores a password, cookie or token.

## Grades, GPA and history (V1.2.0)
Official grades typed in, GPA settings and the optional grade history are stored in `nx:data:<account>` on this device only, like notes and
bookmarks, and are separate for each school and verified account. They are never sent anywhere and never synced to Nexus Desk.
Grade history is off by default, can be switched off and cleared in Grades › History, and is not cleared by "Delete history" (that clears remembered grade changes and page history). It is never trimmed to free space. Changes seen between grade report readings are stored with it under the same rules. No analytics.

## Accounts, stale work and the grade report (V1.3.0)
- Personal data is read, written, refreshed or handed to Nexus Desk only for a verified `school|user id`. A school's
  address alone is never an identity. A sign-in or sign-out page locks the account until an id is read again; nothing
  is deleted. Every change of account raises a generation number, and results started under an older one are dropped.
- Data that earlier versions filed under a school's address alone stays where it is until the signed-in student chooses
  to add it to their account or delete it.
- The grade report is one request for `/grades/grades` with the browser's existing Schoology session. The page is parsed
  and discarded; comments and rubric details are not read or stored. A sign-in page, error page or unfamiliar layout is
  refused and the last good copy is kept.
- Redirects: a page is accepted only if the address that answered is the one asked for. Requests to other sites are
  blocked by the policy above (extension pages) or `mode: 'same-origin'` (Schoology pages). Redirects within Schoology
  are followed: the request is made before its destination can be checked.
- Not addressed: an internet picture's host name can resolve to a private address, and the host can redirect. Chrome
  gives an extension no way to inspect that for an `<img>`. The feature stays opt-in.
- The store build seals what it keeps with AES-256-GCM (`src/core/atrest.js`), and every build seals `src/core/vault.js`. The keys lie in the
  same browser profile, so an open computer or a copy of the whole profile is not protected. A backup file is not encrypted.

Remembered report-to-course links are kept with the account's other data and are erased with it (see course-matching.md).

## Imported school calendar (1.3.3)
The optional class countdown reads an .ics file you choose. Only event names, times and repeat rules are kept, for your account, on this device. No calendar address is stored or fetched.

## Pictures (V1.3.7)
The pixel-art GIFs are files inside the extension. So that course cards on Schoology pages can show them, that one
folder (`src/media/pixel/`) is web accessible to `https://*.schoology.com/*` only; nothing else is, and the checks
require exactly this. A Schoology page could therefore tell the extension is installed, which the Nexus interface on
that page already shows. The "Public domain, online" collection is a list of Wikimedia Commons addresses: nothing is
requested until "pictures from the internet" is allowed, no referrer is sent, and only the chosen address is stored.

## Appearance (V1.3.6)
A theme is data: named colours, numbers in fixed ranges and choices from fixed lists. A theme file cannot bring CSS,
script, markup, an address or a picture, and unknown fields are dropped. Fonts are ones already on the computer. The
built-in cover pictures are drawn by the extension, so choosing one contacts no website; linked pictures still need the
separate permission below.

## Backups (V1.3.5)
A complete backup is built and read only on the extension's own pages, never inside a Schoology page. It is saved where
the browser saves downloads, unencrypted, and nothing is uploaded. A restored file is untrusted input: see
[backup.md](backup.md).
