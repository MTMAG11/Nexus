// The store's copy keeps nothing readable in Chrome's storage: every value is sealed with AES-256-GCM before it is written and opened when it is read
// (the User Data Policy's FAQ asks for data "stored at rest using a strong encryption method"). The key is made on this computer, cannot be taken out
// through the browser's interfaces and lies in a database of the extension's own. It keeps the files from being read by themselves. It does not keep out
// somebody who can use this browser profile, and we say so. Nothing else in Nexus knows of this: chrome.storage.local answers as it always does.
// The betas (NexusUtil.STORE is false) keep what they have as it is; their data moves by backup.
(function (root) {
  'use strict';
  const NAME = 'nexus-atrest', TABLE = 'key', C = root.crypto, te = new TextEncoder(), td = new TextDecoder();
  const b64 = (u8) => { let s = ''; for (let i = 0; i < u8.length; i += 32768) s += String.fromCharCode.apply(null, u8.subarray(i, i + 32768)); return btoa(s); };
  const un64 = (t) => { const s = atob(t), u8 = new Uint8Array(s.length); for (let i = 0; i < s.length; i++) u8[i] = s.charCodeAt(i); return u8; };

  /** The key: made once. Of two pages that start together, the first one's is kept and both use it. */
  async function ownKey() {
    const db = await new Promise((done, fail) => { const r = root.indexedDB.open(NAME, 1); r.onupgradeneeded = () => r.result.createObjectStore(TABLE); r.onsuccess = () => done(r.result); r.onerror = r.onblocked = () => fail(r.error || new Error('blocked')); });
    const act = (mode, work) => new Promise((done, fail) => { const t = db.transaction(TABLE, mode), out = work(t.objectStore(TABLE)); t.oncomplete = () => done(out.result); t.onerror = t.onabort = () => fail(t.error || new Error('stopped')); });
    try {
      const kept = await act('readonly', (s) => s.get(1)); if (kept) return kept;
      const fresh = await C.subtle.generateKey({ name: 'AES-GCM', length: 256 }, false, ['encrypt', 'decrypt']);
      await act('readwrite', (s) => { const r = s.get(1); r.onsuccess = () => { if (!r.result) s.put(fresh, 1); }; return r; });
      return await act('readonly', (s) => s.get(1));
    } finally { db.close(); }
  }

  /** A storage area that seals. Everything asked of it is done in the order it was asked. */
  function wrap(area, getKey = ownKey) {
    let key = null, queue = Promise.resolve();
    const need = () => key || (key = getKey().catch((e) => { key = null; throw new Error('What Nexus keeps could not be opened (' + (e && e.message) + ').'); }));      // asked again next time, never taken for "empty"
    const inTurn = (work, cb) => { const p = queue.then(work); queue = p.then(() => {}, () => {}); if (typeof cb === 'function') { p.then(cb, () => cb()); return undefined; } return p; };
    const sealed = (v) => !!v && typeof v === 'object' && typeof v.nxs === 'string';
    async function seal(name, value) {
      const iv = C.getRandomValues(new Uint8Array(12)), box = new Uint8Array(await C.subtle.encrypt({ name: 'AES-GCM', iv, additionalData: te.encode(name) }, await need(), te.encode(JSON.stringify(value))));
      const all = new Uint8Array(12 + box.length); all.set(iv); all.set(box, 12); return { nxs: b64(all) };
    }
    async function openOne(name, v) {
      if (!sealed(v)) return v; const k = await need(), all = un64(v.nxs);
      let plain; try { plain = await C.subtle.decrypt({ name: 'AES-GCM', iv: all.subarray(0, 12), additionalData: te.encode(name) }, k, all.subarray(12)); } catch (_) { return undefined; }      // damaged: as if it were not there
      return JSON.parse(td.decode(plain));
    }
    async function read(keys) {
      const plain = keys && typeof keys === 'object' && !Array.isArray(keys), raw = await area.get(plain ? Object.keys(keys) : keys === undefined ? null : keys), out = plain ? { ...keys } : {};
      await Promise.all(Object.entries(raw).map(async ([n, v]) => { const x = await openOne(n, v); if (x !== undefined) out[n] = x; })); return out;
    }
    const sized = (n) => Math.round(n * 0.75);      // sealed text is a third longer; the budgets elsewhere are about what is in it
    return {
      get: (keys, cb) => (typeof keys === 'function' ? inTurn(() => read(null), keys) : inTurn(() => read(keys), cb)),
      set: (values, cb) => inTurn(async () => {
        const names = Object.keys(values).filter((n) => values[n] !== undefined), was = await read(names), out = {};
        // Chrome says nothing of a value written again as it was. Sealed anew it would look changed, so it is left out.
        await Promise.all(names.map(async (n) => { if (!(n in was) || JSON.stringify(was[n]) !== JSON.stringify(values[n])) out[n] = await seal(n, values[n]); }));
        if (Object.keys(out).length) await area.set(out);
      }, cb),
      remove: (keys, cb) => inTurn(() => area.remove(keys), cb),
      clear: (cb) => inTurn(() => area.clear(), cb),
      getBytesInUse: (keys, cb) => inTurn(async () => sized(await area.getBytesInUse(keys === undefined ? null : keys)), cb),
      setAccessLevel: (o) => area.setAccessLevel(o),
      get QUOTA_BYTES() { return area.QUOTA_BYTES; }, onChanged: area.onChanged,
    };
  }
  root.NexusAtRest = { wrap };
  if (!root.NexusUtil.STORE || !root.location || !/^(chrome|safari-web)-extension:$/.test(root.location.protocol) || !root.chrome?.storage?.local) return;
  const local = wrap(root.chrome.storage.local); Object.defineProperty(root.chrome.storage, 'local', { configurable: true, enumerable: true, value: local });
  if (root.chrome.storage.local !== local) throw new Error('Nexus will not keep anything unsealed.');
})(globalThis);
