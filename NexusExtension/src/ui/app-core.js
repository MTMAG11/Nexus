// The Nexus interface as one component. The extension's own page mounts it with a sidebar; the Schoology page mounts it
// in the page flow with a top navigation bar. It reads storage, draws one view, and asks the background worker to
// change anything. It owns everything it starts and removes all of it in destroy().
(function (root) {
  'use strict';
  const U = root.NexusUtil;

  // [view, label, icon, shown?]
  const NAV = [
    ['home', 'Dashboard', 'home', () => true], ['courses', 'Courses', 'courses', (f) => f.courseAppearance || f.navigation], ['calendar', 'Calendar', 'calendar', (f) => f.assignments],
    ['assignments', 'Assignments', 'assignments', (f) => f.assignments], ['grades', 'Grades', 'grades', (f) => f.grades], ['search', 'Search', 'search', (f) => f.search],
    ['library', 'Bookmarks', 'bookmark', (f) => f.bookmarks || f.notes], ['settings', 'Settings', 'settings', () => true],
  ];
  const visibleNav = (features) => NAV.filter(([, , , show]) => show(features));

  function mount(options) {
    const { doc, host, env, send, area } = options;
    const life = U.life();
    const state = { view: options.view || 'home', params: options.params || {}, ctx: null, ui: {}, token: 0, pending: false, destroyed: false };
    const c = root.chrome;

    root.NexusStyles.install(options.styleTarget || doc);
    host.classList.add('nx');
    if (options.chrome === 'flow') host.classList.add('flow');

    const refreshOp = (mode) => send(env === 'page' ? { type: 'nxRefresh' } : { type: 'startSync', mode });
    const act = {
      op: (name, args) => send({ type: 'nxOp', name, args, userId: options.userId ? options.userId() : undefined }),
      settings: (patch) => send({ type: 'nxSettings', patch }),
      resetSettings: () => send({ type: 'nxSettings', reset: true }),
      eraseAll: () => send({ type: 'nxEraseAll' }).then(() => reload()),
      cover: (id, change) => send({ type: 'nxCover', id, change, userId: options.userId ? options.userId() : undefined }),
      sweepImages: () => send({ type: 'nxSweepImages', userId: options.userId ? options.userId() : undefined }),
      setBackground: (dataUrl) => send({ type: 'nxBackground', dataUrl }),
      go(view, params, replace, silent) {
        state.view = view; state.params = params || {};
        if (options.onRoute && !silent) options.onRoute(view, state.params, !!replace);
        draw();
      },
      rerender: () => draw(),
      refresh: (mode) => refreshOp(mode).then((r) => { if (!r || !r.ok) act.toast((r && r.error) || 'Could not start.'); }),
      index: (action) => send({ type: 'nxIndex', action }),
      retryRefresh: async () => { await act.cancelRefresh(); setTimeout(() => act.refresh('quick'), 1500); },
      cancelRefresh: () => send(env === 'page' ? { type: 'nxCancel' } : { type: 'cancelSync' }),
      confirm: (text) => (options.confirm ? options.confirm(text) : root.confirm(text)),
      toast(text) { const t = U.h(doc, 'div', { class: 'toast', role: 'status' }, text); host.append(t); life.timeout(() => t.remove(), 3500); },
      async bytes() { try { return await c.storage.local.getBytesInUse(null); } catch (_) { return null; } },
      async requestPermission(name) { try { return await c.permissions.request({ permissions: [name] }); } catch (_) { return false; } },
      async dropPermission(name) { try { return await c.permissions.remove({ permissions: [name] }); } catch (_) { return false; } },
      pingDesk: () => send({ type: 'native', message: { type: 'ping' } }),
      openPage: (path) => send({ type: 'openPage', path }),
      setFallback: options.setFallback || null,
    };

    async function reload(light) {
      if (state.destroyed) return;
      const token = ++state.token;
      const ctx = await root.NexusModel.load(area, Date.now(), options.identity ? options.identity() : undefined);
      if (token !== state.token || state.destroyed) return;     // a newer load, or this view is gone: never draw stale data
      Object.assign(ctx, { doc, act, ui: state.ui, env });
      state.ctx = ctx;
      if (light && lightUpdate(ctx)) return;
      draw();
    }

    /**
     * Only progress changed (a refresh is running): replace the status line, nothing else. The cards, their pictures, the scroll
     * position and any open dialog are left exactly as they are.
     */
    function lightUpdate(ctx) {
      if (ctx.restricted) return false;
      const nodes = [...host.querySelectorAll('[data-nx-status]')];
      if (!nodes.length) return true;          // this screen shows no progress
      const k = root.NexusKit.make(doc);
      for (const node of nodes) {
        const fresh = node.getAttribute('data-nx-status') === 'home' ? root.NexusViewsHome.status(ctx, k) : root.NexusViewsDashboard.status(ctx, k);
        node.replaceWith(fresh);
      }
      return true;
    }

    const VIEWS = { home: ['NexusViewsDashboard', 'dashboard'], assignments: ['NexusViewsHome', 'assignments'], calendar: ['NexusViewsHome', 'calendar'], courses: ['NexusViewsHome', 'courses'], search: ['NexusViewsTools', 'search'],
      library: ['NexusViewsTools', 'library'], grades: ['NexusViewsGrades', 'grades'], gpa: ['NexusViewsGrades', 'gpa'], settings: ['NexusViewsSettings', 'settings'] };

    function draw() {
      const ctx = state.ctx; if (!ctx || state.destroyed) return;
      // The GPA calculator lives inside Grades now. An old address or saved view still lands there.
      if (state.view === 'gpa') { state.view = 'grades'; state.params = { ...(state.params || {}), tab: 'gpa' }; }
      const k = root.NexusKit.make(doc); const { h } = k;
      const theme = root.NexusThemes.resolve(ctx.settings, ctx.prefersDark);
      root.NexusStyles.themeElement(host, theme);
      const features = ctx.settings.features;
      const nav = visibleNav(features);
      if (!nav.some(([id]) => id === state.view)) state.view = 'home';   // a view whose feature was turned off falls back to the dashboard
      const [ns, fn] = VIEWS[state.view];
      const scrollTop = options.scroller ? options.scroller.scrollTop : 0;
      let body;
      if (ctx.restricted) body = restricted(k, ctx);
      else try { body = root[ns][fn](ctx, state.params); } catch (error) { body = h('div', { class: 'errorbox' }, h('p', {}, 'This screen could not be drawn: ' + String(error.message || error)), h('p', { class: 'small' }, 'Your data is safe. Try another screen, or show the original Schoology page.')); }
      const bg = theme.background.enabled && ctx.background && /^data:image\/(png|jpeg|webp);base64,/.test(ctx.background);
      const bgLayer = bg ? h('div', { 'aria-hidden': 'true', style: { position: 'fixed', inset: '0', 'background-image': `url("${ctx.background}")`, 'background-size': 'var(--nx-bg-fit)', 'background-position': 'var(--nx-bg-pos)', opacity: 'var(--nx-bg-opacity)', filter: 'blur(var(--nx-bg-blur))', 'pointer-events': 'none' } }) : null;
      const look = ctx.ui.lookOpen ? h('div', { class: 'lookpop', style: options.chrome === 'flow' ? { top: '64px', right: '20px' } : { left: '232px', bottom: '16px' } },
        root.NexusViewsSettings.lookPanel(ctx, k, { close: k.btn(k.ico('close', 16), () => { ctx.ui.lookOpen = false; draw(); }, { kind: 'quiet', aria: 'Close appearance' }), link: k.btn('All appearance settings', () => { ctx.ui.lookOpen = false; act.go('settings', { tab: 'appearance' }); }, { kind: 'quiet' }) })) : null;
      const coverModal = root.NexusViewsCover.editor(ctx, k);
      if (options.chrome === 'flow') {
        U.setChildren(host, bgLayer, h('main', { class: 'page', id: 'nx-main', tabindex: '-1' }, body), look, coverModal);
      } else {
        const pinned = ctx.courseViews.filter((x) => x.pinned && !x.hidden);
        U.setChildren(host, bgLayer,
          h('div', { class: 'shell', style: { position: 'relative' } },
            h('nav', { class: 'side', 'aria-label': 'Nexus' },
              h('div', { class: 'brand' }, h('span', { 'aria-hidden': 'true' }, '◆'), 'Nexus'),
              nav.map(([id, label, icon]) => h('a', { href: '#' + id, 'aria-current': id === state.view ? 'page' : null, on: { click: (e) => { e.preventDefault(); act.go(id); } } }, k.ico(icon, 16), label)),
              features.navigation && pinned.length ? [h('h3', {}, 'Pinned courses'), pinned.map((x) => h('a', { href: '#courses', title: 'Open assignments for ' + x.name, on: { click: (e) => { e.preventDefault(); act.go('assignments', { courseId: x.id, view: 'all' }); } } }, k.dot(x.color), x.name))] : null,
              h('div', { style: { 'margin-top': '14px' } }, h('button', { type: 'button', class: 'navbtn', 'aria-expanded': String(!!ctx.ui.lookOpen), on: { click: () => { ctx.ui.lookOpen = !ctx.ui.lookOpen; draw(); } } }, k.ico('palette', 16), 'Appearance')),
              options.sideExtra ? options.sideExtra(ctx) : null),
            h('main', { class: 'main', id: 'nx-main' }, body)),
          look, coverModal,
          options.onboarding !== false && !ctx.settings.onboarded ? root.NexusViewsSettings.onboarding(ctx) : null);
      }
      if (coverModal) { const dlg = coverModal.querySelector('[role=dialog]'); if (dlg && !host.contains(host.getRootNode().activeElement || null)) dlg.focus({ preventScroll: true }); }
      if (options.scroller) options.scroller.scrollTop = scrollTop;
      if (options.afterDraw) options.afterDraw(ctx);
    }

    /** Shown when this tab's Schoology account cannot be confirmed: no one's data, and a plain way forward. */
    function restricted(k, ctx) {
      const { h } = k;
      return h('div', { class: 'card stack', role: 'alert' }, h('h2', {}, ctx.restrictedWhy === 'other-account' ? 'This looks like a different Schoology account' : 'Nexus cannot tell which account this is'),
        h('p', {}, ctx.restrictedWhy === 'other-account' ? 'The saved information belongs to another account, so it is hidden here. Press refresh on this account to collect its own information. Nothing from the other account is shown or sent anywhere.'
          : 'Your saved information is hidden until Nexus can confirm whose Schoology this is. This usually fixes itself once you are signed in and the page has loaded.'),
        options.refreshButton ? options.refreshButton(ctx, k) : null);
    }

    // Storage changes redraw, but never while someone is typing: their text must not be wiped.
    const typing = () => { const a = (host.getRootNode && host.getRootNode().activeElement) || doc.activeElement; return a && (a.tagName === 'TEXTAREA' || (a.tagName === 'INPUT' && /text|search|number/.test(a.type))) && host.contains(a); };
    let timer = 0, burst = 0, burstLight = true;
    const LIGHT = new Set(['sync', 'nx:index', 'indexRun', 'autoAt']);     // changes that only move the progress line
    const onChange = (changes, areaName) => {
      if (areaName !== 'local' || state.destroyed) return;
      // Quiet for 150 ms, but never later than one second after the first change: a busy refresh must not freeze the screen.
      if (!timer) { burst = Date.now(); burstLight = true; }
      if (!Object.keys(changes || {}).every((key) => LIGHT.has(key))) burstLight = false;
      clearTimeout(timer);
      timer = setTimeout(() => { timer = 0; if (typing()) { state.pending = true; return; } reload(burstLight); }, Math.max(0, Math.min(150, burst + 1000 - Date.now())));
    };
    c.storage.onChanged.addListener(onChange);
    life.add(() => { c.storage.onChanged.removeListener(onChange); clearTimeout(timer); });
    life.listen(host, 'focusout', () => { if (state.pending) { state.pending = false; life.timeout(reload, 50); } });
    reload();
    return {
      reload, go: act.go, state, act,
      destroy() { state.destroyed = true; state.token++; life.dispose(); U.setChildren(host); host.classList.remove('flow'); },
    };
  }

  root.NexusApp = { mount, NAV, visibleNav };
})(globalThis);
