# The Nexus service

This is the online part. Right now it only gets feedback and runs the dashboard I read it on. Accounts, sync and the community are built but turned off. Nexus works fine without any of it. Why it's built this way: [docs/cloudflare.md](../docs/cloudflare.md), [docs/accounts.md](../docs/accounts.md), [docs/updates.md](../docs/updates.md).

| | |
|---|---|
| `src/api.js` | the public side: `/v1/…` and the sealed files under `/dav/…` |
| `src/account.js` | one account, a Durable Object with its own database |
| `src/admin.js`, `src/passkeys.js`, `src/access.js`, `admin/public/` | the owner’s dashboard; the check for Cloudflare Access, if it is used |
| `src/inbox.js`, `src/usage.js` | the dashboard's inbox, groups, notes and requests; health, usage and limits |
| `src/community.js`, `src/watch.js`, `src/moderation.js` | themes and schedules from students: the public side, what is refused, the dashboard's side ([docs/community.md](../docs/community.md)) |
| `src/feedback.js`, `src/image.js`, `src/updates.js` | feedback, attached pictures (off), releases and notices |
| `src/shared-core.js` | the extension's own checks for themes and schedules, so there is one truth |
| `src/site.js` | the password in front of the website while it is being built |
| `migrations/` | the database |
| `release.mjs` | signing a release, on the owner's Mac only |

```bash
npm ci
```
```bash
npm test
```
```bash
npm run dev
```

To try the community with invented things: `make community` in the main folder.

`npm run dev` starts the service on `http://localhost:8787` and the dashboard on `http://localhost:8788`, with Cloudflare's own runtime and an empty database in `.data` (not in Git). It prints the setup word for the first passkey.

To try it with the programs: the extension takes `http://localhost:8787` in `chrome.storage.local` under `nx:service`; the apps take it from the environment (`NEXUS_SERVICE`), or on Windows and Android under Settings, Report a problem, Test service.

`test/published.test.mjs` runs the files of the public extension against this service, before and after the new tables. It needs the commit of that version in the local Git (`5d77976`). Run it before every deploy, `npm test` does.

If something breaks online: "When something goes wrong" in [docs/launch.md](../docs/launch.md).

`npm run ready` says what the files still lack before the first public release ([docs/launch.md](../docs/launch.md)). `npm run check` builds all three the way they would be sent, and sends nothing. The secrets (`PEPPER`, `DEV_KEY`, `TURNSTILE_SECRET`, `ADMIN_BOOTSTRAP`, and if wanted `STORE_KEY`) are set with `wrangler secret put` and are never written down here.
