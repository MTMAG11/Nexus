# One Nexus app on iPhone, or two?

Written 2026-12-25 from a working proof of concept: the target `NexusOne` on `feature/mobile-alpha`. **Recommendation: one app.** Whether to do it is the owner's decision; until then
Nexus Mobile, Enhanced Schoology and the Safari extension all stay as they are.

## What was built

Nexus Mobile with a fifth tab, Schoology, in which the redesigned Schoology runs. About one screen of new code: the rest is the two apps' own code, compiled together.

| File | Does |
|---|---|
| `NexusMobile/One/SchoolTab.swift` | The tab. It uses the account that is open in the app and that account's web session |
| `NexusMobile/App/Sources/Sync/ExtensionHub.swift` | Answers the extension's requests inside the app, with the code that answers Chrome on a Mac (`BridgeHost`) |
| `NexusMobile/Enhanced/Safari/phone-link.js` | Links the extension to Nexus by itself, only when both are the same Schoology account |

`NexusMobile/scripts/sim-test.sh NexusOne` runs its tests.

## What the tests showed

All in simulators with an invented school. **It has not run on the real iPhone**: there it would be a new app, with a sign-in and a place on a free Apple account of its own.

| Question | Answer | Test |
|---|---|---|
| One sign-in for both? | Yes. `WKWebExtension` runs in the web session the native screens read with | `testOneSignInAndOneSetOfMarks` |
| One set of marks? | Yes, both ways, within seconds | the same |
| Looks and presets? | Yes, both ways | `testLooksFollowInBothDirections` |
| Accounts kept apart? | Yes: the extension's storage and the session belong to one account; signing out closes both | `testTwoPeopleAndSigningOut` |
| Schoology's own pages, handing in, messages? | The same web view as Enhanced Schoology, with the same ways in. Handing in was never tried and is not to be | Enhanced Schoology's tests |
| Does Safari's extension still work beside it? | Yes, and it shares with the app | `testSafariHearsAndTells` |

## Compared

| | Two apps | One app |
|---|---|---|
| Student | Two icons, two sign-ins, two sets of settings; each asks again after being closed | One of each |
| Data | Meet through a shared folder, when the native app next runs | Meet in memory, at once |
| Free Apple account (three apps on a phone) | Two places | One |
| iOS | Nexus Mobile 17.0; Enhanced Schoology 18.4 | 17.0; the Schoology tab from 18.4, plain Schoology pages before that |
| If the extension's page breaks | Only that app is hurt | Only that tab: web content runs in a process of its own |
| Work | Two of everything around the pages: accounts, first run, settings, tests | Once |

## What has to be settled before it replaces the two

1. **One reader.** Both the native reader and the extension read Schoology, so the school is asked twice. The extension should be told what the app has read already, or the other way round.
2. **One consent for grades.** The extension keeps a grade history of its own. In one app it should follow the app's choice, and the two histories should be shown as one without rewriting either.
3. **Moving over.** Enhanced Schoology's stored data, above all its grade history, must be carried across (its backup already holds it) before that app is retired.
4. **Memory.** A web page and its extension beside the native screens: to be measured on a real phone.
5. **App Store review** of an app with a web extension inside is unknown.

## Order, if the owner agrees

Settle 1 and 2 behind the existing target; try it on the owner's phone; carry over the data; then `NexusOne` becomes Nexus Mobile and Enhanced Schoology stops being built. The Safari extension stays, for
students who prefer Safari and for schools that refuse sign-in inside apps.
