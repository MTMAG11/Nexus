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
    ['library', 'Bookmarks', 'bookmark', (f) => f.bookmarks || f.notes], ['gpa', 'GPA', 'grades', (f) => f.grades], ['settings', 'Settings', 'settings', () => true],
  ];
  const visibleNav = (features) => NAV.filter(([, , , show]) => show(features));

  /**
   * The top navigation bar, used by the Schoology page. Real links (/home#nexus/<view>), so back, forward, reload
   * and "open in new tab" all work. `native` items keep Schoology's own messages and account menus in Schoology's header.
   */
  function topnav(doc, ctx, active, options = {}) {
    const k = root.NexusKit.make(doc); const { h, ico } = k;
    const base = (ctx.origin || (doc.defaultView && doc.defaultView.location.origin) || '') + '/home';
    return h('nav', { class: 'topnav', 'aria-label': 'Nexus' },
      h('a', { class: 'brand', href: base + root.NexusKit.formatHash('home'), on: { click: (e) => options.go && (e.preventDefault(), options.go('home')) } }, h('span', { class: 'brandmark', 'aria-hidden': 'true' }, 'N'), 'Nexus'),
      visibleNav(ctx.settings.features).filter(([id]) => id !== 'settings').map(([id, label, icon]) => h('a', { class: 'item', href: base + root.NexusKit.formatHash(id), title: label, 'aria-current': id === active ? 'page' : null,
        on: { click: (e) => { if (options.go && !(e.ctrlKey || e.metaKey || e.shiftKey || e.button)) { e.preventDefault(); options.go(id); } } } }, ico(icon, 17), h('span', { class: 'lbl' }, label))),
      h('span', { class: 'spacer' }),
      options.extra || null,
      h('a', { class: 'item', href: base + root.NexusKit.formatHash('settings'), title: 'Settings', 'aria-current': active === 'settings' ? 'page' : null,
        on: { click: (e) => { if (options.go && !(e.ctrlKey || e.metaKey || e.shiftKey || e.button)) { e.preventDefault(); options.go('settings'); } } } }, ico('settings', 17), h('span', { class: 'lbl' }, 'Settings')));
  }

  function mount(options) {
    const { doc, host, env, send, area } = options;
    const life = U.life();
    const state = { view: options.view || 'home', params: options.params || {}, ctx: null, ui: {}, token: 0, pending: false, destroyed: false };
    const c = root.chrome;

    root.NexusStyles.install(options.styleTarget || doc);
    host.classList.add('nx');
    if (options.chrome === 'topnav') host.classList.add('flow');

    const refreshOp = (mode) => send(env === 'page' ? { type: 'nxRefresh' } : { type: 'startSync', mode });
    const act = {
      op: (name, args) => send({ type: 'nxOp', name, args, userId: options.userId ? options.userId() : undefined }),
      settings: (patch) => send({ type: 'nxSettings', patch }),
      resetSettings: () => send({ type: 'nxSettings', reset: true }),
      eraseAll: () => send({ type: 'nxEraseAll' }).then(() => reload()),
      setBackground: (dataUrl) => send({ type: 'nxBackground', dataUrl }),
      go(view, params, replace, silent) {
        state.view = view; state.params = params || {};
        if (options.onRoute && !silent) options.onRoute(view, state.params, !!replace);
        draw();
      },
      rerender: () => draw(),
      refresh: (mode) => refreshOp(mode).then((r) => { if (!r || !r.ok) act.toast((r && r.error) || 'Could not start.'); }),
      cancelRefresh: () => send(env === 'page' ? { type: 'nxCancel' } : { type: 'cancelSync' }),
      confirm: (text) => (options.confirm ? options.confirm(text) : root.confirm(text)),
      toast(text) { const t = U.h(doc, 'div', { class: 'toast', role: 'status' }, text); host.append(t); life.timeout(() => t.remove(), 3500); },
      async bytes() { try { return await c.storage.local.getBytesInUse(null); } catch (_) { return null; } },
      async requestPermission(name) { try { return await c.permissions.request({ permissions: [name] }); } catch (_) { return false; } },
      pingDesk: () => send({ type: 'native', message: { type: 'ping' } }),
      openPage: (path) => send({ type: 'openPage', path }),
      setFallback: options.setFallback || null,
    };

    async function reload() {
      if (state.destroyed) return;
      const token = ++state.token;
      const ctx = await root.NexusModel.load(area, Date.now(), options.identity ? options.identity() : undefined);
      if (token !== state.token || state.destroyed) return;     // a newer load, or this view is gone: never draw stale data
      Object.assign(ctx, { doc, act, ui: state.ui, env });
      state.ctx = ctx; draw();
    }

    const VIEWS = { home: ['NexusViewsDashboard', 'dashboard'], assignments: ['NexusViewsHome', 'assignments'], calendar: ['NexusViewsHome', 'calendar'], courses: ['NexusViewsHome', 'courses'], search: ['NexusViewsTools', 'search'],
      library: ['NexusViewsTools', 'library'], grades: ['NexusViewsGrades', 'grades'], gpa: ['NexusViewsGrades', 'gpa'], settings: ['NexusViewsSettings', 'settings'] };

    function draw() {
      const ctx = state.ctx; if (!ctx || state.destroyed) return;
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
      if (options.chrome === 'topnav') {
        U.setChildren(host, bgLayer,
          topnav(doc, ctx, state.view, { go: (id) => act.go(id), extra: options.navExtra ? options.navExtra(ctx, k) : null }),
          h('main', { class: 'page', id: 'nx-main', tabindex: '-1' }, body));
      } else {
        const pinned = ctx.courseViews.filter((x) => x.pinned && !x.hidden);
        U.setChildren(host, bgLayer,
          h('div', { class: 'shell', style: { position: 'relative' } },
            h('nav', { class: 'side', 'aria-label': 'Nexus' },
              h('div', { class: 'brand' }, h('span', { 'aria-hidden': 'true' }, '◆'), 'Nexus'),
              nav.map(([id, label, icon]) => h('a', { href: '#' + id, 'aria-current': id === state.view ? 'page' : null, on: { click: (e) => { e.preventDefault(); act.go(id); } } }, k.ico(icon, 16), label)),
              features.navigation && pinned.length ? [h('h3', {}, 'Pinned courses'), pinned.map((x) => h('a', { href: '#courses', title: 'Open assignments for ' + x.name, on: { click: (e) => { e.preventDefault(); act.go('assignments', { courseId: x.id, view: 'all' }); } } }, k.dot(x.color), x.name))] : null,
              options.sideExtra ? options.sideExtra(ctx) : null),
            h('main', { class: 'main', id: 'nx-main' }, body)),
          options.onboarding !== false && !ctx.settings.onboarded ? root.NexusViewsSettings.onboarding(ctx) : null);
      }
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
    let timer = 0;
    const onChange = (_, areaName) => {
      if (areaName !== 'local' || state.destroyed) return;
      clearTimeout(timer);
      timer = setTimeout(() => { timer = 0; if (typing()) { state.pending = true; return; } reload(); }, 150);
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

  root.NexusApp = { mount, NAV, topnav, visibleNav };
})(globalThis);
