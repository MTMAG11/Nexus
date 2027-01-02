# Nexus Community

Themes and school schedules students make for each other. A part of Studio and of the schedule's settings, not a place of its own.
**Built 2027-01-02, private.** Production answers 404 to all of it (`CLOSED` in `Cloud/api/wrangler.jsonc`, and its database does not exist there), no product has an address for it, and the store's copy cannot be given one (`NexusUtil.STORE`).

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
| Use a school's schedule | For the year that is there already it replaces days, bells and dates after saying so, can be undone, and classes, rooms and one's own days off stay. For another year it goes beside it and changes nothing. The same in the extension and every app. |
| Share a school's schedule | Same place. What is sent is shown. Only day types, bell times and dates; the student ticks which days off are the school's. |
| Change what is out | Publish again and choose "A new version of …". It is filled in with what was sent last. Others see the old one until the new one was looked at. Two devices that change it at once do not overwrite each other. |
| Change one's mind | What you published: take back, rename, hide badges, answer a removal once, delete everything. |

## Who is who: the creator pass
There is no account. The first thing published makes a random number and secret on the device (`nxc1.<id>.<secret>`); the service keeps a hash. Whoever has the code can change those entries, so it is also the only way back from another device. It is kept with the other secrets (extension `vault.js`, apps: keychain or the system's store), never in a backup. Two school accounts in one browser have two passes.
Chosen over the Nexus account because that one is for sync, and nobody should need it to share a theme. **The cost:** a lost code means a lost hold on one's entries. The owner can still take them away. Handing one's entries to somebody else is giving them the code; there is no other transfer.

## Privacy
- Looking sends nothing about the student. Answers are cached for five minutes.
- A schedule never names who sent it, because that tells which school somebody goes to. Its web page is seen by the owner only.
- Teachers' names, links, emails, phone numbers and handles are refused in names, titles and schedules. What could be a real name is pointed out to the owner.
- No uploaded pictures: the format has no room for one. The only pictures are those that ship with Nexus, by name.
- What somebody writes in a report goes through the same cleaning as feedback (addresses, numbers, keys and links come out) and is deleted 30 days after it was settled. A way to reach them is not shown with the report: the dashboard asks for it, and that is in the Record.
- Uses are counted once per connection and day, without anything about who. Shown on schedules only, from five up, rounded down. Network addresses are never stored, only a keyed mark that changes daily.

## Copyright
License and own-work tick are required. The very same look is refused. A theme made from another carries its name, and the license of the very revision that was taken is enforced (share-alike, non-commercial, no republishing), not of what it became since. That works after the first one was taken back too: its license is kept, and nothing else of it. "It uses somebody's work" can carry a way to reach the owner of the work; it goes when the report is settled, at the latest after 89 days. Known brands and characters in a name are pointed out. Before this opens, the site needs a page saying how to ask for a removal; whether a formal agent is wanted (US) is the owner's question for an adult or a lawyer.

## Moderation (dashboard, Community)
Nothing is public before the owner looked. **To review:** the look drawn from its values, hints, for a school the other schedules there are. **Names:** looked at on their own, and exactly the name that was read is let through; one changed in between waits again. Two people cannot have the same name, which the database itself makes sure of. **Reports:** only two reasons hide an entry before the owner looked: something private in it (two different neighborhoods of the network) and something hurtful (four), within 14 days. Never one the owner picked, for hurtful ones, never a revision the owner has cleared, and at most ten a day for everybody, so a group cannot empty the shelf. All other reports wait in the list. **Published:** pick, take away, put back. **Creators:** pause, block (hides everything of theirs, and keeps the same look, name and, for that day, the same connection from coming back as somebody new; nothing that follows anybody around), badges, a note, take a name away. Three strikes pause by themselves. Every action is in the Record and behind the passkey.

## Limits and cost
Numbers are in `MOST` (`Cloud/src/community.js`), each can be set as `COMMUNITY_<NAME>` without new code.

| | |
|---|---|
| One creator | 50 entries, 5 waiting (2 before the first one was let through), 10 a day |
| One connection | 60 entries and 30 new creators a day (a school is often one address) |
| Everybody | 300 entries a day, 300 in line, 5,000 in all |
| One theme | 16 KB, usually 2 |

**It cannot take feedback down with it.** Community has a database of its own (`COMMUNITY`), so filling it does not touch feedback, versions or the dashboard. Cloudflare's free plan counts by the day and for the whole account, though: 100,000 requests, 5 million rows read, 100,000 written. So Community also has a budget of its own (`SHARE` in `Cloud/src/budget.js`): 40,000 requests, 2 million rows read, 40,000 written, 300 MB. Above it, it answers "resting" until midnight UTC, and the products do not ask again before that. Taking back one's own things goes on working a little longer.

**What is left:** requests that Community turns away still count for the account, so somebody who wanted to could use up the day for feedback as well. That was so before Community and is so for any address on the free plan. Only a second Cloudflare account, or a paid plan, ends it.

Something taken down is gone from Nexus after five minutes at the latest: every answer may be kept that long and no longer.

## Where things are
`Cloud/src/community.js` (public side), `watch.js` (what is refused or pointed out), `moderation.js` and `admin/public/community.js` (dashboard), `budget.js`, `migrations-community/`, `community.mjs` (trying it). Extension: `nxCommunity` in `src/cloud.js`, `core/gallery.js`, `ui/views-service.js`, `ui/views-make.js`. Apps: `NexusCommunity.swift`, `NexusArt/ServiceViews.swift`, `NexusHost/Service.swift`, `Service.cs`, `Service.kt`.
Tests: `Cloud/test/community.test.mjs`, `tests/e2e/community.py` (student and dashboard in a browser), `Cloud/test/apps.mjs` (Swift), `CommunityTests` (iPhone), `CommunityFlowTests` (Android).

## Before it opens
1. The owner tries it and decides the points in the development log of 2027-01-02.
2. Privacy page, the rules for publishing and the removal page; the store's privacy form, since something is sent.
3. An outside security review, and who looks at entries when the owner is away.
4. In this order, each step undone by going back one:
   1. Create the database (`wrangler d1 create nexus-community`), run `migrations-community` on it and `0005_switches.sql` on the main one.
   2. Add the `COMMUNITY` binding to `api/wrangler.jsonc` and `admin/wrangler.jsonc`, deploy. Nothing is open yet.
   3. Take `community` out of `CLOSED`, switch it on: looking only, with entries of the owner's own.
   4. Later `publishing`, last `newcomers`.
The three switches are in the dashboard and work at once. Off, people keep what they have.
