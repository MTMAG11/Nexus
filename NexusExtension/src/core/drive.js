// The hidden folder that Google Drive gives each app. Nexus asks for that folder and nothing else: it cannot see one file of the student's. Which Google account
// it is has nothing to do with Schoology. Only the background worker uses this, and only after the student chose it. The apps' side: GoogleDrive.swift.
// A pass lasts an hour and is asked for again quietly; no lasting key of Google's is ever held here. Ending Nexus's access at Google is left to the student:
// Google deletes the folder with it, for all their devices. docs/device-ring.md, "Google".
(function (root) {
  'use strict';
  /** `GOOGLE` in core/util.js is the number of the owner's Google Cloud project. Empty until there is one: then Google Drive is on no screen. Another address only for tests, on this computer. */
  const CLIENT = (root.NexusUtil && root.NexusUtil.GOOGLE) || '', KEY = 'nx:google', SCOPE = 'https://www.googleapis.com/auth/drive.appdata', MAX = 40000000, LARGE = 5000000, FIELDS = 'id,name,md5Checksum,size,modifiedTime', X = root.NexusSealed, enc = new TextEncoder();
  const SCHOOL = 'Your school doesn’t let you use Nexus with this Google account. You can use a personal Google account or just this browser.', CLOSED = 'You didn’t finish signing in to Google. If Google said that your school blocks Nexus, use a personal account.';
  const SAY = { google: 'Google wants you to sign in again. Your changes are safe here until then.', school: SCHOOL, full: 'Your Google Drive is full. Nexus keeps your changes here and sends them when there’s room.', busy: 'Google Drive is busy right now. Your changes are safe here and it’ll try again.', offline: 'Google Drive couldn’t be reached. Your changes are safe here and it’ll try again.', large: 'That file is too large.' };
  class Trouble extends Error { constructor(code, message) { super(message || SAY[code]); this.code = code; } }
  const say = (code, message) => new Trouble(code, message), here = (t) => /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(t || '');
  /** What this browser uses, or null while Google Drive is not offered. */
  async function app(area) { if (root.NexusUtil && root.NexusUtil.STORE) return null; const t = (await area.get(KEY))[KEY]; return here(t) ? { client: 'test.apps.googleusercontent.com', signIn: t + '/auth', drive: t } : CLIENT ? { client: CLIENT, signIn: 'https://accounts.google.com/o/oauth2/v2/auth', drive: 'https://www.googleapis.com' } : null; }
  /** Opens Google's own page for it, or asks without one (`quiet`). { token, ends }. */
  async function signIn(a, { hint, quiet, scopes = [SCOPE], less } = {}) {
    const id = root.chrome.identity; if (!id) throw say('google'); const state = X.b64(X.bytes(32)), q = new URLSearchParams({ client_id: a.client, redirect_uri: id.getRedirectURL('google'), response_type: 'token', scope: scopes.join(' '), state, include_granted_scopes: 'false', prompt: quiet ? 'none' : hint ? 'consent' : 'consent select_account' }); if (hint) q.set('login_hint', hint);
    let back; try { back = await id.launchWebAuthFlow({ url: `${a.signIn}?${q}`, interactive: !quiet, ...(quiet ? { abortOnLoadForNonInteractive: true, timeoutMsForNonInteractive: 20000 } : {}) }); } catch (_) { throw quiet ? say(root.navigator && root.navigator.onLine === false ? 'offline' : 'google') : say('closed', CLOSED); }
    const v = new URLSearchParams(String(back || '').split('#')[1] || String(back || '').split('?')[1] || ''); if (v.get('state') !== state) throw say('closed', 'That answer did not belong to this sign-in. Try again.');
    const e = v.get('error'); if (e) throw /admin_policy|org_internal/.test(e) ? say('school') : quiet ? say('google') : say('closed', CLOSED); const token = v.get('access_token'); if (!token) throw say('closed', CLOSED);
    if (v.get('scope') && !scopes.every((x) => v.get('scope').split(' ').includes(x))) throw say('closed', less || 'Nexus needs its own folder in your Google Drive to sync. Leave that box checked, and try again.'); return { token, ends: Date.now() + (Number(v.get('expires_in')) || 3600) * 1000 };
  }
  /** Sealed bytes read before, by what Drive says is in them. Gone with the worker. */
  const held = new Map(); const hold = (k, d) => { if (d.length > 6000000) return; held.set(k, d); let n = 0; for (const x of held.values()) n += x.length; for (const k2 of held.keys()) { if (n <= 24000000) break; n -= held.get(k2).length; held.delete(k2); } };
  /** The folder as a place for core/ring.js and core/devices.js. `pass(old)` gives a pass that is not `old`. Of two files with one name the one changed last counts, and the others go when it is written next. */
  function place(a, pass) {
    let known = null; const E = encodeURIComponent;
    async function go(method, path, { headers = {}, body } = {}) {
      let token = await pass(null), renewed = false; for (let tries = 0; ;) {
        let r; try { r = await root.NexusService.ask(/^https?:/.test(path) ? path : a.drive + path, { method, headers: { ...headers, authorization: 'Bearer ' + token }, body, wait: 60000 }); } catch (_) { throw say('offline'); }
        if (r.status === 401) { if (renewed) throw say('google'); renewed = true; token = await pass(token); continue; }
        let why = ''; if (r.status === 403 || r.status === 429) { const e = ((await r.json().catch(() => null)) || {}).error || {}; why = `${(e.errors && e.errors[0] && e.errors[0].reason) || ''} ${e.status || ''}`; if (/storageQuota/.test(why)) throw say('full'); if (/insufficientPermissions/.test(why)) throw say('google'); if (r.status === 403 && !/limit/i.test(why)) throw say('school'); }
        if (r.status !== 429 && r.status !== 403 && r.status < 500) return r; if (++tries >= 4) throw say('busy'); const wait = Math.max(Number(r.headers.get('retry-after')) || 0, 2 ** (tries - 1) + Math.random()); if (wait > 30) throw say('busy'); await new Promise((d) => setTimeout(d, wait * api.unit));
      }
    }
    async function load() {
      const out = new Map(); let page = ''; for (let n = 0; n < 50; n++) {
        const r = await go('GET', `/drive/v3/files?spaces=appDataFolder&pageSize=1000&orderBy=${E('modifiedTime desc')}&fields=${E(`nextPageToken,files(${FIELDS})`)}${page ? '&pageToken=' + E(page) : ''}`), v = r.ok ? await r.json().catch(() => null) : null; if (!v || !Array.isArray(v.files)) throw say('busy');      // an answer that cannot be read is never an empty folder
        for (const f of v.files) out.set(f.name, [...(out.get(f.name) || []), f]); page = v.nextPageToken; if (!page) break; } for (const l of out.values()) l.sort((x, y) => (x.modifiedTime < y.modifiedTime ? 1 : x.modifiedTime > y.modifiedTime ? -1 : x.id < y.id ? 1 : -1)); return (known = out);
    }
    const entries = async (name) => (known || await load()).get(name) || [], sent = async (r) => { if (r.status === 404) return null; const v = r.ok ? await r.json().catch(() => null) : null; if (!v || !v.id) throw say('busy'); return v; }, tag = (f) => f.md5Checksum || f.modifiedTime || '';
    const at = {
      go, second: api.unit,
      async names() { return [...(await load()).keys()]; },
      async read(name) {
        const f = (await entries(name))[0] || (await load()).get(name)?.[0]; if (!f) return null; if (Number(f.size) > MAX) throw say('large'); const k = f.md5Checksum && `${a.drive} ${f.id} ${f.md5Checksum}`; if (k && held.has(k)) return held.get(k);
        const r = await go('GET', `/drive/v3/files/${E(f.id)}?alt=media`); if (r.status === 404) { known = null; return null; } if (!r.ok) throw say('busy'); const d = new Uint8Array(await r.arrayBuffer()); if (k && d.length === Number(f.size)) hold(k, d); return d;
      },
      async write(name, data) {
        if (!/^[A-Za-z0-9._-]{1,200}$/.test(name)) throw new Error('not a name'); const was = await entries(name), q = 'fields=' + E(FIELDS), json = { 'content-type': 'application/json; charset=UTF-8' }, plain = { 'content-type': 'application/octet-stream' };
        const large = async (method, path, about) => { const r = await go(method, `${path}?uploadType=resumable&${q}`, { headers: json, body: about }), to = r.ok && r.headers.get('location'); if (!to) return r.ok ? Promise.reject(say('busy')) : sent(r); if (new URL(to).origin !== new URL(a.drive).origin) throw say('busy'); return sent(await go('PUT', to, { headers: plain, body: data })); };
        let f = null; if (was[0]) { const p = `/upload/drive/v3/files/${E(was[0].id)}`; f = data.length > LARGE ? await large('PATCH', p, '{}') : await sent(await go('PATCH', `${p}?uploadType=media&${q}`, { headers: plain, body: data })); }
        if (!f) { const about = JSON.stringify({ name, parents: ['appDataFolder'] }); if (data.length > LARGE) f = await large('POST', '/upload/drive/v3/files', about); else { const cut = 'nexus-' + X.hex(X.bytes(16)), head = enc.encode(`--${cut}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n${about}\r\n--${cut}\r\nContent-Type: application/octet-stream\r\n\r\n`), end = enc.encode(`\r\n--${cut}--\r\n`), b = new Uint8Array(head.length + data.length + end.length); b.set(head); b.set(data, head.length); b.set(end, head.length + data.length); f = await sent(await go('POST', `/upload/drive/v3/files?uploadType=multipart&${q}`, { headers: { 'content-type': 'multipart/related; boundary=' + cut }, body: b })); } }
        if (!f) throw say('busy'); for (const x of was.slice(1)) if (x.id !== f.id) await go('DELETE', `/drive/v3/files/${E(x.id)}`).catch(() => {}); if (known) known.set(name, [f]); return tag(f);
      },
      async remove(name) { for (const f of await entries(name)) { const r = await go('DELETE', `/drive/v3/files/${E(f.id)}`); if (!r.ok && r.status !== 404) throw say('busy'); } if (known) known.delete(name); },
      async email() { try { const r = await go('GET', '/drive/v3/about?fields=' + E('user(emailAddress)')); return String(((await r.json()).user || {}).emailAddress || '').slice(0, 200); } catch (_) { return ''; } },
      /** One Schoology account's files, as core/devices.js asks for them. The list is the one the ring has just been looked at with. */
      under: (head) => ({ async list(mark) { const files = [...(known || await load())].filter(([n]) => n.startsWith(head)).map(([n, l]) => ({ name: n.slice(head.length), tag: tag(l[0]), size: Number(l[0].size) || 0 })).filter((f) => f.name.endsWith('.nexus-sync')), now = X.hex(await X.sha(enc.encode(files.map((f) => f.name + ' ' + f.tag).sort().join('\n')))); return mark && mark === now ? null : { mark: now, files }; }, read: (n) => at.read(head + n), write: (n, d) => at.write(head + n, d), remove: (n) => at.remove(head + n) }),
    }; return at;
  }
  const api = (root.NexusDrive = { CLIENT, KEY, SCOPE, SAY, unit: 1000, here, app, signIn, place, Trouble });
})(globalThis);
