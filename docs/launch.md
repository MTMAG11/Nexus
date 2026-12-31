# Opening feedback and the dashboard

For the owner, in this order. Nothing here has been done: no sign-in, no deployment, no purchase. Everything works on the free plan and asks for no payment method. Accounts, sync and community stay closed: production does not have them (`CLOSED`), whatever a switch says.

Two Workers on Cloudflare, one database, one website. **The two addresses are fixed before the store upload,** because the extension carries the first one:

| | Address |
|---|---|
| Feedback service `nexus-api` | `https://nexus-api.nexusdesk-dev.workers.dev` |
| Dashboard `nexus-admin` | `https://nexus-admin.nexusdesk-dev.workers.dev` |
| Website | chosen in step 2 |

A domain of your own instead: say so before the upload. Then the address changes in `NexusExtension/src/core/service.js`, `store/manifest.json`, `Website/site.json` and `Cloud/admin/wrangler.jsonc`, and the store package is built again. Renaming the account's `nexusdesk-dev` later breaks feedback in every installed copy. **Some school networks block all of `workers.dev`;** there Send says that the service could not be reached, and the student can try from another network. A domain of your own is blocked less often.

All commands run in `Cloud/`, after `npm ci`.

## 1. The account
Two-step sign-in on the Cloudflare account. Then sign the command line in; a browser page asks you to press Allow:
```bash
npx wrangler login
```

## 2. The website
Make a **Pages** project in the dashboard (Workers & Pages › Create › Pages › Upload assets) and choose its name: the address is `https://<name>.pages.dev`. Do not connect the Git repository: that would publish every push. Write the address into `Website/site.json` (`address`) and into `SITE_ORIGINS` of `Cloud/api/wrangler.jsonc`, in the part `production`.

Then a **Turnstile** widget (Turnstile › Add widget, mode Managed) for that host name. The public site key goes into `Website/site.json` (`turnstile`). The secret one is for step 4.

## 3. The database
In the United States, since students write into it:
```bash
npx wrangler d1 create nexus --jurisdiction us
```
Its number goes into the `production` part of `api/wrangler.jsonc` and `admin/wrangler.jsonc`. Then the tables:
```bash
npx wrangler d1 migrations apply nexus --remote -c api/wrangler.jsonc --env production
```

## 4. Sending it, and the secrets
What is still missing in the files:
```bash
npm run ready
```
The service first; until it has its secrets it refuses everything:
```bash
npx wrangler deploy -c api/wrangler.jsonc --env production
```
```bash
npx wrangler deploy -c admin/wrangler.jsonc --env production
```
Each secret is asked for and typed or pasted by you. They go into no file and no chat. For a new one: `openssl rand -base64 32`.

| Secret | Where | What |
|---|---|---|
| `PEPPER` | both, a different one in each is fine | long and random; makes the day's codes that count requests |
| `TURNSTILE_SECRET` | api | from step 2 |
| `ADMIN_BOOTSTRAP` | admin | long and random; used up by the first passkey |
| `CF_TOKEN`, `CF_ACCOUNT` | admin, optional | an API token that may only read **Account Analytics**, and the account's number: shows Cloudflare's own usage numbers. Without them the dashboard shows its own estimate |

```bash
npx wrangler secret put PEPPER -c api/wrangler.jsonc --env production
```
```bash
npx wrangler secret put TURNSTILE_SECRET -c api/wrangler.jsonc --env production
```
```bash
npx wrangler secret put PEPPER -c admin/wrangler.jsonc --env production
```
```bash
npx wrangler secret put ADMIN_BOOTSTRAP -c admin/wrangler.jsonc --env production
```

## 5. Your passkey, at once
Open the dashboard's address, enter the setup word, add a passkey. Then, under Access, a second one on another device: with one, losing it locks you out. Take the setup word away again:
```bash
npx wrangler secret delete ADMIN_BOOTSTRAP -c admin/wrangler.jsonc --env production
```

## 6. Open it
Under Switches turn **feedback** on. Send one invented report from the extension and one from the website, find both in the inbox, answer one, press "Check for answers" in the extension, delete both.

## 7. The website goes up
Fill in what `store/privacy-policy.md` leaves in brackets, then build. It stops while something is open:
```bash
python3 -I -B ../Website/build.py --release
```
Upload the folder `Website/site` to the Pages project by hand. Free Pages takes 1,000 files of 25 MiB that way; the site has about 600 files.

## Afterwards
- The day something is wrong: Switches, feedback off. Nexus says so and keeps what was written.
- Free limits: 100,000 requests and 100,000 written rows a day. Above that the service answers with an error until 00:00 UTC, and nothing is charged.
- 500 reports a day in all and 60 from one connection; at 400 MB nothing more is taken. A whole school can share one connection.
- Cleaning runs by itself every day at 09:17 UTC. The dashboard says when it did not.
- Going back: `npx wrangler rollback -c api/wrangler.jsonc --env production`.

Read 2026-12-31: [Pages limits](https://developers.cloudflare.com/pages/platform/limits/), [Direct Upload](https://developers.cloudflare.com/pages/get-started/direct-upload/), [D1 pricing](https://developers.cloudflare.com/d1/platform/pricing/), [D1 free limits](https://developers.cloudflare.com/changelog/post/2026-09-01-d1-free-tier-limit-enforcement/).
