# Enhanced Schoology on iPhone: what works, and what to choose

Prototype on `feature/mobile-alpha`, written 2026-12-24. This is Schoology itself with Nexus's look and tools: the phone's counterpart of Nexus Extension.
Nexus Mobile (`docs/mobile.md`) is a different thing, the counterpart of Nexus Desk. **Everything here was seen in the iOS 27.3 simulator against an invented
school. No real school, no real iPhone yet.**

## Findings

| Question | Answer | How it is known |
|---|---|---|
| Does Nexus Extension run in Safari on iPhone? | **Yes**, from its own source, unchanged | `SafariTests`: turned on in Settings, allowed for the site, draws on the page, workspace opens |
| Does it run inside an app of ours? | **Yes.** From iOS 18.4 an app may load a web extension into its own web view (`WKWebExtension`) | `AppTests`: courses, artwork, grade report, GPA and the background reading; kept after a restart |
| Does it run on a page kept on the Home Screen? | **No.** The page opens, and stays signed in, but no extension runs there | `SafariTests` asserts it, so a change by Apple will show |
| Can we open an assignment in the official Schoology app? | **No.** The app claims one address only, `app.schoology.com/mobile/go` | Apple's public copy of Schoology's link file, read 2026-12-24 |
| Does a real school's sign-in work in an app? | **Unknown.** Google refuses sign-in inside apps; other sign-ins may not. Schoology's site is also behind a service that checks browsers | To be tried by the owner on the phone. It is not to be worked around |

## Recommendation

1. **Safari extension first.** It is the surest: sign-in happens in Safari, where every school's sign-in works, and it is the same extension.
2. **The app second, only if the owner's sign-in works in it.** It is the better experience (own icon, own bar, no Safari controls) and costs little, because it runs
   the same extension. If sign-in is refused there, it has no way in, and should be dropped, not forced.
3. **Not the Home Screen**, as long as Apple keeps extensions out of it. A plain bookmark to Safari does work.

The extension's data in Safari, in the app and in Chrome are three separate stores. Nothing links them yet: Chrome's link to Desk uses a Mac-only channel. Its backup file can carry data across by hand.
A link would go through the device exchange (`docs/sync.md`), with the app passing messages; not built.

## How it is made

`NexusMobile/scripts/safari-extension.py` generates `NexusMobile/Enhanced/Built/` (ignored) from `NexusExtension/`. Nothing in `NexusExtension/` was changed. It
- drops what Safari on a phone lacks from the manifest (offscreen documents, notices, the link to Desk, the Chrome key);
- lists the worker's files as a background page, with `Enhanced/Safari/shim.js` first, which does the hidden page's work in that background page;
- adds `Enhanced/Safari/phone.js`: a bottom bar instead of the side rail, sizes for touch, the theme's colour for the bars around the page.

The app target `EnhancedSchoology` embeds the extension and loads that same copy into its web view. It never reads a password or cookie and does not pose as another browser.
`LAB=1` builds allow the invented school at 127.0.0.1 and are called "(invented school)"; phone builds never are.

## Known limits

- Schoology's own pages on a narrow screen, beside Nexus, have not been seen: the invented pages are plain. Expect work there after the first real look.
- iOS may stop a background page after some seconds. A long first reading may need several visits; the extension already records an interrupted one and goes on.
- A site must be allowed once per extension in Safari ("Always Allow").
- Handing in work, quizzes and discussions are Schoology's own pages in both. Never tried with real work, and not to be.
