// The owner's side of Community: what waits, what was reported, who sends things in. Everything here answers with what goes into the record (`did` in admin.js).
// The dashboard knows a creator as a number and a chosen name. It cannot tell who that is, and has no way to find out.
import { Refuse, oneOf, words } from './lib.js'; import { MOST, badges, check, findable, same } from './community.js';
const all = async (q) => (await q.all()).results, gone = () => new Refuse(404, 'not-there', 'That is not here any more.');
export const GIVEN = ['early', 'team'];

export async function overview(env) {
  const r = await env.DB.prepare(`SELECT (SELECT count(*) FROM revisions r JOIN items i ON i.id = r.item WHERE r.status = 'waiting' AND i.state = 'open') waiting, (SELECT min(r.made) FROM revisions r JOIN items i ON i.id = r.item WHERE r.status = 'waiting' AND i.state = 'open') oldest,
    (SELECT count(DISTINCT item) FROM reports WHERE status = 'new') reports, (SELECT count(*) FROM items WHERE state = 'held') held, (SELECT count(*) FROM items WHERE appeal != '' AND state = 'removed') appeals, (SELECT count(*) FROM creators) creators, (SELECT count(*) FROM items) entries,
    (SELECT count(*) FROM items WHERE kind = 'theme' AND state = 'open' AND live IS NOT NULL) themes, (SELECT count(*) FROM items WHERE kind = 'schedule' AND state = 'open' AND live IS NOT NULL) schedules, (SELECT coalesce(sum(length(data)), 0) FROM revisions) bytes, (SELECT coalesce(sum(uses), 0) FROM items) uses`).first();
  return { ...r, room: Number(env.COMMUNITY_ALL) || MOST.all };
}
export async function waiting(env) {
  const l = await all(env.DB.prepare(`SELECT i.id, i.kind, i.title, i.live, i.owner, r.rev, r.data, r.note, r.hints, r.made, (SELECT o.data FROM revisions o WHERE o.item = i.id AND o.rev = i.live) before, c.name, c.wants, c.state, c.strikes, c.made since,
    (SELECT count(*) FROM items x WHERE x.owner = i.owner AND x.state = 'open' AND x.live IS NOT NULL) others FROM revisions r JOIN items i ON i.id = r.item LEFT JOIN creators c ON c.id = i.owner WHERE r.status = 'waiting' AND i.state = 'open' ORDER BY r.made LIMIT 30`)), out = [];
  for (const x of l) { const data = JSON.parse(x.data); out.push({ ...x, data, hints: x.hints.split('\n').filter(Boolean), before: x.before ? JSON.parse(x.before) : null, near: x.kind === 'schedule' ? (await same(env, { data }, x.id)).map((n) => ({ id: n.id, title: n.title, until: n.until, plan: n.data.plan })) : [] }); } return out;
}
/** Yes or no. A yes lets the name through as well, unless `name` is false. `over`: an older entry that this one takes the place of. `strike`: the creator should have known better. */
export async function decide(env, item, rev, v) {
  const db = env.DB, now = Date.now(), yes = oneOf(v.decision, ['approve', 'refuse'], 'The decision') === 'approve', reason = words(v.reason, 300); if (!yes && !reason) throw new Refuse(400, 'invalid', 'Say why, so that the student knows.');
  const r = await db.prepare("SELECT r.data, i.kind, i.owner, i.shown, c.wants, c.state FROM revisions r JOIN items i ON i.id = r.item LEFT JOIN creators c ON c.id = i.owner WHERE r.item = ? AND r.rev = ? AND r.status = 'waiting' AND i.state = 'open'").bind(item, rev).first(); if (!r) throw gone();
  if (!yes) { await db.batch([db.prepare("UPDATE revisions SET status = 'refused', reason = ? WHERE item = ? AND rev = ?").bind(reason, item, rev), ...(v.strike === true ? [strike(db, r.owner, now)] : [])]); return ['refused', `${r.kind} ${item} revision ${rev}`, reason + (v.strike === true ? ' (strike)' : '')]; }
  if (r.state === 'blocked') throw new Refuse(409, 'blocked', 'This creator is blocked. Let them in again first.');
  const x = JSON.parse(r.data), e = await check(r.kind, r.kind === 'theme' ? { ...x, own: true } : x), over = words(v.over, 20); if (over && !(r.kind === 'schedule' && over !== item && await db.prepare("SELECT 1 FROM items WHERE id = ? AND kind = 'schedule' AND state = 'open'").bind(over).first())) throw gone();
  const name = r.wants ? [v.name === false ? db.prepare("UPDATE creators SET wants = '', plain = CASE name WHEN '' THEN '' ELSE plain END WHERE id = ?").bind(r.owner) : db.prepare("UPDATE creators SET name = wants, wants = '' WHERE id = ?").bind(r.owner)] : [];
  await db.batch([db.prepare("UPDATE revisions SET status = 'approved', reason = '' WHERE item = ? AND rev = ?").bind(item, rev), db.prepare('UPDATE items SET live = ?, title = ?, sort = ?, find = ?, until = ?, print = ?, shown = CASE shown WHEN 0 THEN ? ELSE shown END, changed = ? WHERE id = ?').bind(rev, e.title, e.sort, e.find, e.until, e.print, now, now, item), ...name, ...findable(env, item, r.kind, e),
    ...(over ? [db.prepare("UPDATE items SET state = 'removed', why = 'A newer schedule of this school took its place.', changed = ? WHERE id = ?").bind(now, over), db.prepare('DELETE FROM finds WHERE item = ?').bind(over)] : [])]);
  await badges(env, r.owner); return ['approved', `${r.kind} ${item} revision ${rev}`, over ? 'in place of ' + over : ''];
}
/** Three strikes and sending in rests until the owner says otherwise. Nobody is blocked by a program. */
const strike = (db, owner, now) => db.prepare("UPDATE creators SET strikes = strikes + 1, state = CASE WHEN strikes >= 2 AND state = 'open' THEN 'paused' ELSE state END, changed = ? WHERE id = ?").bind(now, owner);
export async function items(env, q) {
  const state = q('state'), kind = q('kind'), where = state === 'held' ? "i.state = 'held'" : state === 'removed' ? "i.state = 'removed'" : state === 'picked' ? "i.picked = 1 AND i.state = 'open'" : state === 'open' ? "i.state = 'open' AND i.live IS NOT NULL" : '1';
  return all(env.DB.prepare(`SELECT i.id, i.kind, i.title, i.state, i.live, i.latest, i.changed, i.uses, i.picked, i.owner, i.why, i.appeal, c.name maker, (SELECT count(*) FROM reports p WHERE p.item = i.id AND p.status = 'new') reports FROM items i LEFT JOIN creators c ON c.id = i.owner WHERE ${where} AND (?2 = '' OR i.kind = ?2) AND (?1 = '' OR instr(i.find, lower(?1)) > 0) AND (?3 = '' OR i.owner = ?3) ORDER BY i.appeal = '', i.changed DESC LIMIT 100`).bind(q('query'), kind, q('creator')));
}
export async function item(env, key) { const r = await env.DB.prepare('SELECT i.id, i.kind, i.title, i.state, i.why, i.appeal, r.rev, r.data FROM items i JOIN revisions r ON r.item = i.id AND r.rev = coalesce(i.live, i.latest) WHERE i.id = ?').bind(key).first(); if (!r) throw gone(); return { ...r, data: JSON.parse(r.data) }; }
/** Takes away or puts back. The maker reads the reason. Put back after reports, the same people cannot hide it again. */
export async function move(env, key, v) {
  const db = env.DB, now = Date.now(), s = oneOf(v.state, ['open', 'removed'], 'The state'), why = words(v.reason, 300), r = await db.prepare("SELECT i.title, i.owner, i.kind, r.data FROM items i LEFT JOIN revisions r ON r.item = i.id AND r.rev = i.live WHERE i.id = ? AND i.state != 'withdrawn'").bind(key).first(); if (!r) throw gone(); let back = [];
  if (s === 'open' && r.data) { const x = JSON.parse(r.data); back = findable(env, key, r.kind, await check(r.kind, r.kind === 'theme' ? { ...x, own: true } : x)); }
  await db.batch([db.prepare(`UPDATE items SET state = ?, why = ?, changed = ?${s === 'open' ? ", cleared = ?3, appeal = ''" : ", picked = 0, appeal = ''"} WHERE id = ?`).bind(s, s === 'open' ? '' : why, now, key), db.prepare("UPDATE reports SET status = 'done', contact = '' WHERE item = ?").bind(key), ...(s === 'removed' ? [db.prepare('DELETE FROM finds WHERE item = ?').bind(key)] : back), ...(s === 'removed' && v.strike === true ? [strike(db, r.owner, now)] : [])]);
  await badges(env, r.owner); return [s === 'removed' ? 'took away' : 'put back', key, why + (v.strike === true && s === 'removed' ? ' (strike)' : '')];
}
export async function pick(env, key, v) { const r = await env.DB.prepare("UPDATE items SET picked = ?, changed = ? WHERE id = ? AND kind = 'theme' AND state = 'open' AND live IS NOT NULL RETURNING owner, title").bind(v.picked ? 1 : 0, Date.now(), key).first(); if (!r) throw gone(); await badges(env, r.owner); return [v.picked ? 'picked' : 'no longer picked', key, r.title]; }
/** One line for each reported thing, whoever and however many reported it. */
export async function reports(env) {
  const l = await all(env.DB.prepare("SELECT p.id, p.item, p.rev, p.reason, p.text, p.contact, p.made, i.title, i.kind, i.state, i.owner, c.name maker FROM reports p JOIN items i ON i.id = p.item LEFT JOIN creators c ON c.id = i.owner WHERE p.status = 'new' ORDER BY i.state = 'held' DESC, p.made LIMIT 300")), by = new Map();
  for (const r of l) { const g = by.get(r.item) || { id: r.item, item: r.item, title: r.title, kind: r.kind, state: r.state, owner: r.owner, maker: r.maker, made: r.made, all: [] }; g.all.push({ reason: r.reason, text: r.text, contact: r.contact, made: r.made }); by.set(r.item, g); } return [...by.values()];
}
/** Nothing wrong with it: seen again if it was out of sight. */
export async function leave(env, key) { const r = await env.DB.prepare("UPDATE items SET cleared = ?1, state = CASE state WHEN 'held' THEN 'open' ELSE state END WHERE id = ?2 RETURNING title").bind(Date.now(), key).first(); if (!r) throw gone(); await env.DB.prepare("UPDATE reports SET status = 'done', contact = '' WHERE item = ?").bind(key).run(); return ['left as it is', key, r.title]; }
export const creators = (env, q) => all(env.DB.prepare("SELECT id, name, wants, badges, given, quiet, state, strikes, note, made, (SELECT count(*) FROM items i WHERE i.owner = c.id AND i.kind = 'theme' AND i.state = 'open' AND i.live IS NOT NULL) themes, (SELECT count(*) FROM items i WHERE i.owner = c.id AND i.kind = 'schedule' AND i.state = 'open' AND i.live IS NOT NULL) schedules, (SELECT count(*) FROM items i WHERE i.owner = c.id AND i.state = 'removed') removed FROM creators c WHERE (?1 = '' OR instr(lower(name || ' ' || wants || ' ' || id), lower(?1)) > 0) AND (?2 = '' OR state = ?2) ORDER BY changed DESC LIMIT 100").bind(q('query'), q('state')));
/** Blocking takes everything of that creator out of sight, letting them in again brings back what was hidden by it and nothing else. */
export async function change(env, key, v) {
  const db = env.DB, now = Date.now(), c = await db.prepare('SELECT * FROM creators WHERE id = ?').bind(key).first(), did = []; if (!c) throw gone(); const BLOCKED = 'Its creator can’t publish any more.';
  if (v.state !== undefined) { const s = oneOf(v.state, ['open', 'paused', 'blocked'], 'The state'); await db.prepare('UPDATE creators SET state = ?, strikes = CASE ? WHEN \'open\' THEN 0 ELSE strikes END, changed = ? WHERE id = ?').bind(s, s, now, key).run(); did.push({ open: 'let in', paused: 'paused', blocked: 'blocked' }[s]);
    if (s === 'blocked') await db.batch([db.prepare("DELETE FROM finds WHERE item IN (SELECT id FROM items WHERE owner = ? AND state IN ('open', 'held'))").bind(key), db.prepare("UPDATE revisions SET status = 'refused', reason = ? WHERE status = 'waiting' AND item IN (SELECT id FROM items WHERE owner = ?)").bind(BLOCKED, key), db.prepare("UPDATE items SET state = 'removed', why = ?, changed = ? WHERE owner = ? AND state IN ('open', 'held')").bind(BLOCKED, now, key)]);
    else if (c.state === 'blocked') for (const i of await all(db.prepare("SELECT id FROM items WHERE owner = ? AND state = 'removed' AND why = ?").bind(key, BLOCKED))) await move(env, i.id, { state: 'open' }); }
  if (v.name === '') { await db.prepare("UPDATE creators SET name = '', wants = '', plain = '', changed = ? WHERE id = ?").bind(now, key).run(); did.push('took the name away'); }
  if (Array.isArray(v.given)) { await db.prepare('UPDATE creators SET given = ? WHERE id = ?').bind(GIVEN.filter((g) => v.given.includes(g)).join(' '), key).run(); did.push('badges'); } if (typeof v.note === 'string') { await db.prepare('UPDATE creators SET note = ? WHERE id = ?').bind(words(v.note, 300), key).run(); did.push('note'); }
  if (!did.length) throw new Refuse(400, 'invalid', 'Nothing to change.'); await badges(env, key); return ['creator: ' + did.join(', '), key, c.name || c.wants];
}
