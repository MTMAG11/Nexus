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
  // This page is not on Schoology, so nothing on it says whose work it may show. The school does, when it is opened, when it is looked at again, and while it is open.
  const host = document.getElementById('root'), stand = NexusStand.keep({ doc: document, host, send, type: 'nxWho', redraw: () => app.reload(), resumed: () => app.resume() });
  globalThis.__nexusStand = stand;      // read by the tests, like the page's controller
  const app = NexusApp.mount({ proven: stand.proven, held: stand.held, doc: document, host, env: 'app', send: stand.send, area: chrome.storage.local, view: first.view, params: first.params,
    refreshButton: (ctx, k) => k.h('div', { class: 'row' }, k.btn('Try again', () => stand.again(), { kind: 'primary' }), k.btn('Open Schoology', async () => { const { origin } = await chrome.storage.local.get('origin'); chrome.tabs.create({ url: origin || 'https://app.schoology.com/login' }); }, { kind: 'quiet' })),
    onRoute: (view, params, replace) => {
      const hash = '#' + view + (Object.keys(params).length ? '?' + encodeURIComponent(JSON.stringify(params)) : '');
      if (replace) history.replaceState(null, '', hash); else history.pushState(null, '', hash);
    } });
  addEventListener('hashchange', () => { const p = parse(); app.state.view = p.view; app.state.params = p.params; app.state.ctx && app.go(p.view, p.params, true); });
  addEventListener('keydown', (e) => { if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') { e.preventDefault(); app.go('search'); } });
})();
