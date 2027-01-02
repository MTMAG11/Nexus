// Themes and school schedules made by students. Looking needs nothing. Sending in needs a creator's pass: a number and a secret the student's own device made up, no account, no email address.
// Nothing is seen by others before the owner of Nexus has looked at it. An entry is data: a theme goes through the very checks a file goes through in the extension, a schedule through the
// shared schedule check, and only what those let pass is kept. No entry has room for a picture, a file or an address that somebody would open. docs/community.md says why it is this way.
import { DAY, Refuse, alike, around, count, id, json, limit, readJSON, shaHex, source, today, words } from './lib.js'; import { room } from './budget.js';
import { Gallery, Plans, Themes, personal, scrub } from './shared-core.js'; import * as watch from './watch.js'; const { fold } = watch;
export const REASONS = ['copied', 'offensive', 'personal', 'wrong', 'other'], PAGE = 24, KIND = { themes: 'theme', schedules: 'schedule' };
/** The words a theme can be found under. A list and not free text: nothing to look through, and the same in every Nexus. Kept in step with `TAGS` in core/gallery.js. */
export const TAGS = Gallery.TAGS;
/** What one person, and all together, may put here. `first`: how much of somebody who never published anything may wait at once. `all` keeps the database and the owner's evening within bounds: a theme is about 2 KB, a schedule about 4. */
export const MOST = { open: 50, waiting: 5, day: 10, all: 5000, line: 300, theme: 16_000, first: 2 };
const most = (env, k) => Number(env['COMMUNITY_' + k.toUpperCase()]) || MOST[k];
const HTTP = { 'cache-control': 'public, max-age=300' }, missing = () => new Refuse(404, 'not-there', 'That is not here.'), notYours = () => new Refuse(404, 'not-there', 'That is not one of yours.');

// ---------- who sends things in
const PASS = /^Creator ([a-f0-9]{24})\.([A-Za-z0-9_-]{43})$/;
const proofOf = (key, secret) => shaHex(`nexus creator|${key}|${secret}`);
export async function pass(request, env, make = false) {
  const m = PASS.exec(request.headers.get('authorization') || ''); if (!m) throw new Refuse(401, 'no-pass', 'Make your creator pass first.');
  const c = await env.DB.prepare('SELECT * FROM creators WHERE id = ?').bind(m[1]).first(), proof = await proofOf(m[1], m[2]);
  if (c ? !alike(c.proof, proof) : !make) throw new Refuse(401, 'no-pass', 'This creator pass is not known here any more.'); return c || { id: m[1], proof, fresh: true };
}
/** A name is the creator's own, and nobody takes one that reads like another's: the database keeps every name once (`names`), so two who ask in the same moment cannot both get it. The one that is
 *  shown stays kept while another is asked for. It is shown once it was looked at. */
const taken = () => new Refuse(409, 'name', 'Another creator already has a name like that.');
async function claim(env, me, name) {
  const p = watch.creatorName(name), has = me.name ? watch.plain(me.name) : ''; if (await env.DB.prepare("SELECT 1 FROM barred WHERE kind = 'name' AND value = ?").bind(p).first()) throw taken();
  return [env.DB.prepare('DELETE FROM names WHERE owner = ? AND plain NOT IN (?, ?)').bind(me.id, p, has), env.DB.prepare('INSERT INTO names (plain, owner) SELECT ?1, ?2 WHERE NOT EXISTS (SELECT 1 FROM names WHERE plain = ?1 AND owner = ?2)').bind(p, me.id)];
}
const clash = (e) => /UNIQUE|constraint/i.test(String(e && e.message));
const MADE = ['maker', 'helper', 'picked', 'early', 'team'];
/** What somebody gave to Nexus, in words and never as a number: nothing here can be collected faster than somebody else. `given` are the owner's. */
export async function badges(env, creator) {
  const r = await env.DB.prepare("SELECT coalesce(sum(kind = 'theme'), 0) t, coalesce(sum(kind = 'schedule'), 0) s, coalesce(sum(picked), 0) p, min(nullif(shown, 0)) first FROM items WHERE owner = ? AND state = 'open' AND live IS NOT NULL").bind(creator).first(), c = await env.DB.prepare('SELECT given FROM creators WHERE id = ?').bind(creator).first(); if (!c) return;
  const g = c.given.split(' '), b = MADE.filter((x) => g.includes(x) || (x === 'maker' && r.t >= 1) || (x === 'helper' && r.s >= 1) || (x === 'picked' && r.p >= 1)); await env.DB.prepare('UPDATE creators SET badges = ? WHERE id = ?').bind(b.join(' '), creator).run();
}
export async function creators(request, env, path) {
  const m = request.method;
  if (m === 'POST' && !path.length) {
    const me = await pass(request, env, true), v = await readJSON(request, 2000), name = words(v.name, 40), now = Date.now(); if (!me.fresh) return show(env, me);
    if (env.NEWCOMERS === false) throw new Refuse(503, 'closed', 'Nobody new can begin to publish at the moment. Please try again in some days.');
    await limit(env, 'creator', await source(request, env), 30); /* a whole school is often one address */ await limit(env, 'creator', 'all', 300, 'Many people joined today. Please try again tomorrow.'); const mine = name ? await claim(env, me, name) : [];
    try { await env.DB.batch([env.DB.prepare('INSERT INTO creators (id, proof, wants, quiet, made, changed) VALUES (?, ?, ?, ?, ?, ?)').bind(me.id, me.proof, name, v.quiet ? 1 : 0, now, now), ...mine]); }
    catch (e) { if (!clash(e)) throw e; const there = await one(env, me.id); if (there) return show(env, there); throw taken(); }
    await count(env, 'creators made'); return show(env, await one(env, me.id), 201);
  }
  const me = await pass(request, env);
  if (path[0] === 'me' && path.length === 2 && m === 'GET') return mine(env, me, path[1]); if (path[0] !== 'me' || path.length > 1) throw missing(); if (m === 'GET') return show(env, me);
  if (m === 'PATCH') {
    const v = await readJSON(request, 2000); if (typeof v.quiet === 'boolean') await env.DB.prepare('UPDATE creators SET quiet = ?, changed = ? WHERE id = ?').bind(v.quiet ? 1 : 0, Date.now(), me.id).run();
    if (typeof v.name === 'string') {
      const name = words(v.name, 40); await limit(env, 'name', me.id, 5); // Taking a name away needs nobody's leave.
      if (!name || name === me.name) await env.DB.batch([env.DB.prepare("UPDATE creators SET wants = '', name = ?, denied = 0, changed = ? WHERE id = ?").bind(name, Date.now(), me.id), env.DB.prepare('DELETE FROM names WHERE owner = ? AND plain != ?').bind(me.id, name ? watch.plain(name) : '')]);
      else try { await env.DB.batch([...await claim(env, me, name), env.DB.prepare('UPDATE creators SET wants = ?, denied = 0, changed = ? WHERE id = ?').bind(name, Date.now(), me.id)]); } catch (e) { throw clash(e) ? taken() : e; }
    }
    return show(env, await one(env, me.id));
  }
  if (m === 'DELETE') {
    if (request.headers.get('x-nexus-confirm') !== 'delete') throw new Refuse(400, 'confirm', 'Deleting a creator has to be confirmed.');
    // Somebody who may not publish cannot wipe that off by deleting: the random number and that fact stay, and nothing else.
    await env.DB.batch([env.DB.prepare('DELETE FROM items WHERE owner = ?').bind(me.id), env.DB.prepare('DELETE FROM names WHERE owner = ?').bind(me.id), me.state === 'open' ? env.DB.prepare('DELETE FROM creators WHERE id = ?').bind(me.id) : env.DB.prepare("UPDATE creators SET name = '', wants = '', badges = '', given = '', note = '', changed = ? WHERE id = ?").bind(Date.now(), me.id)]); return json({ gone: true });
  }
  throw missing();
}
const one = (env, key) => env.DB.prepare('SELECT * FROM creators WHERE id = ?').bind(key).first();
async function show(env, c, status = 200) {
  const l = (await env.DB.prepare("SELECT i.id, i.kind, i.title, i.live, i.latest rev, i.state, i.why, i.appeal, r.status, r.reason, i.changed FROM items i JOIN revisions r ON r.item = i.id AND r.rev = i.latest WHERE i.owner = ? AND i.state != 'withdrawn' ORDER BY i.changed DESC LIMIT 100").bind(c.id).all()).results;
  return json({ id: c.id, name: c.name, waiting: c.wants && c.wants !== c.name ? c.wants : '', denied: !!c.denied, badges: c.badges.split(' ').filter(Boolean), quiet: !!c.quiet, state: c.state, items: l }, status);
}

/** One of somebody's own, as they sent it last, so that it can be changed on any device that has the pass. */
async function mine(env, me, item) {
  const r = await env.DB.prepare("SELECT i.id, i.kind, i.live, i.state, r.rev, r.status, r.reason, r.data, r.note FROM items i JOIN revisions r ON r.item = i.id AND r.rev = i.latest WHERE i.id = ? AND i.owner = ? AND i.state != 'withdrawn'").bind(item, me.id).first(); if (!r) throw notYours();
  const { data, ...x } = r; return json({ ...x, ...JSON.parse(data) });
}

// ---------- what an entry has to be
/** The checked entry: what others will see (`data`), what it is found by, and what whoever looks at it should know. */
export async function check(kind, v, name = '') {
  if (kind === 'theme') {
    if (JSON.stringify(v.theme || null).length > 60_000) throw new Refuse(413, 'too-large', 'That theme is too large.');
    const r = Themes.validate({ ...v.theme, id: undefined }, undefined); if (!r.ok) throw new Refuse(400, 'theme', r.errors[0]);
    const t = r.theme; if (/^(data:|asset:|https?:)/.test(String((t.background || {}).media || (t.background || {}).image || ''))) throw new Refuse(400, 'theme', 'A theme for others cannot carry a picture of your own.');
    if (!Themes.LICENSES.includes(v.license)) throw new Refuse(400, 'license', 'Choose what others may do with your theme.'); if (v.own !== true) throw new Refuse(400, 'own', 'Say that the theme is your own work.');
    const e = Gallery.check({ id: 'x', rev: 1, theme: { ...t, id: undefined, about: undefined }, license: v.license, tags: (Array.isArray(v.tags) ? v.tags.join(' ') : words(v.tags, 160)) }); if (!e) throw new Refuse(400, 'theme', 'That theme could not be read.');
    delete e.theme.id; delete e.theme.builtin; delete e.theme.about; const tags = e.tags.split(' ').filter(Boolean), data = { theme: e.theme, license: e.license, tags: tags.join(' ') }; if (JSON.stringify(data).length > MOST.theme) throw new Refuse(413, 'too-large', 'That theme is too large.');
    return { title: e.theme.name, sort: fold(e.theme.name), find: fold(`${e.theme.name} ${tags.join(' ')}`), marks: [...tags.map((x) => '#' + x), '#' + e.theme.base], until: '', hints: watch.theme(e.theme, name), print: await watch.print(e.theme), data };
  }
  const r = Plans.check(v.plan); if (!r.ok) throw new Refuse(400, 'schedule', r.errors[0]); const s = r.plan.school;
  return { title: Plans.title(r.plan), sort: fold(`${s.name} ${s.part}`), find: fold(`${s.name} ${s.part} ${s.city} ${s.region} ${s.country} ${Plans.year(r.plan)}`), marks: [], until: r.plan.end, hints: watch.schedule(r.plan), print: '', data: { plan: r.plan } };
}
/** The words an entry is found by. Only what is open to everybody is in there. */
export const findable = (env, item, kind, e) => [env.DB.prepare('DELETE FROM finds WHERE item = ?').bind(item), ...[...new Set([...e.find.split(/[^\p{L}\p{N}]+/u).filter(Boolean).slice(0, 24), ...e.marks])].map((w) => env.DB.prepare("INSERT INTO finds SELECT ?1, ?2, ?3 WHERE EXISTS (SELECT 1 FROM items WHERE id = ?3 AND state = 'open') ON CONFLICT DO NOTHING").bind(kind, w.slice(0, 40), item))];

// ---------- what everybody sees
const COLUMNS = 'i.id, i.sort, i.uses, i.shown, i.picked, i.owner, r.rev, r.data, r.decided, c.name maker, c.badges, c.quiet', FROM = 'FROM items i JOIN revisions r ON r.item = i.id AND r.rev = i.live LEFT JOIN creators c ON c.id = i.owner';
/** A theme names its maker; a schedule never does, because that would tell which school somebody goes to. The page a schedule was compared with stays with the owner. */
function shown(kind, r) {
  const d = JSON.parse(r.data), base = { id: r.id, rev: r.rev, updated: today(r.decided || r.shown) };
  if (kind === 'schedule') { const { source: _, ...school } = d.plan.school; return { ...base, plan: { ...d.plan, school }, year: Plans.year(d.plan), ended: d.plan.end < today(), used: r.uses >= 5 ? Math.floor(r.uses / 5) * 5 : 0 }; }
  return { ...base, ...d, by: r.maker || '', picked: !!r.picked, maker: r.owner.slice(0, 12), badges: r.quiet || !r.badges ? [] : r.badges.split(' ') };
}
const ORDER = { name: ['i.sort', 1], new: ['i.shown', 0], used: ['i.uses', 0] };
export async function list(url, env, plural) {
  const kind = KIND[plural], g = (k, n = 80) => words(url.searchParams.get(k), n), q = [...new Set(fold(g('query')).split(/[^\p{L}\p{N}]+/u).filter((w) => w.length > 1))].slice(0, 5), base = g('base'), tags = g('tag').split(' ').filter((t) => TAGS.includes(t)).slice(0, 3), by = g('maker', 12);
  const sort = ORDER[g('sort')] ? g('sort') : 'name', [col, up] = ORDER[sort], after = g('cursor', 200), cut = after.lastIndexOf('~'), where = ['i.kind = ?', "i.state = 'open'", 'i.live IS NOT NULL'], args = [kind];
  if (g('query') && !/[\p{L}\p{N}]/u.test(g('query'))) return json({ items: [], next: null }, 200, HTTP);
  // The beginning of each word, out of an index: a search reads what it finds and little else.
  for (const w of q) { where.push('i.id IN (SELECT item FROM finds WHERE kind = ? AND word >= ? AND word < ?)'); args.push(kind, w.slice(0, 40), w.slice(0, 40) + '\u{10ffff}'); }
  for (const t of [...tags, ...(kind === 'theme' && ['light', 'dark'].includes(base) ? [base] : [])]) { where.push('i.id IN (SELECT item FROM finds WHERE kind = ? AND word = ?)'); args.push(kind, '#' + t); }
  if (kind === 'theme' && /^[a-f0-9]{12}$/.test(by)) { where.push('i.owner >= ? AND i.owner < ?'); args.push(by, by + 'g'); } if (g('picked')) where.push('i.picked = 1');
  // A school year that is long over helps nobody.
  if (kind === 'schedule') { where.push('i.until >= ?'); args.push(today(Date.now() - 120 * DAY)); }
  if (cut >= 0 && after.length > cut + 1) { where.push(`(${col}, i.id) ${up ? '>' : '<'} (?, ?)`); args.push(up ? after.slice(0, cut) : Number(after.slice(0, cut)) || 0, after.slice(cut + 1)); }
  const rows = (await env.DB.prepare(`SELECT ${COLUMNS} ${FROM} WHERE ${where.join(' AND ')} ORDER BY ${col} ${up ? '' : 'DESC'}, i.id ${up ? '' : 'DESC'} LIMIT ${PAGE + 1}`).bind(...args).all()).results;
  const page = rows.slice(0, PAGE), last = page[page.length - 1]; return json({ items: page.map((r) => shown(kind, r)), next: rows.length > PAGE ? `${last[col.slice(2)]}~${last.id}` : null }, 200, HTTP);
}
/** What the gallery opens with, in one answer instead of three questions. */
export async function shelf(env) {
  const get = (more, order, n) => env.DB.prepare(`SELECT ${COLUMNS} ${FROM} WHERE i.kind = 'theme' AND i.state = 'open' AND i.live IS NOT NULL ${more} ORDER BY ${order} LIMIT ${n}`), [a, b, c] = await env.DB.batch([get('AND i.picked = 1', 'i.changed DESC', 6), get('', 'i.shown DESC, i.id DESC', 12), get('AND i.uses > 0', 'i.uses DESC, i.id DESC', 6)]);
  const l = (r) => r.results.map((x) => shown('theme', x)); return json({ picked: l(a), new: l(b), used: l(c), tags: TAGS }, 200, HTTP);
}
/** One revision. Taken away it answers 410, and no answer is kept longer than five minutes, so that it is out of sight everywhere by then. Copies students saved stay theirs. */
export async function single(env, plural, item, rev) {
  const r = await env.DB.prepare(`SELECT ${COLUMNS}, i.state, i.live, r.status FROM items i JOIN revisions r ON r.item = i.id AND r.rev = coalesce(?3, i.live) LEFT JOIN creators c ON c.id = i.owner WHERE i.id = ?1 AND i.kind = ?2`).bind(item, KIND[plural], rev || null).first();
  if (!r || r.status === 'waiting' || r.status === 'refused') throw missing(); if (r.state !== 'open' || r.status !== 'approved') throw new Refuse(410, 'removed', 'That is no longer offered.');
  return json(shown(KIND[plural], r), 200, HTTP);
}
/** Somebody took it. Counted once a day for each connection, only so that what helps many stands further up; not kept with anybody. */
export async function used(request, env) {
  const v = await readJSON(request, 1000), item = words(v.id, 20), who = await source(request, env); await limit(env, 'uses', who, 100); await limit(env, 'uses', 'all', 5000);
  const i = await env.DB.prepare("SELECT id FROM items WHERE id = ? AND state = 'open' AND live IS NOT NULL").bind(item).first(); if (!i) throw missing();
  const first = await limit(env, 'used ' + i.id, who, 1).then(() => true, () => false); if (first) await env.DB.prepare('UPDATE items SET uses = uses + 1 WHERE id = ?').bind(i.id).run(); return json({ thanks: true });
}

// ---------- sending in
/** A theme made out of somebody else's: what its maker allowed holds, and the name goes along. `from` is the entry and the revision somebody really took (“id.rev”): terms given once stay given,
 *  whatever a later revision says, and also when it was taken back since. Without a revision the newest one counts. */
async function origin(env, from, license, me) {
  const m = /^([a-f0-9]{12})(?:\.([1-9]\d{0,5}))?$/.exec(from || ''); if (!m) return null;
  const r = await env.DB.prepare(`SELECT i.id, i.title, i.owner, r.rev, r.data, c.name FROM items i JOIN revisions r ON r.item = i.id LEFT JOIN creators c ON c.id = i.owner WHERE i.id = ?1 AND i.kind = 'theme' AND r.status IN ('approved', 'past') ORDER BY r.rev = ?2 DESC, r.rev = i.live DESC, r.rev DESC LIMIT 1`).bind(m[1], Number(m[2]) || 0).first(); if (!r || r.owner === me.id) return null;
  const was = JSON.parse(r.data).license, say = { 'All rights reserved': 'The theme this was made from may be used and not published again.', 'CC BY-SA': 'The theme this was made from asks for the same terms: CC BY-SA.', 'CC BY-NC': 'The theme this was made from asks for CC BY-NC.' }[was];
  if (say && license !== (was === 'All rights reserved' ? null : was)) throw new Refuse(409, 'license', say); return { credit: { id: r.id, rev: r.rev, name: r.title, by: r.name || '' }, license: was };
}
export async function publish(request, env, plural, item) {
  const kind = KIND[plural], me = await pass(request, env); if (me.state !== 'open') throw new Refuse(403, 'paused', me.state === 'blocked' ? 'This creator pass can’t publish any more.' : 'Publishing is paused for your creator pass.');
  const v = await readJSON(request, 100_000), name = me.wants || me.name, c = await check(kind, v, name), now = Date.now(), note = words(v.note, 500); if (note) watch.clean(note, 'the note');
  if (kind === 'theme') {
    const from = await origin(env, v.from, v.license, me); if (from) { c.data.from = from.credit; c.hints.push(`Made from “${from.credit.name}” (${from.license})`); }
    if (await env.DB.prepare("SELECT 1 FROM barred WHERE kind = 'print' AND value = ? AND owner != ?").bind(c.print, me.id).first()) throw new Refuse(409, 'twin', 'This theme was taken away before and can’t be sent in again.');
    const twin = await env.DB.prepare("SELECT title, owner, id FROM items WHERE print = ? AND state IN ('open', 'held') AND id != ? LIMIT 1").bind(c.print, item || '').first(); if (twin) throw new Refuse(409, 'twin', twin.owner === me.id ? `You already sent this in as “${twin.title}”.` : 'There is a theme here that looks exactly like this one. Make it your own first.');
  } else { const near = await same(env, c, item); if (near.length) c.hints.push(near.length === 1 ? 'This school is here already' : `This school is here ${near.length} times already`); }
  const who = await source(request, env); if (await env.DB.prepare("SELECT 1 FROM barred WHERE kind = 'source' AND value = ?").bind(who).first()) c.hints.push('From the same network as somebody who was blocked today');
  await limit(env, 'publish', me.id, most(env, 'day')); await limit(env, 'publish', who, 60); await limit(env, 'publish', 'all', 300, 'Nexus received a lot today. Please try again tomorrow.');
  const q = await env.DB.prepare("SELECT (SELECT count(*) FROM items) whole, coalesce(sum(i.state = 'open'), 0) mine, coalesce(sum(i.state = 'open' AND i.live IS NOT NULL), 0) out, (SELECT count(*) FROM revisions w JOIN items x ON x.id = w.item WHERE w.status = 'waiting' AND x.state = 'open') line, (SELECT count(*) FROM revisions w JOIN items x ON x.id = w.item WHERE w.status = 'waiting' AND x.state = 'open' AND x.owner = ?1 AND x.id != ?2) wait FROM items i WHERE i.owner = ?1").bind(me.id, item || '').all(), n = q.results[0], full = 'So much is waiting to be looked at that nothing more fits. Please try again in some days.';
  // Nothing is seen before somebody looked at it, so what a flood of new passes could fill is the owner's evening: newcomers have a few places, and never the whole line.
  if (n.wait >= (n.out ? most(env, 'waiting') : Math.min(most(env, 'first'), most(env, 'waiting')))) throw new Refuse(409, 'waiting', n.out ? `${n.wait} of your things are still being looked at. Send more once they are through.` : `Your first ${n.wait} are still being looked at. Send more once one of them is out.`);
  if (n.line >= most(env, 'line') * (n.out ? 1 : 0.6)) throw new Refuse(503, 'line', full); if (!room(env, q.meta.size_after || 0)) throw new Refuse(503, 'room', 'The gallery is full at the moment. What you made is safe on your device.');
  const text = JSON.stringify(c.data), hints = c.hints.join('\n');
  if (item) {
    const r = await env.DB.prepare("SELECT i.latest, i.live, i.title, r.data FROM items i LEFT JOIN revisions r ON r.item = i.id AND r.rev = i.live WHERE i.id = ? AND i.kind = ? AND i.owner = ? AND i.state = 'open'").bind(item, kind, me.id).first(); if (!r) throw notYours(); const rev = r.latest + 1, other = () => new Refuse(409, 'changed', 'This was changed on another device in the meantime. Open it again and change that one.');
    if (v.rev !== undefined && v.rev !== r.latest) throw other(); if (kind === 'schedule' && r.live && Plans.year(c.data.plan) !== Plans.year(JSON.parse(r.data).plan)) throw new Refuse(409, 'year', 'That is another school year. Share it as a new schedule, so that both can be found.');
    const all = kind === 'schedule' && r.live && r.title !== c.title ? [`Was “${r.title}” before`, ...c.hints].join('\n') : hints;
    try { await env.DB.batch([env.DB.prepare("UPDATE revisions SET status = 'replaced' WHERE item = ? AND status = 'waiting'").bind(item), env.DB.prepare('INSERT INTO revisions (item, rev, data, note, hints, source, made) VALUES (?, ?, ?, ?, ?, ?, ?)').bind(item, rev, text, note, all, who, now), env.DB.prepare('UPDATE items SET latest = ?, changed = ? WHERE id = ?').bind(rev, now, item)]); } catch (e) { throw clash(e) ? other() : e; }
    return json({ id: item, rev, status: 'waiting' });
  }
  if (n.mine >= most(env, 'open')) throw new Refuse(409, 'full', `You have ${n.mine} published things. Take one back first.`); if (n.whole >= most(env, 'all')) throw new Refuse(503, 'room', 'The gallery is full at the moment. Your theme is safe on your device.');
  const key = id(6); await env.DB.batch([env.DB.prepare('INSERT INTO items (id, kind, owner, latest, title, sort, find, until, print, made, changed) VALUES (?, ?, ?, 1, ?, ?, ?, ?, ?, ?, ?)').bind(key, kind, me.id, c.title, c.sort, c.find, c.until, c.print, now, now), env.DB.prepare('INSERT INTO revisions (item, rev, data, note, hints, source, made) VALUES (?, 1, ?, ?, ?, ?, ?)').bind(key, text, note, hints, who, now)]);
  await count(env, 'sent in ' + kind); return json({ id: key, rev: 1, status: 'waiting' }, 201);
}
/** Other schedules of the same school, for whoever decides which one stays. */
export const same = async (env, e, but = '') => { const s = e.data.plan.school; return (await env.DB.prepare("SELECT i.id, i.title, i.until, r.rev, r.data FROM items i JOIN revisions r ON r.item = i.id AND r.rev = i.live WHERE i.kind = 'schedule' AND i.state = 'open' AND i.id != ? AND i.sort LIKE ? ESCAPE '!' LIMIT 5").bind(but, fold(s.name).replace(/[!%_]/g, '!$&') + ' %').all()).results.map((r) => ({ ...r, data: JSON.parse(r.data) })).filter((r) => fold(r.data.plan.school.city) === fold(s.city)); };
/** Taken back: what it held goes at once. Of a theme that was out its terms stay, because whoever took it was given them. */
export async function withdraw(request, env, plural, item) {
  const me = await pass(request, env), db = env.DB, r = await db.prepare("SELECT live, kind FROM items WHERE id = ? AND kind = ? AND owner = ? AND state != 'withdrawn'").bind(item, KIND[plural], me.id).first(); if (!r) throw notYours();
  await db.batch(!r.live || r.kind === 'schedule' ? [db.prepare('DELETE FROM items WHERE id = ?').bind(item)] : [db.prepare("UPDATE items SET state = 'withdrawn', picked = 0, sort = '', find = '', print = '', why = '', appeal = '', changed = ? WHERE id = ?").bind(Date.now(), item), db.prepare("DELETE FROM revisions WHERE item = ? AND status NOT IN ('approved', 'past')").bind(item),
    db.prepare(`UPDATE revisions SET ${PAST} WHERE item = ?`).bind(item), db.prepare('DELETE FROM reports WHERE item = ?').bind(item), db.prepare('DELETE FROM finds WHERE item = ?').bind(item)]); await badges(env, me.id); return json({ gone: true });
}
/** What stays of a revision that is not offered any more. */
export const PAST = "status = 'past', note = '', hints = '', reason = '', source = '', data = json_object('license', json_extract(data, '$.license'))";
/** What was taken away may be answered once. */
export async function appeal(request, env, item) {
  const me = await pass(request, env), v = await readJSON(request, 4000), text = words(v.text, 500, true); if (text.length < 5) throw new Refuse(400, 'invalid', 'Write a few words first.'); watch.clean(text, 'this');
  const r = await env.DB.prepare("UPDATE items SET appeal = ?, changed = ? WHERE id = ? AND owner = ? AND state = 'removed' AND appeal = '' RETURNING id").bind(text, Date.now(), item, me.id).first(); if (!r) throw new Refuse(409, 'answered', 'This was answered already.'); return json({ thanks: true });
}
/** Every report is looked at by a person. Before that, a program hides something only where waiting could hurt somebody, and only when the reports come from different places: a class that agrees on it
 *  sits in one network. What was looked at after reports and left stays, whoever reports the same revision again, and on one day no more than a few things are hidden, so nobody can empty the gallery. */
const HIDE = { personal: 2, offensive: 4 }, WINDOW = 14 * DAY;
const MAIL = /^[^\s@<>()",;:]{1,64}@[a-z0-9-]+(\.[a-z0-9-]+)+$/i;
export async function report(request, env) {
  const v = await readJSON(request, 4000), who = await source(request, env), place = await around(request, env), now = Date.now(); if (!REASONS.includes(v.reason)) throw new Refuse(400, 'invalid', 'Choose what is wrong with it.');
  const contact = v.reason === 'copied' ? words(v.contact, 120) : ''; if (contact && !MAIL.test(contact)) throw new Refuse(400, 'contact', 'That does not look like an email address. Correct it, or leave it empty.'); await limit(env, 'report', who, 20); await limit(env, 'report', place, 60);
  const i = await env.DB.prepare("SELECT id, state, live, cleared, picked FROM items WHERE id = ? AND live IS NOT NULL AND state != 'withdrawn'").bind(words(v.id, 20)).first(); if (!i) throw missing();
  // The words go through the same sieve as feedback: what looks like an address, a number or a key is not kept.
  await env.DB.prepare('INSERT INTO reports (id, item, rev, reason, text, contact, source, place, made) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT (item, source) DO NOTHING').bind(id(8), i.id, Number.isInteger(v.rev) && v.rev > 0 && v.rev <= i.live ? v.rev : i.live, v.reason, personal(scrub(words(v.text, 2000, true))).slice(0, 500), contact, who, place, now).run();
  if (i.state === 'open' && i.cleared !== i.live && HIDE[v.reason] && !(i.picked && v.reason !== 'personal')) {
    const n = await env.DB.prepare("SELECT count(DISTINCT place) n FROM reports WHERE item = ? AND rev = ? AND status = 'new' AND reason = ? AND made > ?").bind(i.id, i.live, v.reason, now - WINDOW).first();
    if (n.n >= HIDE[v.reason] && await limit(env, 'hidden', 'all', 10).then(() => true, () => false)) { await env.DB.prepare("UPDATE items SET state = 'held', changed = ? WHERE id = ? AND state = 'open'").bind(now, i.id).run(); await count(env, 'held after reports'); }
  }
  return json({ thanks: true }, 201);
}
/** Once a day: what is no longer needed goes. */
export async function tidy(env, now = Date.now()) {
  const old = (days) => now - days * DAY, day = (days) => today(old(days)), run = (q, ...a) => env.DB.prepare(q).bind(...a);
  await env.DB.batch([run('DELETE FROM limits WHERE day < ?', day(1)), run('DELETE FROM metrics WHERE day < ?', day(400)), run('DELETE FROM spent WHERE day < ?', day(90)),
    // A report: its words go thirty days after it was dealt with, a way to reach somebody before ninety are over, and the codes of where it came from after thirty.
    run("DELETE FROM reports WHERE (status = 'done' AND made < ?) OR made < ?", old(30), old(365)), run("UPDATE reports SET contact = '' WHERE made < ? AND contact != ''", old(89)), run("UPDATE reports SET source = id, place = '' WHERE made < ? AND source != id", old(30)),
    run("UPDATE revisions SET source = '' WHERE made < ? AND source != ''", old(2)), run("DELETE FROM barred WHERE (kind = 'source' AND made < ?) OR made < ?", old(1), old(400)),
    // Of an entry only what others see and what is being looked at is needed. Terms somebody was given stay; what was refused or replaced goes after ninety days.
    run("DELETE FROM revisions WHERE made < ? AND status IN ('replaced', 'refused') AND rev != (SELECT latest FROM items WHERE id = item)", old(90)), run(`UPDATE revisions SET ${PAST} WHERE made < ? AND status = 'approved' AND rev IS NOT (SELECT live FROM items WHERE id = item) AND rev != (SELECT latest FROM items WHERE id = item)`, old(90)),
    run("DELETE FROM items WHERE live IS NULL AND changed < ? AND NOT EXISTS (SELECT 1 FROM revisions WHERE item = items.id AND status = 'waiting')", old(180)), run("DELETE FROM items WHERE state = 'withdrawn' AND changed < ?", old(730)), run("UPDATE items SET appeal = '' WHERE state = 'removed' AND appeal != '' AND changed < ?", old(180)),
    run("DELETE FROM items WHERE kind = 'schedule' AND until != '' AND until < ?", day(400)), run("DELETE FROM creators WHERE changed < ? AND state = 'open' AND NOT EXISTS (SELECT 1 FROM items WHERE owner = creators.id)", old(180))]);
  await count(env, 'daily cleaning');
}
