// Betas for testers: the owner writes them in the dashboard, and the website's Beta Program page asks for the newest one that is out. A draft, or one that was withdrawn, never leaves the dashboard.
import { Refuse, id, json, words } from './lib.js';
const gone = () => new Refuse(404, 'not-there', 'That is not here any more.'), bad = (m) => new Refuse(400, 'invalid', m);
const FILE = /^[A-Za-z0-9_-]{20,}$/;
/** A file or folder at Google Drive, and nothing else: the website shows this address as its download. */
export function drive(v) {
  const t = words(v, 400); if (!t) return ''; const no = bad('That is not a link to a file in Google Drive. In Drive press Share, then Copy link.'); let u; try { u = new URL(t); } catch { throw no; }
  if (u.protocol !== 'https:' || u.host !== 'drive.google.com' || u.username || u.password) throw no; const p = u.pathname.split('/').filter(Boolean); if (p[0] === 'drive') { p.shift(); if (p[0] === 'u') p.splice(0, 2); }
  const key = p[0] === 'file' && p[1] === 'd' ? p[2] : p[0] === 'folders' ? p[1] : p.length === 1 && ['open', 'uc'].includes(p[0]) ? u.searchParams.get('id') : ''; if (!FILE.test(key || '')) throw no; u.hash = ''; return u.href;
}
const SET = {
  version: (v) => { const t = words(v, 20); if (!/^\d+(\.\d+){1,3}$/.test(t)) throw bad(t ? 'A version looks like 1.5.0.' : 'Fill in the version first, like 1.5.0.'); return t; },
  build: (v) => { const t = words(v, 24); if (t && !/^\d{4}-\d\d-\d\d [a-f0-9]{7,12}$/.test(t)) throw bad('A build looks like 2026-12-31 a2a2262. Nexus shows it in Settings › About.'); return t; },
  day: (v) => { const t = words(v, 10), d = Date.parse(t + 'T12:00:00Z'); if (t && (!/^\d{4}-\d\d-\d\d$/.test(t) || Number.isNaN(d) || new Date(d).toISOString().slice(0, 10) !== t)) throw bad('That is not a date.'); return t; },
  url: drive, notes: (v) => words(v, 6000, true), issues: (v) => words(v, 4000, true),
};
/** Everything a page needs before anybody may see it. */
const whole = (r) => { if (!r.url) throw bad('Put in the Google Drive link first.'); if (!r.notes) throw bad('Write what changed first.'); if (!r.day) throw bad('Put in the release date first.'); };
const fields = (v) => Object.fromEntries(Object.entries(SET).filter(([n]) => n in v).map(([n, f]) => [n, f(v[n])]));
const find = async (env, key) => { const r = await env.DB.prepare('SELECT * FROM betas WHERE id = ?').bind(key).first(); if (!r) throw gone(); return r; };
const NEWEST = "FROM betas WHERE status = 'live' ORDER BY published DESC, id LIMIT 1";

export async function list(env) { const [l, top] = await env.DB.batch([env.DB.prepare('SELECT * FROM betas ORDER BY made DESC LIMIT 200'), env.DB.prepare(`SELECT id ${NEWEST}`)]); return { items: l.results, shown: top.results[0] ? top.results[0].id : '' }; }
export async function draft(env, v, now = Date.now()) {
  const x = { version: '', build: '', day: '', url: '', notes: '', issues: '', ...fields({ version: '', ...v }) }, n = id(8);
  await env.DB.prepare("INSERT INTO betas (id, version, build, day, url, notes, issues, status, made, changed) VALUES (?, ?, ?, ?, ?, ?, ?, 'draft', ?, ?)").bind(n, x.version, x.build, x.day, x.url, x.notes, x.issues, now, now).run(); return { id: n, version: x.version };
}
/** Changes the words, the state, or both. `sure` is asked before anything that the website shows: then the passkey was used a moment ago. */
export async function change(env, key, v, sure, now = Date.now()) {
  const was = await find(env, key), set = fields(v), to = v.status === undefined ? was.status : v.status; if (!['draft', 'live', 'withdrawn'].includes(to) || (to === 'draft' && was.status !== 'draft')) throw bad('A beta is a draft, published or withdrawn.');
  if (!Object.keys(set).length && to === was.status) throw bad('Nothing to change.'); const next = { ...was, ...set, status: to }; if (to === 'live') whole(next); if (to === 'live' || was.status === 'live') sure();
  const out = to === 'live' && was.status !== 'live' ? now : was.published;
  // Somebody may have changed its state in another tab in between: then nothing is written, so that no half-finished text goes out.
  const r = await env.DB.prepare('UPDATE betas SET version = ?, build = ?, day = ?, url = ?, notes = ?, issues = ?, status = ?, changed = ?, published = ? WHERE id = ? AND status = ? AND changed = ? RETURNING id').bind(next.version, next.build, next.day, next.url, next.notes, next.issues, to, now, out, key, was.status, was.changed).first(); if (!r) throw new Refuse(409, 'changed', 'This beta was changed somewhere else just now. Look again first.');
  return { version: next.version, what: to === was.status ? 'changed a beta' : to === 'live' ? 'published a beta' : 'withdrew a beta', detail: Object.keys(set).filter((n) => set[n] !== was[n]).join(', ') };
}
/** Only what nobody ever saw can go. What was out stays in the list. */
export async function drop(env, key) { const r = await env.DB.prepare("DELETE FROM betas WHERE id = ? AND status = 'draft' RETURNING version").bind(key).first(); if (r) return r.version; await find(env, key); throw new Refuse(409, 'invalid', 'Only a draft can be deleted. Withdraw this one instead.'); }

const lines = (t) => t.split('\n').map((x) => x.replace(/^\s*[-*•]\s+/, '').trim()).filter(Boolean);
/** What everybody may see: the newest that is out, named field by field, so that nothing new in the table gets out by itself. */
export async function latest(env) {
  const r = await env.DB.prepare(`SELECT version, build, day, url, notes, issues ${NEWEST}`).first();
  return json({ latest: r ? { version: r.version, build: r.build, day: r.day, url: r.url, notes: lines(r.notes), issues: lines(r.issues) } : null }, 200, { 'cache-control': 'public, max-age=60' });
}
