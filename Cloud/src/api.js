// The public side of the service: /v1/… and /dav/…. No cookies anywhere, so no page can act in somebody's name.
import { Refuse, alike, answer, shaHex, count, empty, fault, id, json, limit, quick, readJSON, source, today } from './lib.js';
import * as feedback from './feedback.js'; import * as community from './community.js'; import { latest } from './betas.js'; import { closed, off, open, status, switches, tidy, updates } from './updates.js'; import { apart } from './budget.js';
import { leave } from './account.js'; export { Account } from './account.js';

const HEX32 = /^[a-f0-9]{32}$/, KEY = /^[A-Za-z0-9_-]{43}$/, TOKEN = /^nx1\.([a-f0-9]{32})\.([a-f0-9]{12})\.([A-Za-z0-9_-]{43})$/, SMALL = /^[a-f0-9]{12}$/;
const out = () => new Refuse(401, 'signed-out', 'This device is not signed in to a Nexus account.');
/** Bearer for Nexus itself, Basic (account as the name, device.secret as the password) for the folder that older versions know. */
function token(request) {
  const h = request.headers.get('authorization') || ''; let m = null;
  if (h.startsWith('Bearer ')) m = TOKEN.exec(h.slice(7)); else if (h.startsWith('Basic ')) { try { m = TOKEN.exec('nx1.' + atob(h.slice(6)).replace(':', '.')); } catch { /* not one */ } }
  else m = TOKEN.exec((request.headers.get('sec-websocket-protocol') || '').split(',').map((x) => x.trim()).find((x) => x.startsWith('nx1.')) || '');
  if (!m) throw out(); return { account: m[1], device: m[2], secret: m[3] };
}
const at = (env, account) => env.ACCOUNTS.getByName(account);
async function ask(env, account, name, ...args) { const r = await at(env, account).call(name, args); if (r.refused) throw new Refuse(...r.refused); return r.ok; }
const given = (account, d) => ({ account, device: d.device, token: `nx1.${account}.${d.device}.${d.secret}` });
const need = (v, re, what) => { if (typeof v !== 'string' || !re.test(v)) throw new Refuse(400, 'invalid', `${what} is not complete. Copy all of it.`); return v; };

async function account(request, env, path) {
  const m = request.method, k = `${m} ${path.join('/')}`;
  if (k === 'POST accounts') {
    await open(env, 'accounts'); const who = await source(request, env); await quick(env, 'QUICK', 'a' + who); const v = await readJSON(request, 4000), find = need(v.find, HEX32, 'The recovery code'), proof = need(v.proof, KEY, 'The recovery code');
    await limit(env, 'account', who, 60); /* a whole school is often one address */ await limit(env, 'account', 'all', Number(env.ACCOUNTS_A_DAY) || 300, 'Many people joined today. Please try again tomorrow.');
    // Not a day's number but all there may be, so that what the service can cost has an upper end.
    if ((await env.DB.prepare('SELECT count(DISTINCT account) n FROM recoveries').first()).n >= (Number(env.ACCOUNTS_MAX) || 1000)) throw new Refuse(503, 'closed', 'There is no room for new accounts at the moment. Nexus itself keeps working.');
    const a = id(16); if (!(await env.DB.prepare('INSERT INTO recoveries VALUES (?, ?, ?) ON CONFLICT DO NOTHING RETURNING find').bind(find, a, today()).first())) throw new Refuse(409, 'exists', 'This account exists already. Use its recovery code to sign in.');
    try { const d = await ask(env, a, 'create', a, find, proof, v.wrap, v.device); await count(env, 'accounts made'); return json(given(a, d), 201); } catch (e) { await env.DB.prepare('DELETE FROM recoveries WHERE find = ?').bind(find).run(); throw e; }
  }
  if (k === 'POST recover') {
    await open(env, 'sync'); const who = await source(request, env); await quick(env, 'QUICK', 'r' + who); await limit(env, 'recover', who, 120); const v = await readJSON(request, 4000), r = await env.DB.prepare('SELECT account FROM recoveries WHERE find = ?').bind(need(v.find, HEX32, 'The recovery code')).first();
    if (!r) throw new Refuse(404, 'no-account', 'No account belongs to this recovery code.'); const d = await ask(env, r.account, 'recover', need(v.proof, KEY, 'The recovery code'), v.device); return json({ ...given(r.account, d), wrap: d.wrap });
  }
  if (k === 'POST links/take') {
    await open(env, 'sync'); const who = await source(request, env); await quick(env, 'QUICK', 'l' + who); await limit(env, 'recover', who, 120); const v = await readJSON(request, 4000), a = need(v.account, HEX32, 'The code'), d = await ask(env, a, 'take', need(v.link, SMALL, 'The code'), need(v.secret, KEY, 'The code'), v.device); return json({ ...given(a, d), wrap: d.wrap });
  }
  const t = token(request), call = (name, ...a) => ask(env, t.account, name, t.device, t.secret, ...a); await quick(env, 'QUICK', 't' + (await source(request, env)) + t.account);
  if (k === 'GET account') return json(await call('show'));
  if (k === 'GET account/vault') return json(await call('vault'));
  if (k === 'PUT account/vault') { const v = await readJSON(request, 100_000); return json(await call('vault', String(v.vault), v.version)); }
  if (k === 'POST account/token') { const r = await call('turn'); return json({ token: `nx1.${t.account}.${t.device}.${r.secret}` }); }
  if (k === 'POST account/prove') { await call('prove', need((await readJSON(request, 1000)).proof, KEY, 'The recovery code')); return json({ done: true }); }
  if (k === 'POST account/keys') { const v = await readJSON(request, 4000); return json(await call('rotate', need(v.proof, KEY, 'The recovery code'), v.wrap)); }
  if (k === 'POST account/links') { const v = await readJSON(request, 4000); return json({ account: t.account, ...(await call('link', v.wrap)) }, 201); }
  if (k === 'PUT account/recovery') {
    const v = await readJSON(request, 4000), find = need(v.find, HEX32, 'The recovery code'), proof = need(v.proof, KEY, 'The recovery code'); await call('maySure');
    // The new one is there before the old one goes: if this stops half way, a code still works. Both find the account; only the one whose proof is kept gets in.
    const r = await env.DB.prepare('INSERT INTO recoveries VALUES (?1, ?2, ?3) ON CONFLICT (find) DO UPDATE SET day = ?3 WHERE account = ?2 RETURNING find').bind(find, t.account, today()).first(); if (!r) throw new Refuse(409, 'exists', 'That recovery code is taken. Make another.');
    const { was } = await call('recovery', find, proof, v.wrap); if (was) await env.DB.prepare('DELETE FROM recoveries WHERE account = ? AND find = ?').bind(t.account, was).run(); return json({ done: true });
  }
  if (k === 'DELETE account') { if (request.headers.get('x-nexus-confirm') !== 'delete') throw new Refuse(400, 'confirm', 'Deleting an account has to be confirmed.'); await call('maySure'); await leave(env, t.account); await call('erase'); await count(env, 'accounts deleted'); return json({ gone: true }); }
  if (path[1] === 'devices' && SMALL.test(path[2] || '') && path.length === 3) { if (m === 'DELETE') { await call('drop', path[2]); return json({ gone: true }); } if (m === 'PATCH') { await call('rename', path[2], (await readJSON(request, 1000)).name); return json({ done: true }); } }
  if (path[1] === 'spaces' && /^[a-f0-9]{16,32}$/.test(path[2] || '') && path.length === 3 && m === 'DELETE') { await call('emptySpace', path[2]); return json({ gone: true }); }
  throw new Refuse(404, 'not-there', 'There is nothing here.');
}
async function files(request, env, path) {
  const t = token(request); await open(env, 'sync'); await quick(env, 'FILES', (await source(request, env)) + t.account);
  const h = new Headers(request.headers); h.delete('authorization'); h.set('x-dev', t.device); h.set('x-sec', t.secret);
  return at(env, t.account).fetch(new Request('https://account/' + path, { method: request.method, headers: h, body: request.body, ...(request.body ? { duplex: 'half' } : {}) }));
}
const GALLERY = /^\/v1\/(themes|schedules|reports|shelf|uses|creators)(\/|$)/;
/** Community: its own database, its own part of the day (budget.js) and three switches: looking, sending in, and beginning to. Taking one's own things back and reporting always work, also while it is switched off. */
async function gallery(request, env, ctx, url, path) {
  const m = request.method, [a, b, c] = path, own = m === 'DELETE' || a === 'reports' || (a === 'creators' && m === 'GET'), on = await switches(env), who = await source(request, env);
  if ((!on.community && !own) || (!on.publishing && ['POST', 'PUT', 'PATCH'].includes(m) && !['uses', 'reports'].includes(a) && c !== 'appeal')) throw off(); if (m !== 'GET' || a === 'creators' || url.searchParams.get('query')) await quick(env, 'QUICK', 'c' + who);
  return apart({ ...env, NEWCOMERS: !!on.newcomers }, ctx, own, async (env) => {
    if (a === 'themes' || a === 'schedules') {
      if (m === 'GET' && !b) return community.list(url, env, a); if (m === 'GET' && SMALL.test(b) && path.length <= 3) return community.single(env, a, b, c === undefined ? 0 : /^[1-9]\d{0,5}$/.test(c) ? Number(c) : -1);
      if (m === 'DELETE' && SMALL.test(b || '') && !c) return community.withdraw(request, env, a, b); if ((m === 'POST' && !b) || (m === 'PUT' && SMALL.test(b || '') && !c)) return community.publish(request, env, a, b);
      if (m === 'POST' && SMALL.test(b || '') && c === 'appeal' && path.length === 3) return community.appeal(request, env, b);
    }
    if (a === 'shelf' && !b && m === 'GET') return community.shelf(env); if (a === 'uses' && !b && m === 'POST') return community.used(request, env); if (a === 'reports' && !b && m === 'POST') return community.report(request, env); if (a === 'creators') return community.creators(request, env, path.slice(1));
    throw new Refuse(404, 'not-there', 'There is nothing here.');
  });
}
async function route(request, env, ctx) {
  const url = new URL(request.url); let p = url.pathname;
  // While it is being built the whole service stands behind a key, in front of the path because the folder of the apps has no place for another header.
  // Without that key it stays shut, so forgetting to set it opens nothing.
  if (env.STAGE === 'dev' && !env.DEV_KEY) return empty(404);
  if (env.STAGE !== 'production' && env.DEV_KEY) { const m = /^\/~([^/]{1,200})(\/.*)$/.exec(p); if (!m || !alike(await shaHex(m[1]), await shaHex(env.DEV_KEY))) return empty(404); p = m[2]; }
  // Before anything is looked up: what one connection may ask for in a minute, whatever it asks for and whoever it says it is.
  await quick(env, 'SOURCE', await source(request, env));
  // What this copy does not have at all is not looked at any further: accounts and sealed files, and what others published.
  if (closed(env).includes('sync') && /^\/(dav|v1\/(live|accounts?|recover|links))(\/|$)/.test(p) || (closed(env).includes('community') || !env.COMMUNITY) && GALLERY.test(p)) throw new Refuse(404, 'not-there', 'There is nothing here.');
  if (p.startsWith('/dav/')) return files(request, env, p.slice(5));
  if (!p.startsWith('/v1/')) throw new Refuse(404, 'not-there', 'There is nothing here.'); const path = p.slice(4).split('/').filter(Boolean), m = request.method, [a, b, c] = path;
  if (p === '/v1/health') return json({ ok: true });
  if (p === '/v1/status' && m === 'GET') return status(env);
  if (p === '/v1/beta' && m === 'GET') return latest(env);
  if (p === '/v1/live') { if (request.headers.get('upgrade') !== 'websocket') throw new Refuse(426, 'invalid', 'There is nothing to see here.'); return files(request, env, 'live'); }
  if (a === 'updates' && m === 'GET' && path.length === 3) return updates(env, b, c);
  if (a === 'feedback') { if (m === 'POST' && !b) { await open(env, 'feedback'); return feedback.send(request, env); } if (HEX32.test(b || '') && !c) { if (m === 'GET') return feedback.status(request, env, b); if (m === 'DELETE') return feedback.takeBack(request, env, b); } }
  if (GALLERY.test(p)) return gallery(request, env, ctx, url, path);
  if (['accounts', 'account', 'recover', 'links'].includes(a)) return account(request, env, path);
  throw new Refuse(404, 'not-there', 'There is nothing here.');
}
/** Pages that may ask from a browser: the website for everything, an extension only for feedback and whether it is open. This is no lock (there are no cookies here, and a program needs no such leave);
 *  it saves Nexus from asking Chrome for one more site. Which extension it is, is only known once the store has given it a name. */
const allowed = (request, env) => { const o = request.headers.get('origin'); return o && ((env.SITE_ORIGINS || '').split(' ').includes(o) || (/^chrome-extension:\/\/[a-p]{32}$/.test(o) && /\/v1\/(feedback|status)(\/[a-f0-9]{32})?$/.test(new URL(request.url).pathname))) ? o : ''; };
export default {
  async fetch(request, env, ctx) {
    const origin = allowed(request, env), cors = origin ? { 'access-control-allow-origin': origin, vary: 'origin', 'access-control-allow-headers': 'authorization, content-type, if-match, if-none-match, x-nexus-confirm', 'access-control-expose-headers': 'etag, retry-after', 'access-control-allow-methods': 'GET, POST, PUT, PATCH, DELETE, PROPFIND', 'access-control-max-age': '86400' } : null;
    if (request.method === 'OPTIONS' && request.headers.get('access-control-request-method')) return empty(204, cors || {});
    let r; try { r = await route(request, env, ctx); } catch (e) { r = answer(e); if (!r) { const p = new URL(request.url).pathname.replace(/^\/~[^/]*/, '').replace(/[a-f0-9]{12,}/g, '…').slice(0, 60); ctx.waitUntil(fault(env, `${request.method} ${p}`, e)); r = json({ error: { code: 'ours', message: 'Something went wrong on our side. Nothing was lost; please try again later.' } }, 500); } }
    ctx.waitUntil(count(env, 'requests', 1, 20)); if (r.status >= 500) ctx.waitUntil(count(env, 'failed'));
    if (cors && r.status !== 101) { r = new Response(r.body, r); for (const [k, v] of Object.entries(cors)) r.headers.set(k, v); } return r;
  },
  async scheduled(event, env, ctx) { ctx.waitUntil(tidy(env).catch((e) => fault(env, 'daily', e))); if (env.COMMUNITY) ctx.waitUntil(community.tidy({ ...env, DB: env.COMMUNITY }).catch((e) => fault(env, 'daily community', e))); },
};
