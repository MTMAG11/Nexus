// The Nexus interface as one component. The extension's own page and the in-page overlay both mount it, so a
// feature is built once. It reads storage, draws one view, and asks the background worker to change anything.
(function (root) {
  'use strict';
  const U = root.NexusUtil;

  const NAV = [
    ['home', 'Home', () => true], ['assignments', 'Assignments', (f) => f.assignments], ['calendar', 'Calendar', (f) => f.assignments], ['courses', 'Courses', (f) => f.courseAppearance || f.navigation],
    ['search', 'Search', (f) => f.search], ['library', 'Bookmarks and notes', (f) => f.bookmarks || f.notes], ['grades', 'Grades', (f) => f.grades], ['gpa', 'GPA', (f) => f.grades], ['settings', 'Settings', () => true],
  ];

  function mount(options) {
    const { doc, host, env, send, area } = options;
    const state = { view: options.view || 'home', params: options.params || {}, ctx: null, ui: {}, token: 0, pending: false };
    const c = root.chrome;

    root.NexusStyles.install(options.styleTarget || doc);
    host.classList.add('nx');

    const act = {
      op: (name, args) => send({ type: 'nxOp', name, args }),
      settings: (patch) => send({ type: 'nxSettings', patch }),
      resetSettings: () => send({ type: 'nxSettings', reset: true }),
      eraseAll: () => send({ type: 'nxEraseAll' }).then(() => reload()),
      setBackground: (dataUrl) => send({ type: 'nxBackground', dataUrl }),
      go(view, params, replace) { state.view = view; state.params = params || {}; if (options.onRoute) options.onRoute(view, state.params, !!replace); draw(); },
      rerender: () => draw(),
      refresh: (mode) => send(env === 'page' ? { type: 'nxRefresh' } : { type: 'startSync', mode }).then((r) => { if (!r || !r.ok) act.toast((r && r.error) || 'Could not start.'); }),
      confirm: (text) => (options.confirm ? options.confirm(text) : root.confirm(text)),
      toast(text) { const t = U.h(doc, 'div', { class: 'toast', role: 'status' }, text); host.append(t); setTimeout(() => t.remove(), 3500); },
      async bytes() { try { return await c.storage.local.getBytesInUse(null); } catch (_) { return null; } },
      async requestPermission(name) { try { return await c.permissions.request({ permissions: [name] }); } catch (_) { return false; } },
      pingDesk: () => send({ type: 'native', message: { type: 'ping' } }),
      openPage: (path) => send({ type: 'openPage', path }),
    };

    async function reload() {
      const token = ++state.token;
      const ctx = await root.NexusModel.load(area);
      if (token !== state.token) return;
      Object.assign(ctx, { doc, act, ui: state.ui, env });
      state.ctx = ctx; draw();
    }

    function draw() {
      const ctx = state.ctx; if (!ctx) return;
      const { h } = root.NexusKit.make(doc);
      const theme = root.NexusThemes.resolve(ctx.settings, ctx.prefersDark);
      root.NexusStyles.themeElement(host, theme);
      const features = ctx.settings.features;
      const nav = NAV.filter(([, , show]) => show(features));
      // A view whose feature was turned off falls back to Home instead of showing nothing.
      if (!nav.some(([id]) => id === state.view)) state.view = 'home';
      const views = { home: 'NexusViewsHome.dashboard', assignments: 'NexusViewsHome.assignments', calendar: 'NexusViewsHome.calendar', courses: 'NexusViewsHome.courses', search: 'NexusViewsTools.search',
        library: 'NexusViewsTools.library', grades: 'NexusViewsGrades.grades', gpa: 'NexusViewsGrades.gpa', settings: 'NexusViewsSettings.settings' };
      const [ns, fn] = views[state.view].split('.');
      const pageOnly = env === 'page' && state.view === 'settings';
      let body;
      try { body = pageOnly ? h('div', { class: 'stack' }, h('h1', {}, 'Settings'), h('p', {}, 'Settings, themes, privacy controls and the Nexus Desk link open in their own page.'), root.NexusKit.make(doc).btn('Open settings', () => act.openPage('app/app.html#settings'), { kind: 'primary' })) : root[ns][fn](ctx, state.params); } catch (error) { body = h('div', { class: 'notice bad' }, h('p', {}, 'This screen could not be drawn: ' + String(error.message || error)), h('p', { class: 'small' }, 'Your data is safe. Try another screen, or turn the interface off in Settings.')); }
      const pinned = ctx.courseViews.filter((x) => x.pinned && !x.hidden);
      const bg = theme.background.enabled && ctx.background && /^data:image\/(png|jpeg|webp);base64,/.test(ctx.background);
      host.replaceChildren(
        bg ? h('div', { 'aria-hidden': 'true', style: { position: 'fixed', inset: '0', 'background-image': `url("${ctx.background}")`, 'background-size': 'var(--nx-bg-fit)', 'background-position': 'var(--nx-bg-pos)', opacity: 'var(--nx-bg-opacity)', filter: 'blur(var(--nx-bg-blur))', 'pointer-events': 'none' } }) : null,
        h('div', { class: 'shell', style: { position: 'relative' } },
          h('nav', { class: 'side', 'aria-label': 'Nexus' },
            h('div', { class: 'brand' }, h('span', { 'aria-hidden': 'true' }, '◆'), 'Nexus'),
            nav.map(([id, label]) => h('a', { href: '#' + id, 'aria-current': id === state.view ? 'page' : null, on: { click: (e) => { e.preventDefault(); act.go(id); } } }, label)),
            features.navigation && pinned.length ? [h('h3', {}, 'Pinned courses'), pinned.map((x) => h('a', { href: '#courses', title: 'Open assignments for ' + x.name, on: { click: (e) => { e.preventDefault(); act.go('assignments', { courseId: x.id, view: 'all' }); } } }, root.NexusKit.make(doc).dot(x.color), x.name))] : null,
            options.sideExtra ? options.sideExtra(ctx) : null),
          h('main', { class: 'main', id: 'nx-main' }, ctx.settings.onboarded ? null : null, body)),
        ctx.settings.onboarded ? null : root.NexusViewsSettings.onboarding(ctx));
      if (options.afterDraw) options.afterDraw(ctx);
    }

    // Storage changes redraw, but never while someone is typing: their text must not be wiped.
    let timer;
    const typing = () => { const a = (host.getRootNode && host.getRootNode().activeElement) || doc.activeElement; return a && (a.tagName === 'TEXTAREA' || (a.tagName === 'INPUT' && /text|search|number/.test(a.type))) && host.contains(a); };
    const onChange = (_, areaName) => {
      if (areaName !== 'local') return;
      clearTimeout(timer);
      timer = setTimeout(() => { if (typing()) { state.pending = true; return; } reload(); }, 150);
    };
    c.storage.onChanged.addListener(onChange);
    host.addEventListener('focusout', () => { if (state.pending) { state.pending = false; setTimeout(reload, 50); } });
    reload();
    return { reload, go: act.go, state, destroy() { c.storage.onChanged.removeListener(onChange); host.replaceChildren(); } };
  }

  root.NexusApp = { mount, NAV };
})(globalThis);
