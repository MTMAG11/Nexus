# Nexus Community

Themes and school schedules students make for each other. A part of Studio and of the schedule's settings, not a place of its own.
**Built 2027-01-02, private.** Production answers 404 to all of it (`CLOSED` in `Cloud/api/wrangler.jsonc`), no product has an address for it, and the store's copy cannot be given one (`NexusUtil.STORE`).

Try it: `make community`, then http://localhost:8091 (Nexus with an invented student) and http://localhost:8788/#community (the dashboard, setup word `only-on-this-computer`). `make community-fresh` starts over. Everything in it is invented and stays in `Cloud/.data/community`.

## What it is, and what it stays without
Free, no ads, no paid tier. No profiles, followers, comments, messages, likes or rankings of people, and no AI. A name, if somebody wants one, and a few badges in words.

## How a student meets it
| | |
|---|---|
| Find a theme | Studio, Themes, Community (apps: Appearance, Community): picked, used most, new. Search, 13 fixed styles, light or dark. |
| Look before taking | Large, and in the extension on their own page. Taken, it is one of their own themes and stays, whatever happens here later. |
| Publish a theme | Save or share, Publish (iPhone: open your theme, Publish). Up to four styles, an optional name, a license, "I made this myself". |
| Find a school | Schedule settings, Find your school: every day with its times and the days off, before it is used. |
| Share a school's schedule | Same place. What is sent is shown. Only day types, bell times and dates; the student ticks which days off are the school's. |
| Change one's mind | What you published: take back, rename, hide badges, answer a removal once, delete everything. |

## Who is who: the creator pass
There is no account. The first thing published makes a random number and secret on the device (`nxc1.<id>.<secret>`); the service keeps a hash. Whoever has the code can change those entries, so it is also the only way back from another device. It is kept with the other secrets (extension `vault.js`, apps: keychain or the system's store), never in a backup. Two school accounts in one browser have two passes.
Chosen over the Nexus account because that one is for sync, and nobody should need it to share a theme. **The cost:** a lost code means a lost hold on one's entries. The owner can still take them away.

## Privacy
- Looking sends nothing about the student. Answers are cached for five minutes.
- A schedule never names who sent it, because that tells which school somebody goes to. Its web page is seen by the owner only.
- Teachers' names, links, emails, phone numbers and handles are refused in names, titles and schedules. What could be a real name is pointed out to the owner.
- No uploaded pictures: the format has no room for one. The only pictures are those that ship with Nexus, by name.
- Uses are counted once per connection and day, without anything about who. Shown on schedules only, from five up, rounded down. Network addresses are never stored, only a keyed mark that changes daily.

## Copyright
License and own-work tick are required. The very same look is refused. A theme made from another carries its name, and the first one's license is enforced (share-alike, non-commercial, no republishing). "It uses somebody's work" can carry a way to reach the owner of the work; it goes when the report is settled, at the latest after 89 days. Known brands and characters in a name are pointed out. Before this opens, the site needs a page saying how to ask for a removal; whether a formal agent is wanted (US) is the owner's question for an adult or a lawyer.

## Moderation (dashboard, Community)
Nothing is public before the owner looked. **To review:** the look drawn from its values, hints, for a school the other schedules there are. **Reports:** four people, or two saying something private is in it, hide an entry at once; cleared, it takes twice as many. **Published:** pick, take away, put back. **Creators:** pause, block (hides everything of theirs), badges, a note, take a name away. Three strikes pause by themselves. Every action is in the Record and behind the passkey.

## Limits and cost
Numbers are in `MOST` (`Cloud/src/community.js`), each can be set as `COMMUNITY_<NAME>` without new code.

| | |
|---|---|
| One creator | 50 entries, 5 waiting, 10 a day |
| One connection | 60 entries and 30 new creators a day (a school is often one address) |
| Everybody | 300 entries a day, 300 in line, 5,000 in all |
| One theme | 16 KB, usually 2. All of it together stays well under the free database's 500 MB |

Everything fits Cloudflare's free plan: text only, no R2, an index for words instead of scans, cached lists. Should a day go over, the community stops answering until midnight UTC; nothing is charged, and Nexus itself needs none of it. **Free means a day can run out:** the limit of 100,000 requests is shared with feedback.

## Where things are
`Cloud/src/community.js` (public side), `watch.js` (what is refused or pointed out), `moderation.js` and `admin/public/community.js` (dashboard), `migrations/0005_community.sql`, `community.mjs` (trying it). Extension: `nxCommunity` in `src/cloud.js`, `core/gallery.js`, `ui/views-service.js`, `ui/views-make.js`. Apps: `NexusCommunity.swift`, `NexusArt/ServiceViews.swift`, `NexusHost/Service.swift`, `Service.cs`, `Service.kt`.
Tests: `Cloud/test/community.test.mjs`, `tests/e2e/community.py` (student and dashboard in a browser), `Cloud/test/apps.mjs` (Swift), `CommunityTests` (iPhone), `CommunityFlowTests` (Android).

## Before it opens
1. The owner tries it and decides the points in the development log of 2027-01-02.
2. Privacy page, the rules for publishing and the removal page; the store's privacy form, since something is sent.
3. An outside security review, and who looks at entries when the owner is away.
4. Migration 0005 in production, then reading only with a few entries of the owner's own, then publishing.
