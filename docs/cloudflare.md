# Cloudflare: architecture, setup and order of work

**What opens first, and how: [launch.md](launch.md)** (feedback and the dashboard, 2026-12-31). Where the two differ, that one is newer.

Prepared 2026-12-30. **The service is built and tested on this computer (`Cloud/`). Nothing is deployed, bought or switched on.** Limits are from Cloudflare's own documentation that day; read them again before relying on one.

## Rules this has to keep
- Nexus works whole without an account and without the network. Everything here is an extra that can be off or gone.
- Schoology passwords, sessions, pages, grades and handed-in work never reach the service, except inside a student's own sealed sync file, which the service cannot open.
- No feeds, followers, messages or public profiles. No dependency on anybody's home server.
- Released programs are signed on the owner's machines. The signing keys are never on Cloudflare or in GitHub.

## What exists (2026-12-30)

`Cloud/README.md` says how it is run. Three Workers in plain JavaScript, one D1 database, one Durable Object class; each with a `dev` and a `production` part in its `wrangler.jsonc`, whose database numbers are still empty.

| Worker | Does | Can reach |
|---|---|---|
| `nexus-api` | feedback, themes, schedules, reports, updates, notices, accounts, sealed files | the database, the accounts |
| `nexus-admin` | the owner's dashboard: feedback, moderation, releases, notices, switches, limits, faults, record of actions | the database. **No binding to the accounts** |
| `nexus-site` | the website | files only |

- **Development stays shut:** the service lies behind `/~<DEV_KEY>/`, the site behind a password, the dashboard behind its passkeys. A development service whose key was forgotten answers 404 to everything.
- **Production cannot start by accident:** no push deploys anything, the database has no number yet, and without `PEPPER` and Turnstile's secret it refuses. Accounts, sync and publishing are closed in the configuration (`CLOSED`), above any switch.
- **The dashboard signs in with a passkey of its own,** so it needs neither Access nor a payment method. Access can stand in front of it as well: the dashboard checks Access's signature itself (`src/access.js`), and the passkey is asked for all the same. `launch.md`, step 8.
- **Feedback is words only** (`PICTURES`, off unless it says `on`). The code that takes a picture apart and rebuilds it stays, for later, with its tests.
- **Limits** (`Cloud/api/wrangler.jsonc`): 1,000 reports a day in all (see `security.md` for how they are shared out) and 300 new accounts,  2,000 accounts in all, 20 GB moved a day, 1,200 requests a minute from one address; less on the development copy. 60 MB, 64 files and 12 devices an account. When the free day is used up, requests fail and every Nexus goes on with what it has.
- **To begin on Cloudflare** (`wrangler login` needs the owner's click): `wrangler d1 create nexus-dev`, its number into the three files, `wrangler d1 migrations apply`, the secrets, then `wrangler deploy --env dev` for each. The setup word of the dashboard is used up by the first passkey.

### Before the first copy
1. Stay on the **free plan**: too much traffic then means that it stops answering until midnight UTC, never a bill. The limits above are ours and approximate; a refused request is still a request that Cloudflare counts.
2. Two-step sign-in on the Cloudflare account.
3. `PEPPER`, `DEV_KEY` and the dashboard's setup word are made new, long and random, and typed by the owner into `wrangler secret put`. None goes into a file.
4. All switches stay off; one is turned on, tried with invented data, and the next follows.
5. Access in front of the dashboard: not at launch, passkeys only (the owner, 2026-12-31). It can be added later (`launch.md`, step 8). It is safe without, since only a passkey opens it; two doors are better.
6. On a paid plan first: a notice for spending, and a rate limit for the whole zone.

### Cost
Today: nothing. Development: nothing. Public: what counts is requests, 100,000 a day free for all students together. Estimated, not measured on real students:

| Open for a day | Requests |
|---|---|
| Extension: a look every 15 minutes while Chrome is open (8 hours), and an exchange after changes | about 65 |
| Phone or tablet, half an hour | about 25 |
| A Mac or Windows window open for 8 hours: a look each minute at first, every five when nothing moves (`ExchangeWatch`) | about 140 |
| No account | 1 to 3 |

So the free plan carries **about 1,100 students a day with extension and phone, about 400 with a computer app open all day as well.** Then requests fail until midnight UTC and every Nexus goes on with what it has. Workers Paid, from $5 a month, carries 10 million requests a month (about 330,000 a day). The dashboard shows the share of the day that is used. What costs money sooner is outside Cloudflare: a domain, Apple's membership, a certificate for Windows.

## The plan it was built from

| Part | Built from | Notes |
|---|---|---|
| Website and demo | A Worker with static files only (`nexus-site`) | `Website/build.py` already makes the files. The demo is the extension's own screens with invented data. No code runs, so requests are free and unlimited |
| Programming interface | One Worker (`nexus-api`): `/v1/themes`, `/schedules`, `/feedback`, `/reports`, `/sync`, `/updates` | Apart from the website, so that a day over the limit never takes the site down |
| Community lists | D1 (`nexus-community`): entries, revisions, reports, creators. No R2: no artwork is taken | [community.md](community.md), with its limits. School schedules follow the same path: bell times and terms only, never a student's classes |
| Accounts and sync | One Durable Object with SQLite for each account, holding sealed files | Below |
| Feedback and bug reports | The same Worker into D1, with Turnstile where there is a web page and a rate limit everywhere | The student sees and can edit exactly what is sent. No pictures in the first release |
| Developer dashboard | A Worker of its own (`nexus-admin`), opened by the owner's passkeys only | Moderation, feedback, releases, usage and health. Cloudflare Access can be put in front later |
| Downloads and updates | R2 (`nexus-releases`), signed update lists | Programs are 50 to 85 MB; a static file may be 25 MB at most |

Not used: KV (1,000 writes a day), Queues and Analytics Engine (no need yet). The website itself goes to Pages by hand (Direct Upload): free, no Git connection, no Worker (`launch.md`).

### Accounts and encryption
Nexus's devices already exchange sealed files (AES-GCM, one key shared by scanning a code) through a folder or WebDAV: `sync.md`, `mobile.md`. **Cloudflare becomes one more `SyncTransport`**; the values,
the merge and the encryption stay.
- An account is a random number and a device credential. No password, and no email address to begin with: nothing to leak, and no mail service needed. (Checking a password well does not fit in the free plan's 10 ms either.)
- The service stores a sealed file for each device, its size and its time. The key never leaves the devices, so **a lost key cannot be recovered by us.** A printed recovery code is part of the first version.
- Another device joins by the code Nexus already shows. One device can be removed, and deleting the account deletes its object.
- Open: the extension has no sealed file today; it shares through Desk. It needs the same format in JavaScript (Web Crypto has AES-GCM), tested against `Contracts/`.
- Open: a security review of the whole before a student's data goes through it.

### Updates
| Product | Way |
|---|---|
| Extension | The Chrome Web Store only. Chrome does not let an extension update itself |
| Desk | Sparkle or the like: a list on R2 signed with a key of its own, and an app notarized by Apple (paid membership) |
| Windows | The same idea; without a certificate Windows warns about every new version |
| Android | The app says that a version is there; the system installs it only if it is signed with the same key. Not in a Play version |
| iPhone | TestFlight and the App Store only |

## What the free plan carries

| Service | Free | What it means for us |
|---|---|---|
| Static files | Unlimited requests; 20,000 files, 25 MiB each | The site costs nothing at any size |
| Workers | 100,000 requests a day, 10 ms of processor each | **The first limit reached.** All Workers with code share it; above it requests fail until 00:00 UTC |
| Durable Objects | 100,000 requests and 100,000 rows written a day, 5 GB | At an assumed 120 exchanges a day per student: about 800 students a day. Fewer and larger exchanges raise that |
| D1 | 5 million rows read, 100,000 written a day; 500 MB a database, 5 GB in all | Plenty for lists that are cached. Seven days of recovery |
| R2 | 10 GB, 1 million writes and 10 million reads a month, no charge for traffic | About 40 releases of all programs at 225 MB; keep the last few |
| Turnstile | 20 widgets, no limit on checks | Enough |
| Access | Up to 50 users | One is needed |
| Builds | 3,000 minutes a month, one at a time | Enough |
| Email | Only to addresses confirmed in the account | Notes to the owner work; mail to students needs the paid plan |

Community has a database of its own and a fixed part of each day's numbers, so that it cannot use up what feedback needs (`community.md`, `Cloud/src/budget.js`). The day's numbers still count for the whole account: requests that are turned away count too.

The first paid step would be Workers Paid (from $5 a month), when a normal day passes roughly half of 100,000 requests. Nothing before that needs it.

**A payment method:** R2 and Access both go through a checkout even when free. R2 then charges for use above the free amount, without a stop. So neither is needed to begin: the website, D1 and
Durable Objects work without them. Before R2 is switched on: a limit on upload sizes, old releases removed, and a billing alert.

## Setup, as found on 2026-12-30

| Matter | State |
|---|---|
| Cloudflare plugin for Claude Code | Installed (1.0.4), its skills load |
| Its connection to the account (`mcp.cloudflare.com`) | Signed in by the owner. It reads the account; billing is outside what it was granted, so the plan was not confirmed |
| The account | One, made 2026-12-29 and empty: no Workers, Pages, D1, KV, Durable Objects, queues, Turnstile widgets, tunnels, zones or registered domains. Its workers.dev name is `nexusdesk-dev` |
| R2; Zero Trust Access | Neither is switched on |
| Two-step sign-in | Not enforced for the account. Whether the owner's own sign-in has it cannot be seen from here |
| Cloudflare's GitHub app on `MTMAG11/Nexus` | Installed: it receives every push (a waiting entry "Cloudflare Workers and Pages" on each commit). No build has ever run on the two commits looked at. From Cloudflare's side the repository is "not found" and there is no build token: GitHub's half is there, but that Cloudflare can build from it is **not proven** until a first Worker is connected |
| Configuration in the repository | `Cloud/*/wrangler.jsonc`, without database numbers, addresses or secrets |
| Command line (`wrangler`) | In `Cloud/node_modules`, with Node from Homebrew. Not signed in |

**Do not connect the repository to a Worker yet.** Connected, every push to `main` is published by itself. When it is time: watch only `Website/` (and later the service's folder), and keep the address behind Access or off until the owner says it is public.

## What is missing, and whose it is
1. **Owner, now:** two-step sign-in on the Cloudflare account, if it is not on. It will hold the updates of every program.
2. **Owner, before anything public:** the domain (cookies, passkeys, update addresses and the extension's permission all hang on it; changing it later is expensive), the five open places of the website, a licence, the terms, a workers.dev name if `nexusdesk-dev` should not be seen by testers, and a privacy policy for a service used by minors.
3. **Owner, before downloads and the dashboard:** a payment method for R2 and Access, if wanted.
4. **Owner, for a protected development address:** `npx wrangler login` in `Cloud/`, and Allow.
5. **Extension:** a permission for the service's address, optional and asked for when a student first uses it, with a new `TERMS` and privacy policy.

## Order of work
1. **Website**, first on a private address. No service, no risk, all files exist.
2. **Feedback and the dashboard's first page.** Small, useful during the beta, and it proves the path from Nexus to D1 to the owner.
3. **Community themes and school schedules, reading only,** filled by the owner. Then sending in, with moderation from the first day. Artwork last (rights: `artwork-sources.md`).
4. **Downloads and update lists**, once Desk can be notarized.
5. **Accounts and sync.** The most to lose, so last: format in the extension, recovery code, security review, then a few testers. Until then the folder and WebDAV do this without us.
