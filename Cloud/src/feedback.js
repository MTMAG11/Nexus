// What a student sends us, on purpose and after seeing it. The program sends the words, the kind, its own version and only those facts from the list below that the student left switched on.
import { Refuse, around, count, id, json, limit, oneOf, quick, readJSON, same, secret, shaHex, source, today, unb64, words, clock, DAY } from './lib.js';
import { clean } from './image.js'; import { personal, scrub } from './shared-core.js'; export { scrub };
export const FEEDBACK = ['bug', 'feature', 'general'], PRODUCTS = ['extension', 'desk', 'mobile', 'windows', 'android', 'website'], STATES = ['new', 'seen', 'planned', 'doing', 'done', 'declined', 'spam'];
/** Older programs named two more. */
const KIND = { appearance: 'general', other: 'general' };
/** Which part of Nexus it is about: a word from this list, never the name of a page or a course. */
export const AREAS = ['home', 'assignments', 'calendar', 'courses', 'grades', 'schedule', 'search', 'notes', 'studio', 'settings', 'schoology', 'website', 'install', 'other'];
/** The only facts that may come along, each short. Anything else a program sends is dropped, not kept. */
export const ABOUT = { system: 60, browser: 60, screen: 20, page: 40, theme: 40, language: 20, motion: 10, zoom: 10 };
/** Which copy of the extension it came from. Every build has the same number, so the number does not say it; the browser does, in a header no page can change: a beta has the name its manifest's key
 *  gives it, and the store's copy the one the store gave it (STORE_ID). Anything else stays unknown. A program that is no browser could claim either, so this sorts reports and decides nothing. */
export const BETA_ID = 'dnbacdgjknkfkiokddeebkfkaeeblbdd', CHANNELS = ['beta', 'stable'];
export const copyOf = (product, origin, env) => { const k = product === 'extension' && /^chrome-extension:\/\/([a-p]{32})$/.exec(origin || ''); return !k ? '' : k[1] === BETA_ID ? 'beta' : k[1] === env.STORE_ID ? 'stable' : ''; };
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
  // Without pictures there is nothing large to send, and no more than this is ever read.
  const shows = env.PICTURES === 'on', v = await readJSON(request, 64_000 + (shows ? PICTURES * PICTURE * 1.4 : 0)), text = personal(scrub(words(v.text, 5000, true))); if (text.length < 5) throw new Refuse(400, 'invalid', 'Write a few words about it first.');
  const kind = oneOf(KIND[v.kind] || v.kind, FEEDBACK, 'The kind'), product = oneOf(v.product, PRODUCTS, 'The product'), key = /^[a-f0-9]{32}$/.test(v.id) ? v.id : id(16), contact = reach(v.contact, product), area = AREAS.includes(v.area) ? v.area : '', error = short(v.error, 300);
  const given = Array.isArray(v.pictures) ? v.pictures : []; if (given.length && !shows) throw new Refuse(400, 'picture', 'Feedback takes words only. Send it without the pictures.'); if (given.length > PICTURES) throw new Refuse(400, 'picture', `Add at most ${PICTURES} pictures.`);
  const shown = product === 'website'; if (!shown && /^https?:/.test(request.headers.get('origin') || '')) throw new Refuse(400, 'invalid', 'The product is not one Nexus knows.');
  const receipt = /^[A-Za-z0-9_-]{43}$/.test(v.receipt) ? v.receipt : secret(), hash = await shaHex(receipt);
  // Sent twice because the answer got lost: the same report, once.
  const found = await env.DB.prepare('SELECT receipt FROM feedback WHERE id = ?').bind(key).all(), there = found.results[0]; if (there) { if (await same(there.receipt, hash)) return json({ id: key, receipt }); throw new Refuse(409, 'exists', 'This was sent already.'); }
  // An end to what may be kept, so that the rest of the service always has room.
  if ((found.meta.size_after || 0) > (Number(env.STORE_MAX) || 400_000_000)) throw new Refuse(503, 'full', 'Nexus cannot take more feedback at the moment. Please try again in a few days.');
  if (shown) await person(v.check, request, env); await room(request, env, who, shown);
  const about = {}; for (const [k, n] of Object.entries(ABOUT)) { const x = short(v.about && v.about[k], n); if (x) about[k] = x; }
  const pictures = given.map((p) => { let b; try { b = unb64(String(p).replace(/^data:image\/(?:png|jpeg);base64,/, '')); } catch { b = new Uint8Array(0); } if (b.length > PICTURE) throw new Refuse(413, 'picture', 'That picture is too large.'); return clean(b); });
  if (pictures.length) { await limit(env, 'feedback-pictures', who, 30, 'That is a lot of pictures for one day. Send the words without them.'); if ((await env.DB.prepare('SELECT count(*) n FROM feedback_files').first()).n + pictures.length > (Number(env.PICTURES_MAX) || KEPT)) throw new Refuse(503, 'pictures', 'Pictures cannot be taken at the moment. Send the words without them.'); }
  // The very same words once more stand behind the first, as long as that one is open.
  const now = Date.now(), print = (await shaHex(kind + '|' + plain(text))).slice(0, 32), lead = await env.DB.prepare("SELECT id, status, request FROM feedback WHERE same = ? AND lead = '' AND status NOT IN ('done', 'declined', 'spam') ORDER BY made LIMIT 1").bind(print).first() || { id: '', status: 'new', request: '' };
  await env.DB.batch([env.DB.prepare('INSERT INTO feedback (id, made, kind, product, version, platform, text, contact, about, receipt, source, changed, area, error, same, lead, status, request, channel) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?2, ?12, ?13, ?14, ?15, ?16, ?17, ?18)').bind(key, now, kind, product, /^\d+(\.\d+){0,3}$/.test(v.version) ? words(v.version, 20) : '', short(v.platform, 60), text, contact, JSON.stringify(about), hash, who, area, error, print, lead.id, lead.status, lead.request, copyOf(product, request.headers.get('origin'), env)),
    ...pictures.map((p, n) => env.DB.prepare('INSERT INTO feedback_files VALUES (?, ?, ?, ?, ?, ?)').bind(key, n, p.type, p.width, p.height, p.data))]);
  await count(env, 'feedback'); return json({ id: key, receipt }, 201);
}
/**
 * Whether today has room for one more. Counted is only what is about to be kept, so rubbish uses up nothing. The website, where somebody shows to be a person, and the programs, which cannot,
 * have a share each. Either share opens over the day, so that one night's flood does not close the next afternoon; and the more of it is used, the less any one network may add. On an ordinary
 * day a whole school behind one address has plenty; on a day with a flood everybody else still gets through. A network is a code for this day only (lib.js), never an address.
 */
export const share = (env, shown, now = Date.now()) => Math.floor((Number(env.FEEDBACK_A_DAY) || 1000) * (shown ? 0.2 : 0.8) * (0.4 + 0.6 * ((now % DAY) / DAY)));
export const each = (used, open) => (used >= open * 0.8 ? 5 : used >= open * 0.5 ? 20 : 150);
async function room(request, env, who, shown) {
  const now = clock(env), pool = shown ? 'website' : 'programs', near = await around(request, env), open = share(env, shown, now), rows = (await env.DB.prepare("SELECT key, n FROM limits WHERE day = ? AND what = 'feedback' AND key IN (?, ?, ?)").bind(today(now), pool, who, near).all()).results, had = (k) => (rows.find((r) => r.key === k) || { n: 0 }).n;
  const most = each(had(pool), open), later = 'Nexus receives a lot of feedback right now. Please try again in a few hours.', many = 'A lot of feedback came from this network today. Please try again tomorrow.';
  if (had(pool) >= open) throw new Refuse(429, 'too-many', later); if (had(who) >= most || had(near) >= most * 2) throw new Refuse(429, 'too-many', many);
  await limit(env, 'feedback', who, most, many, now); await limit(env, 'feedback', near, most * 2, many, now); await limit(env, 'feedback', pool, open, later, now);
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
/** A web form has to show that a person is there, on our own website and for this form. The programs do not have it: their limit is the number a day. */
export async function person(token, request, env, go = (...a) => fetch(...a)) {
  if (!env.TURNSTILE_SECRET) { if (env.STAGE && env.STAGE !== 'local') throw new Refuse(503, 'closed', 'Feedback on the website is not open yet.'); return; }
  const not = () => new Refuse(403, 'person', 'The check that you are a person did not work. Please try it again.'); if (typeof token !== 'string' || !token || token.length > 2048) throw not();
  const f = new FormData(); f.append('secret', env.TURNSTILE_SECRET); f.append('response', token); const ip = request.headers.get('cf-connecting-ip'); if (ip) f.append('remoteip', ip);
  const r = await go('https://challenges.cloudflare.com/turnstile/v0/siteverify', { method: 'POST', body: f, signal: AbortSignal.timeout(5000) }).then((x) => x.json()).catch(() => null), codes = (r && Array.isArray(r['error-codes']) && r['error-codes']) || [];
  // Nobody could say yes or no, or our own secret is wrong: that is not the student's doing.
  if (!r || typeof r.success !== 'boolean' || codes.some((c) => ['internal-error', 'missing-input-secret', 'invalid-input-secret'].includes(c))) throw new Refuse(503, 'check', 'The check that you are a person cannot be made right now. Please try again in a few minutes.');
  const homes = String(env.SITE_ORIGINS || '').split(' ').filter((x) => /^https?:/.test(x)).map((x) => new URL(x).hostname); if (!r.success || r.action !== 'feedback' || !homes.includes(r.hostname)) throw not();
}
