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
//  - The page is not trusted. What is private (the workspace, notes, search, the welcome) is drawn in frames of the extension's own (src/app/frame.js),
//    which a page's scripts can neither read nor press, and this script cannot open the extension's storage: it asks the worker (src/guard.js).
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
  const alive = () => { try { return !!chrome.runtime.id; } catch (_) { return false; } };
  /** Something that may be asked twice. An answer can be lost while the worker starts, and one that never comes must not leave the page waiting for good. */
  async function askFor(message) {
    for (const wait of [250, 1000, 3000, 0]) {
      let late; const r = await Promise.race([sendRaw(message()), new Promise((done) => { late = setTimeout(done, 8000); })]); clearTimeout(late);
      if (r && r.ok) return r; if (!wait || !alive()) return null; await new Promise((go) => setTimeout(go, wait));
    }
  }
  /** What is kept, as far as this page may know it. An answer that does not come is not an empty answer. */
  const area = { async get(keys) { const r = await askFor(() => ({ type: 'nxRead', keys: [].concat(keys), userId: identity().userId })); if (!r) throw Object.assign(new Error('Nexus did not answer.'), { quiet: alive() }); if ('known' in r && identity().userId) lookLater(r.known ? r.left + 200 : 12000); return r.values; } };
  /** The school's word for this student lasts a few minutes. When it is over, or while there is none, what this page shows is asked for once more. */
  let later = 0, due = false; const lookLater = (ms) => { clearTimeout(later); due = false; later = setTimeout(() => { if (document.hidden) due = true; else ctl.again_(); }, ms); };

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
    const space = ctl.parts.get('workspace'); if (space) return space.customize();
    keep({ url: here(), y: window.scrollY, original: originalShown() }); openNexus('home', { make: 1 });
  }
  /** For Studio: how to go back to the page that asked for it, if one of Schoology's did. */
  function cameFrom() {
    const v = kept(); keep(null); if (!v) return null;
    return () => { writeOriginal(!!v.original); if (v.url === here().replace(/#nexus.*$/, '')) { clearRoute(); reconcile(); window.scrollTo(0, v.y); return; } keep({ ...v, arrive: true }); navigate(location.origin + v.url); };
  }
  function arrive() { const v = kept(); if (!v || !v.arrive) return; keep(null); if (v.url === here()) { const go = () => window.scrollTo(0, Number(v.y) || 0); go(); if (document.readyState !== 'complete') window.addEventListener('load', go, { once: true }); } }

  // ---- what is not on every page
  // The living pictures and the what-if panel are fetched from the extension itself the first time something needs them, so that an ordinary page does not carry them.
  const HERE = { art: () => !!globalThis.NexusStage && Object.keys(NexusLive.SETS).every((set) => NexusStage.sets[set]), report: () => !!globalThis.NexusWhatIfPage };
  const NEEDS = { whatif: 'report' };
  const coming = new Map();
  function load(name) {
    if (HERE[name]()) return Promise.resolve(true);
    if (!coming.has(name)) coming.set(name, sendRaw({ type: 'nxParts', name }).then(() => { coming.delete(name); return HERE[name](); }));
    return coming.get(name);
  }

  // ---- the extension's own frames
  // The frame gets a ticket that works once; when it is in, it opens a line to this script that Chrome gives to nothing else on the page.
  const frames = new Map();
  function framed(kind, { title, css, start, on }) {
    if (globalThis.__nexusFrame) return globalThis.__nexusFrame(kind, { title, css, start, on, who: identity() });      // tests draw it without Chrome's own frame
    const el = document.createElement('iframe'); el.title = title; el.allow = 'clipboard-write';
    el.setAttribute('style', 'border:0;display:block;width:100%;background:transparent;color-scheme:light;' + css);
    const f = { el, line: null, of: null, dead: false, tries: 0, post(m) { if (f.line) try { f.line.postMessage(m); } catch (_) { /* it is going */ } },
      async open() {
        if (f.dead) return; if (f.id) frames.delete(f.id); if (f.line) { const was = f.line; f.line = null; try { was.disconnect(); } catch (_) { /* gone */ } }
        const turn = f.turn = (f.turn || 0) + 1; let who; const r = await askFor(() => ({ type: 'nxFrameOpen', kind, userId: (who = identity()).userId })); if (f.dead || f.turn !== turn || !r) return;
        f.id = r.id; f.of = r.known ? who.userId : r.agreed ? false : 'later';      // opened for nobody: again as soon as the school has said who it is
        f.up = false; frames.set(r.id, f); el.src = `${chrome.runtime.getURL('src/app/frame.html')}?${++f.tries}#${r.id}`;
        setTimeout(() => { if (!f.dead && !f.up && f.id === r.id && f.tries < 6) f.open(); }, 2500 * f.tries);      // cut off before it could say it was there: its ticket is spent, so it needs another
      },
      /** The page shows somebody else now, or says only now who it is: what was open belonged to another. */
      check() { if (f.of !== null || f.tries) if (identity().userId !== f.of && f.tries < 30) f.open(); },
      destroy() { f.dead = true; frames.delete(f.id); if (f.line) try { f.line.disconnect(); } catch (_) { /* gone */ } el.remove(); }, start, on };
    f.open();
    return f;
  }
  function onLine(line) {
    const f = /^nexus-frame:/.test(line.name) && line.sender && line.sender.id === chrome.runtime.id && frames.get(line.name.slice(12)); if (!f || f.line) { try { line.disconnect(); } catch (_) { /* gone */ } return; }
    f.line = line;
    line.onMessage.addListener((m) => { if (f.line !== line || !m) return; f.up = true; if (Object.hasOwn(f.on, m.type)) f.on[m.type](m); });
    line.onDisconnect.addListener(() => { if (f.line !== line) return; f.line = null; if (!f.dead && f.tries < 6) setTimeout(() => f.open(), 400); });      // moved about in the page, a frame starts again
    f.post({ ...f.start(), app: document.documentElement.hasAttribute('data-nexus-app'), type: 'start' });
  }
  if (chrome.runtime.onConnect) { chrome.runtime.onConnect.addListener(onLine); ctl.life.add(() => { try { chrome.runtime.onConnect.removeListener(onLine); } catch (_) { /* gone */ } }); }

  /** Our own roots, for the other scripts of this extension on the page. They live in the extension's world, which the page cannot see into. */
  const roots = globalThis.__nexusRoots = {};
  /** A shadow-DOM host for our own interface, so Schoology's CSS can't reach in and ours can't leak out. */
  function shadowHost(id, style) {
    document.getElementById(id)?.remove();
    const host = document.createElement('div');
    host.id = id;
    host.setAttribute('style', 'all:initial;' + style);
    const shadow = host.attachShadow({ mode: 'closed' }); roots[id] = shadow;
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
html[data-nexus-theme] [data-nx-bg=ground]{background-color:var(--nx-bg)!important}
html[data-nexus-theme] [data-nx-bg=surface2]{background-color:var(--nx-surface2)!important}
html[data-nexus-theme] [data-nx-fg=text]{color:var(--nx-text)!important}
html[data-nexus-theme] [data-nx-fg=muted]{color:var(--nx-text-muted)!important}
html[data-nexus-theme] [data-nx-flat]{background-image:none!important}
html[data-nexus-theme] [data-nx-bd]{border-color:var(--nx-border)!important}
/* No ancestor in these four: a drawing shown through <use> has no page above it, so a rule that asks for one never reaches it. The marks are gone when the theme is. */
[data-nx-ink~=fill]{fill:var(--nx-text-muted)!important}
[data-nx-ink~=line]{stroke:var(--nx-text-muted)!important}
html[data-nexus-theme] [data-nx-bar]{background-color:var(--nx-top)!important;background-image:none!important;border-color:color-mix(in srgb,var(--nx-top-text) 14%,var(--nx-top))!important}
html[data-nexus-theme] [data-nx-bar] [data-nx-bar]{background-color:transparent!important;border-color:transparent!important}
html[data-nexus-theme] [data-nx-bd=none]{border-color:transparent!important}
html[data-nexus-theme] [data-nx-bd=bar]{border-color:transparent!important}
html[data-nexus-theme] [data-nx-ink=flip]{filter:var(--nx-top-flip)}
html[data-nexus-theme] [data-nx-barink]{color:var(--nx-top-text)!important}
[data-nx-ink~=barfill]{fill:var(--nx-top-text)!important}
[data-nx-ink~=barline]{stroke:var(--nx-top-text)!important}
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
html[data-nexus-space]{overflow:hidden!important}
[${HIDDEN}]{display:none!important}
/* Schoology's bar is the top edge of the same frame as the side bar: one color, the theme's type, the same touch under the pointer, and a page with a rounded corner set into it. */
html[data-nexus-bar] #header :is(a,button)[data-nx-barink]{font-family:var(--nx-font)!important;border-radius:min(var(--nx-radius),12px);transition:background-color .15s,opacity .15s}
@media (hover:hover){html[data-nexus-bar] #header :is(a,button)[data-nx-barink]:hover{background-color:color-mix(in srgb,var(--nx-top-text) 10%,transparent)!important}}
html[data-nexus-bar] #header :is(a,button):focus-visible{outline:2px solid var(--nx-accent)!important;outline-offset:-2px}
html[data-nexus-bar]:is([data-nexus-rail="full"],[data-nexus-rail="compact"],[data-nexus-rail="wide"]) #header+:is(#nexus-ext-workspace,#nexus-ext-chrome){position:relative!important}
html[data-nexus-bar]:is([data-nexus-rail="full"],[data-nexus-rail="compact"],[data-nexus-rail="wide"]) #header+:is(#nexus-ext-workspace,#nexus-ext-chrome)::before{content:"";position:absolute;z-index:2;left:0;top:0;width:var(--in);height:var(--in);--in:min(calc(var(--nx-radius)*1.6),18px);pointer-events:none;background:radial-gradient(circle at 100% 100%,transparent calc(var(--in) - .5px),var(--nx-top) var(--in))}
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
  /** The private note of this assignment, in a frame: the page never holds its words. It takes the height it asks for. */
  function noteFrame(line) {
    const f = framed('note', { title: 'Private notes', css: 'height:' + (line ? 24 : 120) + 'px;', start: () => ({ line, assignment: assignmentId() }), on: { height: (m) => { const h = Number(m.height); if (h >= 0) f.el.style.height = Math.min(h, 600) + 'px'; } } });
    return f;
  }

  /** The bookmark of the page you are on, if there is one; and the one press that adds or removes it. */
  const bookmarkHere = (ctx) => { const url = location.href.split('#')[0]; return ctx.data.bookmarks.find((b) => b.url === url); };
  function toggleBookmark(ctx) {
    const url = location.href.split('#')[0], saved = bookmarkHere(ctx);
    return send({ type: 'nxOp', ...(saved ? { name: 'removeBookmark', args: { id: saved.id } } : { name: 'addBookmark', args: { title: document.title.slice(0, 200) || url, url, courseId: courseId() || '' } }) });
  }

  /** What Nexus can do with the page you are on. `bar`: opened from the side bar, which has the places, Customize, Settings and Feedback already. It is drawn again in place, so that a note being written stays. */
  function quickPanel(k, close, style, bar) {
    const { h, btn, chip } = k, aid = assignmentId(), kind = pageKind(), small = (t) => h('div', { class: 'small muted' }, t), stack = () => h('div', { class: 'stack' });
    const top = stack(), spot = h('div'), end = stack(), rest = stack(); let note = null;
    const el = h('div', { class: 'stack pagepop' + (bar ? ' bar' : ''), style, role: 'dialog', 'aria-label': bar ? 'This page' : 'Nexus' }, h('div', { class: 'row between' }, h('b', {}, bar ? 'This page' : 'Nexus'), btn('Close', close, { kind: 'quiet' })), h('div', { class: 'stack' }, top, spot, end), rest);
    return { el, destroy() { if (note) note.destroy(); el.remove(); }, draw(ctx) {
      const f = ctx.settings.features, row = aid ? ctx.rows.find((r) => r.id === aid) : null, saved = !!bookmarkHere(ctx), pinned = bar ? [] : ctx.courseViews.filter((c) => c.pinned && !c.hidden).slice(0, 6);
      U.setChildren(top,
        bar ? null : btn('Open Nexus', () => { close(); openNexus('home'); }, { kind: 'primary' }),
        !bar && f.search ? btn('Search  (Ctrl/⌘ K)', () => { close(); openPalette(); }) : null,
        f.bookmarks && kind !== 'home' ? btn(saved ? 'Bookmarked ✓ (remove)' : 'Bookmark this page', () => toggleBookmark(ctx)) : null,
        row && f.assignments ? btn(row.completedLocal ? 'Marked done ✓ (undo)' : 'Mark done', () => send({ type: 'nxOp', name: 'toggleComplete', args: { id: row.id, done: !row.completedLocal } }), { title: 'This does not submit anything to Schoology.' }) : null,
        row && f.assignments ? k.star(row, (name, args) => send({ type: 'nxOp', name, args }), true) : null);
      spot.hidden = !(row && f.notes); if (!spot.hidden && !note) { note = noteFrame(false); spot.append(note.el); }
      U.setChildren(end,
        f.grades ? btn(ctx.settings.grades.hidden ? 'Show grades' : 'Hide grades', () => send({ type: 'nxSettings', patch: { grades: { hidden: !ctx.settings.grades.hidden } } }), { title: 'Hides them everywhere in Nexus. They still update.' }) : null,
        bar ? null : [btn('Customize', () => { close(); openStudio(); }), btn('Settings', () => send({ type: 'openPage', path: 'app/app.html#settings' }))]);
      U.setChildren(rest,
        f.navigation && pinned.length ? h('div', {}, small('Pinned courses'), pinned.map((c) => h('div', {}, h('a', { href: `${location.origin}/course/${c.id}/materials` }, c.name)))) : null,
        f.navigation && ctx.data.recent.length ? h('div', {}, small('Recently opened'), ctx.data.recent.slice(0, 4).map((r) => h('div', {}, h('a', { href: r.url }, r.title || r.url)))) : null,
        h('div', {}, small('Look'), h('div', { class: 'chips' }, S.MODES.map((m) => chip(S.MODE_INFO[m][0], ctx.settings.mode === m, () => send({ type: 'nxSettings', patch: { mode: m } }))))),
        bar ? null : h('div', { class: 'row' }, btn('Show original Schoology', () => showOriginal(true), { title: 'Turns off Nexus on this tab until you turn it back on' })));
    } };
  }

  function launcherPart(ctx0) {
    const { host, inner } = fixedHost('nexus-ext-launcher', 'position:fixed;right:16px;bottom:16px;z-index:2147483000;');
    let ctx = ctx0, quick = null;
    const k = NexusKit.make(document); const { h, ico } = k, above = h('div'), row = h('div', { class: 'row', style: { 'justify-content': 'flex-end' } });
    const toggle = (on) => { if (quick) { quick.destroy(); quick = null; } if (on) { quick = quickPanel(k, () => toggle(false), { 'margin-bottom': '8px' }); above.append(quick.el); } draw(); };
    const draw = () => {
      NexusStyles.themeElement(inner, T.resolve(ctx.settings, ctx.prefersDark));
      const mark = NexusKit.mark(document, 14); mark.style.cssText = 'display:inline-block;vertical-align:-2px;margin-right:7px'; mark.lastChild.style.fill = 'currentColor';
      if (quick) quick.draw(ctx);
      U.setChildren(row,
        ctx.settings.mode === 'enhanced' ? h('button', { type: 'button', class: 'btn', 'aria-label': 'Customize', title: 'Themes, colors, covers and layout', style: { 'border-radius': '999px', 'box-shadow': '0 2px 10px rgba(0,0,0,.3)' }, on: { click: openStudio } }, ico('brush', 18)) : null,
        h('button', { type: 'button', class: 'btn primary', 'aria-label': 'Nexus menu', 'aria-expanded': String(!!quick), style: { 'border-radius': '999px', 'box-shadow': '0 2px 10px rgba(0,0,0,.3)' }, on: { click: () => toggle(!quick) } }, mark, 'Nexus'));
    };
    U.setChildren(inner, above, row); draw();
    return { update(next) { Object.assign(next, { doc: document }); ctx = next; draw(); }, destroy() { if (quick) quick.destroy(); host.remove(); } };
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
    const header = nativeHeader(), html = document.documentElement;
    if (header && header.parentElement) header.after(host); else document.body.prepend(host);
    inner.remove(); ensureSheet();
    let drawn = false, dead = false, over = '', at = route() || { view: 'home', params: {} }, back = null;
    const life = U.life(), asking = () => { if (at.params.make && !back) back = cameFrom(); return !!back; };
    // Waiting, the frame lies over the page unseen, in the size it will have. Then the page's own content goes and it takes the place.
    const size = () => {
      const z = Number(getComputedStyle(document.body).zoom) || 1, box = host.getBoundingClientRect(), top = Math.max(0, box.top + (drawn ? 0 : window.scrollY));
      f.el.style.cssText = 'border:0;display:block;color-scheme:light;' + (over === 'studio' ? `position:fixed;left:0;top:0;width:${window.innerWidth / z}px;height:${window.innerHeight / z}px;z-index:2147483000;`
        : `width:100%;height:${Math.max(200, (window.innerHeight - top) / z)}px;` + (drawn ? '' : 'position:absolute;left:0;opacity:0;pointer-events:none;'));
      host.style.setProperty('position', drawn ? 'relative' : 'static'); host.style.setProperty('z-index', over ? '2147483000' : 'auto');
      host.style.setProperty('box-shadow', over === 'dialog' ? '0 0 0 100vmax rgba(0,0,0,.5)' : 'none');      // the shade behind a dialog covers the bars around the frame as well
    };
    const unseen = () => { html.removeAttribute('data-nexus-over'); html.removeAttribute('data-nexus-space'); };
    const f = framed('workspace', { title: 'Nexus', css: 'position:absolute;opacity:0;pointer-events:none;', start: () => ({ view: at.view, params: at.params, from: asking() }), on: {
      drawn: () => { if (drawn || dead) return; drawn = true; hideNative(host); html.setAttribute('data-nexus-space', ''); host.setAttribute('role', 'region'); host.setAttribute('aria-label', 'Nexus'); size(); },
      over: (m) => { over = ['studio', 'dialog'].includes(m.over) ? m.over : ''; if (over) html.setAttribute('data-nexus-over', over); else html.removeAttribute('data-nexus-over'); size(); },
      route: (m) => { if (dead) return; at = { view: String(m.view), params: U.isObject(m.params) ? m.params : {} }; writeRoute(at.view, at.params, m.replace); const rail = ctl.parts.get('rail'); if (rail) rail.draw(); },
      // A theme being tried on in the workspace is worn by the whole page, so what is seen is what Apply keeps.
      try: (m) => { ctl.trying = m.theme || null; ctl.tried = m.tried || null; const page = ctl.parts.get('theme'), rail = ctl.parts.get('rail'); if (page) page.update({ prefersDark: matchMedia('(prefers-color-scheme: dark)').matches }, ctl.settings); if (rail) rail.draw(); },
      leave: () => { clearRoute(); reconcile(); if (pageKind() === 'home' && ctl.settings.mode === 'redesigned') showOriginal(true); },
      original: () => showOriginal(true), back: () => { const go = back; back = null; if (go) go(); }, palette: () => openPalette(),
    } });
    shadow.append(f.el); size();
    const same = (r) => r.view === at.view && JSON.stringify(r.params) === JSON.stringify(at.params);
    const go = (r) => { if (same(r)) return; at = r; f.post({ type: 'go', view: r.view, params: r.params, from: asking() }); };
    life.listen(window, 'resize', size); if (header && globalThis.ResizeObserver) { const w = new ResizeObserver(size); w.observe(header); life.add(() => w.disconnect()); }
    // Until it has drawn, nothing is hidden and the original page stays. It gets the time its frame may take to be asked for again.
    // A page that was only busy gets one more moment to finish what it began.
    const late = () => { if (!drawn && !dead) { dead = true; ctl.failedWorkspace = true; reconcile(); } };
    life.timeout(() => { if (!drawn) life.timeout(late, 1500); }, 26000);
    const follow = () => { const r = route(), rail = ctl.parts.get('rail'); if (!r) { reconcile(); return; } go(r); if (rail) rail.draw(); };      // Back, Forward and plain links: the side bar goes along
    life.listen(window, 'hashchange', follow); life.listen(window, 'popstate', follow);
    return {
      frame: f, customize: () => f.post({ type: 'customize' }),
      update() { f.check(); size(); go(route() || { view: 'home', params: {} }); },      // the frame listens to storage itself; here it only follows the address (the side rail changes it from outside)
      destroy() { dead = true; life.dispose(); f.destroy(); ctl.trying = ctl.tried = null; showNative(); host.remove(); unseen(); ctl.parts.delete('workspace'); dropSheet(); },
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
    let ctx = ctx0, menu = false, more = false, quick = null;
    const bar = h('div', { style: { display: 'contents' } }), beside = h('div', { style: { display: 'contents' } }); U.setChildren(inner, bar, beside);
    const panel = (on) => { if (quick) { quick.destroy(); quick = null; } if (on) { quick = quickPanel(k, () => { panel(false); draw(); }, null, true); beside.append(quick.el); } };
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
        panel(false); U.setChildren(bar, h('button', { type: 'button', class: 'btn menutoggle floating', 'aria-label': 'Nexus menu', 'aria-expanded': 'false', on: { click: () => { menu = true; draw(); } } }, '☰ Nexus'));
        return;
      }
      const cur = current(), bare = !ctl.parts.has('workspace') && !route(); if (!bare) panel(false);
      const link = (id, label, icon, params) => h('a', { class: 'ritem', href: base + NexusKit.formatHash(id, params), title: label, 'aria-current': id === cur ? 'page' : null,
        on: { click: (e) => { if (plain(e)) { e.preventDefault(); menu = false; openNexus(id, params || {}); draw(); } } } }, ico(icon, 22), h('span', {}, label));
      const lctx = Object.assign({}, ctx, { doc: document, act: { settings: (patch) => send({ type: 'nxSettings', patch }) } });
      const worn2 = ctl.tried ? { ...ctx, settings: ctl.tried } : ctx;      // an order being tried in Customize shows here before it is kept
      if (quick) quick.draw(ctx);
      U.setChildren(bar,
        NexusKit.rail(k, worn2, { layout: layoutOf(), cur, more, onMore: () => { more = !more; draw(); }, href: (id) => base + NexusKit.formatHash(id), course: (c) => `${location.origin}/course/${c.id}/materials`,
          go: (e, id) => { if (plain(e)) { e.preventDefault(); menu = false; openNexus(id, {}); draw(); } }, art: art ? NexusPicture.behind(lctx, theme) : null,
          close: layoutOf() === 'hidden' ? h('button', { type: 'button', class: 'ritem', title: 'Close menu', on: { click: () => { menu = false; draw(); } } }, ico('close', 22), h('span', {}, 'Close')) : null,
          foot: [bare && !ctx.restricted ? h('button', { type: 'button', class: 'ritem', title: 'Bookmark this page, hide grades and other stuff', 'aria-haspopup': 'dialog', 'aria-expanded': String(!!quick), on: { click: () => { panel(!quick); draw(); } } }, ico('more', 22), h('span', {}, 'This page')) : null,
            h('button', { type: 'button', class: 'ritem', title: 'Themes, colors, fonts, covers, cards and layout', on: { click: () => { menu = false; draw(); openStudio(); } } }, ico('brush', 22), h('span', {}, 'Customize')),
          link('settings', 'Settings', 'settings'),
          h('button', { type: 'button', class: 'ritem', title: 'Report a problem or send an idea', on: { click: () => { const r = route() || { view: 'home', params: {} }; menu = false; openNexus(r.view, { ...r.params, feedback: true }); draw(); } } }, ico('chat', 22), h('span', {}, 'Feedback'))] }));
      glide(inner);
      if (globalThis.NexusStage) NexusStage.adopt(inner);
    };
    const shut = () => { menu = false; panel(false); draw(); };
    life.listen(document, 'mousedown', (e) => { if ((menu || quick) && e.target !== host) shut(); }, true);
    life.listen(window, 'blur', () => { if (menu && document.activeElement && document.activeElement !== host && document.activeElement.id === 'nexus-ext-workspace') shut(); });      // a press inside the workspace is not told to the page
    life.listen(window, 'keydown', (e) => { if ((menu || quick) && e.key === 'Escape') shut(); }, true);
    draw();
    return {
      draw, busy: () => !!quick,
      update(next) { Object.assign(next, { doc: document }); ctx = next; draw(); },
      destroy() { life.dispose(); panel(false); host.remove(); document.documentElement.removeAttribute('data-nexus-rail'); document.documentElement.style.removeProperty('--nx-rail-w'); ctl.parts.delete('rail'); dropSheet(); },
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
    let ctx = ctx0, note = null; const summary = h('div', { class: 'stack' }), spot = h('div'), shell = h('section', { class: 'page', 'aria-label': 'Assignment summary', style: { 'padding-bottom': '0' } }, h('div', { class: 'card stack' }, summary, spot));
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
      // The card stays and its words are drawn anew: the frame with the note must not be taken out of the page, or what is being written is lost.
      U.setChildren(summary,
        h('div', { class: 'row between' }, h('div', {}, h('div', { class: 'small muted row' }, k.dot(r.courseColor), r.courseName), h('h2', {}, r.title)),
          h('div', { class: 'row' }, NexusAssignments.labels(r, ctx.settings.grades.hidden).map(([t, kind]) => badge(t, kind)), f.assignments ? k.star(r, (name, args) => send({ type: 'nxOp', name, args }), true) : null, bookmarkButton())),
        h('p', { class: 'small' }, dueText(r), ' \u00b7 ', h('span', { class: 'muted' }, NexusAssignments.why(r))),
        f.assignments ? h('label', { class: 'row' }, h('input', { type: 'checkbox', checked: r.completedLocal, on: { change: (e) => send({ type: 'nxOp', name: 'toggleComplete', args: { id: r.id, done: e.target.checked } }) } }), 'Mark done (does not submit anything)') : null);
      spot.hidden = !f.notes; if (f.notes && !note) { note = noteFrame(true); spot.append(note.el); }
      return shell;
    };

    const draw = () => {
      NexusStyles.themeElement(inner, T.resolve(ctx.settings, ctx.prefersDark));
      const kind = pageKind();
      if (note) note.check();
      if (ctx.restricted) { U.setChildren(inner); if (note) { note.destroy(); note = null; } return; }
      tinted(ctx, T.resolve(ctx.settings, ctx.prefersDark));
      if (kind === 'assignment') { const card = assignmentHeader(); if (!card) U.setChildren(inner); else if (card.parentNode !== inner) U.setChildren(inner, card); }
      else U.setChildren(inner, kind === 'course' ? courseHeader() : null);
      if (globalThis.NexusStage) NexusStage.adopt(inner);
    };
    draw();
    return { update(next) { Object.assign(next, { doc: document }); ctx = next; if (!(shadow.activeElement && shadow.activeElement.tagName === 'INPUT' && shadow.activeElement.type === 'search')) draw(); }, destroy() { if (note) note.destroy(); host.remove(); } };
  }

  // ---- the welcome tour (every mode). Its position is in the settings, so redraws never reset it.
  function onboardingPart() {
    const { host, shadow, inner } = fixedHost('nexus-ext-welcome', 'position:fixed;inset:0;z-index:2147483500;'); inner.remove(); let clash = ctl.clash;
    const f = framed('welcome', { title: 'Welcome to Nexus', css: 'height:100%;', start: () => ({ clash: ctl.clash || '' }), on: { open: (m) => openNexus(m.view, U.isObject(m.params) ? m.params : {}), drawn: () => f.el.focus() } });
    shadow.append(f.el);
    return { update() { f.check(); if (clash !== ctl.clash) { clash = ctl.clash; f.post({ type: 'clash', clash }); } }, destroy() { f.destroy(); host.remove(); } };
  }

  // ---- command palette (opened on demand; not a standing part)
  function openPalette() {
    if (ctl.parts.has('palette')) return;
    const { host, shadow, inner } = fixedHost('nexus-ext-palette', 'position:fixed;inset:0;z-index:2147483600;'); inner.remove();
    const page = { title: document.title.slice(0, 200), url: location.href.split('#')[0], courseId: courseId() || '' };
    const part = { destroy() { f.destroy(); host.remove(); } }, close = () => { if (ctl.parts.get('palette') !== part) return; ctl.parts.delete('palette'); part.destroy(); };
    const f = framed('palette', { title: 'Search', css: 'height:100%;', start: () => ({ page }), on: { close, drawn: () => { f.el.focus(); f.post({ type: 'focus' }); }, original: () => showOriginal(true), open: (m) => openNexus(m.view, U.isObject(m.params) ? m.params : {}), navigate: (m) => navigate(U.safeUrl(m.url, location.origin) || location.href) } });
    shadow.append(f.el); ctl.parts.set('palette', part);
    ctl.life.timeout(() => { if (ctl.parts.get('palette') === part && !f.line && !globalThis.__nexusFrame) close(); }, 6000);      // an unseen layer must not stay over the page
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
      k.h('span', { class: 'small' }, k.h('b', {}, ctl.clash + ' is on as well. '), 'They both change the same pages. If something looks broken, turn it off in Chrome’s menu, Extensions, Manage extensions.'),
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
      const raw = await area.get(KEY);
      const prev = ctl.settings;
      ctl.settings = S.sanitize(raw[KEY]);
      // Picking a look (popup, launcher or settings) is an explicit choice: it ends "Show original" for this tab.
      if (ctl.settings.modeChangedAt !== prev.modeChangedAt && ctl.seenSettings) { writeOriginal(false); if (ctl.settings.mode !== 'redesigned') clearRoute(); }   // Classic and Enhanced leave the workspace when picked
      ctl.seenSettings = true;
      const want = wanted(ctl.settings);
      for (const name of [...ctl.parts.keys()]) if (name !== 'palette' && !want.has(name)) drop(name);
      if (want.size) {
        const ctx = await NexusModel.load(area, Date.now(), identity());
        Object.assign(ctx, { doc: document, clash: ctl.clash });
        for (const name of want) {
          const part = ctl.parts.get(name);
          if (part) { part.update(ctx, ctl.settings); continue; }
          if (NEEDS[name] && !(await load(NEEDS[name]))) { if (name === 'workspace') { ctl.failedWorkspace = true; ctl.again = true; } continue; }
          ctl.parts.set(name, MOUNT[name](ctx, ctl.settings));
        }
        recordVisit(ctx);
      }
      ctl.unheard = 0;
    } catch (error) {
      if (error && error.quiet && (ctl.unheard = (ctl.unheard || 0) + 1) < 6) { ctl.life.timeout(reconcile, 5000); return; }      // Nexus is busy or starting: what is drawn stays, and it is asked again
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
    if ((!live.length && !ctl.parts.has('workspace')) || ctl.busy) return;
    const ctx = await NexusModel.load(area, Date.now(), identity()).catch(() => null); if (!ctx) return;
    for (const [, p] of live) p.update(ctx, ctl.settings);
    const w = ctl.parts.get('workspace'); if (w) w.frame.check();
  }, 400, 1500);
  const onStorage = (changes, area) => {
    if (area !== 'local') return;
    if (changes[KEY]) { reconcile(); return; }
    if (Object.keys(changes).some((k) => k.startsWith('nx:data:') || k === 'nx:locked' || k === 'courses' || k === 'items' || k === 'nx:scope' || k === 'sync' || k === 'lastSync' || k === 'nx:idHosts')) {
      if (U.accountMoved(changes)) catchUp.now(); else catchUp.soon();
    }
  };
  // The worker says what changed, by name only.
  const onWorker = (m, sender) => { if (m && m.type === 'nxChanged' && (!sender || !sender.tab) && Array.isArray(m.keys)) onStorage(Object.fromEntries(m.keys.map((k) => [k, true])), 'local'); return false; };
  if (chrome.runtime.onMessage) chrome.runtime.onMessage.addListener(onWorker);
  ctl.again_ = () => catchUp.now(); ctl.life.listen(document, 'visibilitychange', () => { if (!document.hidden && due) { due = false; catchUp.now(); } }); ctl.life.add(() => clearTimeout(later));
  ctl.life.add(() => { try { chrome.runtime.onMessage.removeListener(onWorker); } catch (_) { /* gone */ } catchUp.stop(); });
  // Schoology may say only later whose page it is.
  for (const ms of [1000, 2500, 5000, 9000]) ctl.life.timeout(() => { const w = ctl.parts.get('workspace'); if (w && (w.frame.of === null || w.frame.of === false)) w.frame.check(); }, ms);

  // Schoology moving to another page without a reload, or the account changing under us.
  ctl.href = location.href;
  ctl.life.interval(() => { if (location.href.split('#')[0] !== ctl.href.split('#')[0]) { ctl.href = location.href; ctl.failedWorkspace = false; reconcile(); } }, 1000);
  ctl.life.listen(window, 'keydown', (e) => {
    if (!e.isTrusted && !globalThis.__nexusTestHost) return;      // only the student's own keys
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
