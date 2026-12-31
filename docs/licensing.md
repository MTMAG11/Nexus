# Licences, names and permissions

Reviewed 2026-12-28 for the first releases. Facts and options; the choices are the owner's. Not legal advice.

## What is in the products
| Material | Origin | Licence | To do |
|---|---|---|---|
| Code | the owner, with AI help (README) | none stated, see below | choose |
| 53 moving artworks, 55 pixel scenes, 40 icons, drawn patterns | drawn by code in this repository, with AI help. Nothing taken from elsewhere | the project's own | say so in the store forms if they ask about AI |
| ical.js in Desk and the phone apps | Philipp Kewisch and contributors | Mozilla Public License 2.0, unchanged file, text included | named with its address in both apps' settings since build 65; the exact version is not known (`Shared/ThirdParty/ical.js.md`) |
| 30 online library pictures (extension) | Wikimedia Commons, NASA | public domain or CC0, checked one by one | not packaged; each shows its author |
| Windows and Android: Swift with Foundation, swift-crypto, QuickJS, SQLite, Avalonia, .NET, QRCoder, AndroidX, Kotlin, ZXing and others | their projects | Apache 2.0, MIT, BSD, public domain | `docs/beta/licences.txt` goes along with every package |
| Fonts | the system's, and five packaged: Bricolage Grotesque, Nunito, Fraunces, Space Grotesk, Pixelify Sans (one letter changed); fixed weights of them under names of our own for Windows and Android (`Artwork/type.py`) | SIL Open Font License 1.1, text beside every copy (`OFL.txt`) and in `docs/beta/licences.txt` | keep the text with the files |
| Build tools: Xcode, XcodeGen | | not shipped | nothing |

The extension contains no third-party code, only the fonts. How far purely AI-made pictures are protected by copyright differs by country and is unsettled: others may be free to copy them.

## Names
| Name | Concern | Suggestion |
|---|---|---|
| Theme once named after a famous first level | the picture is original (a signpost, hills, a small runner) | **"Hill Run" since extension 1.5 beta; "Fox Run" from 1.4.17 and build 66** |
| Theme and picture once named after a 1995 computer desktop | no logo or copied icon in it | **"Beige Box" since then** |
| "Y2K", "Arcade", "Dungeon", "Mainframe" and the rest | ordinary words | keep |
| "Schoology" | PowerSchool's trademark | only to say what Nexus works with, never first in a name or in an icon, always with the sentence that Nexus is independent. "Enhanced Schoology" and "Nexus for Schoology" must not become public product names |
| "Nexus for School" | the extension's name in the store (owner, 2026-12-31); the brand stays Nexus. Longer than "Nexus" alone, but the weak word is still in it | no product of exactly this name turned up on 2026-12-31. It still contains the crowded word |
| "Nexus" | **crowded, in the same classes.** See the search below | "Nexus" alone is the weak spot. Decide before the first upload: a longer name used everywhere ("Nexus Desk" is one; the extension and the phone app have none), or another name |

### What a first search found (2026-12-28; copies of the US register at Justia and Markinton, not the register itself, and no lawyer)
| Mark | Classes | State as shown there |
|---|---|---|
| NEXUS, Nexus Tech, LLC, no. 8231839 | 9 and 42: software as a service, event planning, messaging | registered 28 April 2026, live. **The closest one.** Seen in the [official register](https://tsdr.uspto.gov/statusview/rn8231839) on 2026-12-31 |
| CAMPUSNEXUS | software for schools and colleges | not checked further; same field |
| CONNEXUS, Connections Education, no. 3982753 | 42, school platform | registered 2011; sounds alike, same field |
| NEXUS, Imagesource, no. 7693269 | 41, conferences | registered 2025 |
| NEXUS PREP, no. 7302191 | 41 | registered 2024 |
| NEXUS ACADEMY; an older NEXUS | education; software | cancelled |
| SCHOOLOGY | PowerSchool's group | registered and renewed; also in Canada |

No Chrome extension called Nexus for Schoology turned up. Others there use Schoology's name ("Schoology Plus", "Schoology Grade Manager"); that they exist proves no permission. Google allows "for" or "compatible with" beside somebody's mark, not the mark as the name.
Still open: the official registers (USPTO, EUIPO, the owner's own country), the App Store's names, and a lawyer's word if Nexus is to be sold.

Only the shown names would change: ids stay, since people's courses point at them.

## Schoology's terms
Apple's guideline 5.2.2 asks that an app showing a third-party service's content be **permitted by that service's terms**, and that proof can be given on request. The Chrome store has similar rules about other people's sites. PowerSchool publishes terms for developers who use its
programming interface (developer.schoology.com/terms); Nexus does not use that interface. On 2026-12-31 the developer terms (in force since 15 April 2022) were read: they bind whoever has a developer account or uses that interface, so they do not appear to apply directly; they forbid using the marks, keeping data outside the United States, and advertising. The general terms at powerschool.com and schoology.com stand behind a check for robots, which was not circumvented, so they have not been read. Whether they allow an extension that reads a student's own pages is **open, and a legal question**.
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
