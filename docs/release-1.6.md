# Getting 1.6 ready

Nothing here is switched on, published or sent. The public extension is 1.5.0 and stays as it is. What is being built carries 1.5.1 until the owner says otherwise (`versioning.md`).

## The order I recommend
1. **1.5.1 (or the next number) as an ordinary update of the extension:** what was fixed, no new place data goes to. No new question to students, no change to the store's privacy form.
2. **Sync through Google Drive.** One permission (`drive.appdata`) that Google calls non-sensitive, so its long review is not needed, only that of the name and logo.
3. **Community, looking only,** with entries of the owner's own. Then publishing, then newcomers (`community.md`).
4. **Google Calendar last.** Google names reading calendar events as a sensitive permission: it wants a review with a film, and until it has passed, the whole project may have **100 new users in its lifetime, and that number cannot be reset.** So the calendar permissions must not be asked for by a public build before the review has passed. Otherwise Drive sync, in the same Google project, could suffer with it.
5. **The native apps** each when their own list is done (`app-review.md`, `windows.md`, `android.md`).

## Google (read 2027-01-02)
| | |
|---|---|
| While it says "Testing" | 100 people by name, and every sign-in ends after 7 days |
| Brand review | usually minutes, needed first |
| Sensitive permissions | up to 10 days; a reason for each, why a smaller one is not enough, and an unlisted film of the sign-in and of what each permission does |
| The website | home page open to all, privacy page on the same host, host proven in Search Console |
| Open question | whether Google takes a `pages.dev` host. Their pages do not say. If not, a domain of one's own is needed (costs money, owner's decision) |
| Under 13 | an app made for children may not use Google's services at all. Nexus says 13 and over, and that has to stay so on every page and in every store |
| School accounts | an administrator can block it. Nexus then says so and offers a personal account or a file |

Sources: [sensitive scopes](https://developers.google.com/identity/protocols/oauth2/production-readiness/sensitive-scope-verification), [audience and caps](https://support.google.com/cloud/answer/15549945), [Drive's permissions](https://developers.google.com/workspace/drive/api/guides/api-specific-auth), [user data policy](https://developers.google.com/terms/api-services-user-data-policy).

## What changes in the store's copy, by step
| | Drive | Community | Google Calendar |
|---|---|---|---|
| `store/manifest.json` | `identity` optional, `https://www.googleapis.com` in `connect-src` | nothing: the same service address | nothing more than Drive |
| `src/core/util.js` | `GOOGLE`, and `state.drive` in `app-core.js` no longer leaves the store out | | `GOOGLE_CALENDAR` |
| `src/core/service.js` | | `BASE` | |
| `TERMS` | raise it: data can go to a new place, so students are asked again | raise it, unless done with Drive | raise it, unless done with Drive |
| Store description | "What it reads stays in your browser" is no longer true as it stands. Say "unless you turn on sync" | | |
| Store's privacy form | identifiable information and website content leave the device when sync is on, sealed | what is published is public | personal calendar events |
| Service | nothing | `CLOSED`, database, switches (`community.md`) | nothing |
| Tests | `drive.py` with the store's package, one real school account, one real personal one | `community.py` against the real service, closed to others | a real calendar with a weekly event, a changed one, a canceled one |

## Privacy page: draft to add, each part only when it opens
For the owner to read and change. Nothing of it is on the website.

> **Sync through your Google Drive.** It's off until you turn it on. Nexus then keeps one hidden folder in your own Google Drive, and it can't see any other file there. Everything in it is locked on your device first, with a key that only your devices have. Google can see that there are files, how big they are and when they change, but not what's in them. We don't get any of it. What goes along: your tasks, finished marks, events, notes, class times, looks and settings. Grades and their history only go if you turn that on separately. If you lose all your devices and your recovery code, nobody can open it, and we can't either. To delete it, press Delete it from Google Drive in Nexus.

> **Google Calendar.** It's off until you turn it on. If you let Nexus show your Google calendars, it reads the events of the ones you pick and keeps a copy on your device so it can show them. If you let it put your Nexus things into Google Calendar, it makes its own calendar there and only ever changes that one. None of it is sent to us, and it's not used for anything else. You can turn both off in Settings. The copy on your device goes then, and for your own calendar Nexus asks if it should take out what it put there.

> **Google's rules.** What Nexus gets from Google is only used for these features, isn't sold, isn't used for ads, and no person reads it. Nexus follows the Google API Services User Data Policy, including the Limited Use requirements.

> **Community.** Looking at themes and school schedules tells us nothing about who you are. If you publish something, everybody can see it, and we look at it before it's public. For a theme that's its name, its colors and the name you typed, if you typed one. For a school schedule it's the school, the kinds of days, the bell times and the days off, and it never says who sent it. Please don't use your real name. You don't need an account. Your device keeps a code, and with it you can change or take back what you published. If you lose the code we can't give it back to you. What you took back is gone from Nexus within five minutes and from our records later. If you report something, we read what you wrote and delete it 30 days after we dealt with it. An address you leave for an answer is gone after 89 days at the latest.

> **The apps.** Nexus for Mac, iPhone, iPad, Windows and Android keep your things on your device, in the app's own folder. The apps have no ads and no analytics.

**To settle before it goes up:** the exact days withdrawn entries are kept (now up to two years as an empty place, so that the license of copies can be shown); whether a formal agent for copyright notices is wanted; that an adult has read it. These are not things a program can decide.

## Before the button
- [ ] The complete test matrix on the exact commit, and the upgrade from the published 1.5.0 with real amounts of data
- [ ] `test/published.test.mjs`: installed copies of 1.5.0 go on working with the service
- [ ] Somebody outside has looked at the keys and the recovery code (`device-ring.md`, `security.md`)
- [ ] A backup from 1.5.0 opens in 1.6, and the other way round it is refused with a clear sentence
- [ ] Switches tried on the real service, off and on
- [ ] The owner has read the privacy page, the store's form and the agreement in the welcome
