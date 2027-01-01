// The Nexus service: feedback, themes and school days others shared, and the optional account. Nothing is asked of it before the student does
// something that needs it, and never anything from Schoology. docs/cloudflare.md says what runs there, docs/accounts.md what it can see.
(function (root) {
  'use strict';
  /** Where it is. Empty until the owner opens it to the public: everything that needs it is then not shown at all. */
  const BASE = '', KEY = 'nx:service';
  /** Where feedback goes when the student presses Send. Nothing else is asked of it, and nothing before that. The store's manifest allows exactly this address. */
  const FEEDBACK = 'https://nexus-api.nexusdesk-dev.workers.dev';
  const usable = (v) => { try { const u = new URL(v); return (u.protocol === 'https:' || /^(localhost|127\.0\.0\.1)$/.test(u.hostname)) && !u.search && !u.hash && !u.username ? (u.origin + u.pathname).replace(/\/+$/, '') : ''; } catch (_) { return ''; } };
  /** A test address entered in Settings comes before the built-in one. */
  const base = async (area) => (root.NexusUtil && root.NexusUtil.STORE ? '' : usable((await area.get(KEY))[KEY] || '')) || usable(BASE);
  const feedback = async (area) => (await base(area)) || usable(FEEDBACK);
  class Refused extends Error { constructor(status, code, message, again) { super(message); this.status = status; this.code = code; this.again = again; } }
  const SAY = { away: 'This computer is offline.', offline: 'Couldn’t reach Nexus. Some school wifi blocks it, so try a different network or try later.', busy: 'Nexus is busy right now. You didn’t lose anything, just try again later.' };
  /** The one place that asks anything: no cookies, no address of the page, no following to another place. core/drive.js asks through it too. */
  const ask = (url, { method = 'GET', headers, body, wait = 25000 } = {}) => root.fetch(url, { method, headers, body, credentials: 'omit', redirect: 'error', cache: 'no-store', referrerPolicy: 'no-referrer', signal: AbortSignal.timeout(wait) });
  async function call(at, path, { method = 'GET', token, body, raw, headers = {}, basic, wait = 25000 } = {}) {
    const h = { ...headers }; if (token) h.authorization = 'Bearer ' + token; if (basic) h.authorization = basic; if (body !== undefined && !raw) h['content-type'] = 'application/json'; let r;
    try { r = await ask(at + path, { method, headers: h, body: body === undefined ? undefined : raw ? body : JSON.stringify(body), wait }); } catch (_) { throw new Refused(0, 'offline', root.navigator && root.navigator.onLine === false ? SAY.away : SAY.offline); }
    if (raw) { if (r.ok || r.status === 304 || r.status === 404 || r.status === 412) return r; }
    const v = raw && r.ok ? null : await r.json().catch(() => null); // A page instead of an answer: a filter on the way put it there, whatever it says about itself.
    if (!raw && v === null && r.status !== 204 && r.status !== 205 && r.status !== 429 && r.status < 500) throw new Refused(0, 'offline', SAY.offline); if (r.ok) return v;
    const e = v && v.error, message = e && typeof e.message === 'string' ? e.message.slice(0, 300) : r.status === 429 || r.status >= 500 ? SAY.busy : 'The Nexus service did not accept this.';
    throw new Refused(r.status, e && typeof e.code === 'string' ? e.code : 'refused', message, Number(r.headers.get('retry-after')) || 0);
  }
  root.NexusService = { BASE, FEEDBACK, KEY, usable, base, feedback, ask, call, Refused };
})(globalThis);
