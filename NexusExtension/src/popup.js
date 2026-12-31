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

  /** What the current tab is showing, asked of the page itself: null when it is not a Schoology page Nexus runs on. */
  async function tabState(action) {
    try {
      const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
      if (!tab || tab.id === undefined) return null;
      const r = await chrome.tabs.sendMessage(tab.id, action ? { type: 'nxTabAction', action } : { type: 'nxTabState' });
      return r && r.ok ? r : null;
    } catch (_) { return null; }
  }
  const LOOKS = { classic: 'Classic', enhanced: 'Enhanced', redesigned: 'Redesigned' };

  // How much work there is is a student's own: it is shown once the school has said that this student is the one signed in.
  let known = false; send({ type: 'nxWho' }).then((r) => { known = !!(r && r.ok && (r.scope || r.none)); draw(); });
  async function draw() {
    await NexusMedia.own();
    let raw; try { raw = await chrome.storage.local.get(['items', 'courses', 'lastSync', 'sync', 'origin', 'needsLogin', K.settings]); } catch (e) { NexusStyles.themeElement(root, NexusThemes.resolve(NexusSettings.sanitize(undefined), matchMedia('(prefers-color-scheme: dark)').matches)); NexusUtil.setChildren(root, h('div', { class: 'banner stack', role: 'alert' }, h('b', {}, 'Nexus couldn’t open some of your saved stuff.'), h('div', { class: 'small' }, 'Nothing was changed or deleted.'), btn('See what can be done', () => open('app/app.html'), { kind: 'primary' }))); return; }
    const s = NexusSettings.sanitize(raw[K.settings]);
    const tab = await tabState();
    const dark = matchMedia('(prefers-color-scheme: dark)').matches;
    NexusStyles.themeElement(root, NexusThemes.resolve(s, dark));
    const running = !!(raw.sync && raw.sync.running && Date.now() - (raw.sync.heartbeat || 0) < 90000);
    const count = Object.keys(raw.items || {}).length;
    const patch = (p) => send({ type: 'nxSettings', patch: p });
    const host = raw.origin ? new URL(raw.origin).host : '';
    const original = !!(tab && tab.original);
    const themes = [{ id: 'system', name: 'Match my system', colors: NexusThemes.resolve({ ...s, themeId: 'system' }, dark).colors }, ...NexusThemes.allThemes(s.customThemes).sort((a, b) => !!NexusWorlds.LIVE[b.covers] - !!NexusWorlds.LIVE[a.covers])];
    NexusUtil.setChildren(root,
      h('div', { class: 'row between' },
        h('div', { class: 'hero' }, h('img', { src: chrome.runtime.getURL('icons/icon48.png'), width: 40, height: 40, alt: '' }), h('div', {}, h('b', {}, 'Nexus'), h('div', { class: 'small muted' }, host || 'Open Schoology once'))),
        s.enabled && !s.safeMode ? badge('On', 'ok') : badge(s.safeMode ? 'Safe mode' : 'Off', 'warn')),
      h('div', { class: 'stack', style: { 'margin-top': '12px' } },
        tab && tab.copy ? h('div', { class: 'banner stack', role: 'status' }, h('b', {}, 'Another copy of Nexus is showing on this tab.'),
          h('div', { class: 'small' }, 'To move everything to this one: save a complete backup in the other (Settings › Data and privacy), restore it here, then turn the other off in Chrome’s extensions. Do not remove it before the backup is restored.')) : null,
        original ? h('div', { class: 'banner stack', role: 'status' }, h('div', {}, h('b', {}, 'Original Schoology is showing on this tab.'), h('div', { class: 'small' }, 'Nexus is off here until you turn it back on or pick a look.')),
          btn('Bring Nexus back', async () => { await tabState('restore'); draw(); }, { kind: 'primary' })) : null,
        tab && tab.clash && s.enabled && !original ? h('div', { class: 'banner', role: 'status' }, h('b', {}, tab.clash + ' is on as well.'), h('div', { class: 'small' }, 'They both change the same pages. Turn it off in Chrome’s menu, Extensions, Manage extensions, then reload Schoology.')) : null,
        h('div', {}, h('div', { class: 'small muted' }, original ? 'Look (none is showing on this tab)' : 'Look'), h('div', { class: 'seg', role: 'group', 'aria-label': 'Look on Schoology' },
          NexusSettings.MODES.map((m) => chip(LOOKS[m], !original && s.mode === m, async () => { await patch({ mode: m }); draw(); })))),
        h('div', {}, h('div', { class: 'small muted' }, 'Theme'), h('div', { class: 'themedots', role: 'group', 'aria-label': 'Theme' },
          themes.map((t) => h('button', { type: 'button', class: 'themedot', title: t.name, 'aria-label': 'Theme ' + t.name, 'aria-pressed': String(s.themeId === t.id), style: { background: t.colors.bg }, on: { click: async () => { await patch({ themeId: t.id }); draw(); } } },
            h('i', { style: { background: t.colors.accent } }))))),
        h('div', { class: 'row' }, running ? btn('Cancel', () => send({ type: 'cancelSync' })) : btn('Refresh', async () => { const r = await send({ type: 'startSync', mode: 'quick' }); if (!r || !r.ok) alert((r && r.error) || 'Could not start.'); }, { kind: 'primary', disabled: !raw.origin }),
          btn('Open Nexus', () => open('app/app.html')), raw.origin ? null : btn('Find my school', () => chrome.tabs.create({ url: 'https://app.schoology.com/login' }).then(() => window.close()), { kind: 'primary' })),
        h('p', { class: 'small muted', role: 'status' }, !known ? '' : running ? NexusUI.progressText(raw.sync.progress) : raw.lastSync ? `${count} assignment${count === 1 ? '' : 's'} · refreshed ${NexusKit.ago(raw.lastSync.at)}${Date.now() - raw.lastSync.at > 86400000 ? ' (may be out of date)' : ''}` : `${count} assignments collected so far`),
        !NexusUtil.agreed(s) ? h('div', { class: 'notice small row between' }, h('span', {}, 'Nexus is not reading your Schoology yet.'), btn('See what it reads', () => open('app/app.html'))) : null,
        raw.needsLogin ? h('p', { class: 'notice small' }, 'Sign in to Schoology, then refresh.') : null,
        h('div', { class: 'links' }, btn('Assignments', () => open('app/app.html#assignments')), btn('Grades', () => open('app/app.html#grades')), btn('Search', () => open('app/app.html#search')), btn('Settings', () => open('app/app.html#settings')), btn('Feedback', () => open('app/app.html#settings?' + encodeURIComponent(JSON.stringify({ tab: 'about', feedback: true }))))),
        tab && !tab.copy && !original ? btn('Show original Schoology on this tab', async () => { await tabState('original'); draw(); }) : null,
        s.features.grades ? h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: s.grades.hidden, on: { change: (e) => patch({ grades: { hidden: e.target.checked } }) } }), h('span', {}, 'Hide grades ', h('span', { class: 'small muted' }, '(everywhere in Nexus)'))) : null,
        h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: !s.enabled, on: { change: (e) => patch({ enabled: !e.target.checked }) } }), h('span', {}, 'Turn Nexus off everywhere ', h('span', { class: 'small muted' }, '(Schoology exactly as your school made it)'))),
        h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: s.safeMode, on: { change: (e) => patch({ safeMode: e.target.checked }) } }), h('span', {}, 'Safe mode ', h('span', { class: 'small muted' }, '(no Nexus on Schoology pages)'))),
        s.features.desk ? h('div', { class: 'row' }, h('span', { class: 'small muted' }, 'Nexus Desk link is on'), btn('Sync panel', () => open('desk.html'), { kind: 'quiet' })) : null));
  }
  chrome.storage.onChanged.addListener(() => draw());
  draw();
})();
