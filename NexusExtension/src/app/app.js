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
  // This page is not on Schoology, so nothing on it says whose work it may show. The school does, each time the page is opened or looked at again.
  // Once it has, the page keeps what it shows when the connection drops; it closes when the school names somebody else or nobody.
  let proven = null, asked = 0, again = 0;
  const who = async () => {
    if (document.hidden && asked) return; const n = ++asked; clearTimeout(again); const r = await send({ type: 'nxWho' }); if (n !== asked) return;
    const now = r && r.ok ? (r.none ? undefined : r.scope || (r.gone ? '' : proven || '')) : proven || ''; if (now !== proven) { proven = now; app.reload(); }
    if (proven === '') again = setTimeout(who, 10000);
  };
  const app = NexusApp.mount({ proven: () => proven, doc: document, host: document.getElementById('root'), env: 'app', send, area: chrome.storage.local, view: first.view, params: first.params,
    refreshButton: (ctx, k) => k.h('div', { class: 'row' }, k.btn('Try again', () => { proven = null; app.reload(); who(); }, { kind: 'primary' }), k.btn('Open Schoology', async () => { const { origin } = await chrome.storage.local.get('origin'); chrome.tabs.create({ url: origin || 'https://app.schoology.com/login' }); }, { kind: 'quiet' })),
    onRoute: (view, params, replace) => {
      const hash = '#' + view + (Object.keys(params).length ? '?' + encodeURIComponent(JSON.stringify(params)) : '');
      if (replace) history.replaceState(null, '', hash); else history.pushState(null, '', hash);
    } });
  addEventListener('hashchange', () => { const p = parse(); app.state.view = p.view; app.state.params = p.params; app.state.ctx && app.go(p.view, p.params, true); });
  addEventListener('keydown', (e) => { if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') { e.preventDefault(); app.go('search'); } });
  who(); document.addEventListener('visibilitychange', who);      // also a tab that was left open
  chrome.storage.onChanged.addListener((c, area) => { if (area === 'local' && NexusUtil.accountMoved(c)) who(); });
})();
