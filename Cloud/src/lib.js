// What every part of the service uses: answers, refusals, random names, comparisons that take the same time, and limits that keep no address.
const te = new TextEncoder(), td = new TextDecoder();
export const DAY = 86400000;
export const today = (now = Date.now()) => new Date(now).toISOString().slice(0, 10);

/** Something the caller did that is not accepted. `message` is written for a student; `code` is for the program. */
export class Refuse extends Error { constructor(status, code, message, extra) { super(message); this.status = status; this.code = code; this.extra = extra; } }
const SAFE = { 'x-content-type-options': 'nosniff', 'referrer-policy': 'no-referrer' };
export const json = (v, status = 200, headers = {}) => new Response(JSON.stringify(v), { status, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store', ...SAFE, ...headers } });
export const empty = (status = 204, headers = {}) => new Response(null, { status, headers: { 'cache-control': 'no-store', ...SAFE, ...headers } });
export const answer = (e) => (e instanceof Refuse ? json({ error: { code: e.code, message: e.message, ...e.extra } }, e.status, e.status === 429 ? { 'retry-after': '60' } : {}) : null);

export const hex = (b) => [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, '0')).join('');
export const b64 = (b) => { let s = ''; for (const x of new Uint8Array(b)) s += String.fromCharCode(x); return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, ''); };
export const unb64 = (t) => Uint8Array.from(atob(String(t).replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0));
export const random = (n) => crypto.getRandomValues(new Uint8Array(n));
export const secret = () => b64(random(32));
export const id = (n = 8) => hex(random(n));
export const sha = async (v) => new Uint8Array(await crypto.subtle.digest('SHA-256', typeof v === 'string' ? te.encode(v) : v));
export const shaHex = async (v) => hex(await sha(v));
export async function hmac(key, text) { const k = await crypto.subtle.importKey('raw', te.encode(key), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']); return hex(await crypto.subtle.sign('HMAC', k, te.encode(text))); }
/** Compares hashes of both, so neither the length nor the first difference can be timed. */
export async function same(a, b) { const [x, y] = await Promise.all([sha(String(a)), sha(String(b))]); let d = 0; for (let i = 0; i < 32; i++) d |= x[i] ^ y[i]; return d === 0; }

/** Two hashes, compared without a pause in between, so nothing changes while it is done. */
export const alike = (a, b) => { if (typeof a !== 'string' || typeof b !== 'string' || a.length !== b.length) return false; let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0; };
const here = (env) => !env.STAGE || env.STAGE === 'local';
/** The time. The tests on this computer can start a service that is some days ahead; nothing else can. */
export const clock = (env) => Date.now() + (env.STAGE === 'local' && Number(env.AHEAD) || 0);

/** The body, never more than `max` bytes of it, whatever the header claims. */
export async function body(request, max) {
  if (Number(request.headers.get('content-length')) > max) throw new Refuse(413, 'too-large', 'That is too large to send.');
  const parts = []; let n = 0; if (!request.body) return new Uint8Array(0);
  for await (const p of request.body) { n += p.byteLength; if (n > max) throw new Refuse(413, 'too-large', 'That is too large to send.'); parts.push(p); }
  const out = new Uint8Array(n); let at = 0; for (const p of parts) { out.set(p, at); at += p.byteLength; } return out;
}
export async function readJSON(request, max = 64_000) {
  if (!/^application\/json\b/i.test(request.headers.get('content-type') || '')) throw new Refuse(415, 'not-json', 'This was not sent the way Nexus sends it.');
  const b = await body(request, max); let v; try { v = JSON.parse(td.decode(b)); } catch { throw new Refuse(400, 'not-json', 'This could not be read.'); }
  if (!v || typeof v !== 'object' || Array.isArray(v)) throw new Refuse(400, 'not-json', 'This could not be read.'); return v;
}
/** Text from outside: no control characters, no marks that turn the direction of writing around, trimmed. */
export const words = (s, max, lines = false) => (typeof s === 'string' ? s : '').normalize('NFC').replace(lines ? /[\u0000-\u0009\u000b-\u001f\u007f\u200e\u200f\u202a-\u202e\u2066-\u2069]/g : /[\u0000-\u001f\u007f\u200e\u200f\u202a-\u202e\u2066-\u2069]+/g, lines ? '' : ' ').trim().slice(0, max);
export const oneOf = (v, list, what) => { if (!list.includes(v)) throw new Refuse(400, 'invalid', `${what} is not one Nexus knows.`); return v; };

const pepper = (env) => { if (env.PEPPER) return env.PEPPER; if (!here(env)) throw new Error('PEPPER is not set'); return 'local'; };
/** One connection at home or one school. With IPv6 a single one has more addresses than could be counted, so its network counts. */
export const network = (ip) => { if (!ip.includes(':')) return ip; const [a, b] = ip.toLowerCase().split('::'), x = a ? a.split(':') : [], y = b ? b.split(':') : []; return [...x, ...(b === undefined ? [] : Array(Math.max(0, 8 - x.length - y.length)).fill('0')), ...y].slice(0, 4).map((p) => p.replace(/^0+(?=.)/, '')).join(':'); };
/** Who is asking, for one day only: it cannot be turned back into an address, and tomorrow it is another. */
export const source = async (request, env, now = Date.now()) => (await hmac(pepper(env), today(now) + '|' + network(request.headers.get('cf-connecting-ip') || 'none'))).slice(0, 24);
/** The neighborhood of that connection, for one day and as unreadable: whoever has many addresses usually has them side by side. */
export const around = async (request, env, now = Date.now()) => { const ip = request.headers.get('cf-connecting-ip') || 'none', n = network(ip); return (await hmac(pepper(env), today(now) + '|around|' + n.split(ip.includes(':') ? ':' : '.').slice(0, 3).join('.'))).slice(0, 24); };
/** The name under which somebody's published things are kept. It does not say which account it is. */
export const owner = async (env, account) => (await hmac(pepper(env), 'owner|' + account)).slice(0, 24);
/** Counts, and refuses above `max` a day. */
export async function limit(env, what, key, max, message = 'That is a lot for one day. Please try again tomorrow.', now = Date.now(), by = 1) {
  const r = by > max ? null : await env.DB.prepare('INSERT INTO limits (day, what, key, n) VALUES (?1, ?2, ?3, ?5) ON CONFLICT (day, what, key) DO UPDATE SET n = n + ?5 WHERE n + ?5 <= ?4 RETURNING n').bind(today(now), what, key, max, by).first();
  if (!r) throw new Refuse(429, 'too-many', message);
}
export async function quick(env, binding, key) { const b = env[binding]; if (!b && !here(env)) throw new Error(binding + ' is not set'); if (b && !(await b.limit({ key })).success) throw new Refuse(429, 'too-fast', 'Too many requests at once. Nexus will try again shortly.'); }
/** Daily sums without anybody's name. `sample`: counts one in so many, that many at a time, so that counting does not become the largest cost. */
export async function count(env, name, n = 1, sample = 1) {
  if (sample > 1 && random(1)[0] >= 256 / sample) return;
  try { await env.DB.prepare('INSERT INTO metrics (day, name, n) VALUES (?1, ?2, ?3) ON CONFLICT (day, name) DO UPDATE SET n = n + ?3').bind(today(), name, n * sample).run(); } catch { /* a count is never worth a failure */ }
}
/** A fault of ours: where, and the first line of what the program said. Never the request, an address or a name. */
export async function fault(env, where, e) {
  const text = words(String((e && e.message) || e).split('\n')[0].replace(/https?:\S+/g, '…').replace(/[A-Za-z0-9_-]{16,}/g, '…'), 200); console.error(JSON.stringify({ where, text }));
  try { await env.DB.prepare('INSERT INTO faults (day, place, text, n, last) VALUES (?1, ?2, ?3, 1, ?4) ON CONFLICT (day, place, text) DO UPDATE SET n = n + 1, last = ?4').bind(today(), where, text, Date.now()).run(); } catch { /* the log above has it */ }
}
