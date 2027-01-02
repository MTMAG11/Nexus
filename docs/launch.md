# Opening feedback and the dashboard

For the owner, in this order. Done so far (2026-12-31): the website's project and its Turnstile widget (step 2), the database and its tables (step 3), the command line signed in, both Workers deployed (step 4). The secrets are in, two passkeys are registered, the setup word is taken away, and feedback is on (steps 4 to 6): an invented report went in, was answered and deleted. The website is live (step 7) and Google may index it. Open: its form with a real person in front of Turnstile. Nothing is bought. Everything works on the free plan and asks for no payment method. Accounts, sync and community stay closed: production does not have them (`CLOSED`), whatever a switch says.

Two Workers on Cloudflare, one database, one website. **The two addresses are fixed before the store upload,** because the extension carries the first one:

| | Address |
|---|---|
| Feedback service `nexus-api` | `https://nexus-api.nexusdesk-dev.workers.dev` |
| Dashboard `nexus-admin` | `https://nexus-admin.nexusdesk-dev.workers.dev` |
| Website | `https://nexus-for-school.pages.dev` |

A domain of your own instead: say so before the upload. Then the address changes in `NexusExtension/src/core/service.js`, `store/manifest.json`, `Website/site.json` and `Cloud/admin/wrangler.jsonc`, and the store package is built again. Renaming the account's `nexusdesk-dev` later breaks feedback in every installed copy. **Some school networks block all of `workers.dev`;** there Send says that the service could not be reached, and the student can try from another network. A domain of your own is blocked less often: "A domain later" below.

All commands run in `Cloud/`, after `npm ci`.

## 1. The account
Two-step sign-in on the Cloudflare account. Then sign the command line in; a browser page asks you to press Allow:
```bash
npx wrangler login
```

## 2. The website
Make a **Pages** project in the dashboard (Workers & Pages › Create › Pages › Upload assets) and choose its name: the address is `https://<name>.pages.dev`. Do not connect the Git repository: that would publish every push. Write the address into `Website/site.json` (`address`) and into `SITE_ORIGINS` of `Cloud/api/wrangler.jsonc`, in the part `production`.

Then a **Turnstile** widget (Turnstile › Add widget, mode Managed) for that host name only. The service accepts its answer for the addresses in `SITE_ORIGINS` and for this form, no other. The public site key goes into `Website/site.json` (`turnstile`). The secret one is for step 4.

## 3. The database
In the United States, since students write into it:
```bash
npx wrangler d1 create nexus --jurisdiction us
```
Made on 2026-12-31, empty; its number is written in. Its number goes into the `production` part of `api/wrangler.jsonc` and `admin/wrangler.jsonc`. Then the tables:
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
| `STORE_KEY`, `STORE_PUBLISHER` | admin, optional | the store's numbers, see "The store's numbers" below. Set by `npm run store-key` |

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
Then, in `Cloud/`:
```bash
npx wrangler pages deploy ../Website/site --project-name nexus-for-school --branch main
```

## 8. A second door for the dashboard, if you want one
**Decided on 2026-12-31: the launch is with passkeys only.** Skip this step; it is here for later.

**Cloudflare Access** lets only the email addresses you name reach the dashboard at all, before the passkey. Free for up to 50 people. It is not needed: without a passkey nothing opens. What it adds is that strangers do not even see the sign-in page, and a fault in our own sign-in would not be enough.

It needs you: signing up for Zero Trust means accepting Cloudflare's terms, choosing a team name and perhaps leaving a payment method, on the free plan too. Do steps 1 to 6 first, with two passkeys that work.
1. In the dashboard of Cloudflare: Workers & Pages › `nexus-admin` › Settings › Domains & Routes › `workers.dev` › **Enable Cloudflare Access**. The policy: Allow, Emails, your own address only. Sign-in by a one-time code or your provider with two steps.
2. Open the dashboard in a private window: Access asks first, then the passkey. Do not go on before that works.
3. Zero Trust › Access › Applications › the application › copy its **Application Audience (AUD) tag**. Write it into `ACCESS_AUD` and the team name (the part before `.cloudflareaccess.com`) into `ACCESS_TEAM`, both in `Cloud/admin/wrangler.jsonc`, `production`. Neither is a secret. Then deploy `nexus-admin` again. From now on it also refuses what did not come through Access.

**Locked out?** Empty both values and deploy again, or go back with `npx wrangler rollback -c admin/wrangler.jsonc --env production`; then switch Access off at the same place as in 1. That needs the Cloudflare account, never the passkey. Passkeys stay as they are throughout.

## A domain later
`workers.dev` is right for the launch: free, and nothing to renew. If many schools block it, this order breaks nothing for students who have not updated:
1. Buy the domain and add it to the same Cloudflare account. Add it to `nexus-api` as a **custom domain beside** the old address. `workers_dev` stays on: every installed version asks the old address, as long as there are any.
2. `NexusExtension/src/core/service.js`, `store/manifest.json` and `Website/site.json` get the new one; `migrate.py` and `package.sh` check that they agree. The new address needs no new permission, so Chrome does not ask the student again. Upload the version. Receipts keep working, since both addresses lead to the same service.
3. The website: its new address goes into `site.json`, into `SITE_ORIGINS` beside the old one, and into the Turnstile widget's host names, before it is switched.
4. The dashboard last: passkeys belong to an address. Leave the old one running, set `ADMIN_ORIGIN` and `RP_ID`, add passkeys at the new address with a new setup word, and only then close the old one.
5. The old address goes when the store's numbers show nobody left on a version that uses it.

## Afterwards
- The day something is wrong: Switches, feedback off. Nexus says so and keeps what was written.
- Free limits: 100,000 requests and 100,000 written rows a day. Above that the service answers with an error until 00:00 UTC, and nothing is charged.
- 1,000 reports a day in all (`FEEDBACK_A_DAY`), opening over the day; 150 from one connection, fewer while there is a flood; at 400 MB nothing more is taken. If a flood fills the inbox: Mark as spam takes all from the same place, and the switch closes feedback.
- An email address is deleted within 90 days. Do not copy one into a note or label: those stay longer.
- A network that blocks the service, or the service being away: Nexus says so, keeps the message for 30 days and sends it when the student presses Send again.
- Cleaning runs by itself every day at 09:17 UTC. The dashboard says when it did not.
- Going back: see "When something goes wrong".

## When something goes wrong
In this order. The extension never needs the service for schoolwork, so nothing here is urgent enough to skip a step.
1. **Stop it.** Dashboard › Switches. Without the dashboard, feedback is closed from the command line; installed copies say so and keep what was written:
```bash
npx wrangler d1 execute nexus --remote -c api/wrangler.jsonc --env production --command "UPDATE flags SET value = 0 WHERE name = 'feedback'"
```
2. **The program is at fault:** go back to the one before. The database stays as it is, and every table change so far only adds, so the older program works with it.
```bash
npx wrangler rollback -c api/wrangler.jsonc --env production
```
3. **The data is at fault:** Cloudflare keeps every minute of the last 7 days on the free plan (30 on the paid one), without being asked. Going back replaces the whole database: reports that came in since are lost, and what somebody deleted since is there again and has to be deleted again. So first look at which minute, and write down the bookmark it prints.
```bash
npx wrangler d1 time-travel info nexus -c api/wrangler.jsonc --env production --timestamp "2027-01-01T12:00:00Z"
```
```bash
npx wrangler d1 time-travel restore nexus -c api/wrangler.jsonc --env production --timestamp "2027-01-01T12:00:00Z"
```
**Before every new table** (`migrations apply`): run the `info` line without a time and keep its bookmark. New tables go in first, then the program. `test/published.test.mjs` checks that the version students have works with the service before and after, and that no row changes.

A copy on this Mac is not made by habit: it would hold students' words and email addresses past the day they are deleted.

None of this was tried on the real service yet, only on this computer.

Read 2027-01-02: [Time Travel](https://developers.cloudflare.com/d1/reference/time-travel/). Read 2026-12-31: [Pages limits](https://developers.cloudflare.com/pages/platform/limits/), [Direct Upload](https://developers.cloudflare.com/pages/get-started/direct-upload/), [D1 pricing](https://developers.cloudflare.com/d1/platform/pricing/), [D1 free limits](https://developers.cloudflare.com/changelog/post/2026-09-01-d1-free-tier-limit-enforcement/).

## Betas on the website

Dashboard › Beta releases. Nothing is built or deployed for a new beta.

1. Upload the beta ZIP from `beta-builds/` to Google Drive (never the store ZIP), share it as "Anyone with the link", and copy the link. Open it in a private window to see that it works.
2. New beta: version, build (the folder's date and commit, as Settings › About shows it), release date, the link, what changed, known issues. **Save draft** keeps it in the dashboard.
3. **Publish** puts it on nexus-for-school.pages.dev/beta within a minute or two. Changes to a published one go out the same way.
4. **Withdraw** takes it away. If an older one is still published, that one is shown again. The file in Drive is yours to delete.

Only links to drive.google.com are taken, and nothing is published without a link, notes and a date. Publishing, changing what is published and withdrawing ask for the passkey again if it was used a while ago. All of it is in the Record. The public address is `GET /v1/beta`: the newest published one and nothing else.

**Beta or store version in the inbox:** every build has the same number, so the service goes by the extension's ID, which the browser adds itself. Betas are known already. The store's copy is known by `STORE_ID` in `Cloud/api/wrangler.jsonc`. Reports from the website and all from before 2027-01-01 say "not known".

## Analytics in the dashboard

Cloudflare's own counts need no token: the binding `STATS` reads them. Before a new dashboard is sent, its table has to be there: `npx wrangler d1 migrations apply` for the production database, then deploy `admin`. Visits to the website are counted by Cloudflare Web Analytics (`count` in `Website/site.json`; no cookies). Each source has its own part on the page and says when it last answered.

### The store's numbers
The extension is public since 2027-01-02. Its users, installs and uninstalls can come into Analytics by themselves. Once, by the owner:

1. Google Cloud console, project Nexus for School: switch on the **Chrome Web Store API**.
2. There, IAM & Admin › Service Accounts: make one (`nexus-store`), with no role. Under Keys, make a JSON key.
3. Chrome Web Store Developer Dashboard › Settings: add that account's email as the service account. The publisher ID is the long code in the dashboard's address.
4. In `Cloud/`: `npm run store-key`. It finds the key in Downloads, asks for the publisher ID, tries both with Google, stores them as the secrets `STORE_KEY` and `STORE_PUBLISHER`, and offers to delete the file.

Kept by the day: active users (one day, seven days), installs, uninstalls, opened store pages, impressions, and of the reviews only how many and their average. Asked when Analytics is opened and every day at 09:41 UTC. To end it: `npx wrangler secret delete STORE_KEY -c admin/wrangler.jsonc --env production`, and delete the key in Google Cloud.

Google lets such an account publish as well, so its key goes nowhere but there. Nexus asks for read access only. The store is a day or two behind.
