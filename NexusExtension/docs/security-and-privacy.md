# Security and privacy notes (Nexus Extension)

## Permissions
`storage`, `alarms` (optional automatic refresh), `offscreen` (hidden page for background reading), `nativeMessaging` (Nexus Desk link), host access only to `https://*.schoology.com/*`. Optional: `notifications`, requested only when the student turns notifications on. No `tabs`, `history`, `cookies`, `webRequest`, `scripting`, `declarativeNetRequest`; no `web_accessible_resources`; no custom CSP (MV3 default: no remote or inline script). `scripts/check.sh` fails the build if any of this changes.

`nativeMessaging` is still a required permission, so Chrome shows its warning at install even for people who never use Nexus Desk. Making it optional is a possible improvement; it was not done because it could not be verified in a real browser here and could break upgrades for existing Desk users. Decision for the owner.

## Data
Everything stays in `chrome.storage.local` on the device. It is not encrypted by the extension. No accounts, analytics, ads or remote services; the interface layers contain no network calls (checked by `check.sh`). The only network reads are the existing same-origin Schoology reads the sync already did. Nothing is sent to Nexus Desk unless the link is on and the student sends it.

## Untrusted content
Schoology page text is treated as data: DOM is built with `textContent`/text nodes (`innerHTML`, `outerHTML`, `insertAdjacentHTML`, `document.write`, `eval`, `new Function` are banned by `check.sh`); URLs are limited to http(s) and bookmarks to `https://*.schoology.com`; storage reads are re-sanitised; JSON parsing rejects `__proto__`/`constructor`/`prototype` keys and oversize input; settings patches ignore unsafe keys.

## Themes
Import/export format `nexus-theme` v1 contains only validated colours (#rgb/#rrggbb), a font from a fixed list, density, radius, text size and background opacity/blur. Colours are applied as CSS custom properties; no CSS text from a file is ever used. Imported themes always get a new id. Background pictures stay local (resized, ≤ ~1 MB) and are excluded from exports.

## Honest limits
Account separation is best effort (the user id is read from a profile link when present). Dark mode on the original page uses a colour-inversion approximation. No security audit by a third party has been done.
