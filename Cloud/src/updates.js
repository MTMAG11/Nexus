// What a program asks once a day: is there a newer version, is there a notice, is something switched off. The question says which product and nothing about the student.
import { Refuse, count, json, today, DAY } from './lib.js';
export const CHANNELS = ['stable', 'beta'], UPDATED = ['desk', 'windows', 'android'];
/** Parts that this copy of the service does not have at all (CLOSED in wrangler.jsonc). No switch in the dashboard opens them. */
export const closed = (env) => (env.CLOSED || '').split(' ').filter(Boolean);
export const switches = async (env) => Object.fromEntries((await env.DB.prepare('SELECT name, value FROM flags').all()).results.map((f) => [f.name, !!f.value && !closed(env).includes(f.name)]));
const off = () => new Refuse(503, 'closed', 'This part of the Nexus service is switched off at the moment. Nexus itself keeps working.');
export async function open(env, name) { if (closed(env).includes(name)) throw off(); const f = await env.DB.prepare('SELECT value FROM flags WHERE name = ?').bind(name).first(); if (!f || !f.value) throw off(); }
export async function status(env) {
  const now = Date.now(), n = (await env.DB.prepare("SELECT id, level, title, text, products, ends FROM notices WHERE status = 'live' AND starts <= ? AND ends > ? ORDER BY starts DESC LIMIT 5").bind(now, now).all()).results;
  return json({ service: 'ok', notices: n.map((x) => ({ ...x, products: x.products.split(' ').filter(Boolean) })), open: await switches(env) }, 200, { 'cache-control': 'public, max-age=300' });
}
/** The newest version that is out, signed on the owner's Mac: a program believes the signature, not this service. `rollout`: the program draws a number from 0 to 99 once and keeps it to itself;
 *  it takes the version when its number is below. `before`: the newest that is for everybody, while `latest` goes to a part only. `held`: builds that were taken back, so that a program that has one can say so. */
export async function updates(env, product, channel) {
  if (!UPDATED.includes(product) || !CHANNELS.includes(channel)) throw new Refuse(404, 'not-there', 'There are no updates for that.');
  const l = (await env.DB.prepare("SELECT channel, build, version, manifest, signature, rollout, status FROM releases WHERE product = ?1 AND (channel = 'stable' OR channel = ?2) AND status IN ('live', 'pulled') ORDER BY build DESC LIMIT 40").bind(product, channel).all()).results, live = l.find((r) => r.status === 'live'), whole = l.find((r) => r.status === 'live' && r.rollout === 100), as = (r) => ({ build: r.build, version: r.version, manifest: r.manifest, signature: r.signature, rollout: r.rollout });
  return json({ product, channel, latest: live ? as(live) : null, ...(whole && whole !== live ? { before: as(whole) } : {}), held: l.filter((r) => r.status === 'pulled').map((r) => r.build) }, 200, { 'cache-control': 'public, max-age=900' });
}
/** Once a day: what is no longer needed goes. */
export async function tidy(env, now = Date.now()) {
  const old = (days) => now - days * DAY, day = (days) => today(old(days));
  await env.DB.batch([env.DB.prepare('DELETE FROM limits WHERE day < ?').bind(day(1)), env.DB.prepare('DELETE FROM metrics WHERE day < ?').bind(day(400)), env.DB.prepare('DELETE FROM faults WHERE day < ?').bind(day(90)),
    env.DB.prepare('DELETE FROM sessions WHERE ends < ?').bind(now), env.DB.prepare('DELETE FROM challenges WHERE ends < ?').bind(now), env.DB.prepare('DELETE FROM audit WHERE at < ?').bind(old(400)),
    // The way to reach somebody goes before ninety days are over, whatever became of the report. This runs once a day, so a day early. Ninety days after it was dealt with, feedback loses its pictures. Where it came from (a code, to stop abuse) is forgotten after thirty days, and spam goes after thirty.
    env.DB.prepare("DELETE FROM feedback_files WHERE feedback IN (SELECT id FROM feedback WHERE status IN ('done', 'declined', 'spam') AND changed < ?)").bind(old(90)), env.DB.prepare("UPDATE feedback SET contact = '' WHERE made < ? AND contact != ''").bind(old(89)), env.DB.prepare("UPDATE feedback SET source = '' WHERE made < ? AND source != ''").bind(old(30)),
    // Whatever became of it: pictures stay half a year at most, words a year after they were dealt with and two years in all.
    env.DB.prepare('DELETE FROM feedback_files WHERE feedback IN (SELECT id FROM feedback WHERE made < ?)').bind(old(180)), env.DB.prepare("DELETE FROM feedback WHERE (status IN ('done', 'declined') AND changed < ?) OR made < ?").bind(old(365), old(730)), env.DB.prepare("DELETE FROM reports WHERE status = 'done' AND made < ?").bind(old(365)),
    env.DB.prepare("DELETE FROM feedback WHERE status = 'spam' AND changed < ?").bind(old(30)), env.DB.prepare("DELETE FROM items WHERE state = 'withdrawn' AND changed < ?").bind(old(30)), env.DB.prepare('UPDATE reports SET source = id WHERE made < ? AND source != id').bind(old(90)), env.DB.prepare("UPDATE reports SET contact = '' WHERE made < ? AND contact != ''").bind(old(89)),
    // Of an entry only what others see and what is being looked at is needed; what was refused or replaced goes after ninety days, and a pass nobody ever published anything with after half a year, so that its name is free again.
    env.DB.prepare("DELETE FROM revisions WHERE made < ? AND status IN ('replaced', 'refused', 'approved') AND rev != (SELECT latest FROM items WHERE id = item) AND rev IS NOT (SELECT live FROM items WHERE id = item)").bind(old(90)), env.DB.prepare("DELETE FROM items WHERE live IS NULL AND changed < ? AND NOT EXISTS (SELECT 1 FROM revisions WHERE item = items.id AND status = 'waiting')").bind(old(180)),
    env.DB.prepare("DELETE FROM items WHERE kind = 'schedule' AND until != '' AND until < ?").bind(day(400)), env.DB.prepare("DELETE FROM creators WHERE changed < ? AND state = 'open' AND NOT EXISTS (SELECT 1 FROM items WHERE owner = creators.id)").bind(old(180)),
    // What stood behind a report that is gone stands alone, and no note or picture stays without its report.
    env.DB.prepare("UPDATE feedback SET lead = '' WHERE lead != '' AND lead NOT IN (SELECT id FROM feedback)"), env.DB.prepare('DELETE FROM feedback_files WHERE feedback NOT IN (SELECT id FROM feedback)'), env.DB.prepare('DELETE FROM notes WHERE feedback NOT IN (SELECT id FROM feedback)')]);
  await count(env, 'daily cleaning');
}
