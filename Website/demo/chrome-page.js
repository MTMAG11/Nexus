// What the extension's screens expect of Chrome, answered by worker.js: the extension's own background, running in this tab. Nothing leaves it, and closing the tab forgets everything.
(() => {
  'use strict';
  const w = new Worker('src/demo-worker.js' + location.search), waiting = new Map(), changed = [], heard = []; let n = 0;
  const ask = (what, value) => new Promise((ok) => { waiting.set(++n, ok); w.postMessage({ n, what, value }); });
  w.onmessage = ({ data: d }) => { if (d.n) { const f = waiting.get(d.n); waiting.delete(d.n); f && f(d.value); } else if (d.changed) changed.forEach((f) => f(d.changed, 'local')); else if (d.message) heard.forEach((f) => f(d.message, { id: 'demo' }, () => {})); };
  w.onerror = (e) => { document.body.dataset.broken = e.message; };
  const on = (l) => ({ addListener: (f) => l.push(f), removeListener: (f) => { const i = l.indexOf(f); if (i >= 0) l.splice(i, 1); } });
  const call = (what) => (value, cb) => { const p = ask(what, value); if (typeof cb === 'function') p.then(cb); return p; };
  globalThis.chrome = { runtime: { id: 'demo', getURL: (p) => new URL(p, location.href.replace(/[^/]*$/, '')).href, getManifest: () => ({ version: document.documentElement.dataset.version, manifest_version: 3 }), sendMessage: call('message'), onMessage: on(heard) },
    storage: { local: { get: (k = null, cb) => call('get')(k, cb), set: call('set'), remove: call('remove'), getBytesInUse: async () => 0 }, onChanged: on(changed) } };
  // A link into Schoology has nowhere to go here, and says so.
  const note = document.createElement('p'); note.id = 'note'; note.setAttribute('role', 'status'); let t = 0;
  const say = (text) => { if (!note.isConnected) document.body.append(note); note.textContent = text; note.className = 'on'; clearTimeout(t); t = setTimeout(() => { note.className = ''; }, 3200); };
  addEventListener('click', (e) => { const a = e.composedPath().find((x) => x.tagName === 'A' && x.href); if (!a || new URL(a.href).origin === location.origin) return; e.preventDefault(); e.stopPropagation(); say('This would open the page in Schoology.'); }, true);
  globalThis.open = () => { say('This would open the page in Schoology.'); return null; };
})();
