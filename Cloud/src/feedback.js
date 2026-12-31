// What a student sends us, on purpose and after seeing it. The program sends the words, the kind, its own version and only those facts from the list below that the student left switched on.
import { Refuse, body, count, id, json, limit, oneOf, quick, readJSON, same, secret, shaHex, source, unb64, words } from './lib.js';
import { clean } from './image.js'; import { scrub } from './shared-core.js'; export { scrub };
export const FEEDBACK = ['bug', 'feature', 'appearance', 'other'], PRODUCTS = ['extension', 'desk', 'mobile', 'windows', 'android', 'website'], STATES = ['new', 'seen', 'planned', 'doing', 'done', 'declined', 'spam'];
/** The only facts that may come along, each short. Anything else a program sends is dropped, not kept. */
export const ABOUT = { system: 60, browser: 60, screen: 20, page: 40, theme: 40, language: 20, motion: 10, zoom: 10 };
const PICTURES = 3, PICTURE = 1_500_000;
/** Cleaned while it is whole, and only then cut: half a code would not be known for one. */
const short = (v, n) => scrub(words(v, 5000)).slice(0, n);
/** All there may be of pictures at once, so that nobody can fill the database with them. */
const KEPT = 1500;

export async function send(request, env) {
  const who = await source(request, env); await quick(env, 'QUICK', 'f' + who);
  // Counted before the body is read: up to six million bytes are not taken in just to be refused.
  await limit(env, 'feedback', who, 60);
  const v = await readJSON(request, 64_000 + PICTURES * PICTURE * 1.4), text = scrub(words(v.text, 5000, true)); if (text.length < 5) throw new Refuse(400, 'invalid', 'Write a few words about it first.');
  const kind = oneOf(v.kind, FEEDBACK, 'The kind'), product = oneOf(v.product, PRODUCTS, 'The product'), key = /^[a-f0-9]{32}$/.test(v.id) ? v.id : id(16);
  // Which program it is, is only what the sender says. So whoever does not show that a person is there shares a smaller number a day, and cannot use up the website's.
  const shown = product === 'website'; if (shown) await person(v.check, request, env); else if (/^https?:/.test(request.headers.get('origin') || '')) throw new Refuse(400, 'invalid', 'The product is not one Nexus knows.');
  const receipt = /^[A-Za-z0-9_-]{43}$/.test(v.receipt) ? v.receipt : secret(), hash = await shaHex(receipt);
  // Sent twice because the answer got lost: the same report, once.
  const there = await env.DB.prepare('SELECT receipt FROM feedback WHERE id = ?').bind(key).first(); if (there) { if (await same(there.receipt, hash)) return json({ id: key, receipt }); throw new Refuse(409, 'exists', 'This was sent already.'); }
  const most = Number(env.FEEDBACK_A_DAY) || 500, later = 'Nexus received a lot of feedback today. Please try again tomorrow.'; if (!shown) await limit(env, 'feedback', 'programs', Math.ceil(most * 0.8), later); await limit(env, 'feedback', 'all', most, later); 
  const about = {}; for (const [k, n] of Object.entries(ABOUT)) { const x = short(v.about && v.about[k], n); if (x) about[k] = x; }
  const given = Array.isArray(v.pictures) ? v.pictures : []; if (given.length > PICTURES) throw new Refuse(400, 'picture', `Add at most ${PICTURES} pictures.`);
  const pictures = given.map((p) => { let b; try { b = unb64(String(p).replace(/^data:image\/(?:png|jpeg);base64,/, '')); } catch { b = new Uint8Array(0); } if (b.length > PICTURE) throw new Refuse(413, 'picture', 'That picture is too large.'); return clean(b); });
  if (pictures.length) { await limit(env, 'feedback-pictures', who, 30, 'That is a lot of pictures for one day. Send the words without them.'); if ((await env.DB.prepare('SELECT count(*) n FROM feedback_files').first()).n + pictures.length > (Number(env.PICTURES_MAX) || KEPT)) throw new Refuse(503, 'pictures', 'Pictures cannot be taken at the moment. Send the words without them.'); }
  const now = Date.now();
  await env.DB.batch([env.DB.prepare('INSERT INTO feedback (id, made, kind, product, version, platform, text, contact, about, receipt, source, changed) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?2)').bind(key, now, kind, product, words(v.version, 20), short(v.platform, 60), text, short(v.contact, 120), JSON.stringify(about), hash, who),
    ...pictures.map((p, n) => env.DB.prepare('INSERT INTO feedback_files VALUES (?, ?, ?, ?, ?, ?)').bind(key, n, p.type, p.width, p.height, p.data))]);
  await count(env, 'feedback'); return json({ id: key, receipt }, 201);
}
async function mine(request, env, key) {
  const r = /^Receipt ([A-Za-z0-9_-]{43})$/.exec(request.headers.get('authorization') || ''), f = r && (await env.DB.prepare('SELECT id, kind, status, reply, made, changed, receipt FROM feedback WHERE id = ?').bind(key).first());
  if (!f || !(await same(f.receipt, await shaHex(r[1])))) throw new Refuse(404, 'not-there', 'That feedback is not here any more.'); return f;
}
/** With the receipt a program can show how it stands, and take it back. */
export async function status(request, env, key) { const f = await mine(request, env, key); return json({ id: f.id, kind: f.kind, status: f.status === 'spam' ? 'seen' : f.status, reply: f.reply, made: f.made, changed: f.changed }); }
export async function takeBack(request, env, key) { const f = await mine(request, env, key); await env.DB.batch([env.DB.prepare('DELETE FROM feedback_files WHERE feedback = ?').bind(f.id), env.DB.prepare('DELETE FROM feedback WHERE id = ?').bind(f.id)]); return json({ gone: true }); }
/** A web form has to show that a person is there. The programs do not have it: their limit is the number a day. */
export async function person(token, request, env) {
  if (!env.TURNSTILE_SECRET) { if (env.STAGE && env.STAGE !== 'local') throw new Refuse(503, 'closed', 'Feedback on the website is not open yet.'); return; }
  const f = new FormData(); f.append('secret', env.TURNSTILE_SECRET); f.append('response', words(token, 2048)); const ip = request.headers.get('cf-connecting-ip'); if (ip) f.append('remoteip', ip);
  const r = await fetch('https://challenges.cloudflare.com/turnstile/v0/siteverify', { method: 'POST', body: f, signal: AbortSignal.timeout(5000) }).then((x) => x.json()).catch(() => ({})); if (!r.success) throw new Refuse(403, 'person', 'The check that you are a person did not work. Please try it again.');
}
