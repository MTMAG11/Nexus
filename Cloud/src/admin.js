// The owner's dashboard. It reads what students sent on purpose and the daily sums. There is no way from here into an account: this Worker has no binding to them.
import { Refuse, answer, fault, json, id, oneOf, quick, readJSON, unb64, words, DAY } from './lib.js';
import { IDLE, gate, session, sure } from './passkeys.js'; import { check } from './community.js'; import { PRODUCTS } from './feedback.js'; import { CHANNELS, UPDATED, closed } from './updates.js';
import { access } from './access.js'; import * as inbox from './inbox.js'; import * as betas from './betas.js'; import { overview, service } from './usage.js'; import { analytics, byHand, collect } from './analytics.js';
const all = async (q) => (await q.all()).results;
const gone = () => new Refuse(404, 'not-there', 'That is not here any more.');

/** What a release says about itself, checked against the key the programs carry. A wrong signature never gets in, so it cannot be put out by mistake either. */
export async function manifest(env, text, signature) {
  let v; try { v = JSON.parse(text); } catch { throw new Refuse(400, 'release', 'The manifest is not JSON.'); }
  const bad = (m) => new Refuse(400, 'release', m); if (v.format !== 'nexus-release' || !UPDATED.includes(v.product) || !CHANNELS.includes(v.channel)) throw bad('The manifest names no product or channel that updates itself.');
  if (!Number.isInteger(v.build) || v.build < 1 || !/^\d+(\.\d+){1,3}$/.test(v.version || '')) throw bad('The version or build is missing.'); if (!/^https:\/\//.test(v.url || '') || !/^[a-f0-9]{64}$/.test(v.sha256 || '') || !Number.isInteger(v.size) || v.size < 1) throw bad('The file’s address, size or SHA-256 is missing.');
  if (!env.RELEASE_KEY) throw new Refuse(409, 'release', 'The key that releases are checked with is not set yet (RELEASE_KEY, see docs/updates.md).');
  let ok = false; try { const k = await crypto.subtle.importKey('raw', unb64(env.RELEASE_KEY), { name: 'Ed25519' }, false, ['verify']); ok = await crypto.subtle.verify('Ed25519', k, unb64(signature), new TextEncoder().encode(text)); } catch { ok = false; } if (!ok) throw bad('The signature does not belong to this manifest.'); return v;
}
/** What reaches every student, cannot be undone, or changes who gets in. */
const GRAVE = new Set(['POST releases', 'PATCH releases/x/x', 'PATCH notices/x', 'PATCH flags/x', 'DELETE feedback/x', 'POST feedback/x/spam', 'DELETE requests/x', 'DELETE keys/x', 'DELETE sessions', 'DELETE sessions/x']);
/** { body, did } for a request of somebody who is signed in. `did`: what goes into the record. */
async function act(request, env, path, url, me) {
  const db = env.DB, m = request.method, [a, b, c, d] = path, now = Date.now(), q = (k, n = 80) => words(url.searchParams.get(k), n), k = `${m} ${a}` + (b ? '/x' : '') + (c ? '/' + (a === 'feedback' || a === 'keys' ? c : 'x') : '');
  if (GRAVE.has(k)) sure(me);
  switch (k) {
    case 'GET overview': return { body: await overview(env) };
    case 'GET feedback': return { body: await inbox.list(env, q) };
    case 'PATCH feedback': { const v = await readJSON(request, 20_000), n = Array.isArray(v.ids) ? v.ids.length : 0; if ('lead' in v) { const head = await inbox.group(env, v.ids, v.lead); return { body: { done: true, lead: head }, did: [head ? 'put together' : 'took apart', head, `${n} reports`] }; } return { body: { done: true }, did: ['changed feedback', `${n} reports`, await inbox.change(env, v.ids, v)] }; }
    case 'GET feedback/x': return { body: await inbox.one(env, b), did: ['read feedback', b] };
    case 'GET feedback/x/files': { const f = await db.prepare('SELECT type, data FROM feedback_files WHERE feedback = ? AND n = ?').bind(b, Number(d)).first(); if (!f) throw gone(); return { raw: new Response(new Uint8Array(f.data), { headers: { 'content-type': f.type, 'cache-control': 'private, no-store', 'content-security-policy': "default-src 'none'; sandbox", 'x-content-type-options': 'nosniff', 'cross-origin-resource-policy': 'same-origin' } }) }; }
    case 'PATCH feedback/x': { const v = await readJSON(request, 20_000); if ('lead' in v) { const head = await inbox.group(env, [b], v.lead); return { body: { done: true, lead: head }, did: [head ? 'put together' : 'took apart', b, head] }; } return { body: { done: true }, did: ['changed feedback', b, await inbox.change(env, [b], v)] }; }
    case 'POST feedback/x/notes': return { body: { done: true }, did: ['wrote a ' + (await inbox.note(env, b, await readJSON(request, 20_000), me.name)), b] };
    case 'POST feedback/x/spam': return { body: { done: true }, did: ['marked as spam', b, `${await inbox.flood(env, b)} from one place`] };
    case 'DELETE feedback/x': { if (!(await db.prepare('SELECT 1 FROM feedback WHERE id = ?').bind(b).first())) throw gone(); await inbox.drop(env, b); return { body: { done: true }, did: ['deleted feedback', b] }; }
    case 'GET requests': return { body: { items: await inbox.wishes(env) } };
    case 'POST requests': { const v = await readJSON(request, 20_000), n = await inbox.wish(env, v); return { body: { id: n }, did: ['added a request', n, words(v.title, 120)] }; }
    case 'PATCH requests/x': return { body: { done: true }, did: ['changed a request', b, await inbox.moveWish(env, b, await readJSON(request, 20_000))] };
    case 'DELETE requests/x': return { body: { done: true }, did: ['deleted a request', b, await inbox.dropWish(env, b)] };
    case 'GET versions': return { body: { items: await inbox.versions(env) } };
    case 'GET analytics': return { body: await analytics(env, Number(q('days'))) };
    case 'POST analytics': { const v = await readJSON(request, 2000); return { body: { done: true }, did: ['entered store numbers', await byHand(env, v)] }; }
    case 'GET service': return { body: await service(env) };
    case 'GET review': return { body: { items: (await all(db.prepare("SELECT i.id, i.kind, i.title, i.live, r.rev, r.data, r.note, r.made, (SELECT o.data FROM revisions o WHERE o.item = i.id AND o.rev = i.live) before, (SELECT count(*) FROM items x WHERE x.owner = i.owner AND x.live IS NOT NULL) others FROM revisions r JOIN items i ON i.id = r.item WHERE r.status = 'waiting' AND i.state = 'open' ORDER BY r.made LIMIT 50"))).map((x) => ({ ...x, data: JSON.parse(x.data), before: x.before ? JSON.parse(x.before) : null })) } };
    case 'POST review/x/x': {
      const v = await readJSON(request, 4000), rev = Number(c), yes = oneOf(v.decision, ['approve', 'refuse'], 'The decision') === 'approve', reason = words(v.reason, 300); if (!yes && !reason) throw new Refuse(400, 'invalid', 'Say why, so that the student knows.');
      const r = await db.prepare("SELECT r.data, i.kind FROM revisions r JOIN items i ON i.id = r.item WHERE r.item = ? AND r.rev = ? AND r.status = 'waiting' AND i.state = 'open'").bind(b, rev).first(); if (!r) throw gone();
      if (yes) { const x = JSON.parse(r.data), e = check(r.kind, r.kind === 'theme' ? { ...x, own: true } : x); await db.batch([db.prepare("UPDATE revisions SET status = 'approved', reason = '' WHERE item = ? AND rev = ?").bind(b, rev), db.prepare('UPDATE items SET live = ?, title = ?, sort = ?, find = ?, changed = ? WHERE id = ?').bind(rev, e.title, e.sort, e.find, now, b)]); }
      else await db.prepare("UPDATE revisions SET status = 'refused', reason = ? WHERE item = ? AND rev = ?").bind(reason, b, rev).run(); return { body: { done: true }, did: [yes ? 'approved' : 'refused', `${r.kind} ${b} revision ${rev}`, reason] };
    }
    case 'GET items': return { body: { items: await all(db.prepare("SELECT i.id, i.kind, i.title, i.state, i.live, i.latest, i.changed, (SELECT count(*) FROM reports p WHERE p.item = i.id AND p.status = 'new') reports FROM items i WHERE instr(i.find, lower(?1)) > 0 OR i.find = '' ORDER BY i.changed DESC LIMIT 100").bind(q('query'))) } };
    case 'POST items/x': { const v = await readJSON(request, 2000), s = oneOf(v.state, ['open', 'removed'], 'The state'), r = await db.prepare("UPDATE items SET state = ?, changed = ? WHERE id = ? AND state != 'withdrawn' RETURNING title").bind(s, now, b).first(); if (!r) throw gone(); if (s === 'removed') await db.prepare("UPDATE reports SET status = 'done' WHERE item = ?").bind(b).run(); return { body: { done: true }, did: [s === 'removed' ? 'took away' : 'put back', b, words(v.reason, 300)] }; }
    case 'GET reports': return { body: { items: await all(db.prepare("SELECT p.id, p.item, p.rev, p.reason, p.text, p.made, i.title, i.kind, i.state FROM reports p JOIN items i ON i.id = p.item WHERE p.status = 'new' ORDER BY p.made LIMIT 100")) } };
    case 'POST reports/x': { const r = await db.prepare("UPDATE reports SET status = 'done' WHERE id = ? RETURNING item").bind(b).first(); if (!r) throw gone(); return { body: { done: true }, did: ['closed a report', r.item] }; }
    case 'GET releases': return { body: { items: (await all(db.prepare('SELECT product, channel, build, version, manifest, rollout, status, made FROM releases ORDER BY product, channel, build DESC LIMIT 200'))).map((r) => ({ ...r, manifest: JSON.parse(r.manifest) })), ready: !!env.RELEASE_KEY } };
    case 'POST releases': { const v = await readJSON(request, 40_000), x = await manifest(env, String(v.manifest), String(v.signature)); const r = await db.prepare("INSERT INTO releases VALUES (?, ?, ?, ?, ?, ?, 0, 'draft', ?) ON CONFLICT DO NOTHING RETURNING build").bind(x.product, x.channel, x.build, x.version, v.manifest, v.signature, now).first(); if (!r) throw new Refuse(409, 'exists', 'This build is here already. A build is never replaced; make another.'); return { body: { done: true }, did: ['added a release', `${x.product} ${x.channel} ${x.build}`, x.version] }; }
    case 'PATCH releases/x/x': { const v = await readJSON(request, 2000), roll = v.rollout === undefined ? null : v.rollout, s = v.status === undefined ? null : oneOf(v.status, ['draft', 'live', 'pulled'], 'The state'); if (roll !== null && !(Number.isInteger(roll) && roll >= 0 && roll <= 100)) throw new Refuse(400, 'invalid', 'The share is a number from 0 to 100.'); const r = await db.prepare('UPDATE releases SET rollout = coalesce(?, rollout), status = coalesce(?, status) WHERE product = ? AND channel = ? AND build = ? RETURNING version').bind(roll, s, b, c, Number(d)).first(); if (!r) throw gone(); return { body: { done: true }, did: ['changed a release', `${b} ${c} ${d}`, [s, roll === null ? '' : roll + '%'].filter(Boolean).join(', ')] }; }
    case 'GET betas': return { body: await betas.list(env) };
    case 'POST betas': { const r = await betas.draft(env, await readJSON(request, 40_000)); return { body: { id: r.id }, did: ['wrote a beta', r.id, r.version] }; }
    case 'PATCH betas/x': { const r = await betas.change(env, b, await readJSON(request, 40_000), () => sure(me)); return { body: { done: true }, did: [r.what, b, [r.version, r.detail].filter(Boolean).join(': ')] }; }
    case 'DELETE betas/x': return { body: { done: true }, did: ['deleted a draft beta', b, await betas.drop(env, b)] };
    case 'GET notices': return { body: { items: await all(db.prepare('SELECT * FROM notices ORDER BY made DESC LIMIT 50')) } };
    case 'POST notices': { const v = await readJSON(request, 4000), t = words(v.title, 80), x = words(v.text, 500, true), p = (Array.isArray(v.products) ? v.products : []).filter((y) => PRODUCTS.includes(y)), s = Number(v.starts) || now, e = Number(v.ends); if (!t || !x || !(e > s) || e > s + 90 * DAY) throw new Refuse(400, 'invalid', 'A notice needs a title, a text and an end within 90 days.'); const n = id(6); await db.prepare("INSERT INTO notices VALUES (?, ?, ?, ?, ?, ?, ?, 'draft', ?)").bind(n, oneOf(v.level, ['info', 'problem', 'update'], 'The kind'), t, x, p.join(' '), s, e, now).run(); return { body: { id: n }, did: ['wrote a notice', n, t] }; }
    case 'PATCH notices/x': { const v = await readJSON(request, 1000), s = oneOf(v.status, ['draft', 'live', 'ended'], 'The state'), r = await db.prepare('UPDATE notices SET status = ? WHERE id = ? RETURNING title').bind(s, b).first(); if (!r) throw gone(); return { body: { done: true }, did: ['notice ' + s, b, r.title] }; }
    case 'GET flags': return { body: { items: (await all(db.prepare('SELECT name, value, about, changed FROM flags ORDER BY name'))).map((f) => ({ ...f, locked: closed(env).includes(f.name) })) } };
    case 'PATCH flags/x': { if (closed(env).includes(b)) throw new Refuse(409, 'closed', 'This part is not in this version of the service. It is opened by a new version, not by a switch.'); const v = await readJSON(request, 1000), r = await db.prepare('UPDATE flags SET value = ?, changed = ? WHERE name = ? RETURNING name').bind(v.value ? 1 : 0, now, b).first(); if (!r) throw gone(); return { body: { done: true }, did: [v.value ? 'switched on' : 'switched off', b] }; }
    case 'GET audit': return { body: { items: await all(db.prepare("SELECT n, at, who, what, target, detail FROM audit WHERE n < ?1 AND (?2 = '' OR instr(lower(what || ' ' || target || ' ' || detail || ' ' || who), lower(?2)) > 0) AND (?3 = '' OR what != 'read feedback') ORDER BY n DESC LIMIT 100").bind(Number(q('before')) || 1e15, q('query'), q('quiet'))) } };
    case 'GET keys': return { body: { keys: (await all(db.prepare('SELECT id, name, made, used FROM keys ORDER BY made'))).map((x) => ({ ...x, me: x.id === me.key })), sessions: (await all(db.prepare('SELECT hash, made, ends, used, agent FROM sessions WHERE ends > ? AND used > ? ORDER BY made DESC').bind(now, now - IDLE))).map(({ hash, ...x }) => ({ ...x, id: hash.slice(0, 16), me: hash === me.hash })) } };
    case 'DELETE keys/x': { if (b === me.key) throw new Refuse(409, 'invalid', 'You are signed in with this passkey. Use another one to remove it.'); const r = await db.prepare('DELETE FROM keys WHERE id = ? RETURNING name').bind(b).first(); if (!r) throw gone(); await db.prepare('DELETE FROM sessions WHERE key = ?').bind(b).run(); return { body: { done: true }, did: ['removed a passkey', r.name] }; }
    case 'DELETE sessions/x': { if (!/^[a-f0-9]{16}$/.test(b)) throw gone(); const r = await db.prepare('DELETE FROM sessions WHERE substr(hash, 1, 16) = ? AND hash != ? RETURNING agent').bind(b, me.hash).first(); if (!r) throw gone(); return { body: { done: true }, did: ['ended a session', words(r.agent, 80)] }; }
    case 'DELETE sessions': { await db.prepare('DELETE FROM sessions WHERE hash != ?').bind(me.hash).run(); return { body: { done: true }, did: ['signed out everywhere else', ''] }; }
  }
  throw new Refuse(404, 'not-there', 'There is nothing here.');
}
async function route(request, env) {
  const url = new URL(request.url), path = url.pathname.slice(5).split('/').filter(Boolean).map(decodeURIComponent), m = request.method;
  if (!url.pathname.startsWith('/api/')) return env.ASSETS ? env.ASSETS.fetch(request) : new Response('Not here', { status: 404 });
  await access(request, env);
  // A page elsewhere can neither set this header nor send this origin.
  if (m !== 'GET' && (request.headers.get('origin') !== (env.ADMIN_ORIGIN || url.origin) || request.headers.get('x-nexus-admin') !== '1')) throw new Refuse(403, 'origin', 'This did not come from the dashboard.');
  const me = await session(request, env); let r = await gate(request, env, `${m} ${path.join('/')}`, me);
  if (!r) { if (!me) throw new Refuse(401, 'signed-out', 'Sign in first.'); r = await act(request, env, path, url, me); }
  if (r.did) await env.DB.prepare('INSERT INTO audit (at, who, what, target, detail) VALUES (?, ?, ?, ?, ?)').bind(Date.now(), me ? me.name : r.did[1] || '', r.did[0], r.did[1] || '', r.did[2] || '').run();
  return r.raw || json(r.body, 200, r.headers);
}
export default { async scheduled(event, env, ctx) { ctx.waitUntil(collect(env).catch((e) => fault(env, 'daily sums', e))); }, async fetch(request, env, ctx) { try { return await route(request, env); } catch (e) { const r = answer(e); if (r) return r; ctx.waitUntil(fault(env, 'dashboard ' + new URL(request.url).pathname.replace(/[a-f0-9]{12,}/g, '…').slice(0, 60), e)); return json({ error: { code: 'ours', message: 'Something went wrong. It is in the list of faults.' } }, 500); } } };
