// The part of Nexus that runs on Schoology pages.
//
// How it is built:
//  - One controller decides, from the settings and the page, which PARTS should exist (theme, launcher, workspace,
//    page chrome, welcome tour, palette). A settings change updates parts in place; it never tears everything down,
//    so a theme change cannot lose your place in the tour, your scroll position or the open screen.
//  - Every part owns what it starts (listeners, timers, observers, DOM) and removes all of it when it is destroyed.
//  - The redesigned workspace is part of the page flow (below Schoology's own header), not a layer over it. Native
//    content is hidden only after the workspace has drawn, only with one reversible attribute, and is restored by one
//    function that every "Show original Schoology" control uses.
//  - It does no network requests of its own and never reads more than the page already shows.
(() => {
  'use strict';
  if (globalThis.__nexusExtensionPage) return;
  globalThis.__nexusExtensionPage = true;

  // The test version and the one from the store are two extensions to Chrome. On one page only the first shows itself; the other says so in its popup.
  const COPY = 'data-nexus-copy', me = String(chrome.runtime.id || ''), there = document.documentElement.getAttribute(COPY);
  if (there && there !== me) {
    if (window.top === window && chrome.runtime.onMessage) chrome.runtime.onMessage.addListener((m, _sender, reply) => { if (m && m.type === 'nxTabState') reply({ ok: true, copy: true, original: false, active: false, parts: [] }); return false; });
    return;
  }
  document.documentElement.setAttribute(COPY, me);

  const U = NexusUtil, S = NexusSettings, T = NexusThemes;
  const KEY = NexusStore.KEYS.settings;
  const FLAG = 'nexus-ext-original';          // per-tab "show the original" switch
  const HIDDEN = 'data-nx-hidden';
  const sendRaw = (message) => new Promise((resolve) => { try { chrome.runtime.sendMessage(message, (r) => resolve(chrome.runtime.lastError ? { ok: false } : r)); } catch (_) { resolve({ ok: false }); } });
  const identity = () => ({ host: globalThis.__nexusTestHost || location.host, userId: NexusScope.detectUser(document) });   // the override exists only so tests can stand in for a school
  /** Every request that changes data says which account THIS tab shows, so a slow request cannot land in another account. */
  const send = (message) => sendRaw(message.type === 'nxOp' ? { ...message, userId: identity().userId } : message);

  const ctl = { settings: S.sanitize(undefined), parts: new Map(), href: '', recorded: '', busy: false, again: false, failed: false, sheet: null, life: U.life() };
  globalThis.__nexusController = ctl;     // read by the tests

  const testPath = () => globalThis.__nexusTestPath;
  const path = () => testPath() || location.pathname;
  function pageKind() {
    const p = path();
    if (p === '/' || /^\/home\/?$/.test(p)) return 'home';
    if (/^\/course\/\d+/.test(p)) return 'course';
    if (/^\/assignment\/\d+/.test(p)) return 'assignment';
    if (/^\/grades\/grades\/?$/.test(p)) return 'gradereport';
    return 'other';
  }
  /** Pages where Nexus must not put anything of its own: tests, submissions, uploads and embedded tools keep Schoology's own screen. */
  const protectedPage = () => window.top !== window || /\/(take|submit|submission|quiz|test|exam|upload|embed|lti|external_tool|iframe)(\/|$|\?)/i.test(path()) || /^\/(login|logout|register|iapi|api)/.test(path());
  const assignmentId = () => (/^\/assignment\/(\d+)/.exec(path()) || [])[1];
  const courseId = () => (/^\/course\/(\d+)/.exec(path()) || [])[1];

  const originalShown = () => { try { return sessionStorage.getItem(FLAG) === '1'; } catch (_) { return false; } };
  const writeOriginal = (on) => { try { if (on) sessionStorage.setItem(FLAG, '1'); else sessionStorage.removeItem(FLAG); } catch (_) { /* private mode */ } };
  const navigate = (url) => (globalThis.__nexusNavigate || ((u) => location.assign(u)))(url);

  // ---- the route of the Nexus workspace: /home#nexus/<view>
  const route = () => (pageKind() === 'home' ? NexusKit.parseHash(location.hash) : null);
  function writeRoute(view, params, replace) {
    const next = location.pathname + location.search + NexusKit.formatHash(view, params);
    try { history[replace ? 'replaceState' : 'pushState'](null, '', next); } catch (_) { /* not allowed here */ }
  }
  function clearRoute() { if (/^#nexus\//.test(location.hash)) { try { history.replaceState(null, '', location.pathname + location.search); } catch (_) { /* ignore */ } } }

  /** One way to see the original Schoology again. Everything that offers it calls this. */
  function showOriginal(on = true) {
    writeOriginal(on);
    if (on) clearRoute();
    reconcile();
  }
  /** Opens the Nexus workspace from any page in any mode. */
  function openNexus(view = 'home', params = {}) {
    writeOriginal(false);
    if (pageKind() === 'home') { writeRoute(view, params, false); reconcile(); return; }
    navigate(location.origin + '/home' + NexusKit.formatHash(view, params));
  }

  // Every Customize button opens Studio. On one of Schoology's own pages that means a visit to Home, and afterwards the page is opened again, scrolled as it was.
  const BACK = 'nexus-ext-back', here = () => location.pathname + location.search + location.hash;
  const keep = (v) => { try { if (v) sessionStorage.setItem(BACK, JSON.stringify(v)); else sessionStorage.removeItem(BACK); } catch (_) { /* private mode: Studio then ends on Home */ } };
  const kept = () => { try { const v = JSON.parse(sessionStorage.getItem(BACK)); return v && typeof v.url === 'string' && /^\/(?!\/)/.test(v.url) ? v : null; } catch (_) { return null; } };
  function openStudio() {
    const space = ctl.parts.get('workspace'); if (space) return space.app.customize();
    keep({ url: here(), y: window.scrollY, original: originalShown() }); openNexus('home', { make: 1 });
  }
  /** For Studio: how to go back to the page that asked for it, if one of Schoology's did. */
  function cameFrom() {
    const v = kept(); keep(null); if (!v) return null;
    return () => { writeOriginal(!!v.original); if (v.url === here().replace(/#nexus.*$/, '')) { clearRoute(); reconcile(); window.scrollTo(0, v.y); return; } keep({ ...v, arrive: true }); navigate(location.origin + v.url); };
  }
  function arrive() { const v = kept(); if (!v || !v.arrive) return; keep(null); if (v.url === here()) { const go = () => window.scrollTo(0, Number(v.y) || 0); go(); if (document.readyState !== 'complete') window.addEventListener('load', go, { once: true }); } }

  // ---- what is not on every page
  // The manifest puts the workspace's screens on Schoology's home page and the what-if panel on the grade report. Anywhere else they are fetched from
  // the extension itself the first time something needs them, so that an ordinary page does not carry them.
  const HERE = { art: () => !!globalThis.NexusStage && Object.keys(NexusLive.SETS).every((set) => NexusStage.sets[set]), screens: () => !!globalThis.NexusApp, report: () => !!globalThis.NexusWhatIfPage };
  const NEEDS = { workspace: 'screens', onboarding: 'screens', whatif: 'report' };
  const coming = new Map();
  function load(name) {
    if (HERE[name]()) return Promise.resolve(true);
    if (!coming.has(name)) coming.set(name, sendRaw({ type: 'nxParts', name }).then(() => { coming.delete(name); return HERE[name](); }));
    return coming.get(name);
  }

  /** A shadow-DOM host for our own interface, so Schoology's CSS can't reach in and ours can't leak out. */
  function shadowHost(id, style) {
    document.getElementById(id)?.remove();
    const host = document.createElement('div');
    host.id = id;
    host.setAttribute('style', 'all:initial;' + style);
    const shadow = host.attachShadow({ mode: 'open' });
    const inner = document.createElement('div');
    shadow.append(inner);
    NexusStyles.install(shadow);
    inner.classList.add('nx');
    return { host, shadow, inner };
  }
  const fixedHost = (id, style) => { const p = shadowHost(id, style); p.inner.style.background = 'transparent'; document.documentElement.append(p.host); return p; };

  // ---- the page theme: variables, and a reversible recolor of native elements. No filter, no inversion.
  const PAGE_CSS = `
html[data-nexus-mode]{accent-color:var(--nx-accent)}
html[data-nexus-mode] ::selection{background:color-mix(in srgb,var(--nx-accent) 35%,transparent)}
html[data-nexus-mode] :focus-visible{outline-color:var(--nx-accent)}
html[data-nexus-dark]{color-scheme:dark}
html[data-nexus-mode] body{background-color:var(--nx-bg)!important}
html[data-nexus-theme] [data-nx-bg=surface]{background-color:var(--nx-surface)!important}
html[data-nexus-theme] [data-nx-bg=surface2]{background-color:var(--nx-surface2)!important}
html[data-nexus-theme] [data-nx-fg=text]{color:var(--nx-text)!important}
html[data-nexus-theme] [data-nx-fg=muted]{color:var(--nx-text-muted)!important}
html[data-nexus-theme] [data-nx-flat]{background-image:none!important}
html[data-nexus-theme] [data-nx-bd]{border-color:var(--nx-border)!important}
html[data-nexus-theme] [data-nx-ink~=fill]{fill:var(--nx-text-muted)!important}
html[data-nexus-theme] [data-nx-ink~=line]{stroke:var(--nx-text-muted)!important}
html[data-nexus-theme] [data-nx-bar]{background-color:var(--nx-sidebar)!important;background-image:none!important;border-color:color-mix(in srgb,var(--nx-sidebar-text) 14%,var(--nx-sidebar))!important}
html[data-nexus-theme] [data-nx-barink]{color:var(--nx-sidebar-text)!important}
html[data-nexus-theme] [data-nx-ink~=barfill]{fill:var(--nx-sidebar-text)!important}
html[data-nexus-theme] [data-nx-ink~=barline]{stroke:var(--nx-sidebar-text)!important}
html[data-nexus-dark] [data-nx-bg] a:not([data-nx-fg]):not([class*=btn]):not([class*=button]){color:var(--nx-accent)}
html[data-nexus-rounded] [data-nx-bg=surface],html[data-nexus-rounded] [data-nx-bg=surface2]{border-radius:calc(var(--nx-radius) + 4px)!important}
html[data-nexus-zoom] body{zoom:var(--nx-zoom)}
html[data-nexus-rail="full"]{--nx-rail-at:clamp(52px,(100vw - 760px)*99,84px)}
html[data-nexus-rail="compact"]{--nx-rail-at:52px}
html[data-nexus-rail="float"]{--nx-rail-at:clamp(0px,(100vw - 760px)*99,84px)}
html[data-nexus-rail="wide"]{--nx-rail-at:clamp(52px,(100vw - 900px)*99,var(--nx-rail-w,192px))}
html:is([data-nexus-rail="full"],[data-nexus-rail="compact"],[data-nexus-rail="float"],[data-nexus-rail="wide"]) body{margin-left:var(--nx-rail-at)!important}
html[data-nexus-rail="top"] body{margin-top:56px!important}
html[data-nexus-over="studio"] #nexus-ext-rail{display:none!important}
html[data-nexus-over="dialog"] #nexus-ext-rail{z-index:-1!important}
[${HIDDEN}]{display:none!important}
/* Schoology's bar is the top edge of the same frame as the side bar: one color, the theme's type, the same touch under the pointer, and a page with a rounded corner set into it. */
html[data-nexus-bar] #header :is(a,button)[data-nx-barink]{font-family:var(--nx-font)!important;border-radius:min(var(--nx-radius),12px);transition:background-color .15s,opacity .15s}
@media (hover:hover){html[data-nexus-bar] #header :is(a,button)[data-nx-barink]:hover{background-color:color-mix(in srgb,var(--nx-sidebar-text) 10%,transparent)!important}}
html[data-nexus-bar] #header :is(a,button):focus-visible{outline:2px solid var(--nx-accent)!important;outline-offset:-2px}
html[data-nexus-bar]:is([data-nexus-rail="full"],[data-nexus-rail="compact"],[data-nexus-rail="wide"]) #header+:is(#nexus-ext-workspace,#nexus-ext-chrome){position:relative!important}
html[data-nexus-bar]:is([data-nexus-rail="full"],[data-nexus-rail="compact"],[data-nexus-rail="wide"]) #header+:is(#nexus-ext-workspace,#nexus-ext-chrome)::before{content:"";position:absolute;z-index:2;left:0;top:0;width:var(--in);height:var(--in);--in:min(calc(var(--nx-radius)*1.6),18px);pointer-events:none;background:radial-gradient(circle at 100% 100%,transparent calc(var(--in) - .5px),var(--nx-sidebar) var(--in))}
html[data-nexus-bar] #header[data-nx-bar],html[data-nexus-bar] #header>[data-nx-bar]{border-bottom-color:transparent!important;box-shadow:none!important}
html[data-nexus-nologo] #header [data-nx-logo]{display:none!important}`;
  function ensureSheet() {
    try {
      if (!ctl.sheet) { ctl.sheet = new CSSStyleSheet(); ctl.sheet.replaceSync(PAGE_CSS); }
      if (!document.adoptedStyleSheets.includes(ctl.sheet)) document.adoptedStyleSheets = [...document.adoptedStyleSheets, ctl.sheet];
    } catch (_) { /* no constructable sheets: native hiding then uses inline style below */ }
  }
  function dropSheet() { if (!ctl.parts.has('theme') && !ctl.parts.has('workspace') && !ctl.parts.has('rail') && !ctl.parts.has('logo') && ctl.sheet) document.adoptedStyleSheets = document.adoptedStyleSheets.filter((s) => s !== ctl.sheet); }

  // ---------------------------------------------------------------- parts
  // A part is { update(ctx, settings), destroy() }. destroy() must undo everything the part did.

  function themePart(ctx, settings) {
    const html = document.documentElement;
    const recolor = NexusRecolor.create(document);
    let last = '';
    const part = {
      update(c, s) {
        const theme = ctl.trying || T.resolve(s, c.prefersDark);
        const dark = theme.base === 'dark';
        const sig = JSON.stringify([theme, s.mode, s.page]);
        if (sig === last) return;
        last = sig;
        if (ctl.parts.has('workspace')) NexusStyles.shift(html, theme); else html.__nxWorn = theme.id;      // Schoology's page is put away then: only its bar is there to change color
        for (const [k, v] of Object.entries(T.variables(theme))) html.style.setProperty(k, v);
        html.toggleAttribute('data-nexus-bar', s.mode === 'redesigned' && !s.page.schoolBar);
        html.setAttribute('data-nexus-mode', s.mode);
        html.setAttribute('data-nexus-theme', theme.id);
        if (dark) html.setAttribute('data-nexus-dark', ''); else html.removeAttribute('data-nexus-dark');
        if (s.page.rounded) html.setAttribute('data-nexus-rounded', ''); else html.removeAttribute('data-nexus-rounded');
        if (s.page.zoom !== 1) { html.setAttribute('data-nexus-zoom', ''); html.style.setProperty('--nx-zoom', String(s.page.zoom)); } else html.removeAttribute('data-nexus-zoom');
        ensureSheet();
        recolor.update(dark, s.mode === 'redesigned' && !s.page.schoolBar);          // restarts only when light/dark changed; otherwise the attributes already point at tokens
      },
      destroy() {
        recolor.stop();
        for (const k of [...html.style]) if (k.startsWith('--nx-')) html.style.removeProperty(k);
        for (const a of ['data-nexus-mode', 'data-nexus-theme', 'data-nexus-dark', 'data-nexus-rounded', 'data-nexus-zoom', 'data-nexus-bar']) html.removeAttribute(a);
        ctl.parts.delete('theme'); dropSheet();
      },
    };
    part.update(ctx, settings);
    return part;
  }

  // ---- the school's logo in Schoology's header (Redesigned, unless you ask to keep it)
  // Only the school's own branding goes. Schoology marks it data-sgy-sitenav="custom-header-logo" for every school, and
  // draws a divider between it and its own logo, which stays. A header without that marker is left exactly as it is.
  function logoElements(header) {
    const out = [...header.querySelectorAll('[class*="CustomBrandingLogo-vertical-strip"]')];
    for (const box of header.querySelectorAll('[data-sgy-sitenav="custom-header-logo"]')) {
      // if Schoology's drawn logo is inside the same box, only the school's picture goes
      const pictures = box.querySelector('svg') ? [...box.querySelectorAll('img')] : [box];
      out.push(...pictures);
    }
    return out;
  }
  /** The outermost box that holds only this logo, so its padding and column go with it and the menu moves over. */
  function logoBox(el, header) {
    let box = el;
    for (let up = box.parentElement; up && up !== header && !/^(NAV|UL|OL|HEADER)$/.test(up.tagName); up = box.parentElement) {
      if ([...up.children].some((c) => c !== box) || [...up.childNodes].some((n) => n.nodeType === 3 && n.textContent.trim())) break;
      box = up;
    }
    return box;
  }
  function logoPart() {
    const html = document.documentElement;
    let timer = 0;
    const mark = () => {
      timer = 0;
      const header = nativeHeader();
      if (!header) return;
      for (const el of logoElements(header)) if (!el.closest('[data-nx-logo]')) logoBox(el, header).setAttribute('data-nx-logo', '');
    };
    ensureSheet();
    html.setAttribute('data-nexus-nologo', '');
    mark();
    // Schoology draws its header late and redraws it.
    const watch = new MutationObserver(() => { if (!timer) timer = setTimeout(mark, 100); });
    watch.observe(document.body, { childList: true, subtree: true });
    return {
      update() { mark(); },
      destroy() {
        watch.disconnect(); clearTimeout(timer);
        html.removeAttribute('data-nexus-nologo');
        for (const el of document.querySelectorAll('[data-nx-logo]')) el.removeAttribute('data-nx-logo');
        ctl.parts.delete('logo'); dropSheet();
      },
    };
  }

  // ---- launcher button and panel
  function noteBox(k, ctx, row) {
    const { h, btn } = k;
    const existing = ctx.data.notes[row.key];
    const area = h('textarea', { 'aria-label': 'Private note', placeholder: 'A private note about this assignment', maxlength: 5000 });
    area.value = existing ? existing.text : '';
    return h('div', { class: 'stack' }, area, btn('Save note', () => send({ type: 'nxOp', name: 'setNote', args: { key: row.key, text: area.value } })));
  }

  /** The bookmark of the page you are on, if there is one; and the one press that adds or removes it. */
  const bookmarkHere = (ctx) => { const url = location.href.split('#')[0]; return ctx.data.bookmarks.find((b) => b.url === url); };
  function toggleBookmark(ctx) {
    const url = location.href.split('#')[0], saved = bookmarkHere(ctx);
    return send({ type: 'nxOp', ...(saved ? { name: 'removeBookmark', args: { id: saved.id } } : { name: 'addBookmark', args: { title: document.title.slice(0, 200) || url, url, courseId: courseId() || '' } }) });
  }

  /** What Nexus can do with the page you are on. `bar`: opened from the side bar, which has the places, Customize, Settings and Original already. */
  function quickPanel(k, ctx, close, style, bar) {
    const { h, btn, chip } = k, f = ctx.settings.features, aid = assignmentId(), row = aid ? ctx.rows.find((r) => r.id === aid) : null, saved = !!bookmarkHere(ctx), kind = pageKind();
    const pinned = bar ? [] : ctx.courseViews.filter((c) => c.pinned && !c.hidden).slice(0, 6), small = (t) => h('div', { class: 'small muted' }, t);
    return h('div', { class: 'stack pagepop' + (bar ? ' bar' : ''), style, role: 'dialog', 'aria-label': bar ? 'This page' : 'Nexus' },
      h('div', { class: 'row between' }, h('b', {}, bar ? 'This page' : 'Nexus'), btn('Close', close, { kind: 'quiet' })),
      h('div', { class: 'stack' },
        bar ? null : btn('Open Nexus', () => { close(); openNexus('home'); }, { kind: 'primary' }),
        !bar && f.search ? btn('Search  (Ctrl/⌘ K)', () => { close(); openPalette(); }) : null,
        f.bookmarks && kind !== 'home' ? btn(saved ? 'Bookmarked ✓ (remove)' : 'Bookmark this page', () => toggleBookmark(ctx)) : null,
        row && f.assignments ? btn(row.completedLocal ? 'Marked done ✓ (undo)' : 'Mark done', () => send({ type: 'nxOp', name: 'toggleComplete', args: { id: row.id, done: !row.completedLocal } }), { title: 'This does not submit anything to Schoology.' }) : null,
        row && f.assignments ? k.star(row, (name, args) => send({ type: 'nxOp', name, args }), true) : null,
        row && f.notes ? noteBox(k, ctx, row) : null,
        f.grades ? btn(ctx.settings.grades.hidden ? 'Show grades' : 'Hide grades', () => send({ type: 'nxSettings', patch: { grades: { hidden: !ctx.settings.grades.hidden } } }), { title: 'Everywhere in Nexus. They are still read and kept.' }) : null,
        bar ? null : [btn('Customize', () => { close(); openStudio(); }), btn('Settings', () => send({ type: 'openPage', path: 'app/app.html#settings' }))]),
      f.navigation && pinned.length ? h('div', {}, small('Pinned courses'), pinned.map((c) => h('div', {}, h('a', { href: `${location.origin}/course/${c.id}/materials` }, c.name)))) : null,
      f.navigation && ctx.data.recent.length ? h('div', {}, small('Recently opened'), ctx.data.recent.slice(0, 4).map((r) => h('div', {}, h('a', { href: r.url }, r.title || r.url)))) : null,
      h('div', {}, small('Look'), h('div', { class: 'chips' }, S.MODES.map((m) => chip(S.MODE_INFO[m][0], ctx.settings.mode === m, () => send({ type: 'nxSettings', patch: { mode: m } }))))),
      bar ? null : h('div', { class: 'row' }, btn('Show original Schoology', () => showOriginal(true), { title: 'Removes every Nexus change from this tab until you turn Nexus on again' })));
  }

  function launcherPart(ctx0) {
    const { host, shadow, inner } = fixedHost('nexus-ext-launcher', 'position:fixed;right:16px;bottom:16px;z-index:2147483000;');
    let ctx = ctx0, open = false;
    const k = NexusKit.make(document); const { h, ico } = k;
    const draw = () => {
      NexusStyles.themeElement(inner, T.resolve(ctx.settings, ctx.prefersDark));
      const mark = NexusKit.mark(document, 14); mark.style.cssText = 'display:inline-block;vertical-align:-2px;margin-right:7px'; mark.lastChild.style.fill = 'currentColor';
      U.setChildren(inner,
        open ? quickPanel(k, ctx, () => { open = false; draw(); }, { 'margin-bottom': '8px' }) : null,
        h('div', { class: 'row', style: { 'justify-content': 'flex-end' } },
          ctx.settings.mode === 'enhanced' ? h('button', { type: 'button', class: 'btn', 'aria-label': 'Customize', title: 'Themes, colors, covers and layout', style: { 'border-radius': '999px', 'box-shadow': '0 2px 10px rgba(0,0,0,.3)' }, on: { click: openStudio } }, ico('brush', 18)) : null,
          h('button', { type: 'button', class: 'btn primary', 'aria-label': 'Nexus menu', 'aria-expanded': String(open), style: { 'border-radius': '999px', 'box-shadow': '0 2px 10px rgba(0,0,0,.3)' }, on: { click: () => { open = !open; draw(); } } }, mark, 'Nexus')));
    };
    draw();
    return {
      update(next) { Object.assign(next, { doc: document }); ctx = next; if (!(shadow.activeElement && shadow.activeElement.tagName === 'TEXTAREA')) draw(); },
      destroy() { host.remove(); },
    };
  }

  // ---- the workspace: Nexus views in the page flow
  /** The element Schoology draws its top bar in, if there is one. */
  const nativeHeader = () => document.getElementById('header');
  function hideNative(host) {
    const keep = (el) => el === host || /^(SCRIPT|STYLE|LINK|NOSCRIPT|TEMPLATE)$/.test(el.tagName) || (el.id || '').startsWith('nexus-ext') || el.hasAttribute(HIDDEN);
    const anchor = nativeHeader() || host;
    for (let el = anchor; el && el !== document.body; el = el.parentElement) {
      for (const sib of el.parentElement ? [...el.parentElement.children] : []) {
        if (sib === el || keep(sib)) continue;
        sib.setAttribute(HIDDEN, '');
      }
    }
  }
  function showNative() { for (const el of document.querySelectorAll(`[${HIDDEN}]`)) el.removeAttribute(HIDDEN); }

  function workspacePart(ctx0) {
    const { host, shadow, inner } = shadowHost('nexus-ext-workspace', 'display:block;');
    const header = nativeHeader();
    if (header && header.parentElement) header.after(host); else document.body.prepend(host);
    ensureSheet();
    let drawn = false, dead = false;
    const life = U.life();
    const start = route();
    const app = NexusApp.mount({
      doc: document, host: inner, styleTarget: shadow, env: 'page', chrome: 'flow', onboarding: false, send, area: chrome.storage.local,
      view: start ? start.view : 'home', params: start ? start.params : {},
      identity, userId: () => identity().userId, scroller: document.scrollingElement || document.documentElement,
      leave: () => { clearRoute(); reconcile(); if (pageKind() === 'home' && ctl.settings.mode === 'redesigned') showOriginal(true); },
      cameFrom,
      onRoute: (view, params, replace) => { writeRoute(view, params, replace); const rail = ctl.parts.get('rail'); if (rail) rail.draw(); },
      // A theme being tried on in the workspace is worn by the whole page, so what is seen is what Apply keeps.
      onTry: (theme, ctx, tried) => { if (!theme && !ctl.trying) return; ctl.trying = theme; ctl.tried = tried; const page = ctl.parts.get('theme'), rail = ctl.parts.get('rail'); if (page) page.update(ctx, ctl.settings); if (rail) rail.draw(); },
      refreshButton: (ctx, k) => k.btn('Refresh', () => send({ type: 'nxRefresh' })),
      // Schoology keeps its page in a layer of its own, and the workspace with it, so nothing in there can rise above the bar, whatever its z-index says.
      // The bar steps back instead: gone under Studio (the page on the stage has its own), and behind a dialog's shade.
      afterDraw: () => { const has = (q) => !dead && shadow.querySelector(q), over = has('.mk:not(.bye)') ? 'studio' : has('.modalback,.palette') ? 'dialog' : ''; if (over) document.documentElement.setAttribute('data-nexus-over', over); else document.documentElement.removeAttribute('data-nexus-over');
        if (!drawn && !dead) { drawn = true; hideNative(host); inner.style.minHeight = `calc(100vh - ${Math.max(0, Math.round(host.getBoundingClientRect().top + window.scrollY))}px)`; host.setAttribute('role', 'region'); host.setAttribute('aria-label', 'Nexus'); } },
    });
    // If it has not drawn in a few seconds, nothing was hidden and the original page stays.
    // A page that was only busy gets one more moment to finish what it began.
    const late = () => { if (!drawn && !dead) { dead = true; ctl.failedWorkspace = true; reconcile(); } };
    life.timeout(() => { if (!drawn) life.timeout(late, 1500); }, 6000);
    const follow = () => { const r = route(), rail = ctl.parts.get('rail'); if (!r) { reconcile(); return; } app.act.go(r.view, r.params, false, true); if (rail) rail.draw(); };      // Back, Forward and plain links: the side bar goes along
    life.listen(window, 'hashchange', follow); life.listen(window, 'popstate', follow);
    return {
      app,
      update() {      // the app listens to storage itself; here it only follows the address (the side rail changes it from outside)
        const r = route(); const view = r ? r.view : 'home'; const params = r ? r.params : {};
        if (app.state.view !== view || JSON.stringify(app.state.params) !== JSON.stringify(params)) app.act.go(view, params, false, true);
      },
      destroy() { dead = true; life.dispose(); app.destroy(); showNative(); host.remove(); document.documentElement.removeAttribute('data-nexus-over'); ctl.parts.delete('workspace'); dropSheet(); },
    };
  }

  /** Living pictures are drawn by a part of Nexus most Schoology pages do without. It is fetched when a page has a use for it; `again` is called once it is here. */
  function inkedArt(ctx, theme, again) {
    const id = NexusWorlds.pic(NexusWorlds.pictures(NexusWorlds.familyOf(theme))[0]);
    return NexusPicture.isLive(id) ? staged(ctx, theme, again) : true;
  }
  let artless = false;
  function staged(ctx, theme, again) {
    if (HERE.art()) { NexusStage.set({ motion: ctx.settings.images.animate, speed: ctx.settings.images.speed, paint: NexusLive.paintOf(theme) }); return true; }
    if (!artless) load('art').then((ok) => { if (ok) again(); else artless = true; });
    return false;
  }

  // ---- the side rail (Redesigned, and whenever the Nexus workspace is open): where everything is, on every page
  function railPart(ctx0) {
    const { host, inner } = fixedHost('nexus-ext-rail', 'position:fixed;z-index:2147482000;');
    ensureSheet();
    const life = U.life();
    const k = NexusKit.make(document); const { h, ico, btn } = k;
    let ctx = ctx0, menu = false, more = false, quick = false;
    const glide = NexusKit.glider();
    const worn = () => ctl.trying || T.resolve(ctx.settings, ctx.prefersDark);
    // The theme's own way of navigating, unless the settings ask for a narrow bar or none.
    const layoutOf = () => { const l = (ctl.tried || ctx.settings).nav.layout, n = T.choices(worn()).nav; return l !== 'full' ? l : n === 'slim' ? 'compact' : n === 'side' ? 'full' : n; };
    // The room the bar takes: all of it, a narrow strip, or (hidden) just the Menu button until it is opened.
    const place = () => {
      const layout = layoutOf(), shut = layout === 'hidden' && !menu;
      Object.assign(host.style, shut ? { left: '12px', bottom: '12px', top: 'auto', width: 'auto' } : { left: '0', bottom: layout === 'top' ? 'auto' : '0', top: '0', width: { compact: '52px', top: '100%', float: 'clamp(0px,(100vw - 760px)*99,84px)', wide: `clamp(52px,(100vw - 900px)*99,${worn().navWidth}px)` }[layout] || 'clamp(52px,(100vw - 760px)*99,84px)', height: layout === 'top' ? '56px' : '' });
      document.documentElement.style.setProperty('--nx-rail-w', worn().navWidth + 'px');
      inner.style.height = shut ? 'auto' : '100%';
      if (layout === 'hidden') document.documentElement.removeAttribute('data-nexus-rail'); else document.documentElement.setAttribute('data-nexus-rail', layout);
    };
    const base = location.origin + '/home';
    const current = () => { const r = route(); if (r) return r.view; return pageKind() === 'home' ? 'home' : null; };
    const plain = (e) => !(e.ctrlKey || e.metaKey || e.shiftKey || e.button);
    const draw = () => {
      const theme = worn(), art = T.choices(theme).tone === 'art' && layoutOf() !== 'hidden' && inkedArt(ctx, theme, draw);
      NexusStyles.themeElement(inner, theme); place();
      if (layoutOf() === 'hidden' && !menu) {
        U.setChildren(inner, h('button', { type: 'button', class: 'btn menutoggle floating', 'aria-label': 'Nexus menu', 'aria-expanded': 'false', on: { click: () => { menu = true; draw(); } } }, '☰ Nexus'));
        return;
      }
      const cur = current(), bare = !ctl.parts.has('workspace') && !route(); if (!bare) quick = false;
      const link = (id, label, icon, params) => h('a', { class: 'ritem', href: base + NexusKit.formatHash(id, params), title: label, 'aria-current': id === cur ? 'page' : null,
        on: { click: (e) => { if (plain(e)) { e.preventDefault(); menu = false; openNexus(id, params || {}); draw(); } } } }, ico(icon, 22), h('span', {}, label));
      const lctx = Object.assign({}, ctx, { doc: document, act: { settings: (patch) => send({ type: 'nxSettings', patch }) } });
      const worn2 = ctl.tried ? { ...ctx, settings: ctl.tried } : ctx;      // an order being tried in Customize shows here before it is kept
      U.setChildren(inner,
        NexusKit.rail(k, worn2, { layout: layoutOf(), cur, more, onMore: () => { more = !more; draw(); }, href: (id) => base + NexusKit.formatHash(id), course: (c) => `${location.origin}/course/${c.id}/materials`,
          go: (e, id) => { if (plain(e)) { e.preventDefault(); menu = false; openNexus(id, {}); draw(); } }, art: art ? NexusPicture.behind(lctx, theme) : null,
          close: layoutOf() === 'hidden' ? h('button', { type: 'button', class: 'ritem', title: 'Close menu', on: { click: () => { menu = false; draw(); } } }, ico('close', 22), h('span', {}, 'Close')) : null,
          foot: [bare && !ctx.restricted ? h('button', { type: 'button', class: 'ritem', title: 'Bookmark, hide grades and more for the page you are on', 'aria-haspopup': 'dialog', 'aria-expanded': String(quick), on: { click: () => { quick = !quick; draw(); } } }, ico('more', 22), h('span', {}, 'This page')) : null,
            h('button', { type: 'button', class: 'ritem', title: 'Themes, colors, fonts, covers, cards and layout', on: { click: () => { menu = false; draw(); openStudio(); } } }, ico('brush', 22), h('span', {}, 'Customize')),
          link('settings', 'Settings', 'settings'),
          h('button', { type: 'button', class: 'ritem', title: 'See Schoology exactly as your school made it, on this tab', on: { click: () => showOriginal(true) } }, ico('page', 22), h('span', {}, 'Original'))] }),
        quick ? quickPanel(k, ctx, () => { quick = false; draw(); }, null, true) : null);
      glide(inner);
      if (globalThis.NexusStage) NexusStage.adopt(inner);
    };
    life.listen(document, 'mousedown', (e) => { if ((menu || quick) && !e.composedPath().includes(host)) { menu = quick = false; draw(); } }, true);
    life.listen(window, 'keydown', (e) => { if ((menu || quick) && e.key === 'Escape') { menu = quick = false; draw(); } }, true);
    draw();
    return {
      draw, busy: () => quick,
      update(next) { Object.assign(next, { doc: document }); ctx = next; const at = inner.getRootNode().activeElement; if (!(at && at.tagName === 'TEXTAREA')) draw(); },
      destroy() { life.dispose(); host.remove(); document.documentElement.removeAttribute('data-nexus-rail'); document.documentElement.style.removeProperty('--nx-rail-w'); ctl.parts.delete('rail'); dropSheet(); },
    };
  }

  // ---- page chrome in redesigned mode on pages that are not the dashboard: the navigation bar and a course / assignment header
  /** Courses in the colors Home gives them. */
  const tinted = (ctx, theme) => { if (!ctx.settings.dashboard.tint) return; ctx.courseViews = NexusLive.tint(theme, ctx.courseViews, ctx.data.courses); const hue = new Map(ctx.courseViews.map((v) => [v.id, v.color])); for (const r of ctx.rows) if (hue.has(r.courseId)) r.courseColor = hue.get(r.courseId); };
  function chromePart(ctx0, settings) {
    const { host, shadow, inner } = shadowHost('nexus-ext-chrome', 'display:block;');
    // A course page keeps its header at the top. An assignment's Nexus summary, completion mark and notes go BELOW Schoology's own
    // content (the instructions and the submission area stay first), at the end of the main column.
    const header = nativeHeader();
    if (pageKind() === 'assignment') {
      const main = document.querySelector('#center-inner, #main-content-wrapper, #content-wrapper, #main-content, #content, main, #body');
      if (main) main.append(host); else document.body.append(host);
    } else if (header && header.parentElement) header.after(host); else document.body.prepend(host);
    inner.classList.add('flow');
    const k = NexusKit.make(document); const { h, btn, badge, ico } = k;
    let ctx = ctx0, notesOpen = false;
    const dueText = (r) => (r.due ? NexusKit.dueLabel(r.due) : 'No due date');
    const bookmarkButton = () => { if (!ctx.settings.features.bookmarks) return null; const on = !!bookmarkHere(ctx);
      return h('button', { type: 'button', class: 'btn quiet bookmark', 'aria-pressed': String(on), title: on ? 'Remove this bookmark' : 'Bookmark this page', on: { click: () => toggleBookmark(ctx) } }, ico('bookmark', 16), on ? 'Bookmarked' : 'Bookmark'); };

    const courseHeader = () => {
      const id = courseId(); const c = ctx.courseViews.find((x) => x.id === id);
      if (!c) return null;
      const mine = ctx.rows.filter((r) => r.courseId === id);
      const next = mine.filter((r) => r.state === 'upcoming').sort(NexusAssignments.SORTS.due).slice(0, 3);
      const past = mine.filter((r) => r.pastDue).length;
      const base = `${location.origin}/course/${id}`;
      const dash = `${location.origin}/home`;
      const style = { 'background-color': c.color };
      const theme = T.resolve(ctx.settings, ctx.prefersDark), showArt = ctx.settings.images.covers === 'everywhere', own = c.cover || /^lib:live-/.test(c.coverRef || '');
      const worn = own || ctx.settings.dashboard.defaultArt === 'lines' ? '' : NexusWorlds.wear(theme, ctx.courseViews.filter((x) => !x.hidden).map((x) => x.id), ctx.courseViews.filter((x) => /^lib:/.test(x.coverRef || '')).map((x) => x.coverRef.slice(4)))[id] || '';
      const live = /^live-/.test(worn) || /^lib:live-/.test(c.coverRef || ''), ready = showArt && (!live || staged(ctx, theme, draw));
      return h('section', { class: 'page', 'aria-label': 'Course ' + c.name, style: { 'padding-bottom': '0' } },
        h('p', { class: 'small muted' }, h('a', { href: dash + NexusKit.formatHash('home') }, 'Home'), ' › ', h('a', { href: dash + NexusKit.formatHash('courses') }, 'Courses'), ' › ', c.name),
        h('div', { class: 'cheader', style: { 'margin-top': '8px' } },
          h('div', { class: 'banner' + ((own || worn) && ready ? ' img' : ''), style }, !ready ? null : own ? NexusPicture.art(ctx, c) : live ? NexusPicture.art(ctx, c, { live: worn }) : worn ? NexusPicture.art(ctx, { ...c, coverRef: 'lib:' + worn }, { src: NexusMedia.wide(worn, false) }) : null, c.icon ? h('span', { style: { 'font-size': '30px', position: 'relative' }, 'aria-hidden': 'true' }, c.icon) : null, h('h1', {}, c.name)),
          h('div', { class: 'links' },
            h('a', { href: base + '/materials' }, ico('materials', 16), 'Materials'),
            h('a', { href: dash + NexusKit.formatHash('assignments', { courseId: id, view: 'all' }) }, ico('assignments', 16), 'Assignments'),
            ctx.settings.features.grades ? h('a', { href: dash + NexusKit.formatHash('grades', { courseId: id }) }, ico('grades', 16), 'Grades') : null,
            ctx.settings.features.search ? h('form', { role: 'search', on: { submit: (e) => { e.preventDefault(); const q = e.target.elements.q.value.trim(); if (q) openNexus('search', { q, courseId: id }); } } }, h('input', { type: 'search', name: 'q', placeholder: 'Search this course', 'aria-label': 'Search this course' })) : null, bookmarkButton()),
          next.length || past ? h('div', { class: 'row', style: { padding: '10px 16px', 'border-top': '1px solid var(--nx-border)' } },
            past ? badge(`${past} past due`, 'bad') : null,
            next.map((r) => h('span', { class: 'small' }, (r.url ? h('a', { href: r.url }, r.title) : r.title), h('span', { class: 'muted' }, ' · ' + dueText(r))))) : null));
    };

    const assignmentHeader = () => {
      const r = ctx.rows.find((x) => x.id === assignmentId());
      if (!r) return null;
      const f = ctx.settings.features;
      const existing = ctx.data.notes[r.key];
      const noteLine = existing && existing.text ? existing.text.replace(/\s+/g, ' ').slice(0, 80) : '';
      // Notes start collapsed; what you chose stays across redraws. A saved note is previewed on the closed line.
      const notes = h('details', { class: 'notes', open: notesOpen || null, on: { toggle: (e) => { notesOpen = e.target.open; } } },
        h('summary', {}, 'Private notes', existing ? h('span', { class: 'small muted' }, ' \u00b7 ' + (noteLine || 'saved') + (existing.text.length > 80 ? '\u2026' : '')) : null),
        h('div', { class: 'stack', style: { 'padding-top': '8px' } }, noteBox(k, ctx, r)));
      return h('section', { class: 'page', 'aria-label': 'Assignment summary', style: { 'padding-bottom': '0' } }, h('div', { class: 'card stack' },
        h('div', { class: 'row between' }, h('div', {}, h('div', { class: 'small muted row' }, k.dot(r.courseColor), r.courseName), h('h2', {}, r.title)),
          h('div', { class: 'row' }, NexusAssignments.labels(r, ctx.settings.grades.hidden).map(([t, kind]) => badge(t, kind)), f.assignments ? k.star(r, (name, args) => send({ type: 'nxOp', name, args }), true) : null, bookmarkButton())),
        h('p', { class: 'small' }, dueText(r), ' \u00b7 ', h('span', { class: 'muted' }, NexusAssignments.why(r))),
        f.assignments ? h('label', { class: 'row' }, h('input', { type: 'checkbox', checked: r.completedLocal, on: { change: (e) => send({ type: 'nxOp', name: 'toggleComplete', args: { id: r.id, done: e.target.checked } }) } }), 'Mark done (does not submit anything)') : null,
        f.notes ? notes : null));
    };

    const draw = () => {
      NexusStyles.themeElement(inner, T.resolve(ctx.settings, ctx.prefersDark));
      const kind = pageKind();
      if (ctx.restricted) { U.setChildren(inner); return; }
      tinted(ctx, T.resolve(ctx.settings, ctx.prefersDark));
      U.setChildren(inner,
        kind === 'course' ? courseHeader() : null, kind === 'assignment' ? assignmentHeader() : null);
      if (globalThis.NexusStage) NexusStage.adopt(inner);
    };
    draw();
    return { update(next) { Object.assign(next, { doc: document }); ctx = next; if (!(shadow.activeElement && /TEXTAREA|INPUT/.test(shadow.activeElement.tagName))) draw(); }, destroy() { host.remove(); } };
  }

  // ---- the welcome tour (every mode). Its position is in the settings, so redraws never reset it.
  function onboardingPart(ctx0) {
    const { host, shadow, inner } = fixedHost('nexus-ext-welcome', 'position:fixed;inset:0;z-index:2147483500;');
    let ctx = ctx0, sig = '';
    const act = { settings: (patch) => send({ type: 'nxSettings', patch }), rerender: () => {}, go: (view, params) => openNexus(view, params) };
    const draw = () => { NexusStyles.themeElement(inner, T.resolve(ctx.settings, ctx.prefersDark)); Object.assign(ctx, { doc: document, act, ui: {}, clash: ctl.clash }); U.setChildren(inner, NexusViewsSettings.onboarding(ctx)); if (staged(ctx, T.resolve(ctx.settings, ctx.prefersDark), draw)) NexusStage.adopt(inner); };
    draw();
    return {
      update(next) {
        const s = JSON.stringify([next.settings.mode, next.settings.themeId, next.settings.onboardingStep, next.settings.features, next.prefersDark, ctl.clash]);
        ctx = next; if (s === sig) return; sig = s; draw();
      },
      destroy() { host.remove(); },
    };
  }

  // ---- command palette (opened on demand; not a standing part)
  async function openPalette() {
    if (ctl.parts.has('palette') || !(await load('screens')) || ctl.parts.has('palette')) return;
    const ctx = await NexusModel.load(chrome.storage.local, Date.now(), identity()); Object.assign(ctx, { doc: document });
    const { host, inner } = fixedHost('nexus-ext-palette', 'position:fixed;inset:0;z-index:2147483600;');
    NexusStyles.themeElement(inner, T.resolve(ctx.settings, ctx.prefersDark));
    const { h } = NexusKit.make(document);
    const index = NexusViewsTools.searchIndex(ctx);
    const here = ctx.settings.features.bookmarks && !ctx.restricted ? [[bookmarkHere(ctx) ? 'Remove the bookmark of this page' : 'Bookmark this page', () => toggleBookmark(ctx)]] : [];
    const commands = [...here, ['Open Nexus', () => openNexus('home')], ['Open Nexus settings', () => send({ type: 'openPage', path: 'app/app.html#settings' })],
      ...(ctx.settings.features.grades ? [[ctx.settings.grades.hidden ? 'Show grades' : 'Hide grades', () => send({ type: 'nxSettings', patch: { grades: { hidden: !ctx.settings.grades.hidden } } })]] : []),
      ...S.MODES.map((m) => ['Look: ' + S.MODE_INFO[m][0], () => send({ type: 'nxSettings', patch: { mode: m } })]), ['Show original Schoology (this tab)', () => showOriginal(true)]];
    let results = [], at = 0;
    const list = h('ul', { role: 'listbox', 'aria-label': 'Results' });
    const input = h('input', { type: 'search', placeholder: 'Search courses, assignments, files… or type a command', 'aria-label': 'Search Nexus' });
    const part = { destroy() { host.remove(); } };
    const close = () => { ctl.parts.delete('palette'); part.destroy(); };
    const choose = (r) => { close(); if (r.run) r.run(); else if (r.url) navigate(U.safeUrl(r.url, location.origin) || location.href); };
    const draw = () => {
      const q = input.value;
      const found = NexusSearch.query(index, q, { limit: 8 }).results;
      const cmds = commands.filter(([name]) => name.toLowerCase().includes(q.trim().toLowerCase())).map(([title, run]) => ({ title, extra: 'Command', run }));
      results = [...cmds, ...found]; at = Math.min(at, Math.max(0, results.length - 1));
      U.setChildren(list, results.length ? results.map((r, i) => h('li', { role: 'option', 'aria-selected': String(i === at), on: { click: () => choose(r) } }, h('b', {}, r.title), h('span', { class: 'small muted' }, r.extra || ''), h('span', { class: 'badge' }, NexusViewsTools.TYPES[r.type] || r.extra))) : [h('li', { class: 'muted' }, 'Nothing found in what has been collected.')]);
    };
    input.addEventListener('input', () => { at = 0; draw(); });
    input.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') { e.preventDefault(); close(); }
      else if (e.key === 'ArrowDown') { e.preventDefault(); at = Math.min(results.length - 1, at + 1); draw(); }
      else if (e.key === 'ArrowUp') { e.preventDefault(); at = Math.max(0, at - 1); draw(); }
      else if (e.key === 'Enter' && results[at]) { e.preventDefault(); if (input.value.trim() && !results[at].run) send({ type: 'nxOp', name: 'addSearch', args: { q: input.value } }); choose(results[at]); }
    });
    inner.append(h('div', { class: 'palette', on: { click: (e) => { if (e.target.classList.contains('palette')) close(); } } }, h('div', { class: 'box stack', role: 'dialog', 'aria-modal': 'true', 'aria-label': 'Search' }, input, list,
      h('p', { class: 'small muted' }, NexusSearch.coverage(ctx.courseViews, ctx.rows, ctx.lastSync && ctx.lastSync.at, ctx.index).text))));
    ctl.parts.set('palette', part);
    draw(); input.focus();
  }

  /**
   * Another extension that restyles Schoology, recognized by the names it gives its own elements on this page. Nothing is asked of
   * Chrome, which would need a permission to list extensions, and nothing is switched off.
   */
  const otherLook = () => (document.querySelector('[id^="splus-"],[class^="splus-"],[class*=" splus-"]') ? 'Schoology Plus' : '');
  function clashPart(ctx0) {
    const { host, inner } = fixedHost('nexus-ext-clash', 'position:fixed;left:50%;top:12px;transform:translateX(-50%);width:min(560px,calc(100vw - 32px));z-index:2147483200;');
    const k = NexusKit.make(document);
    const draw = (ctx) => { NexusStyles.themeElement(inner, T.resolve(ctx.settings, ctx.prefersDark)); U.setChildren(inner, k.h('div', { class: 'card row between', role: 'status', style: { 'box-shadow': '0 8px 28px rgba(0,0,0,.3)', 'flex-wrap': 'nowrap' } },
      k.h('span', { class: 'small' }, k.h('b', {}, ctl.clash + ' is on as well. '), 'Both change the same pages. If something overlaps or looks broken, turn it off in Chrome’s menu, Extensions, Manage extensions.'),
      k.btn('OK', () => send({ type: 'nxSettings', patch: { clashSeen: true } }), { kind: 'primary' }))); };
    draw(ctx0);
    return { update: draw, destroy() { host.remove(); } };
  }
  /** The other one may start after Nexus does, so it is looked for a few times and then no more. */
  function watchForOthers() {
    const look = () => { if (ctl.clash) return; ctl.clash = otherLook(); if (ctl.clash) reconcile(); };
    for (const ms of [0, 1500, 5000]) ctl.life.timeout(look, ms);
  }

  /** When Nexus is off for this tab: one small way back, so nothing is a dead end. */
  function pillPart(settings) {
    const { host, inner } = fixedHost('nexus-ext-pill', 'position:fixed;right:16px;bottom:16px;z-index:2147483000;');
    NexusStyles.themeElement(inner, T.resolve(settings, false));
    inner.append(NexusKit.make(document).btn('Nexus is off on this tab. Turn on', () => showOriginal(false)));
    return { update() {}, destroy() { host.remove(); } };
  }

  // ---------------------------------------------------------------- the controller
  /** Which parts should exist right now. */
  function wanted(settings) {
    const kind = pageKind();
    const active = S.active(settings, kind) && !protectedPage() && !ctl.failed;
    const original = originalShown();
    const r = route();
    const out = new Set();
    if (!active) return out;
    if (original) { out.add('pill'); return out; }
    const redesigned = settings.mode === 'redesigned';
    const feed = !!r && r.view === 'activity';              // "Activity" is Schoology's own feed, shown under the Nexus rail
    const ws = !ctl.failedWorkspace && !(feed && redesigned) && (!!r || (redesigned && kind === 'home'));
    if (settings.mode !== 'classic') out.add('theme');
    if (redesigned && !settings.page.schoolLogo) out.add('logo');
    if (ws) out.add('workspace');
    if (redesigned || ws) out.add('rail'); else out.add('launcher');      // one way in: the side bar, or the button where there is none
    if (redesigned && !ws && (kind === 'course' || kind === 'assignment')) out.add('chrome');
    if (!settings.onboarded) out.add('onboarding'); else if (ctl.clash && !settings.clashSeen && settings.mode !== 'classic') out.add('clash');
    if (kind === 'gradereport' && settings.features.grades && U.agreed(settings)) out.add('whatif');
    return out;
  }

  const MOUNT = { theme: themePart, logo: logoPart, launcher: launcherPart, workspace: workspacePart, rail: railPart, chrome: chromePart, onboarding: onboardingPart, pill: pillPart, clash: clashPart, whatif: (ctx, settings) => NexusWhatIfPage.mount(ctx, settings, document) };
  function drop(name) { const p = ctl.parts.get(name); if (!p) return; ctl.parts.delete(name); try { p.destroy(); } catch (_) { /* keep going */ } }

  async function reconcile() {
    if (ctl.busy) { ctl.again = true; return; }
    ctl.busy = true;
    try {
      const raw = await chrome.storage.local.get(KEY);
      const prev = ctl.settings;
      ctl.settings = S.sanitize(raw[KEY]);
      // Picking a look (popup, launcher or settings) is an explicit choice: it ends "Show original" for this tab.
      if (ctl.settings.modeChangedAt !== prev.modeChangedAt && ctl.seenSettings) { writeOriginal(false); if (ctl.settings.mode !== 'redesigned') clearRoute(); }   // Classic and Enhanced leave the workspace when picked
      ctl.seenSettings = true;
      const want = wanted(ctl.settings);
      for (const name of [...ctl.parts.keys()]) if (name !== 'palette' && !want.has(name)) drop(name);
      if (want.size) {
        const ctx = await NexusModel.load(chrome.storage.local, Date.now(), identity());
        Object.assign(ctx, { doc: document, clash: ctl.clash });
        for (const name of want) {
          const part = ctl.parts.get(name);
          if (part) { part.update(ctx, ctl.settings); continue; }
          if (NEEDS[name] && !(await load(NEEDS[name]))) { if (name === 'workspace') { ctl.failedWorkspace = true; ctl.again = true; } continue; }
          ctl.parts.set(name, MOUNT[name](ctx, ctl.settings));
        }
        recordVisit(ctx);
      }
    } catch (error) {
      // Anything unexpected: remove everything we added so Schoology is untouched.
      ctl.failed = true; ctl.lastError = String(error && error.stack || error);
      for (const name of [...ctl.parts.keys()]) drop(name);
      showNative();
    } finally {
      ctl.busy = false;
      if (ctl.again) { ctl.again = false; reconcile(); }
    }
  }

  /** Remembers pages you open, for the Recent list. */
  function recordVisit(ctx) {
    const kind = pageKind();
    if (!ctx.settings.features.navigation || ctx.restricted || kind === 'home' || kind === 'other' || kind === 'gradereport') return;
    const url = location.href.split('#')[0];
    if (ctl.recorded === url) return;
    ctl.recorded = url;
    ctl.life.timeout(() => send({ type: 'nxOp', name: 'addRecent', args: { key: kind, title: document.title.replace(/\s*\|\s*Schoology.*$/i, '').slice(0, 150), url } }), 1500);
  }

  /** Removes everything this script added and everything it started. */
  function destroyAll() {
    for (const name of [...ctl.parts.keys()]) drop(name);
    showNative();
    ctl.life.dispose();
    globalThis.__nexusExtensionPage = false;
  }
  ctl.destroy = destroyAll; ctl.reconcile = reconcile; ctl.showOriginal = showOriginal; ctl.openNexus = openNexus;

  // One storage listener for the whole script: settings changes reconcile; data changes refresh the parts that show data.
  const catchUp = U.gather(document, async () => {      // quiet for 0.4 s, but never later than 1.5 s after the first change
    const live = [...ctl.parts].filter(([n, p]) => (n === 'rail' && p.busy()) || n === 'launcher' || n === 'chrome' || n === 'onboarding');
    if (!live.length || ctl.busy) return;
    const ctx = await NexusModel.load(chrome.storage.local, Date.now(), identity());
    for (const [, p] of live) p.update(ctx, ctl.settings);
  }, 400, 1500);
  const onStorage = (changes, area) => {
    if (area !== 'local') return;
    if (changes[KEY]) { reconcile(); return; }
    if (Object.keys(changes).some((k) => k.startsWith('nx:data:') || k === 'nx:locked' || k === 'courses' || k === 'items' || k === 'nx:scope' || k === 'sync' || k === 'lastSync' || k === 'nx:idHosts')) {
      if (U.accountMoved(changes)) catchUp.now(); else catchUp.soon();
    }
  };
  chrome.storage.onChanged.addListener(onStorage);
  ctl.life.add(() => { chrome.storage.onChanged.removeListener(onStorage); catchUp.stop(); });

  // Schoology moving to another page without a reload, or the account changing under us.
  ctl.href = location.href;
  ctl.life.interval(() => { if (location.href.split('#')[0] !== ctl.href.split('#')[0]) { ctl.href = location.href; ctl.failedWorkspace = false; reconcile(); } }, 1000);
  ctl.life.listen(window, 'keydown', (e) => {
    if (!((e.ctrlKey || e.metaKey) && !e.shiftKey && !e.altKey && e.key.toLowerCase() === 'k')) return;
    if (!ctl.settings.features.search || !S.active(ctl.settings, pageKind()) || originalShown() || ctl.parts.has('palette') || !ctl.parts.size) return;
    e.preventDefault(); e.stopPropagation();
    openPalette();
  }, true);
  // The toolbar popup asks this tab what it is showing, so its buttons tell the truth (for example after "Show original").
  if (window.top === window && chrome.runtime.onMessage) {
    const onMessage = (m, _sender, reply) => {
      if (!m || (m.type !== 'nxTabState' && m.type !== 'nxTabAction')) return false;
      if (m.type === 'nxTabAction') { if (m.action === 'original') showOriginal(true); else if (m.action === 'restore') showOriginal(false); }
      reply({ ok: true, original: originalShown(), active: ctl.parts.size > 0, clash: otherLook(), parts: [...ctl.parts.keys()] });
      return false;
    };
    chrome.runtime.onMessage.addListener(onMessage);
    ctl.life.add(() => { try { chrome.runtime.onMessage.removeListener(onMessage); } catch (_) { /* gone */ } });
  }
  arrive();
  reconcile();
  if (window.top === window) watchForOthers();
})();
