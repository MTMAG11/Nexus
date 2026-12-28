# Enhanced Schoology on iPhone: what works, and what to choose

In Safari the extension may read once Nexus has been set up on the phone: that is where reading is explained and chosen. Without Nexus it asks for itself, as in any browser.

Prototype, written 2026-12-24. This is Schoology itself with Nexus's look and tools: the phone's counterpart of Nexus Extension.
Nexus Mobile (`docs/mobile.md`) is a different thing, the counterpart of Nexus Desk. **Findings come from the iOS 27.3 simulator and an invented
school, unless they say "real phone"** (the owner's iPhone and school, 2026-12-24).

## Findings

| Question | Answer | How it is known |
|---|---|---|
| Does Nexus Extension run in Safari on iPhone? | **Yes**, from its own source, unchanged | `SafariTests`: turned on in Settings, allowed for the site, draws on the page, workspace opens. Real phone: the owner turned it on, signed in and says it works at a readable size |
| Does it run inside an app of ours? | **Yes.** From iOS 18.4 an app may load a web extension into its own web view (`WKWebExtension`) | `AppTests`: courses, artwork, grade report, GPA and the background reading; kept after a restart |
| Does it run on a page kept on the Home Screen? | **No.** The page opens, and stays signed in, but no extension runs there | `SafariTests` asserts it, so a change by Apple will show |
| Can we open an assignment in the official Schoology app? | **No.** The app claims one address only, `app.schoology.com/mobile/go` | Apple's public copy of Schoology's link file, read 2026-12-24 |
| Does a real school's sign-in work in an app? | **Yes, at the owner's school**, which signs in through Google. Another school's may still refuse; that is not to be worked around | Real phone, in Enhanced Schoology and in Nexus Mobile. It lasts until the app is fully closed |

## Recommendation

1. **Safari extension first.** It is the surest: sign-in happens in Safari, where every school's sign-in works, and it is the same extension.
2. **The app second, only if the owner's sign-in works in it.** It is the better experience (own icon, own bar, no Safari controls) and costs little, because it runs
   the same extension. If sign-in is refused there, it has no way in, and should be dropped, not forced.
3. **Not the Home Screen**, as long as Apple keeps extensions out of it. A plain bookmark to Safari does work.

The extension keeps a store of its own in Safari, in the app and in Chrome. Since 2026-12-25 Safari's and the app's meet Nexus Mobile on the same phone (`docs/sync.md`, "The extension on a phone"), and through it
Desk and Chrome. Whether the two phone apps should become one: [mobile-one-app.md](mobile-one-app.md).

## How it is made

`NexusMobile/scripts/safari-extension.py` generates `NexusMobile/Enhanced/Built/` (ignored) from `NexusExtension/`. Nothing in `NexusExtension/` was changed. It
- drops what Safari on a phone lacks from the manifest (offscreen documents, notices, the link to Desk, the Chrome key);
- lists the worker's files as a background page, with `Enhanced/Safari/shim.js` first, which does the hidden page's work in that background page;
- adds `Enhanced/Safari/phone.js`: a bottom bar instead of the side rail, sizes for touch, the theme's colour for the bars around the page.

The app target `EnhancedSchoology` embeds the extension and loads that same copy into its web view. It never reads a password or cookie and does not pose as another browser.
`LAB=1` builds allow the invented school at 127.0.0.1 and are called "(invented school)"; phone builds never are.

## The app, since the evening of 2026-12-24

- **School search and several accounts**, shared with Nexus Mobile. Each account has its own web session and its own extension storage. Signing out keeps what was recorded; "Remove from this
  iPhone" deletes it, after saying so.
- **Over Nexus, Schoology's header is not shown**: the app's bar leads everywhere, and More › Schoology home, Messages and Notifications open Schoology's pages with their header. There it wraps to the
  phone's width, and its menus stay on the screen (`Safari/phone.js`).
- A page of Schoology's gets a title and a way back. Dialogs, forms and wide tables fit; text fields are large enough that iOS does not zoom.
- No connection, an ended sign-in and a failed file leave the page where it was. A form is never sent twice by the app.

## Known limits

- Schoology serves these views a page made for a desktop, which the phone shrank until nothing was readable. `phone.js` now sets the width of the phone. The rest was fitted
  to an invented page made as wide and as unaware of phones as the real one. The real header and menus were looked at on 2026-12-25 and fit; the real dialogs were not.
- iOS may stop a background page after some seconds. A long first reading may need several visits; the extension already records an interrupted one and goes on.
- A site must be allowed once per extension in Safari ("Always Allow").
- Handing in work, quizzes and discussions are Schoology's own pages in both. Never tried with real work, and not to be.
