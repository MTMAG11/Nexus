// How Nexus does over time, in sums by the day only. Four sources, never mixed: Cloudflare's own counts, its Web Analytics of the website, the Chrome Web Store, and what the owner typed in.
// Nothing here comes out of the extension: it sends no statistics. A number that a source did not give is missing, not zero.
import { Refuse, today, words, DAY } from './lib.js'; import { CLOSED } from './inbox.js';
export const HAND = ['users', 'installs', 'uninstalls', 'rating', 'ratings'], STORE = ['users', 'users-7d', 'installs', 'installs-7d', 'uninstalls', 'impressions', 'page-views'], BEGUN = '2026-12-01';
/** The first whole day on which visits are counted properly. Until 2027-01-02, 10:26 UTC the website did not say where a click came from, so every page opened inside it passed for a visit too. Those days stay as they were counted and are shown apart. */
export const VISITS_FROM = '2027-01-03';
const KEPT = 32, back = (n) => today(Date.now() - n * DAY), clean = (d) => String(d).slice(0, 10);
const put = (db, rows) => rows.map(([d, s, n, v]) => db.prepare('INSERT INTO stats VALUES (?1, ?2, ?3, ?4) ON CONFLICT DO UPDATE SET n = ?4 WHERE n != ?4').bind(d, s, n, v));

/** Cloudflare's numbers through the binding that reads this account's statistics and nothing else. No token exists for it. */
const sql = async (env, query, params) => (await env.STATS.query({ query, params })).data;
async function cloudflare(env, start) {
  const p = { start }, [w, rows, size] = await Promise.all([sql(env, 'SELECT toDate(timestamp) AS day, status, COUNT(*) AS n FROM events.workersInvocations WHERE timestamp >= $start GROUP BY day, status ORDER BY day LIMIT 1000', p),
    sql(env, 'SELECT toDate(timestamp) AS day, SUM(rowsRead) AS r, SUM(rowsWritten) AS w FROM events.d1BackendRequest WHERE timestamp >= $start GROUP BY day ORDER BY day LIMIT 100', p), sql(env, 'SELECT toDate(timestamp) AS day, databaseId AS id, MAX(databaseSizeBytes) AS b FROM states.d1Storage WHERE timestamp >= $start GROUP BY day, id ORDER BY day LIMIT 1000', p)]);
  const out = {}, add = (d, n, v) => { const x = out[clean(d)] ||= { requests: 0, errors: 0, read: 0, written: 0 }; x[n] = (x[n] || 0) + Number(v); };
  // Somebody who closes the page before the answer is there is no mistake of the service.
  for (const x of w) { add(x.day, 'requests', x.n); if (!['success', 'clientDisconnected', 'responseStreamDisconnected'].includes(x.status)) add(x.day, 'errors', x.n); } for (const x of rows) { add(x.day, 'read', x.r); add(x.day, 'written', x.w); } for (const x of size) add(x.day, 'bytes', x.b);
  return out;
}
async function website(env, start) {
  if (!env.SITE_HOST) return null; const p = { start, host: env.SITE_HOST }, where = 'FROM events.rumPageloadEvents WHERE timestamp >= $start AND bot = 0 AND requestHost = $host', out = {};
  // A visit, as Cloudflare counts it: a page opened from elsewhere, not from another page of the site. Nobody is recognized again.
  for (const [n, q] of [['views', ''], ['visits', ' AND refererHost != $host']]) for (const x of await sql(env, `SELECT toDate(timestamp) AS day, COUNT(*) AS n ${where}${q} GROUP BY day ORDER BY day LIMIT 100`, p)) (out[clean(x.day)] ||= { views: 0, visits: 0 })[n] = Number(x.n);
  return out;
}
/** The pages opened most and where visitors came from. Only sums, and only as far back as Cloudflare keeps them. */
async function top(env, start) {
  const host = env.SITE_HOST, get = (what, q, start) => sql(env, `SELECT ${what} AS name, COUNT(*) AS n FROM events.rumPageloadEvents WHERE timestamp >= $start AND bot = 0 AND requestHost = $host${q} GROUP BY name ORDER BY n DESC LIMIT 6`, { start, host }).then((l) => l.map((x) => [words(x.name, 80), Number(x.n)]));
  const [pages, from] = await Promise.all([get('requestPath', '', start), get('refererHost', ' AND refererHost != $host', [start, VISITS_FROM + 'T00:00:00Z'].sort().pop())]); return { pages, from };
}

const b64 = (x) => btoa(typeof x === 'string' ? x : String.fromCharCode(...new Uint8Array(x))).replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_');
const refused = (r) => new Error('The Chrome Web Store ' + ({ 400: 'did not understand the question (400).', 401: 'did not accept the key (401).', 403: 'refused (403): its API is off in the Google project, or the service account is not in the Developer Dashboard.', 404: 'does not know this publisher or extension (404).' }[r.status] || `did not answer properly (${r.status}).`));
/** The store's own numbers, with a service account of the owner's that is asked only to read. STORE_KEY and STORE_PUBLISHER are secrets; no answer and no error repeats them. */
export async function store(env, from, go = fetch) {
  if (!storeOn(env)) return null; let k, key; const t = Math.floor(Date.now() / 1000);
  try { k = JSON.parse(env.STORE_KEY); key = await crypto.subtle.importKey('pkcs8', Uint8Array.from(atob(k.private_key.replace(/-----[^-]+-----|\s/g, '')), (c) => c.charCodeAt(0)), { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']); } catch { throw new Error('The Chrome Web Store key cannot be read. Put the whole JSON file in again.'); }
  const head = `${b64('{"alg":"RS256","typ":"JWT"}')}.${b64(JSON.stringify({ iss: k.client_email, scope: 'https://www.googleapis.com/auth/chromewebstore.readonly', aud: 'https://oauth2.googleapis.com/token', iat: t, exp: t + 600 }))}`, jwt = `${head}.${b64(await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(head)))}`;
  const a = await go('https://oauth2.googleapis.com/token', { method: 'POST', body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: jwt }), signal: AbortSignal.timeout(8000) }); if (!a.ok) throw new Error('Google did not accept the service account.');
  const { access_token } = await a.json(), out = {}, item = `https://chromewebstore.googleapis.com/v2/publishers/${encodeURIComponent(env.STORE_PUBLISHER.trim())}/items/${env.STORE_ITEM}`, ask = async (what, q) => { const r = await go(`${item}:${what}?${q}`, { headers: { authorization: 'Bearer ' + access_token }, signal: AbortSignal.timeout(8000) }); if (!r.ok) throw refused(r); return r.json(); };
  let page = '';
  for (let i = 0; i < 5; i++) {
    const [y, m, d] = from.split('-').map(Number), v = await ask('queryMetrics', new URLSearchParams([...STORE.map((x) => ['metrics', x]), ['timeSpec.firstDate.year', y], ['timeSpec.firstDate.month', m], ['timeSpec.firstDate.day', d], ['pageSize', 1000], ...(page ? [['pageToken', page]] : [])]));
    for (const x of v.metricRows || []) { const day = [x.date.year, x.date.month, x.date.day].map((z, n) => String(z).padStart(n ? 2 : 4, '0')).join('-'); for (const y of x.metricValues || []) if (STORE.includes(y.metric) && y.value !== undefined) (out[day] ||= {})[y.metric] = Number(y.value); } if (!(page = v.nextPageToken || '')) break;
  }
  // Of the reviews only how many there are and their stars: no names and no words. More than 1000 are not added up, because half an average is none.
  const stars = []; page = ''; for (let i = 0; i < 5; i++) { const v = await ask('fetchReviews', new URLSearchParams([['pageSize', 200], ...(page ? [['pageToken', page]] : [])])); for (const x of v.reviews || []) if (x.rating >= 1 && x.rating <= 5) stars.push(x.rating); if (!(page = v.nextPageToken || '')) break; }
  if (!page) { const d = out[today()] ||= {}; d.reviews = stars.length; if (stars.length) d.stars = Math.round((stars.reduce((x, n) => x + n, 0) / stars.length) * 100) / 100; }
  return out;
}
const storeOn = (env) => !!(env.STORE_KEY && env.STORE_ITEM && env.STORE_PUBLISHER);

/** Asks each source for the days that are not here yet, and the last three again: a day is not over when it is first counted. One source that fails keeps nothing from the others. */
export async function collect(env, go = fetch) {
  const db = env.DB, last = Object.fromEntries((await db.prepare("SELECT source, max(day) day FROM stats WHERE source NOT IN ('hand', 'seen') AND name NOT IN ('reviews', 'stars') GROUP BY source").all()).results.map((x) => [x.source, x.day])), state = {};
  for (const [name, on, ask] of [['cloudflare', !!env.STATS, (d) => cloudflare(env, d + 'T00:00:00Z')], ['web', !!(env.STATS && env.SITE_HOST), (d) => website(env, d + 'T00:00:00Z')], ['store', storeOn(env), (d) => store(env, d, go)]]) {
    state[name] = { on }; if (!on) continue; const far = name === 'store' ? 400 : KEPT - 1, since = last[name] ? new Date(Date.parse(last[name]) - 2 * DAY).toISOString().slice(0, 10) : '', from = [since, back(far), BEGUN].sort().pop();
    try { const days = await ask(from), rows = Object.entries(days || {}).flatMap(([d, v]) => Object.entries(v).filter(([, n]) => Number.isFinite(n)).map(([n, x]) => [d, name, n, x])); for (let i = 0; i < rows.length; i += 90) await db.batch(put(db, rows.slice(i, i + 90))); state[name].days = Object.keys(days || {}).length; await db.batch(put(db, [[today(), 'seen', name, Date.now()]])); }
    catch (e) { state[name].error = /^(Google|The Chrome Web Store) /.test(e.message) ? e.message : 'It did not answer just now.'; }
  }
  return state;
}
/** Everything the page shows. `days`: how far back; as many days before that go along, to compare with. 0: all there is. */
export async function analytics(env, days) {
  const n = [7, 30, 90, 365].includes(days) ? days : 0, from = n ? back(2 * n - 1) : BEGUN, db = env.DB, start = n ? back(n - 1) : from, state = await collect(env);
  const [stats, feedback, open, parts, first, seen] = await db.batch([db.prepare('SELECT day, source, name, n FROM stats WHERE day >= ? AND source != \'seen\' ORDER BY day').bind(from), db.prepare("SELECT date(made / 1000, 'unixepoch') day, kind, count(*) n FROM feedback WHERE made >= ? AND status != 'spam' GROUP BY day, kind").bind(Date.parse(from)), db.prepare(`SELECT count(*) n, min(made) oldest FROM feedback WHERE lead = '' AND status NOT IN ${CLOSED}`),
    db.prepare("SELECT area, count(*) n FROM feedback WHERE made >= ? AND status != 'spam' GROUP BY area ORDER BY n DESC LIMIT 6").bind(Date.parse(start)), db.prepare("SELECT min(day) day FROM (SELECT min(day) day FROM stats WHERE source != 'seen' UNION ALL SELECT date(min(made) / 1000, 'unixepoch') FROM feedback)"), db.prepare("SELECT name, max(n) at FROM stats WHERE source = 'seen' GROUP BY name")]);
  for (const x of seen.results) if (state[x.name]) state[x.name].at = x.at;      // when it last answered, also if it does not now
  const kept = start > back(KEPT - 1) ? start : back(KEPT - 1), web = state.web.on && !state.web.error ? await top(env, kept + 'T00:00:00Z').catch(() => null) : null;
  return { days: n, today: today(), start: n ? start : first.results[0].day || today(), first: first.results[0].day, stats: stats.results, feedback: feedback.results, open: open.results[0], parts: parts.results, web, webSince: kept, visitsFrom: VISITS_FROM, state };
}
/** Numbers the owner read elsewhere. They keep their own name and never pass for the store's. An empty field takes a number away. */
export async function byHand(env, v) {
  const day = String(v.day); if (!/^\d{4}-\d\d-\d\d$/.test(day) || !(Date.parse(day) <= Date.now() + DAY) || day < '2026-01-01' || clean(new Date(Date.parse(day)).toISOString()) !== day) throw new Refuse(400, 'invalid', 'Choose the day the numbers are from.');
  const go = []; for (const k of HAND) { if (!(k in v)) continue; if (v[k] === '' || v[k] === null) { go.push(env.DB.prepare("DELETE FROM stats WHERE day = ? AND source = 'hand' AND name = ?").bind(day, k)); continue; } const n = Number(v[k]); if (!Number.isFinite(n) || n < 0 || n > 1e9 || (k === 'rating' ? n > 5 : !Number.isInteger(n))) throw new Refuse(400, 'invalid', k === 'rating' ? 'A rating is between 0 and 5.' : 'Whole numbers only.'); go.push(...put(env.DB, [[day, 'hand', k, n]])); }
  if (!go.length) throw new Refuse(400, 'invalid', 'No number was given.'); await env.DB.batch(go); return day;
}
