// The part of Nexus that runs on Schoology pages. Rules it follows:
//  - Nothing here hides or removes Schoology's own content. The redesigned home is drawn ON TOP of the page, only
//    after it has drawn successfully, and is one click from gone.
//  - Anything that goes wrong removes everything this script added and leaves Schoology exactly as it was.
//  - It does no network requests of its own and never reads more than the page already shows.
(() => {
  'use strict';
  if (globalThis.__nexusExtensionPage) return;
  globalThis.__nexusExtensionPage = true;

  const U = NexusUtil, S = NexusSettings, T = NexusThemes;
  const KEY = NexusStore.KEYS.settings;
  const FLAG = 'nexus-ext-original';          // per-tab "show the original" switch
  const send = (message) => new Promise((resolve) => { try { chrome.runtime.sendMessage(message, (r) => resolve(chrome.runtime.lastError ? { ok: false } : r)); } catch (_) { resolve({ ok: false }); } });

  const state = { settings: S.sanitize(undefined), parts: new Set(), overlay: null, launcher: null, palette: null, sheet: null, href: '', recorded: '', failed: false };

  function pageKind() {
    const p = globalThis.__nexusTestPath || location.pathname;   // the override exists only so tests can stand in for Schoology paths
    if (p === '/' || /^\/home\/?$/.test(p)) return 'home';
    if (/^\/course\/\d+/.test(p)) return 'course';
    if (/^\/assignment\/\d+/.test(p)) return 'assignment';
    return 'other';
  }
  const assignmentId = () => (/^\/assignment\/(\d+)/.exec(location.pathname) || [])[1];
  const originalShown = () => { try { return sessionStorage.getItem(FLAG) === '1'; } catch (_) { return false; } };
  const setOriginal = (on) => { try { if (on) sessionStorage.setItem(FLAG, '1'); else sessionStorage.removeItem(FLAG); } catch (_) { /* private mode */ } };

  /** A shadow-DOM host for our own interface, so Schoology's CSS can't reach in and ours can't leak out. */
  function shadowHost(id, style) {
    document.getElementById(id)?.remove();
    const host = document.createElement('div');
    host.id = id;
    host.setAttribute('style', 'all:initial;' + style);
    const root = host.attachShadow({ mode: 'open' });
    const inner = document.createElement('div');
    root.append(inner);
    document.documentElement.append(host);
    state.parts.add(host);
    return { host, root, inner };
  }

  // ---- the page theme: only variables and a few conservative rules; never layout
  function pageStyle(theme, dark) {
    const html = document.documentElement;
    for (const [k, v] of Object.entries(T.variables(theme))) html.style.setProperty(k, v);
    html.dataset.nexusMode = state.settings.mode;
    if (dark) html.dataset.nexusDark = ''; else delete html.dataset.nexusDark;
    const css = `
html[data-nexus-mode]{accent-color:var(--nx-accent)}
html[data-nexus-mode] body{font-family:var(--nx-font)}
html[data-nexus-mode] ::selection{background:color-mix(in srgb,var(--nx-accent) 35%,transparent)}
html[data-nexus-mode] :focus-visible{outline-color:var(--nx-accent)}
html[data-nexus-dark]{filter:invert(1) hue-rotate(180deg);background:#fff}
html[data-nexus-dark] :is(img,video,canvas,picture,iframe,svg image,[style*="background-image"]){filter:invert(1) hue-rotate(180deg)}
html[data-nexus-dark] #nexus-ext-launcher,html[data-nexus-dark] #nexus-ext-overlay,html[data-nexus-dark] #nexus-ext-palette{filter:invert(1) hue-rotate(180deg)}`;
    try {
      if (!state.sheet) { state.sheet = new CSSStyleSheet(); }
      state.sheet.replaceSync(css);
      if (!document.adoptedStyleSheets.includes(state.sheet)) document.adoptedStyleSheets = [...document.adoptedStyleSheets, state.sheet];
    } catch (_) { /* no constructable sheets: the variables alone are harmless */ }
  }
  function clearPageStyle() {
    const html = document.documentElement;
    for (const k of [...html.style]) if (k.startsWith('--nx-')) html.style.removeProperty(k);
    delete html.dataset.nexusMode; delete html.dataset.nexusDark;
    if (state.sheet) document.adoptedStyleSheets = document.adoptedStyleSheets.filter((s) => s !== state.sheet);
  }

  function teardown() {
    for (const part of state.parts) part.remove();
    state.parts.clear();
    state.overlay = null; state.launcher = null; state.palette = null;
    clearPageStyle();
  }

  // ---- launcher button and panel
  function launcher(first) {
    let ctx = first;
    const { host, root, inner } = shadowHost('nexus-ext-launcher', 'position:fixed;right:16px;bottom:16px;z-index:2147483000;');
    NexusStyles.install(root);
    inner.classList.add('nx'); inner.style.background = 'transparent';
    const theme = T.resolve(ctx.settings, ctx.prefersDark);
    NexusStyles.themeElement(inner, theme);
    const k = NexusKit.make(document); const { h, btn, chip } = k;
    let open = false;
    const send2 = (op, args) => send({ type: 'nxOp', name: op, args });
    const url = location.href.split('#')[0];
    const draw = () => {
      const f = ctx.settings.features;
      const pinned = ctx.courseViews.filter((c) => c.pinned && !c.hidden).slice(0, 6);
      const aid = assignmentId();
      const row = aid ? ctx.rows.find((r) => r.id === aid) : null;
      const bookmarked = ctx.data.bookmarks.some((b) => b.url === url);
      inner.replaceChildren(
        open ? h('div', { class: 'card stack', style: { width: '270px', 'margin-bottom': '8px', 'box-shadow': '0 8px 28px rgba(0,0,0,.3)' }, role: 'dialog', 'aria-label': 'Nexus' },
          h('div', { class: 'row between' }, h('b', {}, 'Nexus'), btn('Close', () => { open = false; draw(); }, { kind: 'quiet' })),
          h('div', { class: 'stack' },
            btn('Open Nexus', () => { open = false; showOverlay(ctx, true); draw(); }, { kind: 'primary' }),
            f.search ? btn('Search  (Ctrl/⌘ K)', () => { open = false; openPalette(ctx); draw(); }) : null,
            f.bookmarks ? btn(bookmarked ? 'Bookmarked ✓ (remove)' : 'Bookmark this page', () => { const b = ctx.data.bookmarks.find((x) => x.url === url); if (b) send2('removeBookmark', { id: b.id }); else send2('addBookmark', { title: document.title.slice(0, 200) || url, url, courseId: (/^\/course\/(\d+)/.exec(location.pathname) || [])[1] || '' }); }) : null,
            row && f.assignments ? btn(row.completedLocal ? 'Marked done on this device ✓ (undo)' : 'Mark done on this device', () => send2('toggleComplete', { id: row.id, done: !row.completedLocal }), { title: 'This does not submit anything to Schoology.' }) : null,
            row && f.notes ? h('div', { class: 'stack' }, noteBox(k, ctx, row)) : null),
          f.navigation && pinned.length ? h('div', {}, h('div', { class: 'small muted' }, 'Pinned courses'), pinned.map((c) => h('div', {}, h('a', { href: `${location.origin}/course/${c.id}/materials` }, c.name)))) : null,
          f.navigation && ctx.data.recent.length ? h('div', {}, h('div', { class: 'small muted' }, 'Recently opened'), ctx.data.recent.slice(0, 4).map((r) => h('div', {}, h('a', { href: r.url }, r.title || r.url)))) : null,
          h('div', {}, h('div', { class: 'small muted' }, 'Look'), h('div', { class: 'chips' }, S.MODES.map((m) => chip(NexusViewsSettings.MODE_INFO[m][0], ctx.settings.mode === m, () => send({ type: 'nxSettings', patch: { mode: m } }))))),
          h('div', { class: 'row' }, btn('Show original Schoology', () => { setOriginal(true); apply(); }, { title: 'Removes every Nexus change from this tab until you reload' })))
        : null,
        h('button', { type: 'button', class: 'btn primary', 'aria-label': 'Nexus menu', 'aria-expanded': String(open), style: { 'border-radius': '999px', 'box-shadow': '0 2px 10px rgba(0,0,0,.3)' }, on: { click: () => { open = !open; draw(); } } }, '◆ Nexus'));
    };
    draw();
    state.launcher = { host, update(next) { Object.assign(next, { doc: document }); ctx = next; if (!(root.activeElement && root.activeElement.tagName === 'TEXTAREA')) draw(); } };
  }

  function noteBox(k, ctx, row) {
    const { h, btn } = k;
    const key = row.key; const existing = ctx.data.notes[key];
    const area = h('textarea', { 'aria-label': 'Private note', placeholder: 'A private note about this assignment', maxlength: 5000 });
    area.value = existing ? existing.text : '';
    return h('div', { class: 'stack' }, area, btn('Save note', () => send({ type: 'nxOp', name: 'setNote', args: { key, text: area.value } })));
  }

  // ---- full interface drawn over the page
  function showOverlay(ctx, manual) {
    if (state.overlay) { state.overlay.host.style.display = ''; return; }
    const { host, root, inner } = shadowHost('nexus-ext-overlay', 'position:fixed;inset:0;z-index:2147482000;overflow:auto;display:none;');
    inner.style.minHeight = '100%';
    let shown = false;
    const app = NexusApp.mount({ doc: document, host: inner, styleTarget: root, env: 'page', send, area: chrome.storage.local, view: 'home',
      sideExtra: () => NexusKit.make(document).h('div', { class: 'stack', style: { 'margin-top': '14px' } },
        NexusKit.make(document).btn('Show original Schoology', () => hideOverlay(), { kind: 'primary' })),
      afterDraw: () => { if (!shown) { shown = true; host.id = 'nexus-ext-overlay'; host.style.display = ''; host.setAttribute('role', 'region'); host.setAttribute('aria-label', 'Nexus'); } } });
    state.overlay = { host, app };
    // If the interface has not drawn in a few seconds, the original page stays: nothing was hidden.
    setTimeout(() => { if (!shown) { host.remove(); state.parts.delete(host); state.overlay = null; } }, 6000);
  }
  function hideOverlay() { if (!state.overlay) return; state.overlay.app.destroy(); state.overlay.host.remove(); state.parts.delete(state.overlay.host); state.overlay = null; showPill(); }

  /** After "show original" on the redesigned home: a small way back, so nothing is a dead end. */
  function showPill() {
    if (state.settings.mode !== 'redesigned' || pageKind() !== 'home') return;
    const { inner } = shadowHost('nexus-ext-pill', 'position:fixed;right:16px;bottom:64px;z-index:2147483000;');
    const doc = document; const k = NexusKit.make(doc);
    inner.classList.add('nx'); inner.style.background = 'transparent';
    NexusStyles.install(inner.getRootNode());
    NexusStyles.themeElement(inner, T.resolve(state.settings, false));
    inner.append(k.btn('Back to the Nexus home', () => { inner.getRootNode().host.remove(); apply(); }, { kind: 'primary' }));
  }

  // ---- command palette
  async function openPalette(ctx) {
    if (state.palette) return;
    const { host, root, inner } = shadowHost('nexus-ext-palette', 'position:fixed;inset:0;z-index:2147483600;');
    NexusStyles.install(root); inner.classList.add('nx'); inner.style.background = 'transparent'; NexusStyles.themeElement(inner, T.resolve(ctx.settings, ctx.prefersDark));
    const k = NexusKit.make(document); const { h } = k;
    const index = NexusViewsTools.searchIndex(ctx);
    const commands = [['Open Nexus', () => showOverlay(ctx, true)], ['Open Nexus settings', () => send({ type: 'openPage', path: 'app/app.html#settings' })],
      ...S.MODES.map((m) => ['Look: ' + NexusViewsSettings.MODE_INFO[m][0], () => send({ type: 'nxSettings', patch: { mode: m } })]), ['Show original Schoology (this tab)', () => { setOriginal(true); apply(); }]];
    let results = [], at = 0;
    const list = h('ul', { role: 'listbox', 'aria-label': 'Results' });
    const input = h('input', { type: 'search', placeholder: 'Search courses, assignments, files… or type a command', 'aria-label': 'Search Nexus' });
    const close = () => { host.remove(); state.parts.delete(host); state.palette = null; };
    const choose = (r) => { close(); if (r.run) r.run(); else if (r.url) location.assign(NexusUtil.safeUrl(r.url, location.origin) || location.href); };
    const draw = () => {
      const q = input.value;
      const found = NexusSearch.query(index, q, { limit: 8 }).results;
      const cmds = commands.filter(([name]) => q && name.toLowerCase().includes(q.trim().toLowerCase())).map(([title, run]) => ({ title, extra: 'Command', run }));
      results = [...cmds, ...found]; at = Math.min(at, Math.max(0, results.length - 1));
      list.replaceChildren(...(results.length ? results.map((r, i) => h('li', { role: 'option', 'aria-selected': String(i === at), on: { click: () => choose(r) } }, h('b', {}, r.title), h('span', { class: 'small muted' }, r.extra || ''), h('span', { class: 'badge' }, NexusViewsTools.TYPES[r.type] || r.extra))) : [h('li', { class: 'muted' }, q ? 'Nothing found in what has been collected.' : 'Start typing.')]));
    };
    input.addEventListener('input', () => { at = 0; draw(); });
    input.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') { e.preventDefault(); close(); }
      else if (e.key === 'ArrowDown') { e.preventDefault(); at = Math.min(results.length - 1, at + 1); draw(); }
      else if (e.key === 'ArrowUp') { e.preventDefault(); at = Math.max(0, at - 1); draw(); }
      else if (e.key === 'Enter' && results[at]) { e.preventDefault(); if (input.value.trim() && !results[at].run) send({ type: 'nxOp', name: 'addSearch', args: { q: input.value } }); choose(results[at]); }
    });
    inner.append(h('div', { class: 'palette', on: { click: (e) => { if (e.target.classList.contains('palette')) close(); } } }, h('div', { class: 'box stack', role: 'dialog', 'aria-modal': 'true', 'aria-label': 'Search' }, input, list,
      h('p', { class: 'small muted' }, NexusSearch.coverage(ctx.courseViews, ctx.rows, ctx.lastSync && ctx.lastSync.at).text))));
    state.palette = { host };
    draw(); input.focus();
  }

  // ---- put it together
  let applying = false, again = false;
  async function apply() {
    if (applying) { again = true; return; }
    applying = true;
    try {
      teardown();
      const raw = await chrome.storage.local.get(KEY);
      state.settings = S.sanitize(raw[KEY]);
      const kind = pageKind();
      if (!S.active(state.settings, kind) || originalShown()) { if (originalShown() && S.active(state.settings, kind)) restorePill(); return; }
      const ctx = await NexusModel.load(chrome.storage.local);
      Object.assign(ctx, { doc: document });
      const theme = T.resolve(state.settings, ctx.prefersDark);
      if (state.settings.mode !== 'classic') pageStyle(theme, theme.base === 'dark');
      launcher(ctx);
      if (state.settings.mode === 'redesigned' && kind === 'home') showOverlay(ctx, false);
      recordVisit(ctx, kind);
    } catch (error) {
      // Anything unexpected: remove everything we added so Schoology is untouched.
      teardown(); state.failed = true;
    } finally {
      applying = false;
      if (again) { again = false; apply(); }
    }
  }
  function restorePill() {
    const { inner } = shadowHost('nexus-ext-pill', 'position:fixed;right:16px;bottom:16px;z-index:2147483000;');
    inner.classList.add('nx'); inner.style.background = 'transparent'; NexusStyles.install(inner.getRootNode()); NexusStyles.themeElement(inner, T.resolve(state.settings, false));
    inner.append(NexusKit.make(document).btn('Nexus is off on this tab. Turn on', () => { setOriginal(false); apply(); }));
  }
  /** Remembers pages you open, for the Recent list. */
  function recordVisit(ctx, kind) {
    if (!ctx.settings.features.navigation || kind === 'home' || kind === 'other') return;
    const url = location.href.split('#')[0];
    if (state.recorded === url) return;
    state.recorded = url;
    setTimeout(() => send({ type: 'nxOp', name: 'addRecent', args: { key: kind, title: document.title.replace(/\s*\|\s*Schoology.*$/i, '').slice(0, 150), url } }), 1500);
  }

  // Settings changed in the popup or the Nexus page: redraw. Schoology navigating without a reload: redraw too.
  chrome.storage.onChanged.addListener((changes, area) => {
    if (area !== 'local') return;
    if (changes[KEY]) { apply(); return; }
    if (state.launcher && Object.keys(changes).some((k) => k.startsWith('nx:data:') || k === 'courses' || k === 'items' || k === 'nx:scope')) {
      clearTimeout(state.refreshTimer);
      state.refreshTimer = setTimeout(async () => { if (!applying && state.launcher) state.launcher.update(await NexusModel.load(chrome.storage.local)); }, 400);
    }
  });
  setInterval(() => { if (location.href !== state.href) { const was = state.href; state.href = location.href; if (was) apply(); } }, 1000);
  state.href = location.href;
  addEventListener('keydown', async (e) => {
    if (!((e.ctrlKey || e.metaKey) && !e.shiftKey && !e.altKey && e.key.toLowerCase() === 'k')) return;
    if (!state.launcher || !state.settings.features.search || state.palette) return;
    e.preventDefault(); e.stopPropagation();
    const ctx = await NexusModel.load(chrome.storage.local); Object.assign(ctx, { doc: document });
    openPalette(ctx);
  }, true);
  apply();
})();
