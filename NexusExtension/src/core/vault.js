// What proves who you are to the Nexus service: the account's token and key, and the feedback you sent with its receipts and answers. It is kept in a
// database of the extension's own, which only the extension's own pages and worker can open: a script on a Schoology page, this extension's included, has no
// way to it. It is in no backup and never leaves through a message. Every value is sealed with AES-256-GCM, in every build. The key is made here, cannot be
// taken out through the browser's interfaces and lies in the same database: it goes only when everything sealed with it goes (`clear`).
// What cannot be opened is never taken for "nothing there": reading it fails, and nothing is written over it.
// Earlier versions kept these beside the settings, or here unsealed: both are sealed the first time they are asked for.
(function (root) {
  'use strict';
  const NAME = 'nexus-vault', STORE = 'kept', KEY = ' key', C = root.crypto, te = new TextEncoder(), td = new TextDecoder();
  let opened = null, queue = Promise.resolve();
  const open = () => opened || (opened = new Promise((resolve, reject) => {
    const r = root.indexedDB.open(NAME, 1);
    r.onupgradeneeded = () => { r.result.createObjectStore(STORE); };
    r.onsuccess = () => { r.result.onversionchange = () => { r.result.close(); opened = null; }; r.result.onclose = () => { opened = null; }; resolve(r.result); };
    r.onerror = () => { opened = null; reject(new Error('The place for keys could not be opened.')); };
  }));
  async function act(mode, work) {
    const db = await open();
    return new Promise((resolve, reject) => { const t = db.transaction(STORE, mode, { durability: 'strict' }), q = work(t.objectStore(STORE)); t.oncomplete = () => resolve(q && q.result); t.onerror = t.onabort = () => reject(new Error('The key could not be kept.')); });
  }
  /** One after the other, also between two workers: what is read, changed and written back is one step. */
  const alone = (work) => {
    if (root.navigator && root.navigator.locks) return root.navigator.locks.request(NAME, work);
    const p = queue.then(work); queue = p.then(() => {}, () => {}); return p;
  };
  const sealed = (v) => !!v && typeof v === 'object' && v.sealed instanceof Uint8Array, damaged = () => new Error('Nexus couldn’t open what it kept about your feedback. Nothing was changed.');
  async function key(make) {
    const k = await act('readonly', (s) => s.get(KEY)); if (k) return k; if (!make) throw damaged();
    const all = await act('readonly', (s) => s.getAll()); if (all.some(sealed)) throw damaged();      // its key is gone: a second one would only hide that
    await act('readwrite', (s) => s.put(make, KEY)); return make;
  }
  const seal = async (name, v) => { const k = await key(await C.subtle.generateKey({ name: 'AES-GCM', length: 256 }, false, ['encrypt', 'decrypt'])), iv = C.getRandomValues(new Uint8Array(12)), box = new Uint8Array(await C.subtle.encrypt({ name: 'AES-GCM', iv, additionalData: te.encode(name) }, k, te.encode(JSON.stringify(v)))), all = new Uint8Array(12 + box.length); all.set(iv); all.set(box, 12); return { sealed: all }; };
  const unseal = async (name, v) => { const k = await key(); try { return JSON.parse(td.decode(await C.subtle.decrypt({ name: 'AES-GCM', iv: v.sealed.subarray(0, 12), additionalData: te.encode(name) }, k, v.sealed.subarray(12)))); } catch (_) { throw damaged(); } };
  const put = async (name, v) => { const box = await seal(name, v); await act('readwrite', (s) => s.put(box, name)); };
  /** Two lists of the same things: what only the older one has is added, nothing is replaced. */
  const both = (now, was) => (Array.isArray(now) && Array.isArray(was) ? [...now, ...was.filter((x) => x && !now.some((y) => y.id === x.id))] : now);
  /** `old`: the settings' storage, where earlier versions kept it. It goes from there only once it can be read here. */
  async function read(name, old) {
    const raw = await act('readonly', (s) => s.get(name)); let v = raw === undefined ? undefined : sealed(raw) ? await unseal(name, raw) : raw;
    const was = old ? (await old.get(name))[name] : undefined, all = v === undefined ? was : was === undefined ? v : both(v, was);
    if (all !== undefined && (!sealed(raw) || all !== v)) { await put(name, all); v = await unseal(name, await act('readonly', (s) => s.get(name))); }
    if (was !== undefined) await old.remove(name);
    return v;
  }
  const get = (name, old) => alone(() => read(name, old)), set = (name, v) => alone(() => put(name, v));
  /** Reads, changes and writes in one step. `change` gets what is there now and gives what shall be there. */
  const update = (name, change, old) => alone(async () => { const v = change(await read(name, old)); await put(name, v); return v; });
  const remove = (name) => alone(() => act('readwrite', (s) => s.delete(name))), clear = () => alone(() => act('readwrite', (s) => s.clear()));
  root.NexusVault = { get, set, update, remove, clear };
})(globalThis);
