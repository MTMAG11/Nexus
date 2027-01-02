// Community lives beside feedback in one Cloudflare account, and the free plan counts requests and database rows for the whole account: past the day's number everything stops, also for
// somebody who only wants to report a problem. So Community has a database of its own (room and load) and a part of the day's numbers. Used up, it rests until tomorrow and the rest goes on.
import { Refuse, random, today, DAY } from './lib.js';
/** Of 100,000 requests, 5,000,000 rows read and 100,000 written a day (docs/cloudflare.md), and of the 500 MB one database may hold. */
export const SHARE = { asked: 40_000, read: 2_000_000, written: 40_000, store: 300_000_000 };
const share = (env, k) => Number(env['COMMUNITY_MAX_' + k.toUpperCase()]) || SHARE[k];
class Statement {
  constructor(s, t) { this.s = s; this.t = t; }
  bind(...a) { return new Statement(this.s.bind(...a), this.t); }
  async all() { const r = await this.s.all(); add(this.t, r); return r; }
  run() { return this.all(); }
  async first(k) { const r = (await this.all()).results[0]; return r === undefined ? null : k ? r[k] : r; }
}
const add = (t, r) => { t.read += (r.meta && r.meta.rows_read) || 0; t.written += (r.meta && r.meta.rows_written) || 0; };
/** The same database, counting what it does. */
export const metered = (db, t) => ({ prepare: (q) => new Statement(db.prepare(q), t), batch: async (l) => { const r = await db.batch(l.map((x) => x.s)); for (const x of r) add(t, x); return r; } });
export const spent = async (db) => (await db.prepare('SELECT asked, read, written FROM spent WHERE day = ?').bind(today()).first()) || { asked: 0, read: 0, written: 0 };
let known = { day: '', at: 0, over: 0 };
/** How much of its part is used, 1 being all of it. Asked at most every half minute in each place. */
async function used(env) {
  const now = Date.now(), day = today(now); if (env.STAGE !== 'local' && known.day === day && now - known.at < 30_000) return known.over;
  const s = await spent(env.COMMUNITY); known = { day, at: now, over: Math.max(...['asked', 'read', 'written'].map((k) => s[k] / share(env, k))) }; return known.over;
}
/** Runs `go` with Community's own database. `own`: somebody takes their things back or reports something, which still works for a while after the rest stopped. */
export async function apart(env, ctx, own, go) {
  const over = await used(env); if (over >= (own ? 1.5 : 1)) { const e = new Refuse(503, 'resting', 'Community had a very busy day and rests until tomorrow. Everything you already have keeps working.'); e.wait = Math.ceil((DAY - (Date.now() % DAY)) / 1000) + 60 * (random(1)[0] % 60); throw e; }
  const t = { read: 1, written: 0 };
  // Most requests only look: one in ten of those writes down ten times what it used.
  try { return await go({ ...env, DB: metered(env.COMMUNITY, t) }); } finally { const few = env.STAGE === 'local' || t.written || t.read > 500 ? 1 : 10; if (few === 1 || random(1)[0] < 25) ctx.waitUntil(env.COMMUNITY.prepare('INSERT INTO spent (day, asked, read, written) VALUES (?1, ?2, ?3, ?4) ON CONFLICT (day) DO UPDATE SET asked = asked + ?2, read = read + ?3, written = written + ?4').bind(today(), few, t.read * few, t.written * few + 1).run().catch(() => {})); }
}
export const room = (env, size) => size < share(env, 'store');
