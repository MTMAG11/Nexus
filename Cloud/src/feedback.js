// What a student sends us, on purpose and after seeing it. The program sends the words, the kind, its own version and only those facts from the list below that the student left switched on.
import { Refuse, body, count, id, json, limit, oneOf, quick, readJSON, same, secret, shaHex, source, unb64, words } from './lib.js';
import { clean } from './image.js'; import { personal, scrub } from './shared-core.js'; export { scrub };
export const FEEDBACK = ['bug', 'feature', 'general'], PRODUCTS = ['extension', 'desk', 'mobile', 'windows', 'android', 'website'], STATES = ['new', 'seen', 'planned', 'doing', 'done', 'declined', 'spam'];
/** Older programs named two more. */
const KIND = { appearance: 'general', other: 'general' };
/** Which part of Nexus it is about: a word from this list, never the name of a page or a course. */
export const AREAS = ['home', 'assignments', 'calendar', 'courses', 'grades', 'schedule', 'search', 'notes', 'studio', 'settings', 'schoology', 'website', 'install', 'other'];
/** The only facts that may come along, each short. Anything else a program sends is dropped, not kept. */
export const ABOUT = { system: 60, browser: 60, screen: 20, page: 40, theme: 40, language: 20, motion: 10, zoom: 10 };
const PICTURES = 3, PICTURE = 1_500_000;
/** Cleaned while it is whole, and only then cut: half a code would not be known for one. */
const short = (v, n) => personal(scrub(words(v, 5000))).slice(0, n);
const MAIL = /^[^\s@<>()",;:]{1,64}@[a-z0-9-]+(\.[a-z0-9-]+)+$/i, plain = (t) => t.toLowerCase().normalize('NFKD').replace(/[^\p{L}\p{N}]+/gu, ' ').trim();
/** An email address, or nothing. The older programs let people write anything there. */
function reach(v, product) { const t = words(v, 120); if (!t || MAIL.test(t)) return t; if (product === 'extension' || product === 'website') throw new Refuse(400, 'contact', 'That does not look like an email address. Correct it, or leave it empty.'); return scrub(t); }
/** All there may be of pictures at once, so that nobody can fill the database with them. */
const KEPT = 1500;

export async function send(request, env) {
  const who = await source(request, env); await quick(env, 'QUICK', 'f' + who);
  // Counted before the body is read: up to six million bytes are not taken in just to be refused.
  await limit(env, 'feedback', who, 60);
  const v = await readJSON(request, 64_000 + PICTURES * PICTURE * 1.4), text = personal(scrub(words(v.text, 5000, true))); if (text.length < 5) throw new Refuse(400, 'invalid', 'Write a few words about it first.');
  const kind = oneOf(KIND[v.kind] || v.kind, FEEDBACK, 'The kind'), product = oneOf(v.product, PRODUCTS, 'The product'), key = /^[a-f0-9]{32}$/.test(v.id) ? v.id : id(16), contact = reach(v.contact, product), area = AREAS.includes(v.area) ? v.area : '', error = short(v.error, 300);
  // Which program it is, is only what the sender says. So whoever does not show that a person is there shares a smaller number a day, and cannot use up the website's.
  const shown = product === 'website'; if (shown) await person(v.check, request, env); else if (/^https?:/.test(request.headers.get('origin') || '')) throw new Refuse(400, 'invalid', 'The product is not one Nexus knows.');
  const receipt = /^[A-Za-z0-9_-]{43}$/.test(v.receipt) ? v.receipt : secret(), hash = await shaHex(receipt);
  // Sent twice because the answer got lost: the same report, once.
  const found = await env.DB.prepare('SELECT receipt FROM feedback WHERE id = ?').bind(key).all(), there = found.results[0]; if (there) { if (await same(there.receipt, hash)) return json({ id: key, receipt }); throw new Refuse(409, 'exists', 'This was sent already.'); }
  // An end to what may be kept, so that the rest of the service always has room.
  if ((found.meta.size_after || 0) > (Number(env.STORE_MAX) || 400_000_000)) throw new Refuse(503, 'full', 'Nexus cannot take more feedback at the moment. Please try again in a few days.');
  const most = Number(env.FEEDBACK_A_DAY) || 500, later = 'Nexus received a lot of feedback today. Please try again tomorrow.'; if (!shown) await limit(env, 'feedback', 'programs', Math.ceil(most * 0.8), later); await limit(env, 'feedback', 'all', most, later);
  const about = {}; for (const [k, n] of Object.entries(ABOUT)) { const x = short(v.about && v.about[k], n); if (x) about[k] = x; }
  const given = Array.isArray(v.pictures) ? v.pictures : []; if (given.length > PICTURES) throw new Refuse(400, 'picture', `Add at most ${PICTURES} pictures.`);
  const pictures = given.map((p) => { let b; try { b = unb64(String(p).replace(/^data:image\/(?:png|jpeg);base64,/, '')); } catch { b = new Uint8Array(0); } if (b.length > PICTURE) throw new Refuse(413, 'picture', 'That picture is too large.'); return clean(b); });
  if (pictures.length) { await limit(env, 'feedback-pictures', who, 30, 'That is a lot of pictures for one day. Send the words without them.'); if ((await env.DB.prepare('SELECT count(*) n FROM feedback_files').first()).n + pictures.length > (Number(env.PICTURES_MAX) || KEPT)) throw new Refuse(503, 'pictures', 'Pictures cannot be taken at the moment. Send the words without them.'); }
  // The very same words once more stand behind the first, as long as that one is open.
  const now = Date.now(), print = (await shaHex(kind + '|' + plain(text))).slice(0, 32), lead = await env.DB.prepare("SELECT id, status, request FROM feedback WHERE same = ? AND lead = '' AND status NOT IN ('done', 'declined', 'spam') ORDER BY made LIMIT 1").bind(print).first() || { id: '', status: 'new', request: '' };
  await env.DB.batch([env.DB.prepare('INSERT INTO feedback (id, made, kind, product, version, platform, text, contact, about, receipt, source, changed, area, error, same, lead, status, request) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?2, ?12, ?13, ?14, ?15, ?16, ?17)').bind(key, now, kind, product, /^\d+(\.\d+){0,3}$/.test(v.version) ? words(v.version, 20) : '', short(v.platform, 60), text, contact, JSON.stringify(about), hash, who, area, error, print, lead.id, lead.status, lead.request),
    ...pictures.map((p, n) => env.DB.prepare('INSERT INTO feedback_files VALUES (?, ?, ?, ?, ?, ?)').bind(key, n, p.type, p.width, p.height, p.data))]);
  await count(env, 'feedback'); return json({ id: key, receipt }, 201);
}
async function mine(request, env, key) {
  const r = /^Receipt ([A-Za-z0-9_-]{43})$/.exec(request.headers.get('authorization') || ''), f = r && (await env.DB.prepare('SELECT id, kind, status, reply, made, changed, receipt FROM feedback WHERE id = ?').bind(key).first());
  if (!f || !(await same(f.receipt, await shaHex(r[1])))) throw new Refuse(404, 'not-there', 'That feedback is not here any more.'); return f;
}
/** With the receipt a program can show how it stands, and take it back. */
export async function status(request, env, key) { const f = await mine(request, env, key); return json({ id: f.id, kind: f.kind, status: f.status === 'spam' ? 'seen' : f.status, reply: f.reply, made: f.made, changed: f.changed }); }
export async function takeBack(request, env, key) { const f = await mine(request, env, key); await drop(env, f.id); return json({ gone: true }); }
/** A report goes with its pictures and notes. If others stood behind it, the oldest of them takes its place. */
export async function drop(env, key) {
  const db = env.DB, heir = await db.prepare('SELECT id FROM feedback WHERE lead = ? ORDER BY made, id LIMIT 1').bind(key).first();
  await db.batch([...(heir ? [db.prepare('UPDATE feedback SET lead = ? WHERE lead = ?').bind(heir.id, key), db.prepare("UPDATE feedback SET lead = '' WHERE id = ?").bind(heir.id)] : []), db.prepare('DELETE FROM feedback_files WHERE feedback = ?').bind(key), db.prepare('DELETE FROM notes WHERE feedback = ?').bind(key), db.prepare('DELETE FROM feedback WHERE id = ?').bind(key)]);
}
/** A web form has to show that a person is there. The programs do not have it: their limit is the number a day. */
export async function person(token, request, env) {
  if (!env.TURNSTILE_SECRET) { if (env.STAGE && env.STAGE !== 'local') throw new Refuse(503, 'closed', 'Feedback on the website is not open yet.'); return; }
  const f = new FormData(); f.append('secret', env.TURNSTILE_SECRET); f.append('response', words(token, 2048)); const ip = request.headers.get('cf-connecting-ip'); if (ip) f.append('remoteip', ip);
  const r = await fetch('https://challenges.cloudflare.com/turnstile/v0/siteverify', { method: 'POST', body: f, signal: AbortSignal.timeout(5000) }).then((x) => x.json()).catch(() => ({})); if (!r.success) throw new Refuse(403, 'person', 'The check that you are a person did not work. Please try it again.');
}
