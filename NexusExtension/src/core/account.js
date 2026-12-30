// The optional Nexus account: no name, no address, no password. One recovery code, which only the student has, and devices that let each other in.
(function (root) {
  'use strict';
  const X = root.NexusSealed, V = root.NexusService, KEY = 'nx:account', enc = new TextEncoder(), dec = new TextDecoder(), NONE = 'That code is not complete. Copy all of it.';
  const call = (a, path, o = {}) => V.call(a.base, path, { token: a.token, ...o });
  const kept = (base, r, master) => ({ base, id: r.account, device: r.device, token: r.token, master: X.b64(master), since: Date.now() });
  /** Makes an account. The code is shown to the student and kept nowhere. */
  async function make(base, device) {
    const code = X.bytes(32), master = X.bytes(32), k = await X.recovery(code), r = await V.call(base, '/v1/accounts', { method: 'POST', body: { find: k.find, proof: k.proof, wrap: await X.wrap(k.wrap, master, 'wrap'), device } });
    return { account: kept(base, r, master), code: await X.keyText(code) };
  }
  async function recover(base, text, device) {
    const code = await X.readKey(text); if (!code) throw new Error('That code has a mistake in it. Check it letter by letter.'); const k = await X.recovery(code), r = await V.call(base, '/v1/recover', { method: 'POST', body: { find: k.find, proof: k.proof, device } }), master = await X.unwrap(k.wrap, r.wrap, 'wrap');
    if (!master) throw new Error('The account answered, but its key could not be opened with this code.'); return { account: kept(base, r, master) };
  }
  /** A code that lets one more device in, for ten minutes and once. */
  async function link(a) { const key = X.bytes(32), r = await call(a, '/v1/account/links', { method: 'POST', body: { wrap: await X.wrap(key, X.unb64(a.master), 'link') } }); return { text: X.linkText({ account: r.account, link: r.link, secret: r.secret, key, base: a.base }), ends: r.ends || Date.now() + 600000 }; }
  async function join(text, device) {
    const l = X.readLink(text); if (!l) throw new Error(NONE); const r = await V.call(l.base, '/v1/links/take', { method: 'POST', body: { account: l.account, link: l.link, secret: l.secret, device } }), master = await X.unwrap(l.key, r.wrap, 'link');
    if (!master) throw new Error(NONE); return { account: kept(l.base, r, master) };
  }
  /** A new recovery code. The one before it opens nothing from then on. */
  async function renew(a) { const code = X.bytes(32), k = await X.recovery(code); await call(a, '/v1/account/recovery', { method: 'PUT', body: { find: k.find, proof: k.proof, wrap: await X.wrap(k.wrap, X.unb64(a.master), 'wrap') } }); return X.keyText(code); }
  /** Which Schoology accounts are kept here, so another device can offer them. Sealed: the service cannot read it. */
  async function vault(a, add) {
    for (let i = 0; i < 4; i++) {
      const r = await call(a, '/v1/account/vault'); let v = { v: 1, schools: [] }; if (r.vault) { const o = await X.unwrap(X.unb64(a.master), r.vault, 'vault'); if (!o) throw new Error('What this account keeps could not be opened here.'); v = JSON.parse(dec.decode(o)); }
      const schools = (Array.isArray(v.schools) ? v.schools : []).filter((s) => s && typeof s.host === 'string' && /^\d{1,20}$/.test(String(s.userId))); if (!add || schools.some((s) => s.host === add.host && String(s.userId) === add.userId)) return schools;
      schools.push({ host: add.host, userId: add.userId }); try { await call(a, '/v1/account/vault', { method: 'PUT', body: { vault: await X.wrap(X.unb64(a.master), enc.encode(JSON.stringify({ ...v, v: 1, schools })), 'vault'), version: r.version } }); return schools; } catch (e) { if (e.code !== 'changed' && e.status !== 409 && e.status !== 412) throw e; }
    }
    throw new Error('Another device is changing the account. Try again.');
  }
  root.NexusAccount = { KEY, call, make, recover, link, join, renew, vault, show: (a) => call(a, '/v1/account'), drop: (a, id) => call(a, '/v1/account/devices/' + id, { method: 'DELETE' }), rename: (a, id, name) => call(a, '/v1/account/devices/' + id, { method: 'PATCH', body: { name } }), erase: (a) => call(a, '/v1/account', { method: 'DELETE', headers: { 'x-nexus-confirm': 'delete' } }) };
})(globalThis);
