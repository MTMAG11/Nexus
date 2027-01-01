// How the service is: its own counts, and what Cloudflare itself counted.
import { today, DAY } from './lib.js'; import { CLOSED, REACH } from './inbox.js'; import { collect } from './analytics.js';
/** The free plan, as Cloudflare's documentation had it on 2026-12-31 (docs/cloudflare.md). They count for the whole Cloudflare account. */
export const FREE = { requests: 100_000, read: 5_000_000, written: 100_000, store: 500_000_000 };
export async function health(env) {
  const db = env.DB, now = Date.now(), days = [today(now), today(now - DAY)], [m, faults, flag, clean] = await db.batch([db.prepare("SELECT name, sum(n) n FROM metrics WHERE day IN (?, ?) GROUP BY name").bind(...days), db.prepare('SELECT coalesce(sum(n), 0) n FROM faults WHERE last >= ?').bind(now - DAY), db.prepare("SELECT value FROM flags WHERE name = 'feedback'"), db.prepare("SELECT max(day) day, (SELECT min(made) FROM keys) since FROM metrics WHERE name = 'daily cleaning'")]);
  const n = Object.fromEntries(m.results.map((x) => [x.name, x.n])), size = m.meta.size_after || 0, last = clean.results[0].day, young = !last && now - clean.results[0].since < 2 * DAY; let answers = null; if (env.API) answers = await env.API.fetch('https://service/v1/health', { signal: AbortSignal.timeout(4000) }).then((r) => r.ok, () => false);
  const line = (what, ok, says) => ({ what, ok, says });
  return { size, checks: [...(answers === null ? [] : [line('The public service', answers, answers ? 'Answers' : 'Does not answer')]), line('Feedback', !!(flag.results[0] || {}).value, (flag.results[0] || {}).value ? 'Open' : 'Switched off: nobody can send any'), line('Faults in 24 hours', !faults.results[0].n, faults.results[0].n ? `${faults.results[0].n} written down` : 'None'),
    line('Failed answers since yesterday', !(n.failed > 0), n.failed ? `${n.failed}` : 'None'), line('Daily cleaning', young || last === days[0] || last === days[1], last ? 'Last on ' + last : young ? 'First one is due' : 'Has not run yet'), line('Database', size < FREE.store * .8, `${Math.round(size / FREE.store * 100)}% of 500 MB`), line('Refused sign-ins since yesterday', (n['refused sign-ins'] || 0) < 10, String(n['refused sign-ins'] || 0))] };
}
export async function overview(env) {
  const db = env.DB, now = Date.now(), week = now - 7 * DAY, [states, bugs, urgent, fresh, kinds, days, latest, answer] = await db.batch([db.prepare("SELECT status, count(*) n FROM feedback WHERE lead = '' GROUP BY status"), db.prepare(`SELECT count(*) n FROM feedback WHERE lead = '' AND kind = 'bug' AND status NOT IN ${CLOSED}`), db.prepare(`SELECT count(*) n FROM feedback WHERE lead = '' AND priority = 3 AND status NOT IN ${CLOSED}`),
    db.prepare("SELECT count(*) n FROM feedback WHERE made >= ? AND status != 'spam'").bind(week), db.prepare(`SELECT kind, count(*) n FROM feedback WHERE lead = '' AND status NOT IN ${CLOSED} GROUP BY kind`), db.prepare("SELECT date(made / 1000, 'unixepoch') day, kind, count(*) n FROM feedback WHERE made >= ? AND status != 'spam' GROUP BY day, kind").bind(Date.parse(today(now - 29 * DAY))),
    db.prepare(`SELECT id, made, kind, area, product, version, channel, substr(text, 1, 160) text, status, priority, (SELECT count(*) FROM feedback d WHERE d.lead = f.id) again FROM feedback f WHERE lead = '' AND status NOT IN ${CLOSED} ORDER BY priority DESC, made DESC LIMIT 8`), db.prepare(`SELECT count(*) n FROM feedback WHERE lead = '' AND contact != '' AND made > ${now - REACH} AND reply = '' AND status NOT IN ${CLOSED}`)]);
  const o = (r, k) => Object.fromEntries(r.results.map((x) => [x[k], x.n])); return { feedback: o(states, 'status'), kinds: o(kinds, 'kind'), bugs: bugs.results[0].n, urgent: urgent.results[0].n, week: fresh.results[0].n, answer: answer.results[0].n, days: days.results, next: latest.results, today: today(now), stage: env.STAGE || 'local', health: (await health(env)).checks };
}
/** Today's use as Cloudflare itself counted it, out of what analytics.js collected. */
async function cloudflare(env) {
  if (!env.STATS) return { set: false }; const { cloudflare: c } = await collect(env); if (c.error) return { set: true, error: 'Cloudflare could not be asked just now.' };
  return { set: true, requests: 0, read: 0, written: 0, ...Object.fromEntries((await env.DB.prepare("SELECT name, n FROM stats WHERE source = 'cloudflare' AND day = ?").bind(today()).all()).results.map((x) => [x.name, x.n])) };
}
export async function service(env) {
  const db = env.DB, from = today(Date.now() - 29 * DAY), [m, pictures, faults, h, c] = [...(await db.batch([db.prepare('SELECT day, name, n FROM metrics WHERE day >= ? ORDER BY day').bind(from), db.prepare('SELECT count(*) files, coalesce(sum(length(data)), 0) bytes FROM feedback_files'), db.prepare('SELECT day, place, text, n, last FROM faults ORDER BY last DESC LIMIT 100')])), await health(env), await cloudflare(env)];
  return { metrics: m.results, pictures: pictures.results[0], faults: faults.results, checks: h.checks, size: h.size, free: FREE, cloudflare: c, today: today() };
}
