# Licences, names and permissions

Reviewed 2026-12-28 for the first releases. Facts and options; the choices are the owner's. Not legal advice.

## What is in the products
| Material | Origin | Licence | To do |
|---|---|---|---|
| Code | the owner, with AI help (README) | none stated, see below | choose |
| 48 moving artworks, 55 pixel scenes, 40 icons, drawn patterns | drawn by code in this repository, with AI help. Nothing taken from elsewhere | the project's own | say so in the store forms if they ask about AI |
| ical.js in Desk and the phone apps | Philipp Kewisch and contributors | Mozilla Public License 2.0, unchanged file, text included | named with its address in both apps' settings since build 65; the exact version is not known (`Shared/ThirdParty/ical.js.md`) |
| 30 online library pictures (extension) | Wikimedia Commons, NASA | public domain or CC0, checked one by one | not packaged; each shows its author |
| Fonts | the system's | none shipped | nothing |
| Build tools: Xcode, XcodeGen | | not shipped | nothing |

The extension contains no third-party code. How far purely AI-made pictures are protected by copyright differs by country and is unsettled: others may be free to copy them.

## Names
| Name | Concern | Suggestion |
|---|---|---|
| Theme "World 1–1" | the famous first level of a Nintendo game. The picture is original (a fox, a signpost, hills) | "First Level" |
| Theme and picture "Desktop ’95" | reads as Windows 95. The picture has no logo or copied icon | "Old Desktop" |
| "Y2K", "Arcade", "Dungeon", "Mainframe" and the rest | ordinary words | keep |
| "Schoology" | PowerSchool's trademark | only to say what Nexus works with, never first in a name or in an icon, always with the sentence that Nexus is independent. "Enhanced Schoology" and "Nexus for Schoology" must not become public product names |
| "Nexus" | a common word that many products use, large ones among them. No search of the trademark registers was made | search the registers and both stores before the first upload; a fuller name ("Nexus Desk") is safer than "Nexus" alone |

Only the shown names would change: ids stay, since people's courses point at them.

## Schoology's terms
Apple's guideline 5.2.2 asks that an app showing a third-party service's content be **permitted by that service's terms**, and that proof can be given on request. The Chrome store has similar rules about other people's sites. PowerSchool publishes terms for developers who use its
programming interface (developer.schoology.com/terms); Nexus does not use that interface. The public address of the general terms led to a product page on 2026-12-28, so they have not been read.
**To do before submitting anything:** read the terms shown inside Schoology and the school's own rules, and consider asking PowerSchool in writing. This is the largest open question for the App Store; no technical work answers it.

## A licence for the public repository
Without one, everybody may read the code and nobody may use it: all rights stay with the owner.

| Option | Others may | Fits when |
|---|---|---|
| No licence, "All rights reserved" said in the README | look | selling it, or deciding later. Nothing is given away |
| MIT or Apache 2.0 | do anything, also sell it closed; Apache adds a patent clause | being used widely matters most |
| MPL 2.0 | use it anywhere, but changed files stay open | in between; the same as ical.js |
| GPL 3 or AGPL 3 | use it only in open programs | copies must stay open. Outside contributions under GPL are hard to combine with the App Store |

Recommendation: say "All rights reserved" now, since a licence once given cannot be taken back for the versions it was given with, and choose an open one later if wanted. Artwork can have terms of its own (for example code under MPL, pictures reserved).
