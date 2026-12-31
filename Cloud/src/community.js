// Themes and school schedules made by students: looking needs no account, sending in does, and nothing is seen by others before the owner of Nexus has looked at it.
// An entry is data. A theme goes through the very checks a file goes through in the extension, a schedule through the shared schedule check, and only what those let pass is kept.
import { Refuse, count, id, json, limit, owner, readJSON, source, words } from './lib.js';
import { Gallery, Plans, Themes } from './shared-core.js';
export const REASONS = ['copied', 'offensive', 'personal', 'wrong', 'other'], PAGE = 24;
const fold = (s) => s.normalize('NFKD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
const HTTP = { 'cache-control': 'public, max-age=300' };

/** The checked entry: what others will see (`data`), what it is found by, and in what order it stands. */
export function check(kind, v) {
  if (kind === 'theme') {
    if (JSON.stringify(v.theme || null).length > 60_000) throw new Refuse(413, 'too-large', 'That theme is too large.');
    const r = Themes.validate({ ...v.theme, id: undefined }, undefined); if (!r.ok) throw new Refuse(400, 'theme', r.errors[0]);
    const t = r.theme; if (/^(data:|asset:|https?:)/.test(String((t.background || {}).media || (t.background || {}).image || ''))) throw new Refuse(400, 'theme', 'A theme for others cannot carry a picture of your own.');
    if (!Themes.LICENSES.includes(v.license)) throw new Refuse(400, 'license', 'Choose what others may do with your theme.'); if (v.own !== true) throw new Refuse(400, 'own', 'Say that the theme is your own work.');
    const e = Gallery.check({ id: 'x', rev: 1, theme: { ...t, id: undefined }, by: words(v.by, 40), license: v.license, tags: words(v.tags, 160) }); if (!e) throw new Refuse(400, 'theme', 'That theme could not be read.');
    delete e.theme.id; delete e.theme.builtin; const data = { theme: e.theme, by: e.by, license: e.license, tags: e.tags };
    return { title: e.theme.name, sort: fold(e.theme.name), find: fold(`${e.theme.name} ${e.by} ${e.tags} ${e.theme.base}`), data };
  }
  const r = Plans.check(v.plan); if (!r.ok) throw new Refuse(400, 'schedule', r.errors[0]); const s = r.plan.school;
  return { title: Plans.title(r.plan), sort: fold(`${s.name} ${s.part}`), find: fold(`${s.name} ${s.part} ${s.city} ${s.region} ${s.country} ${Plans.year(r.plan)}`), data: { plan: r.plan } };
}
const shown = (kind, r) => ({ id: r.id, rev: r.rev, ...JSON.parse(r.data), ...(kind === 'schedule' ? { year: Plans.year(JSON.parse(r.data).plan) } : {}) });
const KIND = { themes: 'theme', schedules: 'schedule' };

export async function list(url, env, plural) {
  const kind = KIND[plural], q = fold(words(url.searchParams.get('query'), 80)).split(' ').filter(Boolean).slice(0, 5), base = url.searchParams.get('base'), after = words(url.searchParams.get('cursor'), 200), cut = after.lastIndexOf('~');
  const where = ["i.kind = ?", "i.state = 'open'", 'i.live IS NOT NULL'], args = [kind]; for (const w of q) { where.push('instr(i.find, ?) > 0'); args.push(w); }
  if (kind === 'theme' && (base === 'light' || base === 'dark')) { where.push("json_extract(r.data, '$.theme.base') = ?"); args.push(base); }
  if (cut > 0) { where.push('(i.sort, i.id) > (?, ?)'); args.push(after.slice(0, cut), after.slice(cut + 1)); }
  const rows = (await env.DB.prepare(`SELECT i.id, i.sort, r.rev, r.data FROM items i JOIN revisions r ON r.item = i.id AND r.rev = i.live WHERE ${where.join(' AND ')} ORDER BY i.sort, i.id LIMIT ${PAGE + 1}`).bind(...args).all()).results;
  const page = rows.slice(0, PAGE), last = page[page.length - 1]; return json({ items: page.map((r) => shown(kind, r)), next: rows.length > PAGE ? `${last.sort}~${last.id}` : null }, 200, HTTP);
}
/** One revision never changes, so it may be kept for good. Taken away again, it answers 410: copies students saved stay theirs. */
export async function one(env, plural, item, rev) {
  const r = await env.DB.prepare("SELECT i.id, i.state, i.live, r.rev, r.status, r.data FROM items i JOIN revisions r ON r.item = i.id AND r.rev = coalesce(?3, i.live) WHERE i.id = ?1 AND i.kind = ?2").bind(item, KIND[plural], rev || null).first();
  if (!r || r.status === 'waiting' || r.status === 'refused') throw new Refuse(404, 'not-there', 'That is not here.'); if (r.state !== 'open' || r.status !== 'approved') throw new Refuse(410, 'removed', 'That is no longer offered.');
  return json(shown(KIND[plural], r), 200, rev ? { 'cache-control': 'public, max-age=86400' } : HTTP);
}
export async function publish(request, env, plural, account, item) {
  const kind = KIND[plural], v = await readJSON(request, 100_000), c = check(kind, v), me = await owner(env, account), now = Date.now(), note = words(v.note, 500);
  await limit(env, 'publish', me, 10); await limit(env, 'publish', 'all', 300, 'Nexus received a lot today. Please try again tomorrow.');
  if (item) {
    const r = await env.DB.prepare("SELECT latest FROM items WHERE id = ? AND kind = ? AND owner = ? AND state = 'open'").bind(item, kind, me).first(); if (!r) throw new Refuse(404, 'not-there', 'That is not one of yours.'); const rev = r.latest + 1;
    await env.DB.batch([env.DB.prepare("UPDATE revisions SET status = 'replaced' WHERE item = ? AND status = 'waiting'").bind(item), env.DB.prepare('INSERT INTO revisions (item, rev, data, note, made) VALUES (?, ?, ?, ?, ?)').bind(item, rev, JSON.stringify(c.data), note, now), env.DB.prepare('UPDATE items SET latest = ?, changed = ? WHERE id = ?').bind(rev, now, item)]);
    return json({ id: item, rev, status: 'waiting' });
  }
  if ((await env.DB.prepare("SELECT count(*) n FROM items WHERE owner = ? AND state = 'open'").bind(me).first()).n >= 50) throw new Refuse(409, 'full', 'You have 50 published things. Take one back first.');
  const key = id(6); await env.DB.batch([env.DB.prepare('INSERT INTO items (id, kind, owner, latest, title, sort, find, made, changed) VALUES (?, ?, ?, 1, ?, ?, ?, ?, ?)').bind(key, kind, me, c.title, c.sort, c.find, now, now), env.DB.prepare('INSERT INTO revisions (item, rev, data, note, made) VALUES (?, 1, ?, ?, ?)').bind(key, JSON.stringify(c.data), note, now)]);
  await count(env, 'sent in ' + kind); return json({ id: key, rev: 1, status: 'waiting' }, 201);
}
export async function mine(env, account) {
  const l = (await env.DB.prepare("SELECT i.id, i.kind, i.title, i.live, i.latest rev, i.state, r.status, r.reason, i.changed FROM items i JOIN revisions r ON r.item = i.id AND r.rev = i.latest WHERE i.owner = ? AND i.state != 'withdrawn' ORDER BY i.changed DESC LIMIT 100").bind(await owner(env, account)).all()).results; return json({ items: l });
}
export async function withdraw(env, plural, account, item) {
  const r = await env.DB.prepare("UPDATE items SET state = 'withdrawn', changed = ? WHERE id = ? AND kind = ? AND owner = ? RETURNING id").bind(Date.now(), item, KIND[plural], await owner(env, account)).first(); if (!r) throw new Refuse(404, 'not-there', 'That is not one of yours.'); return json({ gone: true });
}
/** An account that goes takes its things along. */
export async function forget(env, account, ...also) { await env.DB.batch([env.DB.prepare('DELETE FROM items WHERE owner = ?').bind(await owner(env, account)), ...also]); }
export async function report(request, env) {
  const v = await readJSON(request, 4000), who = await source(request, env); if (!REASONS.includes(v.reason)) throw new Refuse(400, 'invalid', 'Choose what is wrong with it.'); await limit(env, 'report', who, 20);
  const i = await env.DB.prepare("SELECT id FROM items WHERE id = ? AND live IS NOT NULL").bind(words(v.id, 20)).first(); if (!i) throw new Refuse(404, 'not-there', 'That is not here.');
  await env.DB.prepare('INSERT INTO reports (id, item, rev, reason, text, source, made) VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT (item, source) DO NOTHING').bind(id(8), i.id, Number.isInteger(v.rev) ? v.rev : 1, v.reason, words(v.text, 500, true), who, Date.now()).run(); return json({ thanks: true }, 201);
}
