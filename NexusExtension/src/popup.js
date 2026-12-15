// The toolbar popup: a small control center. It reads local storage only; it never contacts Nexus Desk or Schoology.
(async () => {
  'use strict';
  const root = document.getElementById('root');
  root.className = 'nx popup';
  NexusStyles.install(document);
  const K = NexusStore.KEYS;
  const send = (message) => new Promise((resolve) => chrome.runtime.sendMessage(message, (r) => resolve(chrome.runtime.lastError ? { ok: false } : r)));
  const open = (path) => chrome.tabs.create({ url: chrome.runtime.getURL('src/' + path) }).then(() => window.close());
  const { h, btn, chip, badge } = NexusKit.make(document);

  async function draw() {
    const raw = await chrome.storage.local.get(['items', 'courses', 'lastSync', 'sync', 'origin', 'needsLogin', K.settings]);
    const s = NexusSettings.sanitize(raw[K.settings]);
    NexusStyles.themeElement(root, NexusThemes.resolve(s, matchMedia('(prefers-color-scheme: dark)').matches));
    const running = !!(raw.sync && raw.sync.running && Date.now() - (raw.sync.heartbeat || 0) < 90000);
    const count = Object.keys(raw.items || {}).length;
    const patch = (p) => send({ type: 'nxSettings', patch: p });
    const host = raw.origin ? new URL(raw.origin).host : '';
    NexusUtil.setChildren(root,
      h('div', { class: 'row between' }, h('div', { class: 'row' }, h('img', { src: '../icons/icon48.png', width: 28, height: 28, alt: '' }), h('b', {}, 'Nexus Extension')),
        s.enabled && !s.safeMode ? badge('On', 'ok') : badge(s.safeMode ? 'Safe mode' : 'Off', 'warn')),
      h('div', { class: 'stack', style: { 'margin-top': '10px' } },
        h('p', { class: 'small muted', role: 'status' }, host ? `School: ${host}` : 'Open your Schoology page once so Nexus can find your school.'),
        h('p', { class: 'small', role: 'status' }, running ? NexusUI.progressText(raw.sync.progress) : raw.lastSync ? `${count} assignments · refreshed ${NexusKit.ago(raw.lastSync.at)}${Date.now() - raw.lastSync.at > 86400000 ? ' (may be out of date)' : ''}` : `${count} assignments collected so far`),
        raw.needsLogin ? h('p', { class: 'notice small' }, 'Sign in to Schoology, then refresh.') : null,
        h('div', { class: 'row' }, running ? btn('Cancel', () => send({ type: 'cancelSync' })) : btn('Refresh', async () => { const r = await send({ type: 'startSync', mode: 'quick' }); if (!r || !r.ok) alert((r && r.error) || 'Could not start.'); }, { kind: 'primary', disabled: !raw.origin }),
          btn('Open Nexus', () => open('app/app.html'))),
        h('div', {}, h('div', { class: 'small muted' }, 'Look on Schoology'), h('div', { class: 'chips' }, NexusSettings.MODES.map((m) => chip(m[0].toUpperCase() + m.slice(1), s.mode === m, () => patch({ mode: m }))))),
        h('div', { class: 'row' }, btn('Assignments', () => open('app/app.html#assignments')), btn('Search', () => open('app/app.html#search')), btn('Grades', () => open('app/app.html#grades')), btn('Settings', () => open('app/app.html#settings'))),
        h('label', { class: 'row' }, h('input', { type: 'checkbox', checked: !s.enabled, on: { change: (e) => patch({ enabled: !e.target.checked }) } }), 'Show Schoology exactly as it is (changes off)'),
        h('label', { class: 'row' }, h('input', { type: 'checkbox', checked: s.safeMode, on: { change: (e) => patch({ safeMode: e.target.checked }) } }), 'Safe mode (no Nexus on Schoology pages)'),
        s.features.desk ? h('div', { class: 'row' }, h('span', { class: 'small muted' }, 'Nexus Desk link is on'), btn('Sync panel', () => open('desk.html'), { kind: 'quiet' })) : null));
  }
  chrome.storage.onChanged.addListener(() => draw());
  draw();
})();
