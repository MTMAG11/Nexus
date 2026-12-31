// Who may open the dashboard: whoever holds one of its passkeys, and nobody else. No password exists that could leak. The first passkey needs a word that only the owner has set
// (`wrangler secret put ADMIN_BOOTSTRAP`), and that word opens nothing once a passkey is there.
import { generateAuthenticationOptions, generateRegistrationOptions, verifyAuthenticationResponse, verifyRegistrationResponse } from '@simplewebauthn/server';
import { Refuse, b64, count, readJSON, same, secret, shaHex, source, limit, unb64, words } from './lib.js';
export const IDLE = 900000;      // without anything done
const LASTS = 43200000, /* how long one touch of the passkey covers what cannot be undone */ SURE = 300000, NAME = '__Host-nexus-admin';
const place = (request, env) => { if (env.STAGE && env.STAGE !== 'local' && !(env.ADMIN_ORIGIN && env.RP_ID)) throw new Refuse(503, 'closed', 'The dashboard’s own address is not set yet (ADMIN_ORIGIN, RP_ID).'); const u = new URL(request.url); return { origin: env.ADMIN_ORIGIN || u.origin, rp: env.RP_ID || u.hostname }; };
const cookie = (v, more = '') => ({ 'set-cookie': `${NAME}=${v}; Path=/; Secure; HttpOnly; SameSite=Strict${more}` });
/** A session is the browser's cookie together with a secret that only the tab has in which the passkey was used. Another tab of the same open browser has the cookie and gets in nowhere. */
const held = (request) => { const t = (request.headers.get('cookie') || '').split(/;\s*/).find((x) => x.startsWith(NAME + '=')), v = t && t.slice(NAME.length + 1); return v && v.length === 43 ? v : null; };
const first = async (env) => !(await env.DB.prepare('SELECT 1 FROM keys LIMIT 1').first());
async function challenge(env, kind, value) { await env.DB.prepare('INSERT INTO challenges VALUES (?, ?, ?)').bind(await shaHex(value), kind, Date.now() + 300000).run(); }
/** Each is good once. */
const taken = (env, kind) => async (value) => !!(await env.DB.prepare('DELETE FROM challenges WHERE hash = ? AND kind = ? AND ends > ? RETURNING hash').bind(await shaHex(value), kind, Date.now()).first());

export async function session(request, env) {
  const v = held(request), tab = request.headers.get('x-nexus-tab') || ''; if (!v || tab.length !== 43) return null;
  const now = Date.now(), s = await env.DB.prepare('SELECT s.hash, s.key, s.made, s.used, s.sure, k.name FROM sessions s JOIN keys k ON k.id = s.key WHERE s.hash = ? AND s.ends > ? AND s.used > ?').bind(await shaHex(`${v}.${tab}`), now, now - IDLE).first();
  if (s && now - s.used > 60000) await env.DB.prepare('UPDATE sessions SET used = ? WHERE hash = ?').bind(now, s.hash).run(); return s;
}
/** An open dashboard on a desk is not enough for what reaches every student or changes who gets in here. */
export const sure = (me) => { if (!(me.sure > Date.now() - SURE)) throw new Refuse(403, 'confirm', 'Use your passkey once more for this.'); };
async function begin(request, env, key) { const v = held(request) || secret(), tab = secret(); await env.DB.prepare('INSERT INTO sessions VALUES (?, ?, ?, ?, ?, ?, ?)').bind(await shaHex(`${v}.${tab}`), key, Date.now(), Date.now() + LASTS, words(request.headers.get('user-agent'), 160), Date.now(), Date.now()).run(); return { tab, headers: cookie(v) }; }
/** { body, headers, did } or null when the path is not one of these. */
export async function gate(request, env, k, me) {
  const { origin, rp } = place(request, env);
  if (k === 'GET session') return { body: { signedIn: !!me, name: me ? me.name : '', first: await first(env) } };
  if (k === 'POST confirm/options' && !me) return null; if (k === 'POST confirm' && !me) return null;
  if (k === 'POST login/options' || k === 'POST confirm/options') { await limit(env, 'login', await source(request, env), 60); const o = await generateAuthenticationOptions({ rpID: rp, userVerification: 'required' }); await challenge(env, k.slice(5, -8), o.challenge); return { body: o }; }
  if (k === 'POST login' || k === 'POST confirm') {
    await limit(env, 'login', await source(request, env), 60); const v = await readJSON(request, 20_000), key = await env.DB.prepare('SELECT * FROM keys WHERE id = ?').bind(words(v.id, 1400)).first(), no = async () => { await count(env, 'refused sign-ins'); return new Refuse(401, 'login', 'That passkey does not open this dashboard.'); }; if (!key) throw await no();
    let r; try { r = await verifyAuthenticationResponse({ response: v, expectedChallenge: taken(env, k.slice(5)), expectedOrigin: origin, expectedRPID: rp, requireUserVerification: true, credential: { id: key.id, publicKey: unb64(key.public), counter: key.counter, transports: key.transports.split(' ').filter(Boolean) } }); } catch { throw await no(); }
    if (!r.verified) throw await no(); await env.DB.prepare('UPDATE keys SET counter = ?, used = ? WHERE id = ?').bind(r.authenticationInfo.newCounter, Date.now(), key.id).run();
    if (k === 'POST confirm') { await env.DB.prepare('UPDATE sessions SET sure = ? WHERE hash = ?').bind(Date.now(), me.hash).run(); return { body: { done: true } }; }
    const b = await begin(request, env, key.id); return { body: { signedIn: true, tab: b.tab }, headers: b.headers, did: ['signed in', key.name] };
  }
  if (k === 'POST register/options' || k === 'POST register') {
    await limit(env, 'login', await source(request, env), 60); const v = await readJSON(request, 20_000);
    if (!me && !((await first(env)) && env.ADMIN_BOOTSTRAP && env.ADMIN_BOOTSTRAP.length >= 20 && (await same(String(v.word), env.ADMIN_BOOTSTRAP)))) { await count(env, 'refused sign-ins'); throw new Refuse(403, 'word', 'That is not the setup word, or a passkey exists already. Then sign in to add another.'); }
    if (me) sure(me);
    if (k === 'POST register/options') { const keys = (await env.DB.prepare('SELECT id FROM keys').all()).results, o = await generateRegistrationOptions({ rpName: 'Nexus dashboard', rpID: rp, userName: 'owner', userID: new TextEncoder().encode('nexus-owner'), attestationType: 'none', excludeCredentials: keys.map((x) => ({ id: x.id })), authenticatorSelection: { residentKey: 'required', userVerification: 'required' } }); await challenge(env, 'register', o.challenge); return { body: o }; }
    let r; try { r = await verifyRegistrationResponse({ response: v.key, expectedChallenge: taken(env, 'register'), expectedOrigin: origin, expectedRPID: rp, requireUserVerification: true }); } catch { r = {}; } if (!r.verified) throw new Refuse(400, 'register', 'That passkey could not be added.');
    const c = r.registrationInfo.credential, name = words(v.name, 40) || 'Passkey', now = Date.now(); const kept = await env.DB.prepare(`INSERT INTO keys SELECT ?, ?, ?, ?, ?, ?, ?${me ? '' : ' WHERE NOT EXISTS (SELECT 1 FROM keys)'} RETURNING id`).bind(c.id, name, b64(c.publicKey), c.counter, (c.transports || []).join(' '), now, now).first(); if (!kept) throw new Refuse(403, 'word', 'Only somebody who is signed in can add a passkey.');
    const b = me ? {} : await begin(request, env, c.id); return { body: { signedIn: true, tab: b.tab }, headers: b.headers || {}, did: ['added a passkey', name] };
  }
  if (k === 'POST logout') { if (me) await env.DB.prepare('DELETE FROM sessions WHERE hash = ?').bind(me.hash).run(); return { body: { signedIn: false }, headers: {} }; }
  return null;
}
