// The extension's background as it is, with an invented student in its storage and no way out of this tab.
importScripts('../clock.js');
(() => {
  const mem = {}, changed = [], heard = []; let ready; const seeded = new Promise((ok) => { ready = ok; }), copy = (x) => (x === undefined ? undefined : structuredClone(x)), none = { addListener() {}, removeListener() {} };
  const pick = (k) => { if (k === null || k === undefined) return copy(mem); if (typeof k === 'object' && !Array.isArray(k)) return Object.fromEntries(Object.entries(k).map(([x, d]) => [x, x in mem ? copy(mem[x]) : d])); return Object.fromEntries([].concat(k).filter((x) => x in mem).map((x) => [x, copy(mem[x])])); };
  const tell = (c) => { if (!Object.keys(c).length) return; postMessage({ changed: c }); changed.forEach((f) => f(c, 'local')); };
  const back = (cb, v) => { if (typeof cb === 'function') cb(v); return v; };
  const local = {
    async get(k, cb) { await seeded; return back(cb, pick(k)); },
    async set(v, cb) { await seeded; const c = {}; for (const [k, x] of Object.entries(v)) { if (JSON.stringify(mem[k]) === JSON.stringify(x)) continue; c[k] = { oldValue: mem[k], newValue: copy(x) }; mem[k] = copy(x); } tell(c); return back(cb); },
    async remove(l, cb) { await seeded; const c = {}; for (const k of [].concat(l)) if (k in mem) { c[k] = { oldValue: mem[k] }; delete mem[k]; } tell(c); return back(cb); },
    async clear() { await this.remove(Object.keys(mem)); }, async getBytesInUse() { return JSON.stringify(mem).length; }, QUOTA_BYTES: 1e8,
  };
  const held = {}, session = { async get(k) { return Object.fromEntries((k === null || k === undefined ? Object.keys(held) : [].concat(k)).filter((x) => x in held).map((x) => [x, copy(held[x])])); }, async set(v) { Object.assign(held, copy(v)); }, async remove(l) { for (const k of [].concat(l)) delete held[k]; }, setAccessLevel: async () => undefined };
  const base = new URL('../', location.href).href, quiet = async () => undefined;
  globalThis.chrome = { runtime: { id: 'demo', getURL: (p) => new URL(p, base).href, getManifest: () => ({ version: '0', manifest_version: 3 }), sendMessage: async (m) => { postMessage({ message: m }); }, sendNativeMessage: (a, b, cb) => back(cb, undefined), onMessage: { addListener: (f) => heard.push(f) }, onInstalled: none, onStartup: none, onConnect: none, reload() {} },
    storage: { local, session, onChanged: { addListener: (f) => changed.push(f), removeListener() {} } }, alarms: { get: quiet, create: quiet, clear: quiet, onAlarm: none }, tabs: { query: async () => [], sendMessage: quiet, create: quiet, onUpdated: none, onRemoved: none }, action: { setBadgeText: quiet, setBadgeBackgroundColor: quiet },
    permissions: { contains: async () => false }, offscreen: { hasDocument: async () => false, createDocument: quiet, closeDocument: quiet }, notifications: { create: quiet, onClicked: none }, scripting: { executeScript: quiet } };
  const real = globalThis.fetch; globalThis.fetch = (u, o) => (new URL(u, base).href.startsWith(base) ? real(u, o) : Promise.reject(new TypeError('The demo asks nobody.')));
  const sender = { id: 'demo', url: base + 'src/app/app.html' };
  const message = (m) => new Promise((ok) => {
    // Reading the school is the one thing with nothing behind it.
    if (['startSync', 'nxRefresh', 'openPage'].includes(m && m.type)) return ok({ ok: false, error: 'This student is invented, so there is no Schoology to read.' });
    if (m && m.type === 'nxFeedback') return ok(m.action === 'list' ? { ok: true, open: true, items: [] } : { ok: false, error: 'This is only the demo. Use the Feedback page of this website.' });
    if (m && m.as) delete m.as;
    if (m && m.type === 'nxWho') return ok({ ok: true, scope: demoScope, left: 300000 });      // the invented student is always the one who is signed in
    let later = false; for (const f of heard) if (f(m, sender, ok) === true) later = true; if (!later) setTimeout(() => ok(undefined), 0);
  });
  onmessage = async ({ data: { n, what, value } }) => { await seeded; let r; try { r = what === 'message' ? await message(value) : await local[what](value); } catch (e) { r = what === 'message' ? { ok: false, error: String(e && e.message) } : {}; } postMessage({ n, value: r }); };
  let demoScope = ''; globalThis.demoReady = (all) => { demoScope = all['nx:scope']; Object.assign(mem, copy(all)); ready(); };
})();
importScripts('background.js', 'core/gpa.js', '../student.js');
demoReady(demoStudent());
