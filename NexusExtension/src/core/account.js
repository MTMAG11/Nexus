// The optional Nexus account: no name, no address, no password. One recovery code, which only the student has, and devices that let each other in.
(function (root) {
  'use strict';
  const X = root.NexusSealed, V = root.NexusService, KEY = 'nx:account', enc = new TextEncoder(), dec = new TextDecoder(), NONE = 'That code is not complete. Copy all of it.';
  const call = (a, path, o = {}) => V.call(a.base, path, { token: a.token, ...o });
  const kept = (base, r, master) => ({ base, id: r.account, device: r.device, token: r.token, turned: Date.now(), master: X.b64(master), since: Date.now() });
  /** How old a device's key may get before it is changed. The service takes none older than thirty days. */
  const TURN = 7 * 86400000, old = (a, now = Date.now()) => !(now - (a.turned || 0) < TURN);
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
  async function join(text, device, base) {
    const l = X.readLink(text); if (!l) throw new Error(NONE); if (l.base !== base) throw new Error('That code belongs to another service than the one this Nexus uses.'); const r = await V.call(l.base, '/v1/links/take', { method: 'POST', body: { account: l.account, link: l.link, secret: l.secret, device } }), master = await X.unwrap(l.key, r.wrap, 'link');
    if (!master) throw new Error(NONE); return { account: kept(l.base, r, master) };
  }
  /** A new recovery code. The one before it opens nothing from then on. When the answer gets lost it is asked once more, and if it is still not sure, `unsure` says to keep both. */
  async function renew(a) {
    const code = X.bytes(32), k = await X.recovery(code), body = { find: k.find, proof: k.proof, wrap: await X.wrap(k.wrap, X.unb64(a.master), 'wrap') }, go = () => call(a, '/v1/account/recovery', { method: 'PUT', body }); let unsure = false;
    try { await go(); } catch (e) { if (e.status && e.status < 500) throw e; try { await go(); } catch (f) { if (f.status && f.status < 500) throw f; unsure = true; } } return { code: await X.keyText(code), unsure };
  }
  const read = async (text) => { const code = await X.readKey(text); if (!code) throw new Error('That code has a mistake in it. Check it letter by letter.'); return X.recovery(code); };
  /** Shows the service that whoever sits here has the recovery code. For ten minutes this device may then do what a signed-in device alone may not. */
  const prove = async (a, text) => call(a, '/v1/account/prove', { method: 'POST', body: { proof: (await read(text)).proof } });
  /** This device's next key. It is kept before it is used, and the one before it holds until then. */
  const turn = async (a, now = Date.now()) => ({ ...a, token: (await call(a, '/v1/account/token', { method: 'POST' })).token, turned: now });
  /** Another key for the whole account, under the same recovery code; every other device is out. `keep` is called with it before the service knows, so that a lost answer loses nothing. */
  async function rekey(a, text, keep) {
    const k = await read(text), master = X.bytes(32), { epoch } = await show(a), next = { master: X.b64(master), epoch: epoch + 1 }; await keep({ ...a, next });
    const r = await call(a, '/v1/account/keys', { method: 'POST', body: { proof: k.proof, wrap: await X.wrap(k.wrap, master, 'wrap') } }); return settled({ ...a, next }, r.epoch);
  }
  const settled = ({ next, ...a }, epoch) => (next && next.epoch === epoch ? { ...a, master: next.master } : a), show = (a) => call(a, '/v1/account');
  /** After a change of keys whose answer did not arrive: which of the two it is. */
  const settle = async (a) => settled(a, (await show(a)).epoch);
  /** Which Schoology accounts are kept here, so another device can offer them. Sealed: the service cannot read it. */
  async function vault(a, add) {
    for (let i = 0; i < 4; i++) {
      const r = await call(a, '/v1/account/vault'); let v = { v: 1, schools: [] }; if (r.vault) { const o = await X.unwrap(X.unb64(a.master), r.vault, 'vault'); if (!o) throw new Error('What this account keeps could not be opened here.'); v = JSON.parse(dec.decode(o)); }
      const schools = (Array.isArray(v.schools) ? v.schools : []).filter((s) => s && typeof s.host === 'string' && /^\d{1,20}$/.test(String(s.userId))); if (!add || schools.some((s) => s.host === add.host && String(s.userId) === add.userId)) return schools;
      schools.push({ host: add.host, userId: add.userId }); try { await call(a, '/v1/account/vault', { method: 'PUT', body: { vault: await X.wrap(X.unb64(a.master), enc.encode(JSON.stringify({ ...v, v: 1, schools })), 'vault'), version: r.version } }); return schools; } catch (e) { if (e.code !== 'changed' && e.status !== 409 && e.status !== 412) throw e; }
    }
    throw new Error('Another device is changing the account. Try again.');
  }
  root.NexusAccount = { KEY, call, make, recover, link, join, renew, prove, turn, old, rekey, settle, vault, show, drop: (a, id) => call(a, '/v1/account/devices/' + id, { method: 'DELETE' }), rename: (a, id, name) => call(a, '/v1/account/devices/' + id, { method: 'PATCH', body: { name } }), erase: (a) => call(a, '/v1/account', { method: 'DELETE', headers: { 'x-nexus-confirm': 'delete' } }) };
})(globalThis);
