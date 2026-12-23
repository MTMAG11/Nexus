// Safari's background page, standing in for two things Chrome has. Loaded before anything else, only in the Safari build.
//  - chrome.offscreen: this page can already parse HTML, so src/offscreen.js runs right here.
//  - messages between the worker and that hidden page: a page is not sent its own messages, so they are handed over directly.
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
  globalThis.importScripts = () => {};      // the manifest lists the same files, in the same order
})();
