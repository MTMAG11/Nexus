// The store's copy keeps nothing readable in Chrome's storage: every value is sealed with AES-256-GCM before it is written and opened when it is read
// (the User Data Policy's FAQ asks for data "stored at rest using a strong encryption method"). The key is made on this computer, cannot be taken out
// through the browser's interfaces and lies in a database of the extension's own. It keeps the files from being read by themselves. It does not keep out
// somebody who can use this browser profile, and we say so. Nothing else in Nexus knows of this: chrome.storage.local answers as it always does.
// What cannot be opened is never taken for "nothing there": reading it fails, writing over it is refused, and no second key is made while something
// sealed with the first is kept. The student is told, and may set it aside: moved under another name, unchanged, never deleted (docs/security.md).
// The betas (NexusUtil.STORE is false) keep what they have as it is; their data moves by backup.
(function (root) {
  'use strict';
  const NAME = 'nexus-atrest', TABLE = 'key', C = root.crypto, te = new TextEncoder(), td = new TextDecoder();
  const b64 = (u8) => { let s = ''; for (let i = 0; i < u8.length; i += 32768) s += String.fromCharCode.apply(null, u8.subarray(i, i + 32768)); return btoa(s); };
  const un64 = (t) => { const s = atob(t), u8 = new Uint8Array(s.length); for (let i = 0; i < s.length; i++) u8[i] = s.charCodeAt(i); return u8; };

  const ASIDE = 'nx:aside:', sealed = (v) => !!v && typeof v === 'object' && Object.hasOwn(v, 'nxs');
  /** `why`: 'key' (it is gone), 'closed' (it cannot be reached just now) or 'damaged' (this record). The words are the same for all of them. */
  const trouble = (why) => Object.assign(new Error('Nexus couldn’t open some of what it saved in this browser. It didn’t change anything. Open Nexus in its own tab to see what you can do.'), { atrest: why });

  /** The key: made once, and only where nothing sealed is kept yet. Of two pages that start together, the first one's is kept and both use it. */
  async function ownKey(anySealed) {
    const db = await new Promise((done, fail) => { const r = root.indexedDB.open(NAME, 1); r.onupgradeneeded = () => r.result.createObjectStore(TABLE); r.onsuccess = () => done(r.result); r.onerror = r.onblocked = () => fail(trouble('closed')); }).catch(() => { throw trouble('closed'); });
    const act = (mode, work) => new Promise((done, fail) => { const t = db.transaction(TABLE, mode, { durability: 'strict' }), out = work(t.objectStore(TABLE)); t.oncomplete = () => done(out.result); t.onerror = t.onabort = () => fail(trouble('closed')); }), isKey = (k) => k instanceof root.CryptoKey, look = async () => { const k = await act('readonly', (s) => s.get(1)); return isKey(k) ? k : null; };
    try {
      const kept = await look(); if (kept) return kept;
      // Another page may have made one, and written with it, since the look above: so it is looked for once more before it is called gone.
      if (await anySealed()) { const now = await look(); if (now) return now; throw trouble('key'); }
      const fresh = await C.subtle.generateKey({ name: 'AES-GCM', length: 256 }, false, ['encrypt', 'decrypt']);
      await act('readwrite', (s) => { const r = s.get(1); r.onsuccess = () => { if (!isKey(r.result)) s.put(fresh, 1); }; return r; });
      const mine = await look(); if (!mine) throw trouble('closed'); return mine;
    } finally { db.close(); }
  }

  /** A storage area that seals. Everything asked of it is done in the order it was asked. */
  function wrap(area, getKey = ownKey) {
    let key = null, queue = Promise.resolve();
    const anySealed = async () => Object.values(await area.get(null)).some(sealed);
    const need = () => key || (key = Promise.resolve().then(() => getKey(anySealed)).catch((e) => { key = null; throw e && e.atrest ? e : trouble('closed'); }));      // asked again next time
    const inTurn = (work, cb) => { const p = queue.then(work); queue = p.then(() => {}, () => {}); if (typeof cb === 'function') { p.then(cb, () => cb()); return undefined; } return p; };
    async function seal(name, value) {
      const iv = C.getRandomValues(new Uint8Array(12)), box = new Uint8Array(await C.subtle.encrypt({ name: 'AES-GCM', iv, additionalData: te.encode(name) }, await need(), te.encode(JSON.stringify(value))));
      const all = new Uint8Array(12 + box.length); all.set(iv); all.set(box, 12); return { nxs: b64(all) };
    }
    const unlock = (k, name, all) => C.subtle.decrypt({ name: 'AES-GCM', iv: all.subarray(0, 12), additionalData: te.encode(name) }, k, all.subarray(12));
    async function openOne(name, v) {
      if (!sealed(v)) return v; const k = await need(); let all; try { all = un64(v.nxs); } catch (_) { throw trouble('damaged'); }
      let plain; try { plain = await unlock(k, name, all); } catch (_) {
        key = null; const now = await need(); try { plain = await unlock(now, name, all); } catch (_e) { throw trouble('damaged'); }      // a page left open may hold a key that is not the one in use any more
      }
      try { return JSON.parse(td.decode(plain)); } catch (_) { throw trouble('damaged'); }
    }
    async function read(keys) {
      const plain = keys && typeof keys === 'object' && !Array.isArray(keys), raw = await area.get(plain ? Object.keys(keys) : keys === undefined ? null : keys), out = plain ? { ...keys } : {};
      await Promise.all(Object.entries(raw).map(async ([n, v]) => { if (!n.startsWith(ASIDE)) out[n] = await openOne(n, v); })); return out;
    }
    /** { ok }, or why not and which records it is about. Changes nothing. */
    async function look() {
      const raw = Object.entries(await area.get(null)).filter(([, v]) => sealed(v)), names = [];
      try { if (raw.length) await need(); } catch (e) { return { ok: false, why: e.atrest, names: raw.map(([n]) => n) }; }
      for (const [n, v] of raw) try { await openOne(n, v); } catch (e) { if (e.atrest !== 'damaged') return { ok: false, why: e.atrest, names: raw.map(([x]) => x) }; names.push(n); }
      return names.length ? { ok: false, why: 'damaged', names } : { ok: true, why: '', names };
    }
    /** Moves what cannot be opened out of the way, as it is. `along(names)`: what else must go with it. The copies are read back before the originals go. */
    async function setAside(along) {
      const was = await look(); if (was.ok) return []; if (was.why === 'closed') throw trouble('closed');
      const names = [...new Set([...was.names, ...(along ? along(was.names) : [])])], raw = await area.get(names), at = Date.now(), copies = Object.fromEntries(Object.entries(raw).map(([n, v]) => [`${ASIDE}${at}:${n}`, { name: n, at, value: v }]));
      await area.set(copies); const back = await area.get(Object.keys(copies)); 
      if (Object.entries(copies).some(([n, v]) => !back[n] || back[n].name !== v.name || JSON.stringify(back[n].value) !== JSON.stringify(v.value))) { await area.remove(Object.keys(copies)); throw trouble('closed'); }
      await area.remove(Object.keys(raw)); key = null; return Object.keys(raw);
    }
    const sized = (n) => Math.round(n * 0.75);      // sealed text is a third longer; the budgets elsewhere are about what is in it
    return {
      get: (keys, cb) => (typeof keys === 'function' ? inTurn(() => read(null), keys) : inTurn(() => read(keys), cb)),
      set: (values, cb) => inTurn(async () => {
        const names = Object.keys(values).filter((n) => values[n] !== undefined), was = await read(names), out = {};      // one that cannot be opened stops here: nothing is written over it
        // Chrome says nothing of a value written again as it was. Sealed anew it would look changed, so it is left out.
        await Promise.all(names.map(async (n) => { if (!(n in was) || JSON.stringify(was[n]) !== JSON.stringify(values[n])) out[n] = await seal(n, values[n]); }));
        if (Object.keys(out).length) await area.set(out);
      }, cb),
      remove: (keys, cb) => inTurn(() => area.remove(keys), cb),
      clear: (cb) => inTurn(() => area.clear(), cb),
      getBytesInUse: (keys, cb) => inTurn(async () => sized(await area.getBytesInUse(keys === undefined ? null : keys)), cb),
      look: () => inTurn(look), setAside: (along) => inTurn(() => setAside(along)),
      setAccessLevel: (o) => area.setAccessLevel(o),
      get QUOTA_BYTES() { return area.QUOTA_BYTES; }, onChanged: area.onChanged,
    };
  }
  root.NexusAtRest = { wrap, look: async () => ({ ok: true, why: '', names: [] }), setAside: async () => [] };
  if (!root.NexusUtil.STORE || !root.location || !/^(chrome|safari-web)-extension:$/.test(root.location.protocol) || !root.chrome?.storage?.local) return;
  const local = wrap(root.chrome.storage.local); Object.defineProperty(root.chrome.storage, 'local', { configurable: true, enumerable: true, value: local }); Object.assign(root.NexusAtRest, { look: local.look, setAside: local.setAside });
  if (root.chrome.storage.local !== local) throw new Error('Nexus will not keep anything unsealed.');
})(globalThis);
