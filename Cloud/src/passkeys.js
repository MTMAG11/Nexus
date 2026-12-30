// Who may open the dashboard: whoever holds one of its passkeys, and nobody else. No password exists that could leak. The first passkey needs a word that only the owner has set
// (`wrangler secret put ADMIN_BOOTSTRAP`), and that word opens nothing once a passkey is there.
import { generateAuthenticationOptions, generateRegistrationOptions, verifyAuthenticationResponse, verifyRegistrationResponse } from '@simplewebauthn/server';
import { Refuse, b64, readJSON, same, secret, shaHex, source, limit, unb64, words } from './lib.js';
const HOURS = 3600000, LASTS = 12 * HOURS, NAME = '__Host-nexus-admin';
const place = (request, env) => { const u = new URL(request.url); return { origin: env.ADMIN_ORIGIN || u.origin, rp: env.RP_ID || u.hostname }; };
const cookie = (v, age) => ({ 'set-cookie': `${NAME}=${v}; Path=/; Secure; HttpOnly; SameSite=Strict; Max-Age=${age}` });
const first = async (env) => !(await env.DB.prepare('SELECT 1 FROM keys LIMIT 1').first());
async function challenge(env, kind, value) { await env.DB.prepare('INSERT INTO challenges VALUES (?, ?, ?)').bind(await shaHex(value), kind, Date.now() + 300000).run(); }
/** Each is good once. */
const taken = (env, kind) => async (value) => !!(await env.DB.prepare('DELETE FROM challenges WHERE hash = ? AND kind = ? AND ends > ? RETURNING hash').bind(await shaHex(value), kind, Date.now()).first());

export async function session(request, env) {
  const t = (request.headers.get('cookie') || '').split(/;\s*/).find((x) => x.startsWith(NAME + '=')), v = t && t.slice(NAME.length + 1); if (!v || v.length !== 43) return null;
  return env.DB.prepare('SELECT s.hash, s.key, s.made, k.name FROM sessions s JOIN keys k ON k.id = s.key WHERE s.hash = ? AND s.ends > ?').bind(await shaHex(v), Date.now()).first();
}
async function begin(request, env, key) { const t = secret(); await env.DB.prepare('INSERT INTO sessions VALUES (?, ?, ?, ?, ?)').bind(await shaHex(t), key, Date.now(), Date.now() + LASTS, words(request.headers.get('user-agent'), 160)).run(); return cookie(t, LASTS / 1000); }
/** { body, headers, did } or null when the path is not one of these. */
export async function gate(request, env, k, me) {
  const { origin, rp } = place(request, env);
  if (k === 'GET session') return { body: { signedIn: !!me, name: me ? me.name : '', first: await first(env) } };
  if (k === 'POST login/options') { await limit(env, 'login', await source(request, env), 60); const o = await generateAuthenticationOptions({ rpID: rp, userVerification: 'required' }); await challenge(env, 'login', o.challenge); return { body: o }; }
  if (k === 'POST login') {
    await limit(env, 'login', await source(request, env), 60); const v = await readJSON(request, 20_000), key = await env.DB.prepare('SELECT * FROM keys WHERE id = ?').bind(words(v.id, 1400)).first(), no = () => new Refuse(401, 'login', 'That passkey does not open this dashboard.'); if (!key) throw no();
    let r; try { r = await verifyAuthenticationResponse({ response: v, expectedChallenge: taken(env, 'login'), expectedOrigin: origin, expectedRPID: rp, requireUserVerification: true, credential: { id: key.id, publicKey: unb64(key.public), counter: key.counter, transports: key.transports.split(' ').filter(Boolean) } }); } catch { throw no(); }
    if (!r.verified) throw no(); await env.DB.prepare('UPDATE keys SET counter = ?, used = ? WHERE id = ?').bind(r.authenticationInfo.newCounter, Date.now(), key.id).run(); return { body: { signedIn: true }, headers: await begin(request, env, key.id), did: ['signed in', key.name] };
  }
  if (k === 'POST register/options' || k === 'POST register') {
    await limit(env, 'login', await source(request, env), 60); const v = await readJSON(request, 20_000);
    if (!me && !((await first(env)) && env.ADMIN_BOOTSTRAP && env.ADMIN_BOOTSTRAP.length >= 20 && (await same(String(v.word), env.ADMIN_BOOTSTRAP)))) throw new Refuse(403, 'word', 'Only somebody who is signed in can add a passkey.');
    if (k === 'POST register/options') { const keys = (await env.DB.prepare('SELECT id FROM keys').all()).results, o = await generateRegistrationOptions({ rpName: 'Nexus dashboard', rpID: rp, userName: 'owner', userID: new TextEncoder().encode('nexus-owner'), attestationType: 'none', excludeCredentials: keys.map((x) => ({ id: x.id })), authenticatorSelection: { residentKey: 'required', userVerification: 'required' } }); await challenge(env, 'register', o.challenge); return { body: o }; }
    let r; try { r = await verifyRegistrationResponse({ response: v.key, expectedChallenge: taken(env, 'register'), expectedOrigin: origin, expectedRPID: rp, requireUserVerification: true }); } catch { r = {}; } if (!r.verified) throw new Refuse(400, 'register', 'That passkey could not be added.');
    const c = r.registrationInfo.credential, name = words(v.name, 40) || 'Passkey', now = Date.now(); await env.DB.prepare('INSERT INTO keys VALUES (?, ?, ?, ?, ?, ?, ?)').bind(c.id, name, b64(c.publicKey), c.counter, (c.transports || []).join(' '), now, now).run();
    return { body: { signedIn: true }, headers: me ? {} : await begin(request, env, c.id), did: ['added a passkey', name] };
  }
  if (k === 'POST logout') { if (me) await env.DB.prepare('DELETE FROM sessions WHERE hash = ?').bind(me.hash).run(); return { body: { signedIn: false }, headers: cookie('', 0) }; }
  return null;
}
