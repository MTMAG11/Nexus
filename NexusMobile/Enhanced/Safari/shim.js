// Safari's background page, standing in for two things Chrome has. Loaded before anything else, only in the Safari build.
//  - chrome.offscreen: this page can already parse HTML, so src/offscreen.js runs right here.
//  - messages between the worker and that hidden page: a page is not sent its own messages, so they are handed over directly.
//  - the line between a Nexus frame and the script on the page around it. Safari does not let a frame reach a tab, so both call here and are joined.
(() => {
  'use strict';
  const real = globalThis.browser || globalThis.chrome;
  const own = { id: real.runtime.id };
  const heard = [];
  const inside = (m) => m && (m.target === 'offscreen' || m.target === 'worker');
  const deliver = (message) => new Promise((resolve) => {
    // Through JSON, as a message would be: nothing is shared by accident.
    const m = JSON.parse(JSON.stringify(message)); let waiting = false;
    for (const f of [...heard]) if (f(m, own, resolve) === true) waiting = true;
    if (!waiting) setTimeout(() => resolve(undefined), 0);
  });
  const over = (target, extra) => new Proxy({}, { get: (_, k) => { if (k in extra) return extra[k]; const v = target[k]; return typeof v === 'function' ? v.bind(target) : v; }, has: (_, k) => k in extra || k in target });
  const onMessage = over(real.runtime.onMessage, { addListener: (f) => { heard.push(f); real.runtime.onMessage.addListener(f); } });
  const runtime = over(real.runtime, { onMessage, sendMessage: (m, ...rest) => (inside(m) ? deliver(m) : real.runtime.sendMessage(m, ...rest)) });
  const offscreen = { hasDocument: async () => true, createDocument: async () => {}, closeDocument: async () => {} };
  const facade = over(real, { runtime, offscreen });
  Object.defineProperty(globalThis, 'chrome', { value: facade, configurable: true, writable: true });
  const lines = new Map(), home = real.runtime.getURL('src/app/frame.html'), shut = (p) => { try { p.disconnect(); } catch (_) { /* gone */ } };
  real.runtime.onConnect.addListener((p) => {
    const m = /^nexus-frame:([a-f0-9]{36})$/.exec(p.name), from = p.sender || {}, tab = from.tab && from.tab.id, frame = String(from.url || '').split(/[?#]/)[0] === home; if (!m || tab == null) return shut(p);
    // The page's end comes first: it asked for the ticket. A frame joins it once, in the same tab.
    let l = lines.get(m[1]); if (frame ? !l || l.frame || l.tab !== tab : l || from.frameId) return shut(p);
    if (frame) { l.frame = p; for (const x of l.waiting.splice(0)) p.postMessage(x); } else lines.set(m[1], l = { tab, page: p, waiting: [] });
    p.onMessage.addListener((x) => { if (frame) l.page.postMessage(x); else if (l.frame) l.frame.postMessage(x); else if (l.waiting.length < 50) l.waiting.push(x); });
    p.onDisconnect.addListener(() => { if (lines.get(m[1]) === l) lines.delete(m[1]); shut(frame ? l.page : l.frame || p); });
  });
  globalThis.importScripts = () => {};      // the manifest lists the same files, in the same order
})();
