// What proves who you are to the Nexus service: the account's token and key, and the receipts of feedback. It is kept in a database of the extension's
// own, which only the extension's own pages and worker can open: a script on a Schoology page, this extension's included, has no way to it. It is
// in no backup and never leaves through a message. Earlier versions kept it beside the settings; it is moved the first time it is asked for.
(function (root) {
  'use strict';
  const NAME = 'nexus-vault', STORE = 'kept';
  let opened = null;
  const open = () => opened || (opened = new Promise((resolve, reject) => {
    const r = root.indexedDB.open(NAME, 1);
    r.onupgradeneeded = () => { r.result.createObjectStore(STORE); };
    r.onsuccess = () => { r.result.onversionchange = () => { r.result.close(); opened = null; }; r.result.onclose = () => { opened = null; }; resolve(r.result); };
    r.onerror = () => { opened = null; reject(new Error('The place for keys could not be opened.')); };
  }));
  async function act(mode, work) {
    const db = await open();
    return new Promise((resolve, reject) => { const t = db.transaction(STORE, mode), q = work(t.objectStore(STORE)); t.oncomplete = () => resolve(q.result); t.onerror = t.onabort = () => reject(new Error('The key could not be kept.')); });
  }
  const set = (key, value) => act('readwrite', (s) => s.put(value, key));
  const remove = (key) => act('readwrite', (s) => s.delete(key));
  const clear = () => act('readwrite', (s) => s.clear());
  /** `old`: the settings' storage, where earlier versions kept it. It goes from there only once it can be read here. */
  async function get(key, old) {
    let v = await act('readonly', (s) => s.get(key));
    if (old) {
      const was = (await old.get(key))[key];
      if (was !== undefined) { if (v === undefined) { await set(key, was); v = await act('readonly', (s) => s.get(key)); } if (v !== undefined) await old.remove(key); }
    }
    return v;
  }
  root.NexusVault = { get, set, remove, clear };
})(globalThis);
