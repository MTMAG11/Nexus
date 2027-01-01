// The Nexus interface as one component. The extension's own page mounts it with a sidebar; the Schoology page mounts it
// in the page flow with a top navigation bar. It reads storage, draws one view, and asks the background worker to
// change anything. It owns everything it starts and removes all of it in destroy().
(function (root) {
  'use strict';
  const U = root.NexusUtil;

  const { NAV, visibleNav } = root.NexusKit;

  function mount(options) {
    const { doc, host, env, send, area } = options;
    const life = U.life();
    const state = { view: options.view || 'home', params: options.params || {}, ctx: null, ui: {}, artTried: new Set(), token: 0, pending: false, destroyed: false };
    const c = root.chrome;

    root.NexusStyles.install(options.styleTarget || doc);
    host.classList.add('nx');
    if (options.chrome === 'flow') host.classList.add('flow');

    const refreshOp = (mode) => send(env === 'page' ? { type: 'nxRefresh' } : { type: 'startSync', mode });
    /** Nexus's own question over whatever is open: true or false, or the words when `was` is given. Closed any other way it is a no. */
    function question(text, was) {
      return new Promise((done) => {
        const { h, btn } = root.NexusKit.make(doc), before = (host.getRootNode() || doc).activeElement, words = was === undefined ? null : h('input', { type: 'text', value: was, maxlength: 200, 'aria-label': text });
        const end = (yes) => { el.remove(); if (before && before.isConnected && before.focus) before.focus(); done(words ? (yes ? words.value : null) : yes); };
        const ok = btn('OK', () => end(true), { kind: 'primary' }), no = btn('Cancel', () => end(false), { kind: 'quiet' }), stops = [words, no, ok].filter(Boolean);
        const el = h('div', { class: 'modalback over question', on: { mousedown: (e) => { if (e.target === el) end(false); }, keydown: (e) => {
          e.stopPropagation(); if (e.key === 'Escape') end(false); else if (e.key === 'Enter' && words && e.target === words) { e.preventDefault(); end(true); }
          else if (e.key === 'Tab') { e.preventDefault(); const at = stops.indexOf((el.getRootNode() || doc).activeElement); stops[(at + (e.shiftKey ? -1 : 1) + stops.length) % stops.length].focus(); }
        } } }, h('div', { class: 'modal small1', role: 'alertdialog', 'aria-modal': 'true', 'aria-label': text }, h('p', { style: { 'white-space': 'pre-line' } }, text), words, h('div', { class: 'row' }, no, ok)));
        host.append(el); (words || ok).focus(); if (words) words.select();
      });
    }
    const act = {
      // A change that was not saved says so.
      /** Your own events and school schedules (docs/sync.md). Everything goes through the one calendar store. */
      cal: (op, args) => send({ type: 'nxCal', op, args, userId: options.userId ? options.userId() : undefined }).then((r) => { if (r && r.ok === false) act.toast(r.error || 'That was not saved.'); return r; }),
      redraw: () => draw(),
      op: (name, args) => send({ type: 'nxOp', name, args, userId: options.userId ? options.userId() : undefined }).then((r) => { if (r && r.ok === false) act.toast(r.error || 'That was not saved.'); return r; }),
      clearCollected: () => send({ type: 'nxClearCollected' }),
      // Only from the extension's own pages: a backup is never built or read inside a Schoology page.
      backup: (everyAccount) => send({ type: 'nxBackup', everyAccount }),
      readBackup: (text) => send({ type: 'nxBackupRead', text }),
      restore: (args) => send({ type: 'nxRestore', ...args }),
      /** What the extension is using, split into what can be collected again and what only exists here. */
      async storage() {
        try {
          const all = await c.storage.local.get(null);
          const total = await c.storage.local.getBytesInUse(null);
          const sum = async (test) => { const keys = Object.keys(all).filter(test); return keys.length ? c.storage.local.getBytesInUse(keys) : 0; };
          const collected = await sum((key) => ['items', 'courses', 'nx:index'].includes(key) || key.startsWith('nx:grades:'));
          const pictures = await sum((key) => key.startsWith('nx:img:') || key === 'nx:bg');
          return { total, collected, pictures, other: Math.max(0, total - collected - pictures), quota: c.storage.local.QUOTA_BYTES || 10485760 };
        } catch (_) { return null; }
      },
      settings: (patch) => send({ type: 'nxSettings', patch }),
      resetSettings: () => send({ type: 'nxSettings', reset: true }),
      eraseAll: () => send({ type: 'nxEraseAll' }).then(() => reload()),
      cover: (id, change) => send({ type: 'nxCover', id, change: { keep: true, ...change }, userId: options.userId ? options.userId() : undefined }),
      snapshot: async (grades) => {
        const ctx = state.ctx, F = root.NexusDeskFacts;
        if (!ctx || !F) return send({ type: 'nxSnapshot', grades, scope: ctx && ctx.scope, facts: null });
        // Library and web covers are drawn here (only a page can draw) so Desk can show the same artwork.
        const renders = {};
        for (const v of ctx.courseViews || []) {
          const c = ctx.data.courses[v.id];
          if (!c || !c.cover || /^asset:/.test(c.cover) || /^lib:px-/.test(c.cover) || c.coverArt || !root.NexusCoverArt) continue;
          const url = await root.NexusCoverArt.render(c.cover, { remote: ctx.settings.images.remote === true });
          if (url) renders[v.id] = url;
        }
        return send({ type: 'nxSnapshot', grades, scope: ctx.scope, facts: { officials: F.officials(ctx), defaults: F.defaults(ctx), timeZone: F.timeZone(ctx), renders } });
      },
      picture: (change) => send({ type: 'nxPicture', ...change, userId: options.userId ? options.userId() : undefined }),
      /** Your own pictures: the ones you added, and any other a course shows. */
      async pictures() {
        const ctx = state.ctx; if (!ctx || ctx.restricted || !ctx.scope) return [];
        const kept = ctx.data.pictures, ids = [...new Set([...kept.map((p) => p.id), ...ctx.courseViews.map((v) => v.coverRef || '').filter((r) => /^asset:/.test(r)).map((r) => r.slice(6))])];
        const key = (id) => root.NexusStore.KEYS.asset(ctx.scope, id), got = ids.length ? await area.get(ids.map(key)) : {};
        return ids.filter((id) => typeof got[key(id)] === 'string').map((id) => { const p = kept.find((x) => x.id === id); return { id, url: got[key(id)], name: p ? p.name : '', kept: !!p }; });
      },
      sweepImages: () => send({ type: 'nxSweepImages', userId: options.userId ? options.userId() : undefined }),
      setBackground: (dataUrl) => send({ type: 'nxBackground', dataUrl }),
      /** Where the student is, so that Studio can put it back: the screen, what it was showing and how far it was scrolled. */
      here: () => ({ view: state.view, params: { ...(state.params || {}) }, y: options.scroller ? options.scroller.scrollTop : 0 }),
      comeBack({ view, params, y }) {
        if (view !== state.view) act.go(view, params, true); else draw();
        if (options.scroller) options.scroller.scrollTop = y;
      },
      go(view, params, replace, silent) {
        if (state.ctx && view !== state.view) state.ctx.ui.cardMenu = null;      // an open card menu does not follow you
        const arriving = view !== state.view;
        if (state.ctx && arriving) state.ctx.ui.partMenu = null;
        state.view = view; state.params = params || {};
        if (options.onRoute && !silent) options.onRoute(view, state.params, !!replace);
        draw();
        if (arriving && view === 'search') { const i = host.querySelector('.searchfield'); if (i) i.focus({ preventScroll: true }); }   // ready to type
      },
      rerender: () => draw(),
      /** Up to when hand-ins on Schoology were celebrated on this browser, for each account. Bookkeeping of this browser: not a setting, not in a backup. */
      cheered: async (at) => { const s = state.ctx && state.ctx.scope; if (!s) return; const all = (await area.get('nx:cheered'))['nx:cheered'] || {}; if (!(all[s] >= at)) await area.set({ 'nx:cheered': { ...all, [s]: at } }); },
      /** Ask for Schoology's grade report. The background decides whether one is actually needed. */
      grades: (force) => send({ type: 'nxGrades', force: !!force, userId: options.userId ? options.userId() : undefined }),
      legacy: (action) => send({ type: 'nxAdoptLegacy', action, userId: options.userId ? options.userId() : undefined }),
      refresh: (mode) => refreshOp(mode).then((r) => { if (!r || !r.ok) act.toast((r && r.error) || 'Could not start.'); }),
      index: (action) => send({ type: 'nxIndex', action }),
      /** Schoology as the school made it, on this tab. Only where there is a Schoology page around Nexus. */
      original: options.original || null,
      retryRefresh: async () => { await act.cancelRefresh(); setTimeout(() => act.refresh('quick'), 1500); },
      cancelRefresh: () => send(env === 'page' ? { type: 'nxCancel' } : { type: 'cancelSync' }),
      /** Yes or no. Nexus's own pages ask with the browser's box; inside a Schoology page not every browser lets a frame show one, so Nexus asks itself. */
      confirm: async (text) => (options.confirm ? options.confirm(text) : env === 'page' ? !!(await question(text)) : root.confirm(text)),
      ask: async (text, was) => (env === 'page' && !options.confirm ? question(text, was || '') : root.prompt(text, was)),
      /** `way`: [label, run], one thing that can still be done about it, such as Undo. */
      toast(text, way) { for (const old of host.querySelectorAll(':scope>.toast')) old.remove(); const t = U.h(doc, 'div', { class: 'toast', role: 'status' }, text, way ? U.h(doc, 'button', { type: 'button', on: { click: () => { t.remove(); way[1](); } } }, way[0]) : null); host.append(t); life.timeout(() => t.remove(), way ? 8000 : 3500); },
      async bytes() { try { return await c.storage.local.getBytesInUse(null); } catch (_) { return null; } },
      async requestPermission(name) { try { return await c.permissions.request({ permissions: [name] }); } catch (_) { return false; } },
      async dropPermission(name) { try { return await c.permissions.remove({ permissions: [name] }); } catch (_) { return false; } },
      pingDesk: () => send({ type: 'native', message: { type: 'ping' } }),
      share: async (what, on, how) => { const r = await send({ type: 'nxShare', what, on, how }); return r || { ok: false }; },
      deskSync: (action) => send({ type: 'nxDeskSync', action }),
      nativeReady: () => send({ type: 'nxNativeReady' }),
      restart: (grades) => send({ type: 'nxRestart', grades }),
      connectPending: (clear) => send({ type: 'nxConnectPending', clear }),
      openPage: (path) => send({ type: 'openPage', path }),
      /** The optional Nexus service: `nxAccount`, `nxFeedback`, `nxCommunity`, `nxService`. */
      service: (type, m) => send({ type, ...m }),
      host: () => host,
      setFallback: options.setFallback || null,
    };

    async function reload(light) {
      if (state.destroyed) return; const held = () => !!options.held && options.held(); if (held()) { state.pending = true; return; }      // covered: what is under it stays as it is
      const token = ++state.token;
      let ctx; try { ctx = await root.NexusModel.load(area, Date.now(), options.identity ? options.identity() : undefined, options.proven ? options.proven() : undefined); } catch (e) { if (!e.atrest) throw e; if (token === state.token && !state.destroyed) await damaged(); return; }
      if (held()) { state.pending = true; return; } if (token !== state.token || state.destroyed) return;     // a newer load, or this view is gone: never draw stale data
      if (state.service === undefined || env !== 'page') state.service = root.NexusService ? !!(await root.NexusService.base(area)) : false;
      if (state.drive === undefined) state.drive = env !== 'page' && !root.NexusUtil.STORE && (!!root.NexusUtil.GOOGLE || !!(await area.get('nx:google'))['nx:google']);
      Object.assign(ctx, { doc, act, ui: state.ui, env, service: state.service, drive: state.drive });
      state.ctx = ctx;
      rememberArt(ctx);
      shareCoverArt(ctx);
      shareFacts(ctx);
      if (light && lightUpdate(ctx)) return;
      draw();
    }

    /** What only the dashboard can work out goes to the background for the next exchange with Desk (see `nxFacts`). */
    function shareFacts(ctx) {
      if (ctx.restricted || !root.NexusDeskFacts || !ctx.settings.features.desk) return;
      const share = ctx.settings.deskShare && ctx.settings.deskShare.grades === true;
      const facts = { officials: share ? root.NexusDeskFacts.officials(ctx) : {}, defaults: root.NexusDeskFacts.defaults(ctx), timeZone: root.NexusDeskFacts.timeZone(ctx) };
      const key = ctx.scope + JSON.stringify(facts);
      if (state.factsSent === key) return;
      state.factsSent = key;
      send({ type: 'nxFacts', ...facts, scope: ctx.scope, userId: options.userId ? options.userId() : undefined }).catch(() => {});
      if (root.NexusCoverArt) shareBackground(ctx);       // only the extension's own page can draw one
    }

    /** The picture behind the pages goes to Desk as a checked copy: a picture you chose, or a library scene drawn here. */
    async function shareBackground(ctx) {
      const theme = root.NexusThemes.resolve(ctx.settings, false), b = theme.background;
      const kind = b.enabled && (b.kind === 'picture' || b.kind === 'library') ? b.kind : '';
      let url = '';
      if (kind === 'picture' && /^data:image\/(png|jpeg|webp);base64,/.test(ctx.background || '')) url = ctx.background;
      const media = kind === 'library' ? b.media : '';
      const key = ctx.scope + '|' + kind + '|' + media + '|' + (url ? url.length + url.slice(-24) : '');
      if (state.bgSent === key) return;
      state.bgSent = key;
      if (kind === 'library' && media && !/^px-/.test(media) && root.NexusCoverArt) url = (await root.NexusCoverArt.render('lib:' + media, { remote: false, wide: true })) || '';
      send({ type: 'nxBackgroundArt', scope: ctx.scope, kind, media, url }).catch(() => {});
    }

    /** Library and web covers get a checked copy Nexus Desk can show. Once per cover, and only while Desk is linked. */
    function shareCoverArt(ctx) {
      if (ctx.restricted || !root.NexusCoverArt || !ctx.settings.features.desk || !ctx.data.shared || !ctx.data.shared.linked) return;
      const todo = Object.entries(ctx.data.courses).filter(([id, c]) => c.cover && !/^asset:/.test(c.cover) && !(c.coverArt && c.coverArtOf === c.cover) && !state.artTried.has(id + c.cover));
      if (!todo.length) return;
      for (const [id, c] of todo) state.artTried.add(id + c.cover);
      (async () => {
        let did = 0;
        for (const [id, c] of todo) {
          const packaged = /^lib:px-/.test(c.cover);
          const url = packaged ? '' : await root.NexusCoverArt.render(c.cover, { remote: ctx.settings.images.remote === true });
          if (!url && !packaged) continue;
          const r = await send({ type: 'nxCoverArt', id, cover: c.cover, dataUrl: url, userId: options.userId ? options.userId() : undefined }).catch(() => null);
          if (r && r.ok) did++;
        }
        if (did) reload(true);
      })();
    }

    /** Writes down the artwork a course has just been given. Once per set of courses, so a refused save cannot loop. */
    function rememberArt(ctx) {
      if (ctx.restricted || !root.NexusViewsDashboard) return;
      const missing = Object.entries(root.NexusViewsDashboard.artPlan(ctx)).filter(([id]) => !ctx.data.art[id]);
      const key = ctx.scope + ':' + missing.map(([id]) => id).join();
      if (!missing.length || state.artAsked === key) return;
      state.artAsked = key;
      Promise.resolve(send({ type: 'nxOp', name: 'assignArt', args: { art: Object.fromEntries(missing) }, userId: options.userId ? options.userId() : undefined })).catch(() => {});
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

    const VIEWS = { home: ['NexusViewsDashboard', 'dashboard'], assignments: ['NexusViewsHome', 'assignments'], calendar: ['NexusViewsCalendar', 'view'], courses: ['NexusViewsHome', 'courses'], search: ['NexusViewsTools', 'search'],
      library: ['NexusViewsTools', 'library'], grades: ['NexusViewsGrades', 'grades'], gpa: ['NexusViewsGrades', 'gpa'], settings: ['NexusViewsSettings', 'settings'] };

    /** A picture that stays on screen keeps its element, so a redraw does not start a GIF again. */
    function keepImages(render) {
      const ALL = 'img,canvas[data-live]', pool = new Map(), keyOf = (img) => (img.dataset.live ? ['live', img.dataset.live, img.dataset.paint, 'hover' in img.dataset, 'still' in img.dataset].join(':') : img.dataset.art ? 'art:' + img.dataset.art : img.getAttribute('src'));      // artwork is the same picture, still or moving
      for (const img of host.querySelectorAll(ALL)) { if (img.closest('.mk')) continue; const key = keyOf(img); if (!pool.has(key)) pool.set(key, []); pool.get(key).push(img); }
      render();
      for (const img of host.querySelectorAll(ALL)) {
        if (img.closest('.mk')) continue;
        const old = (pool.get(keyOf(img)) || []).shift();
        if (!old || old === img || old.className !== img.className) continue;
        for (const a of img.getAttributeNames()) if (a !== 'src' && !(img.dataset.live && (a === 'width' || a === 'height')) && old.getAttribute(a) !== img.getAttribute(a)) old.setAttribute(a, img.getAttribute(a));
        for (const a of old.getAttributeNames()) if (!img.hasAttribute(a)) old.removeAttribute(a);
        if (!img.dataset.live) old.playable = img.playable; if (img.dataset.art && old.__show) old.__show(!!old.__seen);
        img.replaceWith(old);
      }
    }

    const glide = root.NexusKit.glider();
    function draw() {
      keepImages(render); glide(host);
      if (root.NexusStage) { const c2 = state.ctx; if (c2 && state.worn) root.NexusStage.set({ motion: state.moves.animate, speed: state.moves.speed, paint: root.NexusLive.paintOf(state.worn) }); root.NexusStage.adopt(host); }
      // A row of choices that slides keeps the chosen one in sight.
      for (const row of host.querySelectorAll('.tabs,.views,.ltabs,.lchips')) {
        const on = row.scrollWidth > row.clientWidth + 1 && row.querySelector('[aria-selected=true],[aria-pressed=true]');
        if (on) row.scrollLeft = on.offsetLeft - row.offsetLeft - (row.clientWidth - on.offsetWidth) / 2;
      }
    }

    /** Puts the screen in, without lifting Studio out of the page: it keeps its scroll, its focus and what is being pointed at. */
    function place(host, stay, kids) {
      const here = stay.filter((x) => x && x.parentNode === host && kids.includes(x)), toast = host.querySelector(':scope>.toast'), over = [...host.querySelectorAll(':scope>.modalback.over,:scope>.knock')];
      if (!here.length) { const bye = host.querySelector(':scope>.mk.bye'); U.setChildren(host, kids); if (bye) host.append(bye); if (toast) host.append(toast); host.append(...over); return; }
      for (const c of [...host.childNodes]) if (!here.includes(c) && c !== toast && !over.includes(c)) c.remove();
      let at = host.firstChild; for (const c of kids) { if (c === at) { at = c.nextSibling; continue; } host.insertBefore(c, at); }
    }

    function render() {
      const ctx = state.ctx; if (!ctx || state.destroyed) return;
      // The GPA calculator lives inside Grades now. An old address or saved view still lands there.
      if (state.view === 'gpa') { state.view = 'grades'; state.params = { ...(state.params || {}), tab: 'gpa' }; }
      const k = root.NexusKit.make(doc); const { h } = k;
      // A theme being tried on is shown on every page, with a bar to keep it or leave it.
      const studying = state.view === 'settings' && ((state.params || {}).tab || 'appearance') === 'appearance';      // Settings opens here
      if (!studying && !ctx.ui.make && !(ctx.ui.studio && ctx.ui.studio.away)) ctx.ui.studio = null;
      // Said once: left in the address, it would open Studio again and again. One of Schoology's own pages that asked for it is gone back to afterwards.
      if ((state.params || {}).make) { const { make, ...rest } = state.params, from = options.cameFrom ? options.cameFrom() : null; state.params = rest; if (!ctx.ui.make) ctx.ui.make = { tab: typeof make === 'string' && make !== 'studio' ? make : 'themes', back: from ? { leave: from } : null }; if (options.onRoute) options.onRoute(state.view, rest, true); }
      const unsaved = ctx.ui.make && ctx.ui.make.before ? null : root.NexusViewsStudio.preview(ctx);      // "Before" in Studio: the page as it is kept
      const theme = unsaved ? root.NexusThemes.resolve(unsaved.settings, ctx.prefersDark, unsaved.draft) : root.NexusThemes.resolve(ctx.settings, ctx.prefersDark);
      const big = root.NexusViewsMake.big(ctx, k);       // Studio: the page stands on a stage and wears the theme there, so that the tools around it stay as they are
      root.NexusStyles.themeElement(host, big ? root.NexusViewsMake.neutral(ctx, theme) : theme); if (big) root.NexusStyles.themeElement(big.page, theme); state.worn = theme;
      // The covers a tried-on theme would bring are shown too; nothing is saved until Apply.
      const plain = ctx.courseViews; if ((unsaved ? unsaved.settings : ctx.settings).dashboard.tint) ctx.courseViews = root.NexusLive.tint(theme, plain, ctx.data.courses);
      const covers = { ...(unsaved && ctx.ui.studio.covers ? root.NexusViewsLibrary.dress(ctx, theme) : {}), ...(unsaved && ctx.ui.studio.picks) };
      if (Object.keys(covers).length) ctx.courseViews = ctx.courseViews.map((v) => (covers[v.id] === '' ? { ...v, coverStyle: root.NexusImages.sanitizeStyle(), cover: '', coverRef: '', coverKind: '' } : covers[v.id] ? { ...v, coverStyle: root.NexusImages.sanitizeStyle(), cover: (/^asset:/.test(covers[v.id]) ? ((ctx.ui.make && ctx.ui.make.own || []).find((p) => 'asset:' + p.id === covers[v.id]) || {}).url || '' : root.NexusPicture.isLive(covers[v.id]) ? 'live' : root.NexusMedia.url(covers[v.id], root.NexusViewsCover.animationOn(ctx.settings, doc.defaultView))), coverRef: (/^asset:/.test(covers[v.id]) ? '' : 'lib:') + covers[v.id], coverKind: /^asset:/.test(covers[v.id]) ? 'local' : 'library' } : v));
      // Layout choices waiting in the on-page studio are drawn like the saved ones; the settings themselves are put back below.
      const kept = ctx.settings; if (unsaved && ctx.ui.studio.patch) ctx.settings = root.NexusSettings.merge(kept, ctx.ui.studio.patch);
      state.moves = ctx.settings.images; const tried = ctx.settings;
      const hue = new Map(ctx.courseViews.map((v) => [v.id, v.color])); for (const r of ctx.rows) if (hue.has(r.courseId)) r.courseColor = hue.get(r.courseId);      // a course has one color, wherever it is met
      const features = ctx.settings.features;
      if (state.view !== 'settings') ctx.ui.from = state.view;
      const nav = visibleNav(features, ctx.settings);
      if (!nav.some(([id]) => id === state.view)) state.view = 'home';   // a view whose feature was turned off falls back to the dashboard
      const [ns, fn] = VIEWS[state.view];
      // Opening a screen lets it settle in, once. Drawing it again for new data does not.
      const screen = state.view + ':' + ((state.params || {}).tab || ''), come = state.shown !== screen && !ctx.ui.make && ctx.settings.images.animate !== 'never' ? ' arrive' : ''; state.shown = screen;
      const scrollTop = options.scroller ? options.scroller.scrollTop : 0;
      let body;
      const asking = !U.agreed(ctx.settings) && state.view !== 'settings';      // before anything about an account: nothing was read yet
      if (asking) body = root.NexusViewsSettings.askToRead(ctx, k);
      else if (ctx.restricted) body = restricted(k, ctx);
      else try { body = root[ns][fn](ctx, state.params); body = root.NexusViewsToday.beside(ctx, state.view, body); } catch (error) { if (root.NexusTrouble) root.NexusTrouble.note(error); body = h('div', { class: 'errorbox' }, h('p', {}, 'This screen could not be drawn: ' + String(error.message || error)), h('p', { class: 'small' }, 'Your data is fine. Try another page, or go to the original Schoology page.'), root.NexusViewsService ? k.btn('Report this', () => root.NexusViewsService.feedback(ctx, k, 'bug')) : null); }
      const bgLayer = backgroundLayer(ctx, theme, h);
      const wish = root.NexusThemes.choices(theme), layout = ctx.settings.nav.layout, bar_ = layout === 'full' ? wish.nav.replace('slim', 'compact') : layout;
      ctx.courseViews = plain; ctx.settings = kept;
      const make = ctx.restricted || asking ? null : root.NexusViewsMake.panel(ctx, k);
      const coverModal = root.NexusViewsCover.editor(ctx, k) || root.NexusViewsLibrary.stage(ctx, k);
      const bar = ctx.restricted || ctx.ui.make ? null : root.NexusViewsLibrary.previewBar(ctx, k);
      // Opening the workspace in Classic or Enhanced is a visit, and there is always a way back.
      if (ctx.settings.mode !== 'redesigned' && !ctx.restricted && options.leave) body = [h('div', { class: 'nx-visit' }, h('button', { type: 'button', class: 'btn quiet flush', on: { click: () => options.leave() } }, 'Back to Schoology')), body];
      if (ctx.legacy && !ctx.restricted && (state.view === 'home' || state.view === 'settings')) body = [legacyNotice(k), body];
      const put = (...kids) => { let l = U.kids(kids); if (big) { const tools = l.filter((x) => x === make || x === coverModal); root.NexusViewsMake.stage(big, l.filter((x) => !tools.includes(x))); l = [...tools.slice(0, 1), big.el, ...tools.slice(1)]; } place(host, [make, big && big.el], l); };
      if (options.chrome === 'flow') {
        const main = h('main', { class: 'page' + come, id: 'nx-main', tabindex: '-1' }, body);
        put(bgLayer, big ? root.NexusViewsMake.beside(ctx, k, theme, tried, main, state.view) : main, make, coverModal, bar);
      } else {
        const pinned = root.NexusKit.shortcuts({ ...ctx, settings: tried });
        put(bgLayer,
          h('div', { class: 'shell nav-' + bar_ + (ctx.ui.menuOpen ? ' menu-open' : ''), style: { position: 'relative' } },
            layout === 'hidden' ? h('button', { type: 'button', class: 'btn menutoggle', 'aria-expanded': String(!!ctx.ui.menuOpen), on: { click: () => { ctx.ui.menuOpen = !ctx.ui.menuOpen; draw(); } } }, ctx.ui.menuOpen ? '✕ Close' : '☰ Menu') : null,
            layout === 'hidden' && !ctx.ui.menuOpen ? null : h('nav', { class: 'side' + (tried.nav.tight ? ' tight' : ''), 'aria-label': 'Nexus' }, wish.tone === 'art' ? root.NexusPicture.behind(ctx, theme) : null,
              h('div', { class: 'brand' }, h('span', { class: 'brandmark' }, root.NexusKit.mark(doc, 25)), h('span', {}, 'Nexus')),
              sideLinks(ctx, k, tried),
              pinned.length ? h('div', { class: 'pins', role: 'group', 'aria-label': 'Courses' }, pinned.map((x) => h('a', { href: '#courses', title: 'Open assignments for ' + x.name, on: { click: (e) => { e.preventDefault(); ctx.ui.menuOpen = false; act.go('assignments', { courseId: x.id, view: 'all' }); } } }, h('span', { class: 'ni', 'aria-hidden': 'true' }, k.dot(x.color)), h('span', {}, x.name)))) : null,
              h('div', { class: 'foot' }, h('button', { type: 'button', class: 'navbtn', 'aria-expanded': String(!!ctx.ui.make), on: { click: () => (ctx.ui.make ? null : root.NexusViewsMake.open(ctx)) } }, h('span', { class: 'ni', 'aria-hidden': 'true' }, k.ico('brush', 19)), h('span', {}, 'Customize'))),
              options.sideExtra ? options.sideExtra(ctx) : null),
            h('main', { class: 'main' + come, id: 'nx-main' }, body)),
          make, coverModal, bar,
          options.onboarding !== false && !ctx.settings.onboarded ? root.NexusViewsSettings.onboarding(ctx) : null);
      }
      if (coverModal) { const dlg = coverModal.querySelector('[role=dialog]'); if (dlg && !host.contains(host.getRootNode().activeElement || null)) dlg.focus({ preventScroll: true }); }
      root.NexusViewsMake.wire(ctx, host);
      if ((state.params || {}).feedback) { const { feedback, ...rest } = state.params; state.params = rest; if (options.onRoute) options.onRoute(state.view, rest, true); root.NexusViewsService.feedback(ctx, k, feedback === true ? undefined : feedback); }
      if (options.scroller) options.scroller.scrollTop = scrollTop;
      if (options.onTry) options.onTry(unsaved ? theme : null, ctx, unsaved ? tried : null);
      if (options.afterDraw) options.afterDraw(ctx);
    }

    /** The side bar in the student's order, with the number of unfinished things beside Assignments. */
    function sideLinks(ctx, k, settings) {
      const { h } = k;
      const work = ctx.restricted || !root.NexusViewsToday ? null : root.NexusViewsToday.openWork(ctx);
      const open = work ? work.late.length + work.upcoming.length : 0;
      const link = ([id, label, icon]) => h('a', { href: '#' + id, title: label, 'aria-current': id === state.view ? 'page' : null, on: { click: (e) => { e.preventDefault(); ctx.ui.menuOpen = false; act.go(id); } } },
        h('span', { class: 'ni', 'aria-hidden': 'true' }, k.ico(icon, 19)), h('span', {}, label), id === 'assignments' && open ? h('em', { class: 'navcount', title: open + ' unfinished' }, String(open)) : null);
      const plan = root.NexusKit.navPlan(settings), open2 = !!ctx.ui.navMore, away = plan.more.filter(([id]) => open2 || id === state.view);
      return [link(plan.home), plan.shown.map(link), away.map(link),
        plan.more.length ? h('button', { type: 'button', class: 'navbtn', 'aria-expanded': String(open2), title: open2 ? 'Show less' : plan.more.map((n) => n[1]).join(', '), on: { click: () => { ctx.ui.navMore = !open2; draw(); } } }, h('span', { class: 'ni', 'aria-hidden': 'true' }, k.ico(open2 ? 'up' : 'more', 19)), h('span', {}, open2 ? 'Less' : 'More')) : null, link(plan.settings)];
    }

    /** The picture, color or gradient behind everything, when the theme asks for one. */
    function backgroundLayer(ctx, theme, h) {
      const b = theme.background;
      if (!b.enabled) return null;
      const style = {};
      if (b.kind === 'color') style['background-color'] = b.color;
      else if (b.kind === 'gradient') style['background-image'] = `linear-gradient(${b.angle}deg, ${b.color}, ${b.color2})`;
      else if (b.kind === 'library') {
        if (root.NexusPicture.isLive(b.media)) return h('div', { class: 'bgwrap', 'aria-hidden': 'true' }, h('div', { class: 'bglayer' }, root.NexusPicture.living(ctx, b.media, { cls: 'pic', dpr: 1, still: !b.animate })));
        const moving = b.animate && root.NexusViewsCover.animationOn(ctx.settings, doc.defaultView);
        const src = b.media && root.NexusMedia.wide(b.media, moving);
        if (!src) return null;
        style['background-image'] = `url("${src}")`;
      } else {
        if (!ctx.background || !/^data:image\/(png|jpeg|webp);base64,/.test(ctx.background)) return null;
        style['background-image'] = `url("${ctx.background}")`;
      }
      const px = b.kind === 'library' && (root.NexusMedia.art(b.media) || {}).pixel;
      return h('div', { class: 'bgwrap', 'aria-hidden': 'true' }, h('div', { class: 'bglayer', style, ...(px ? { 'data-px': '' } : {}) }));
    }

    /** Notes and settings from before accounts had to be confirmed. They are only moved if you say they are yours. */
    function legacyNotice(k) {
      const { h, btn } = k;
      const run = (action) => act.legacy(action).then((r) => { if (!r || !r.ok) act.toast((r && r.error) || 'That didn’t work. Nothing was changed.'); });
      return h('div', { class: 'card stack', role: 'region', 'aria-label': 'Saved information from an earlier version' }, h('b', {}, 'Saved information from an earlier version'),
        h('p', { class: 'small' }, 'There’s notes, pictures, course settings or check marks in this browser from an older version, and it didn’t save which account they’re from. Only add them if they’re yours.'),
        h('div', { class: 'row' }, btn('Add to this account', () => run('adopt'), { kind: 'primary' }),
          btn('Delete them', async () => { if (await act.confirm('Delete the old saved information for this school? This cannot be undone.')) run('delete'); }, { kind: 'danger' })));
    }

    /** Something kept cannot be opened. It says so, instead of looking as if nothing had ever been there, and changes nothing until the student decides. */
    async function damaged() {
      const k = root.NexusKit.make(doc), { h, btn } = k, token = state.token; state.ctx = null;
      root.NexusStyles.themeElement(host, root.NexusThemes.resolve(root.NexusSettings.sanitize(undefined), !!(root.matchMedia && root.matchMedia('(prefers-color-scheme: dark)').matches)));
      const show = (...body) => { U.setChildren(host, h('main', { class: 'page', id: 'nx-main', style: env === 'page' ? {} : { 'min-height': '100vh' } }, h('div', { class: 'card stack kept', role: 'alert', style: { 'max-width': '560px', margin: '0 auto' } }, h('h2', {}, 'Nexus couldn’t open some of your saved stuff'), U.kids(body)))); if (options.afterDraw) options.afterDraw(); };
      if (env === 'page') return show(h('p', {}, 'Nothing was changed or deleted.'), h('div', { class: 'row' }, btn('See what can be done', () => send({ type: 'openPage', path: 'app/app.html' }), { kind: 'primary' })));
      const r = await send({ type: 'nxKept' }); if (token !== state.token || state.destroyed) return; if (r && r.fine) { reload(); return; }
      const names = (r && r.names) || [], KIND = [[/^nx:data:/, 'your notes, marks, tasks and grade history'], [/^nx:settings$/, 'your settings'], [/^nx:grades:/, 'your last grade report'], [/^nx:cal/, 'your calendar'], [/^nx:(img:|bg)/, 'pictures'], [/^(items|courses|nx:index)$/, 'what was read from Schoology']], about = KIND.filter(([re]) => names.some((n) => re.test(n))).map(([, t]) => t), say = h('p', { class: 'small', role: 'status' });
      const again = btn('Try again', () => { again.disabled = true; reload(); }, { kind: 'primary' }), aside = btn('Set it aside and go on', async () => {
        if (!await question('Nexus will keep working without it. The part it couldn’t open stays in this browser, it just isn’t used anymore.')) return;
        aside.disabled = true; const x = await send({ type: 'nxKept', action: 'aside' }); if (x && x.ok && x.fine) root.location.reload(); else { aside.disabled = false; say.textContent = 'That didn’t work. Nothing was changed. Close Chrome, open it and try again.'; }
      }, { kind: 'quiet' });
      show(h('p', {}, r && r.why === 'key' ? 'The key to it is missing from this browser profile. Nothing was changed or deleted.' : r && r.why === 'damaged' ? 'Part of it is damaged. Nothing was changed or deleted.' : 'Its key cannot be reached at the moment. Nothing was changed or deleted. Close Chrome completely and open it again.'),
        r && r.why === 'damaged' && about.length ? h('p', {}, 'It is about: ' + about.join(', ') + '.') : null, r && (r.why === 'key' || r.why === 'damaged') ? h('p', {}, 'Do you have a complete backup? Set this aside, then restore the backup in Settings › Data and privacy.') : null,
        h('div', { class: 'row' }, again, r && (r.why === 'key' || r.why === 'damaged') ? aside : null), say);
    }
    /** Shown when this tab's Schoology account cannot be confirmed: no one's data, and a plain way forward. */
    function restricted(k, ctx) {
      const { h } = k; if (ctx.restrictedWhy === 'asking') return h('p', { class: 'muted', role: 'status' }, 'Asking Schoology who is signed in…');
      return h('div', { class: 'card stack', role: 'alert' }, h('h2', {}, ctx.restrictedWhy === 'other-account' ? 'This looks like a different Schoology account' : 'Nexus cannot tell which account this is'),
        h('p', {}, ctx.restrictedWhy === 'other-account' ? 'What’s saved here is from another account, so it’s hidden. Press refresh to read this account’s stuff. Nothing from the other account is shown or sent anywhere.'
          : 'Your stuff is hidden until Nexus knows whose Schoology this is. It usually fixes itself once you’re signed in and the page is loaded.'),
        h('div', { class: 'row' }, options.refreshButton ? options.refreshButton(ctx, k) : null, root.NexusViewsService ? k.btn('Report a problem', () => root.NexusViewsService.feedback(ctx, k, 'bug'), { kind: 'quiet' }) : null));
    }

    // Storage changes redraw, but never while someone is typing: their text must not be wiped.
    const typing = () => { const a = (host.getRootNode && host.getRootNode().activeElement) || doc.activeElement; return a && (a.tagName === 'TEXTAREA' || (a.tagName === 'INPUT' && /^(text|url|email|search|number|date|time)$/.test(a.type))) && host.contains(a); };
    let burstLight = true;
    // Quiet for 150 ms, but never later than one second after the first change: a busy refresh must not freeze the screen.
    const catchUp = U.gather(doc, () => { const light = burstLight; burstLight = true; if (typing()) { state.pending = true; return; } reload(light); }, 150, 1000);
    const LIGHT = new Set(['sync', 'nx:index', 'indexRun', 'autoAt']);     // changes that only move the progress line
    const onChange = (changes, areaName) => {
      if (areaName !== 'local' || state.destroyed) return;
      const keys = Object.keys(changes || {});
      // Bookkeeping that no screen shows, and grade-report progress while you are elsewhere, redraw nothing.
      if (keys.length && keys.every((key) => key === 'nx:gen' || key === 'nx:cheered' || (key === 'nx:gradesState' && state.view !== 'grades'))) return;
      if (!keys.every((key) => LIGHT.has(key))) burstLight = false;
      if (U.accountMoved(changes)) { state.pending = false; reload(); return; }      // also while someone is typing: it is no longer theirs
      catchUp.soon();
    };
    c.storage.onChanged.addListener(onChange);
    // ⌘K / Ctrl+K goes to Search from anywhere in the workspace (Schoology pages have their own palette on the same keys).
    if (env !== 'page') life.listen(doc, 'keydown', (e) => {
      if ((e.key || '').toLowerCase() !== 'k' || !(e.metaKey || e.ctrlKey) || e.altKey || e.shiftKey || !state.ctx || !state.ctx.settings.features.search) return;
      e.preventDefault(); act.go('search');
      life.timeout(() => { const i = host.querySelector('input[type=search], .main input'); if (i) i.focus(); }, 80);
    });
    life.add(() => { c.storage.onChanged.removeListener(onChange); catchUp.stop(); });
    // A new device of the student's wants in: asked wherever they are in Nexus. A Schoology page only says so, and the question is on Nexus's own page.
    let knocking = null; const knock = async () => {
      if (state.destroyed) return; let r = null; if (!doc.hidden) r = await send(env === 'page' ? { type: 'nxKnock' } : { type: 'nxRing', action: 'tend' }); if (state.destroyed) return;
      const p = r && r.ok && !r.off ? (env === 'page' ? (r.name ? { name: r.name, digits: '' } : null) : r.prompt) : null, key = p ? p.name + p.digits : '';
      if (r && r.ok && key !== (knocking ? knocking.key : '')) { if (knocking) knocking.el.remove(); knocking = p ? { key, el: knockCard(p) } : null; if (knocking) host.append(knocking.el); }
      life.timeout(knock, r && r.busy ? 2000 : r && r.off ? 10000 : 8000);
    };
    /** The digits are beside both answers, and nothing is given before Yes. */
    const knockCard = (p) => {
      const h = (...a) => U.h(doc, ...a), b = (label, run, main) => h('button', { type: 'button', class: main ? 'btn primary' : 'btn', on: { click: run } }, label), say = h('p', { class: 'small', role: 'status' }), shut = () => { el.remove(); knocking = null; };
      const go = async (action) => { for (const x of el.querySelectorAll('button')) x.disabled = true; say.textContent = action === 'yes' ? 'Letting it in…' : ''; const r = await send({ type: 'nxRing', action, text: p.digits }); shut(); act.toast(action === 'no' ? 'Nothing was shared. If that wasn’t you, somebody might be in your Google account, so check it.' : r && r.ok ? `${p.name} can now sync with your devices.` : (r && r.error) || 'That didn’t work.'); };
      const el = h('div', { class: 'knock card stack', role: 'alertdialog', 'aria-label': 'A new device' }, h('b', {}, p.digits ? 'Is this you?' : `${p.name} wants to sync with your devices.`),
        ...(p.digits ? [h('p', {}, `${p.name} wants to sync with your devices. It has to show this number:`), h('p', { class: 'bigcode digits', 'aria-label': p.digits.replace(/\D/g, '').split('').join(' ') }, p.digits), h('div', { class: 'row' }, b('Yes, let it in', () => go('yes'), true), b('No', () => go('no'))), say]
          : [h('div', { class: 'row' }, b('Look', () => { send({ type: 'openPage', path: 'app/app.html' }); }, true))])); return el;
    };
    if (!options.quiet) life.timeout(knock, 1500);
    // Google Calendar, while somebody is looking. The worker knows when it is time again.
    if (env !== 'page') life.interval(() => { if (state.ctx && state.ctx.googleOn && !doc.hidden) c.runtime.sendMessage({ type: 'nxDays', action: 'look' }).catch(() => {}); }, 60000);
    // The countdown is arithmetic on the saved calendar: only its own words change, and nothing is requested.
    life.interval(() => {
      // The Day Line moves in place; a new period draws the screen again, unless someone is typing.
      if (state.ctx && !(options.held && options.held()) && !typing() && !root.NexusViewsToday.tick(state.ctx, host)) reload();
    }, 10000);
    life.listen(host, 'focusout', () => { if (state.pending) { state.pending = false; life.timeout(reload, 50); } });
    reload();
    return {
      reload, resume() { if (state.pending && !typing()) { state.pending = false; reload(); } }, go: act.go, state, act, customize: () => { if (state.ctx && !state.ctx.restricted) root.NexusViewsMake.open(state.ctx); },
      destroy() { state.destroyed = true; state.token++; life.dispose(); U.setChildren(host); host.classList.remove('flow'); },
    };
  }

  root.NexusApp = { mount, NAV, visibleNav };
})(globalThis);
