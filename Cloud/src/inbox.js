// The owner's work with feedback: finding it, putting together what says the same, wishes, versions. Only the dashboard (admin.js) uses this.
import { Refuse, id, oneOf, words, DAY } from './lib.js'; import { AREAS, CHANNELS, FEEDBACK, PRODUCTS, STATES, drop } from './feedback.js';
const all = async (q) => (await q.all()).results, LIST = 50, gone = () => new Refuse(404, 'not-there', 'That is not here any more.'), HEX = /^[a-f0-9]{32}$/;
/** An email address is there for ninety days after the report was sent, and not shown a moment longer, also if the daily cleaning did not run. */
export const REACH = 90 * DAY;
export const CLOSED = "('done', 'declined', 'spam')", WISHES = ['idea', 'planned', 'doing', 'shipped', 'declined'];
const version = (v) => { const t = words(v, 20); if (t && !/^\d+(\.\d+){0,3}$/.test(t)) throw new Refuse(400, 'invalid', 'A version looks like 1.5.0.'); return t; };

/** The inbox. What repeats another report stands behind it, unless something is searched for or `each` is asked for. */
export async function list(env, get) {
  const w = [], v = [], is = (col, x, ok = !!x) => { if (ok) { w.push(col + ' = ?'); v.push(x); } }, state = get('status'), query = get('query'), each = !!query || get('each') === '1';
  if (state === 'open') w.push(`f.status NOT IN ${CLOSED}`); else is('f.status', state, STATES.includes(state));
  is('f.kind', get('kind'), FEEDBACK.includes(get('kind'))); is('f.product', get('product'), PRODUCTS.includes(get('product'))); is('f.area', get('area'), AREAS.includes(get('area'))); is('f.version', get('version')); is('f.channel', get('channel'), CHANNELS.includes(get('channel'))); if (get('channel') === 'unknown') w.push("f.channel = ''"); is('f.priority', Number(get('priority')), ['1', '2', '3'].includes(get('priority'))); is('f.request', get('request'));
  if (get('has') === 'contact') { w.push("f.contact != '' AND f.made > ?"); v.push(Date.now() - REACH); } if (get('has') === 'error') w.push("f.error != ''"); if (get('has') === 'pictures') w.push('EXISTS (SELECT 1 FROM feedback_files p WHERE p.feedback = f.id)');
  if (query) { w.push('(' + ['f.text', 'f.tags', 'f.error', 'f.version'].map((c) => `instr(lower(${c}), lower(?)) > 0`).join(' OR ') + ' OR EXISTS (SELECT 1 FROM notes n WHERE n.feedback = f.id AND instr(lower(n.text), lower(?)) > 0))'); v.push(query, query, query, query, query); }
  if (!each) w.push("f.lead = ''"); const from = Math.min(5000, Math.max(0, Math.floor(Number(get('from'))) || 0)), order = get('sort') === 'priority' ? 'f.priority DESC, f.made DESC' : get('sort') === 'most' ? 'again DESC, f.made DESC' : get('sort') === 'old' ? 'f.made, f.id' : 'f.made DESC, f.id';
  const l = await all(env.DB.prepare(`SELECT f.id, f.made, f.kind, f.area, f.product, f.version, f.channel, f.platform, substr(f.text, 1, 220) text, f.status, f.priority, f.tags, f.contact != '' AND f.made > ${Date.now() - REACH} contact, f.error != '' error, f.issue, f.lead, f.request, (SELECT count(*) FROM feedback_files p WHERE p.feedback = f.id) pictures, (SELECT count(*) FROM feedback d WHERE d.lead = f.id) again FROM feedback f${w.length ? ' WHERE ' + w.join(' AND ') : ''} ORDER BY ${order} LIMIT ${LIST + 1} OFFSET ${from}`).bind(...v));
  return { items: l.slice(0, LIST), next: l.length > LIST ? from + LIST : null };
}

const wordsOf = (t) => new Set(String(t).toLowerCase().match(/[\p{L}\p{N}]{3,}/gu) || []);
/** How much two reports have in common, from 0 to 1. The same error counts for more than the same words. */
export function alikeness(a, b) { const x = wordsOf(a.text), y = wordsOf(b.text); let n = 0; for (const w of x) if (y.has(w)) n++; const words = n < 2 ? 0 : n / Math.min(30, Math.max(4, Math.min(x.size, y.size) + Math.abs(x.size - y.size) / 3)); return Math.min(1, words + (a.error && a.error === b.error ? 0.6 : 0)); }
export async function one(env, key) {
  const db = env.DB, f = await db.prepare('SELECT id, made, kind, area, product, version, channel, platform, text, contact, about, error, status, priority, tags, reply, issue, fixed, lead, request, changed, source FROM feedback WHERE id = ?').bind(key).first(); if (!f) throw gone();
  const head = f.lead || f.id, brief = 'id, made, status, product, version, channel, substr(text, 1, 160) text';
  const [near, notes, pictures, group, others, wish] = await db.batch([db.prepare("SELECT count(*) n FROM feedback WHERE source = ? AND source != '' AND id != ?").bind(f.source, key), db.prepare('SELECT n, at, who, kind, text FROM notes WHERE feedback = ? ORDER BY n').bind(key), db.prepare('SELECT n, type, width, height, length(data) bytes FROM feedback_files WHERE feedback = ? ORDER BY n').bind(key),
    db.prepare(`SELECT ${brief}, lead FROM feedback WHERE (id = ?1 OR lead = ?1) AND id != ?2 ORDER BY made LIMIT 100`).bind(head, key), db.prepare(`SELECT ${brief}, error FROM feedback WHERE lead = '' AND id != ?1 AND kind = ?2 AND status != 'spam' ORDER BY made DESC LIMIT 400`).bind(head, f.kind), db.prepare('SELECT id, title, state FROM requests WHERE id = ?').bind(f.request)]);
  delete f.source; if (f.made <= Date.now() - REACH) f.contact = ''; const like = others.results.map((o) => ({ ...o, like: Math.round(alikeness(f, o) * 100) })).filter((o) => o.like >= 34).sort((a, b) => b.like - a.like).slice(0, 5).map(({ error, ...o }) => o);
  return { ...f, about: JSON.parse(f.about), sameSource: near.results[0].n, notes: notes.results, pictures: pictures.results, group: group.results, like, wish: wish.results[0] || null };
}

const SET = { status: (v) => oneOf(v, STATES, 'The state'), kind: (v) => oneOf(v, FEEDBACK, 'The kind'), area: (v) => oneOf(v, ['', ...AREAS], 'The part'), priority: (v) => oneOf(v, [0, 1, 2, 3], 'The priority'), tags: (v) => words(v, 120), reply: (v) => words(v, 1000, true), fixed: version,
  issue: (v) => { const t = words(v, 200); if (t && !/^https:\/\/github\.com\/[\w.-]+\/[\w.-]+\/issues\/\d+$/.test(t)) throw new Refuse(400, 'invalid', 'That is not the address of a GitHub issue.'); return t; } };
/** These go for every report of a group: what became of it is the same for all who wrote. An answer is not among them: it is for the one person who wrote that report, and goes to nobody else. */
const SHARED = ['status', 'fixed'];
const some = (l) => { const x = [...new Set(Array.isArray(l) ? l : [])]; if (!x.length || x.length > LIST || !x.every((y) => HEX.test(y))) throw new Refuse(400, 'invalid', 'Choose the reports first, fifty at most.'); return x; }, marks = (l) => l.map(() => '?').join(', ');
export async function change(env, ids, v, now = Date.now()) {
  ids = some(ids); if ('reply' in v && ids.length !== 1) throw new Refuse(400, 'invalid', 'An answer goes to one report at a time.'); const set = Object.entries(SET).filter(([n]) => n in v).map(([n, f]) => [n, f(v[n])]), db = env.DB, said = []; const there = await all(db.prepare(`SELECT id, lead FROM feedback WHERE id IN (${marks(ids)})`).bind(...ids)); if (there.length !== ids.length) throw gone();
  let request = null; if ('request' in v) { request = words(v.request, 32); if (request && !(await db.prepare('SELECT 1 FROM requests WHERE id = ?').bind(request).first())) throw gone(); }
  if (!set.length && request === null) throw new Refuse(400, 'invalid', 'Nothing to change.'); const own = set.filter(([n]) => !SHARED.includes(n)), shared = [...set.filter(([n]) => SHARED.includes(n)), ...(request === null ? [] : [['request', request]])], run = [];
  const put = (l, where, ...more) => db.prepare(`UPDATE feedback SET ${l.map(([n]) => n + ' = ?').join(', ')}, changed = ? WHERE ${where}`).bind(...l.map((x) => x[1]), now, ...more);
  if (own.length) run.push(put(own, `id IN (${marks(ids)})`, ...ids)); if (shared.length) run.push(put(shared, `id IN (${marks(ids)}) OR lead IN (${marks(ids)})`, ...ids, ...ids)); await db.batch(run);
  for (const [n, x] of set) said.push(n === 'reply' ? n : `${n}: ${x}`); if (request !== null) said.push(request ? 'request: ' + request : 'request: none'); return said.join(', ');
}
/** Puts reports behind the one they repeat, with whatever stood behind them, and gives them its state, never its answer. An empty lead lets them stand alone again. */
export async function group(env, ids, lead, now = Date.now()) {
  ids = some(ids); const db = env.DB; if (!lead) { await db.prepare(`UPDATE feedback SET lead = '', changed = ? WHERE id IN (${marks(ids)})`).bind(now, ...ids).run(); return ''; }
  const t = await db.prepare('SELECT id, lead FROM feedback WHERE id = ?').bind(String(lead)).first(); if (!t) throw gone(); const head = t.lead || t.id; ids = ids.filter((x) => x !== head); if (!ids.length) throw new Refuse(400, 'invalid', 'A report cannot repeat itself. Choose two.');
  const f = await db.prepare('SELECT status, request, fixed FROM feedback WHERE id = ?').bind(head).first();
  await db.prepare(`UPDATE feedback SET lead = ?1, status = ?2, request = ?3, fixed = ?4, changed = ?5 WHERE id != ?1 AND (id IN (SELECT value FROM json_each(?6)) OR lead IN (SELECT value FROM json_each(?6)))`).bind(head, f.status, f.request, f.fixed, now, JSON.stringify(ids)).run(); return head;
}
/** What came from the same connection on the same day. A school is often one connection, so the owner sees the number first. */
export async function flood(env, key, now = Date.now()) { const f = await env.DB.prepare('SELECT source FROM feedback WHERE id = ?').bind(key).first(); if (!f) throw gone(); if (!f.source) return 0; return (await env.DB.prepare("UPDATE feedback SET status = 'spam', changed = ? WHERE source = ? AND status = 'new' OR id = ?").bind(now, f.source, key).run()).meta.changes; }
export async function note(env, key, v, who, now = Date.now()) { const text = words(v.text, 4000, true), kind = oneOf(v.kind || 'note', ['note', 'resolution'], 'The kind'); if (!text) throw new Refuse(400, 'invalid', 'Write the note first.'); const r = await env.DB.prepare('INSERT INTO notes (feedback, at, who, kind, text) SELECT id, ?2, ?3, ?4, ?5 FROM feedback WHERE id = ?1 RETURNING n').bind(key, now, who, kind, text).first(); if (!r) throw gone(); return kind; }
export { drop };

export const wishes = async (env) => all(env.DB.prepare(`SELECT r.*, count(f.id) asked, sum(f.contact != '' AND f.made > ${Date.now() - REACH}) reach, max(f.made) last FROM requests r LEFT JOIN feedback f ON f.request = r.id AND f.status != 'spam' GROUP BY r.id ORDER BY asked DESC, r.changed DESC LIMIT 200`));
export async function wish(env, v, now = Date.now()) {
  const title = words(v.title, 120); if (title.length < 3) throw new Refuse(400, 'invalid', 'Give it a name.'); const n = id(8), from = v.from === undefined ? null : some(v.from);
  await env.DB.prepare('INSERT INTO requests (id, title, text, made, changed) VALUES (?, ?, ?, ?, ?)').bind(n, title, words(v.text, 2000, true), now, now).run(); if (from) await change(env, from, { request: n }, now); return n;
}
/** When a wish is planned, being made or there, those who asked for it can see that in their Nexus. */
const TELLS = { planned: 'planned', doing: 'doing', shipped: 'done', declined: 'declined' };
export async function moveWish(env, key, v, now = Date.now()) {
  const set = Object.entries({ title: (x) => { const t = words(x, 120); if (t.length < 3) throw new Refuse(400, 'invalid', 'Give it a name.'); return t; }, state: (x) => oneOf(x, WISHES, 'The state'), version, text: (x) => words(x, 2000, true) }).filter(([n]) => n in v).map(([n, f]) => [n, f(v[n])]); if (!set.length) throw new Refuse(400, 'invalid', 'Nothing to change.');
  const r = await env.DB.prepare(`UPDATE requests SET ${set.map(([n]) => n + ' = ?').join(', ')}, changed = ? WHERE id = ? RETURNING title, state, version`).bind(...set.map((x) => x[1]), now, key).first(); if (!r) throw gone();
  if ('state' in v && TELLS[r.state]) await env.DB.prepare("UPDATE feedback SET status = ?1, fixed = CASE WHEN ?1 = 'done' THEN ?2 ELSE fixed END, changed = ?3 WHERE request = ?4 AND status != 'spam'").bind(TELLS[r.state], r.version, now, key).run(); return `${r.title}: ${set.filter(([n]) => n !== 'text').map(([n, x]) => `${n} ${x}`).join(', ')}`;
}
export async function dropWish(env, key) { const r = await env.DB.prepare('DELETE FROM requests WHERE id = ? RETURNING title').bind(key).first(); if (!r) throw gone(); await env.DB.prepare("UPDATE feedback SET request = '' WHERE request = ?").bind(key).run(); return r.title; }

/** What came in for each version of each program, newest version first. */
export async function versions(env) {
  const l = await all(env.DB.prepare(`SELECT product, version, count(*) n, sum(kind = 'bug') bugs, sum(kind = 'feature') features, sum(kind = 'general') general, sum(kind = 'bug' AND status NOT IN ${CLOSED}) open, sum(priority = 3 AND status NOT IN ${CLOSED}) urgent, sum(error != '') errors, sum(channel = 'beta') beta, sum(channel = 'stable') stable, min(made) first, max(made) last FROM feedback WHERE status != 'spam' GROUP BY product, version LIMIT 400`));
  const areas = await all(env.DB.prepare(`SELECT product, version, area, count(*) n FROM feedback WHERE kind = 'bug' AND area != '' AND status != 'spam' GROUP BY product, version, area ORDER BY n DESC LIMIT 1000`)), fixed = await all(env.DB.prepare("SELECT product, fixed version, count(*) n FROM feedback WHERE fixed != '' AND lead = '' GROUP BY product, fixed"));
  const parts = (v) => String(v).split('.').map(Number), newer = (a, b) => { const x = parts(a), y = parts(b); for (let i = 0; i < 4; i++) if ((y[i] || 0) !== (x[i] || 0)) return (y[i] || 0) - (x[i] || 0); return 0; }, of = (r) => (x) => x.product === r.product && x.version === r.version;
  for (const x of fixed) if (!l.some(of(x))) l.push({ product: x.product, version: x.version, n: 0, bugs: 0, features: 0, general: 0, open: 0, urgent: 0, errors: 0, beta: 0, stable: 0, first: null, last: null });
  return l.map((r) => ({ ...r, areas: areas.filter(of(r)).slice(0, 4).map((a) => [a.area, a.n]), solved: (fixed.find(of(r)) || { n: 0 }).n })).sort((a, b) => a.product.localeCompare(b.product) || newer(a.version, b.version));
}
