// The Nexus Extension page: the same interface as the in-page view, in its own tab.
(() => {
  'use strict';
  const send = (message) => new Promise((resolve) => chrome.runtime.sendMessage(message, (r) => resolve(chrome.runtime.lastError ? { ok: false, error: chrome.runtime.lastError.message } : r)));
  const parse = () => {
    const [view, query] = location.hash.slice(1).split('?');
    let params = {};
    if (query) { const p = NexusUtil.parseJSON(decodeURIComponent(query), 20000); if (NexusUtil.isObject(p)) params = p; }
    return { view: view || 'home', params };
  };
  const first = parse();
  const app = NexusApp.mount({ doc: document, host: document.getElementById('root'), env: 'app', send, area: chrome.storage.local, view: first.view, params: first.params,
    onRoute: (view, params, replace) => {
      const hash = '#' + view + (Object.keys(params).length ? '?' + encodeURIComponent(JSON.stringify(params)) : '');
      if (replace) history.replaceState(null, '', hash); else history.pushState(null, '', hash);
    } });
  addEventListener('hashchange', () => { const p = parse(); app.state.view = p.view; app.state.params = p.params; app.state.ctx && app.go(p.view, p.params, true); });
  addEventListener('keydown', (e) => { if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') { e.preventDefault(); app.go('search'); } });
  const who = () => { if (!document.hidden) send({ type: 'nxWho' }); }; who(); document.addEventListener('visibilitychange', who);      // also a tab that was left open
})();
