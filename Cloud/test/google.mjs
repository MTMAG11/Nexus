// As much of Google as Nexus uses, on this computer: signing in, passes that run out, and the hidden folder of Drive with its habits (two files of one name, pages, sums,
// uploads in two steps, limits). Nothing of Google's is asked. Used by ring.test.mjs, drive.mjs and the apps' tests.
// node Cloud/test/google.mjs 8899   keeps it running, for trying the apps (NEXUS_GOOGLE=http://127.0.0.1:8899).
import { createServer } from 'node:http'; import { createHash, randomBytes } from 'node:crypto'; import { pathToFileURL } from 'node:url';
const SCOPE = 'https://www.googleapis.com/auth/drive.appdata', id = () => randomBytes(12).toString('hex');
export function google({ base = 'http://google.test', page = 1000, life = 3600 } = {}) {
  const people = new Map(), codes = new Map(), passes = new Map(), lasting = new Map(), uploads = new Map(), calls = []; let clock = 0;
  const g = { base, calls, as: 'student@example.org', school: false, fail: null, people, folder: (who = g.as) => { if (!people.has(who)) people.set(who, new Map()); return people.get(who); }, names: (who) => [...g.folder(who).values()].map((f) => f.name).sort(), empty: (who) => g.folder(who).clear(), expire: () => passes.clear(), disconnect: () => { passes.clear(); lasting.clear(); g.folder().clear(); }, put(name, data, who) { const f = { id: id(), name, data: Buffer.from(data), at: ++clock }; g.folder(who).set(f.id, f); return f; }, get: (name, who) => [...g.folder(who).values()].filter((f) => f.name === name).sort((a, b) => b.at - a.at)[0] };
  const say = (status, v, h = {}) => new Response(v === undefined ? null : JSON.stringify(v), { status, headers: { 'content-type': 'application/json', ...h } }), err = (code, reason, h) => say(code, { error: { code, errors: [{ reason }], status: reason } }, h);
  const show = (f) => ({ id: f.id, name: f.name, size: String(f.data.length), md5Checksum: createHash('md5').update(f.data).digest('hex'), modifiedTime: new Date(1.8e12 + f.at).toISOString() }), pass = (who) => { const t = id(); passes.set(t, { who, ends: Date.now() + life * 1000 }); return t; };
  g.fetch = async (u, o = {}) => {
    const q = new Request(u, { ...o, signal: undefined, redirect: 'manual', ...(o.body ? { duplex: 'half' } : {}) }), url = new URL(q.url), p = url.pathname, s = url.searchParams, m = q.method, body = Buffer.from(await q.arrayBuffer()); calls.push(`${m} ${p}`);
    if (g.fail) { const r = await g.fail(m, p, url, body); if (r === 'cut') throw new TypeError('cut'); if (r) return r.status ? err(r.status, r.reason || '', r.headers) : r; }
    if (p === '/auth') {
      const back = new URL(s.get('redirect_uri')), out = new URLSearchParams(), who = g.picks || s.get('login_hint') || g.as;   /* picks: the student chose another account than was offered */ if (s.get('scope') !== SCOPE) return say(400, { error: 'invalid_scope' }); out.set('state', s.get('state') || '');
      if (g.school) out.set('error', 'admin_policy_enforced'); else if (g.refuse) out.set('error', 'access_denied');
      else if (s.get('response_type') === 'token') { if (s.get('prompt') === 'none' && g.out) out.set('error', 'login_required'); else { out.set('access_token', pass(who)); out.set('expires_in', String(life)); out.set('scope', SCOPE); } }
      else { const c = id(); codes.set(c, { who, proof: s.get('code_challenge'), redirect: back.href, client: s.get('client_id') }); out.set('code', c); }
      return new Response(null, { status: 302, headers: { location: s.get('redirect_uri') + (s.get('response_type') === 'token' ? '#' : '?') + out } });
    }
    if (p === '/token') {
      const f = new URLSearchParams(body.toString()); if (f.get('grant_type') === 'refresh_token') { const who = lasting.get(f.get('refresh_token')); return who ? say(200, { access_token: pass(who), expires_in: life, scope: SCOPE }) : say(400, g.school ? { error: 'invalid_grant', error_subtype: 'admin_policy_enforced' } : { error: 'invalid_grant' }); }
      const c = codes.get(f.get('code')); codes.delete(f.get('code')); if (!c || createHash('sha256').update(f.get('code_verifier') || '').digest('base64url') !== c.proof || c.redirect !== new URL(f.get('redirect_uri')).href) return say(400, { error: 'invalid_grant' });
      const r = id(); lasting.set(r, c.who); return say(200, { access_token: pass(c.who), refresh_token: r, expires_in: life, scope: SCOPE });
    }
    if (p === '/revoke') { const t = new URLSearchParams(body.toString()).get('token') || s.get('token'); lasting.delete(t); passes.delete(t); return say(200, {}); }
    const a = passes.get((q.headers.get('authorization') || '').replace('Bearer ', '')); if (!a || a.ends < Date.now()) return err(401, 'authError'); const files = g.folder(a.who);
    if (p === '/drive/v3/about') return say(200, { user: { emailAddress: a.who } });
    if (p === '/drive/v3/files' && m === 'GET') { if (s.get('spaces') !== 'appDataFolder') return err(403, 'insufficientPermissions'); const all = [...files.values()].sort((x, y) => y.at - x.at), n = Number(s.get('pageToken') || 0), size = Math.min(page, Number(s.get('pageSize')) || 100); return say(200, { files: all.slice(n, n + size).map(show), ...(n + size < all.length ? { nextPageToken: String(n + size) } : {}) }); }
    const up = /^\/upload\/drive\/v3\/files(?:\/([^/]+))?$/.exec(p), one = /^\/drive\/v3\/files\/([^/]+)$/.exec(p);
    const keep = (f, data) => { if (f.id && !files.has(f.id)) return err(404, 'notFound'); const x = files.get(f.id) || { id: id(), name: f.name }; x.data = data; x.at = ++clock; files.set(x.id, x); return say(200, show(x)); };
    if (up) {
      if (up[1] && !files.has(up[1])) return err(404, 'notFound'); if (s.get('upload_id')) { const w = uploads.get(s.get('upload_id')); uploads.delete(s.get('upload_id')); return w ? keep(w, body) : err(404, 'notFound'); }
      const kind = s.get('uploadType'); if (kind === 'media' && m === 'PATCH') return keep({ id: up[1] }, body);
      if (kind === 'resumable') { const n = id(), w = m === 'PATCH' ? { id: up[1] } : JSON.parse(body); if (m === 'POST' && w.parents?.[0] !== 'appDataFolder') return err(403, 'insufficientPermissions'); uploads.set(n, w); return say(200, {}, { location: `${url.origin}${p}?uploadType=resumable&upload_id=${n}` }); }
      const cut = /boundary=(.+)$/.exec(q.headers.get('content-type'))?.[1]; if (kind !== 'multipart' || !cut) return err(400, 'badRequest'); const t = body.toString('latin1'), parts = t.split('--' + cut).slice(1, -1).map((x) => x.slice(x.indexOf('\r\n\r\n') + 4, -2)), w = JSON.parse(Buffer.from(parts[0], 'latin1')); if (w.parents?.[0] !== 'appDataFolder') return err(403, 'insufficientPermissions'); return keep({ name: w.name }, Buffer.from(parts[1], 'latin1'));
    }
    if (one) { const f = files.get(one[1]); if (!f) return err(404, 'notFound'); if (m === 'DELETE') { files.delete(f.id); return new Response(null, { status: 204 }); } if (m === 'GET' && s.get('alt') === 'media') return new Response(f.data); return say(200, show(f)); }
    return err(404, 'notFound');
  };
  g.listen = (port = 0) => new Promise((ok) => { const s = createServer(async (req, res) => { const b = []; for await (const x of req) b.push(x); if (req.headers.origin) { res.setHeader('access-control-allow-origin', req.headers.origin); res.setHeader('access-control-expose-headers', 'location'); if (req.method === 'OPTIONS') { res.writeHead(204, { 'access-control-allow-methods': 'GET, POST, PUT, PATCH, DELETE', 'access-control-allow-headers': req.headers['access-control-request-headers'] || '' }); return res.end(); } }   /* a browser asks first, as with Google */
    try { const r = await g.fetch(g.base + req.url, { method: req.method, headers: Object.fromEntries(Object.entries(req.headers).filter(([k]) => !['host', 'connection', 'content-length', 'transfer-encoding', 'expect'].includes(k))), body: b.length && !['GET', 'HEAD'].includes(req.method) ? Buffer.concat(b) : undefined }); const d = Buffer.from(await r.arrayBuffer()); res.writeHead(r.status, { ...Object.fromEntries(r.headers), ...(r.status === 204 ? {} : { 'content-length': d.length }) }); res.end(d); } catch (_) { req.socket.destroy(); } }); s.listen(port, '127.0.0.1', () => { g.base = `http://127.0.0.1:${s.address().port}`; ok({ ...g, base: g.base, stop: () => new Promise((d) => { s.close(d); s.closeAllConnections(); }) }); }); });
  return g;
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) { const g = google(), s = await g.listen(Number(process.argv[2]) || 8899); console.log('Google, as far as Nexus needs it: ' + s.base); }
