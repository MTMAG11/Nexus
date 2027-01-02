// Says what is still missing before the public feedback service may be sent to Cloudflare (docs/launch.md). Reads files only; asks nobody and sends nothing.
import { readFileSync } from 'node:fs';
const at = (p) => new URL(p, import.meta.url), text = (p) => readFileSync(at(p), 'utf8'), live = (p) => JSON.parse(text(p).replace(/^\s*\/\/.*$/gm, '')).env.production, open = [];
const api = live('api/wrangler.jsonc'), admin = live('admin/wrangler.jsonc'), site = JSON.parse(text('../Website/site.json')), home = (/const FEEDBACK = '([^']+)'/.exec(text('../NexusExtension/src/core/service.js')) || [])[1], store = text('../NexusExtension/store/manifest.json');
const ask = (ok, what) => { if (!ok) open.push(what); }, id = api.d1_databases[0].database_id;
ask(/^[0-9a-f-]{36}$/.test(id) && !/^0{8}/.test(id), 'the number of the database, in api/wrangler.jsonc and admin/wrangler.jsonc');
ask(admin.d1_databases[0].database_id === id, 'the same database for the dashboard as for the service');
ask(api.vars.CLOSED === 'accounts sync community publishing newcomers' && admin.vars.CLOSED === api.vars.CLOSED, 'accounts, sync and Community closed in both');
ask(api.vars.PICTURES !== 'on', 'pictures off in api/wrangler.jsonc: the first release takes words only');
ask(!/"COMMUNITY"/.test(JSON.stringify([api, admin])) || (api.d1_databases[1].database_id === admin.d1_databases[1].database_id && !/^0{8}/.test(api.d1_databases[1].database_id)), 'one number for the database of Community in both, or none in either');
ask(!admin.vars.ACCESS_TEAM === !admin.vars.ACCESS_AUD, 'ACCESS_TEAM and ACCESS_AUD, both or neither, in admin/wrangler.jsonc');
ask(home && new URL(home).hostname.startsWith(api.name + '.') && store.includes(home) && site.feedback === home, 'one address for feedback in core/service.js, store/manifest.json and site.json');
ask(admin.vars.ADMIN_ORIGIN === 'https://' + admin.vars.RP_ID && admin.vars.RP_ID.startsWith(admin.name + '.'), 'the address of the dashboard (ADMIN_ORIGIN, RP_ID)');
ask(/^https:\/\/[a-z0-9.-]+$/.test(site.address) && api.vars.SITE_ORIGINS.split(' ').includes(site.address), 'the website\'s address, in Website/site.json and in SITE_ORIGINS of api/wrangler.jsonc');
ask(site.turnstile, 'Turnstile\'s public site key, in Website/site.json');
console.log(open.length ? 'Still missing:\n- ' + open.join('\n- ') : 'The files are ready. The secrets cannot be seen from here: docs/launch.md, step 4.'); process.exitCode = open.length ? 1 : 0;
