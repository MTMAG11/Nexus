# Security and privacy notes (Nexus Extension)

## Permissions
Required: `storage`, `alarms` (optional automatic refresh), `offscreen` (hidden page for background reading), host access only to `https://*.schoology.com/*`. Optional, each requested only when the student turns the matching feature on, from an extension page: `notifications` (grade notifications) and `nativeMessaging` (the Nexus Desk link). No `tabs`, `history`, `cookies`, `webRequest`, `scripting`, `declarativeNetRequest`; no `web_accessible_resources`; no custom CSP; no remote code.

**V1.0.2: `nativeMessaging` is optional.** Chrome therefore no longer shows "communicate with cooperating native applications" at install, and a standalone install never has the API at all (checked in a real Chrome: `chrome.runtime.sendNativeMessage` is undefined until the link is allowed). Turning the link on asks for the permission on an extension page; turning it off gives it back. Someone who already had the link on must switch it on once more in Settings, under Nexus Desk. Without the permission the background reports a plain "not allowed yet" message and never throws.

## Data
Everything stays in `chrome.storage.local` on the device. It is not encrypted by the extension. No accounts, analytics, ads or remote services; the interface layers contain no network calls (checked by `check.sh`). The only network reads are the existing same-origin Schoology reads the sync already did. Nothing is sent to Nexus Desk unless the link is on and the student sends it.

## Untrusted content
Schoology page text is treated as data: DOM is built with `textContent`/text nodes (`innerHTML`, `outerHTML`, `insertAdjacentHTML`, `document.write`, `eval`, `new Function` are banned by `check.sh`); URLs are limited to http(s) and bookmarks to `https://*.schoology.com`; storage reads are re-sanitised; JSON parsing rejects `__proto__`/`constructor`/`prototype` keys and oversize input; settings patches ignore unsafe keys.

## Themes
Import/export format `nexus-theme` v1 contains only validated colours (#rgb/#rrggbb), a font from a fixed list, density, radius, text size and background opacity/blur. Colours are applied as CSS custom properties; no CSS text from a file is ever used. Imported themes always get a new id. Background pictures stay local (resized, ≤ ~1 MB) and are excluded from exports.

## Honest limits
Account separation is best effort (the user id is read from a profile link when present). Dark mode on the original page uses a colour-inversion approximation. No security audit by a third party has been done.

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
