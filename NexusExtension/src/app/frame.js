// What Nexus shows inside a Schoology page, in a frame that belongs to the extension. The page around it can neither read nor press what is here, and the
// frame takes nothing from the page's word: the worker says which school and account it was opened for (src/guard.js), and it talks only with this
// extension's own script on the page, over a port that Chrome gives to nobody else.
(function (root) {
  'use strict';
  const U = root.NexusUtil;
  /** `port`: { post, listen }. `who`: { host, userId }, from the worker. `start`: what the page's script asks for. */
  function mount({ kind, doc, host, styleTarget, port, who, word, start, send, area, confirm }) {
    const life = U.life(); let redraw = () => {}, resumed = () => {}, covered = null; const said = (type, more) => port.post({ type, ...more });
    // Only where a student's things are shown. In the tests there is no worker, so no word either.
    const stand = word && root.NexusStand && kind !== 'welcome' ? root.NexusStand.keep({ doc, host, type: 'nxStand', start: word, send: (m) => send({ ...m, userId: who.userId }), redraw: () => redraw(), covered: () => { if (covered) covered(); }, resumed: () => resumed() }) : null;
    const ask = (message) => (stand ? stand.send({ ...message, userId: who.userId }) : send({ ...message, userId: who.userId })), proven = () => (stand ? stand.proven() : undefined), held = () => !!stand && stand.held(); if (stand) life.add(() => stand.destroy());
    const parts = { workspace, palette, note, welcome };
    root.NexusStyles.install(styleTarget || doc); host.classList.add('nx');
    const made = Object.hasOwn(parts, kind) ? parts[kind]() : null;
    port.listen((m) => { if (m && made && Object.hasOwn(made.on || {}, m.type)) made.on[m.type](m); });
    return { app: made && made.app, destroy() { life.dispose(); if (made && made.destroy) made.destroy(); } };

    function workspace() {
      let drawn = false, over = null, tried = '', from = !!start.from;
      const frameHash = (view, params) => { if (root.location && /^chrome-extension:|^safari-web-extension:/.test(root.location.protocol)) try { root.history.replaceState(null, '', root.NexusKit.formatHash(view, params)); } catch (_) { /* its address is a convenience */ } };
      // What lies over the page: the side bar outside steps behind it. Told whenever something opens or closes, since closing a window draws nothing anew.
      const tell = () => { const has = (q) => (styleTarget || doc).querySelector(q), now = has('.mk:not(.bye)') ? 'studio' : has('.modalback,.palette') ? 'dialog' : ''; if (now !== over) { over = now; said('over', { over }); } };
      const app = root.NexusApp.mount({
        doc, host, styleTarget, env: 'page', ...(stand ? { proven, held } : {}), chrome: 'flow', onboarding: false, send: ask, area, confirm, view: start.view || 'home', params: start.params || {},
        identity: () => who, userId: () => who.userId, scroller: styleTarget ? null : doc.scrollingElement || doc.documentElement,
        leave: () => said('leave'), original: () => said('original'),
        cameFrom: () => { if (!from) return null; from = false; return () => said('back'); },
        onRoute: (view, params, replace) => { frameHash(view, params); said('route', { view, params, replace: !!replace }); },
        // A theme being tried on is worn by the whole page, so what is seen is what Apply keeps.
        onTry: (theme, ctx, settings) => { const now = JSON.stringify([theme, settings]); if (now === tried || (!tried && !theme)) return; tried = now; said('try', { theme, tried: settings }); },
        refreshButton: (ctx, k) => k.btn('Refresh', () => ask({ type: 'nxRefresh' })),
        afterDraw: () => {
          tell();
          if (!drawn) { drawn = true; said('drawn'); }
        },
      });
      frameHash(app.state.view, app.state.params); redraw = () => app.reload(); resumed = () => app.resume();
      const watch = new doc.defaultView.MutationObserver(tell); watch.observe(host, { childList: true });
      life.listen(doc, 'keydown', (e) => { if (e.isTrusted !== false && (e.key || '').toLowerCase() === 'k' && (e.metaKey || e.ctrlKey) && !e.altKey && !e.shiftKey && !styleTarget) { e.preventDefault(); said('palette'); } });
      return { app, on: { go: (m) => { from = from || !!m.from; frameHash(m.view, m.params); app.act.go(m.view, m.params || {}, false, true); }, customize: () => app.customize() }, destroy: () => { watch.disconnect(); app.destroy(); } };
    }

    /** Reads what is kept and draws; again whenever it changes, but never while somebody is typing. */
    function kept(draw) {
      let last = null, gone = false;
      const typing = () => { const a = (host.getRootNode && host.getRootNode().activeElement) || doc.activeElement; return !!a && host.contains(a) && /^(TEXTAREA|INPUT)$/.test(a.tagName); };
      const load = async () => {
        if (held()) return; let ctx; try { ctx = await root.NexusModel.load(area, Date.now(), who, proven()); } catch (e) { if (!e.atrest) throw e; if (!gone && !last) { U.setChildren(host, U.h(doc, 'p', { class: 'small muted', role: 'status' }, e.message)); said('height', { height: Math.ceil(host.getBoundingClientRect().height) }); said('drawn'); } return; } if (gone || held()) return; Object.assign(ctx, { doc }); const theme = root.NexusThemes.resolve(ctx.settings, ctx.prefersDark);
        root.NexusStyles.themeElement(host, theme); host.style.background = 'transparent'; const first = !last; last = ctx; draw(ctx, theme); if (first) said('drawn');
      };
      const soon = U.gather(doc, () => { if (!typing()) load(); }, 150, 1000), heard = (c, where) => { if (where === 'local' && Object.keys(c || {}).some((k) => k === 'nx:settings' || k.startsWith('nx:data:') || k === 'items' || k === 'courses' || U.accountMoved(c))) soon.soon(); };
      root.chrome.storage.onChanged.addListener(heard); life.add(() => { gone = true; root.chrome.storage.onChanged.removeListener(heard); soon.stop(); });
      redraw = load; resumed = () => soon.soon(); load();
      return () => last;
    }

    /** The private note of the assignment on the page. `line`: folded, with its first words; otherwise only the box to write in. */
    function note() {
      const k = root.NexusKit.make(doc), { h, btn } = k; let open = false;
      const box = (row, was) => { const t = h('textarea', { 'aria-label': 'Private note', placeholder: 'A private note about this assignment', maxlength: 5000 }); t.value = was ? was.text : ''; const say = h('span', { class: 'small', role: 'status' }), save = btn('Save note', async () => { save.disabled = true; say.textContent = ''; const r = await ask({ type: 'nxOp', name: 'setNote', args: { key: row.key, text: t.value } }); save.disabled = false; say.textContent = r && r.ok === false ? 'Not saved. ' + (r.error || '') : ''; }); return h('div', { class: 'stack' }, t, h('div', { class: 'row' }, save, say)); };
      const size = () => said('height', { height: Math.ceil(host.getBoundingClientRect().height) }), watch = root.ResizeObserver ? new root.ResizeObserver(size) : null;
      if (watch) { watch.observe(host); life.add(() => watch.disconnect()); }
      kept((ctx) => {
        const row = ctx.restricted ? null : ctx.rows.find((r) => r.id === String(start.assignment)); if (!row || !ctx.settings.features.notes) { U.setChildren(host); size(); return; }
        const was = ctx.data.notes[row.key], words = was && was.text ? was.text.replace(/\s+/g, ' ').slice(0, 80) : '';
        U.setChildren(host, !start.line ? box(row, was) : h('details', { class: 'notes', open: open || null, on: { toggle: (e) => { open = e.target.open; } } },
          h('summary', {}, 'Private notes', was ? h('span', { class: 'small muted' }, ' \u00b7 ' + (words || 'saved') + (was.text.length > 80 ? '\u2026' : '')) : null), h('div', { class: 'stack', style: { 'padding-top': '8px' } }, box(row, was))));
        size();
      });
      return {};
    }

    /** The welcome. Its place is in the settings, so drawing it again never loses it. */
    function welcome() {
      let sig = '', ctx = null, clash = start.clash || ''; const act = { settings: (patch) => ask({ type: 'nxSettings', patch }), rerender: () => {}, go: (view, params) => said('open', { view, params }) };
      const draw = (next, theme) => {
        ctx = next || ctx; if (!ctx) return; const s = JSON.stringify([ctx.settings.mode, ctx.settings.themeId, ctx.settings.onboardingStep, ctx.settings.features, ctx.settings.dashboard, ctx.prefersDark, clash]); if (s === sig) return; sig = s; const t = theme || root.NexusThemes.resolve(ctx.settings, ctx.prefersDark);
        Object.assign(ctx, { doc, act, ui: {}, clash }); U.setChildren(host, root.NexusViewsSettings.onboarding(ctx));
        if (root.NexusStage) { root.NexusStage.set({ motion: ctx.settings.images.animate, speed: ctx.settings.images.speed, paint: root.NexusLive.paintOf(t) }); root.NexusStage.adopt(host); }
      };
      kept(draw);
      return { on: { clash: (m) => { clash = m.clash; draw(); } } };
    }

    /** Search and commands, over whatever page is open. */
    function palette() {
      const { h } = root.NexusKit.make(doc), S = root.NexusSettings, page = start.page || {}, close = () => said('close'); covered = close; redraw = close;
      (async () => {
        let ctx; try { ctx = await root.NexusModel.load(area, Date.now(), who, proven()); } catch (e) { if (!e.atrest) throw e; ask({ type: 'openPage', path: 'app/app.html' }); return close(); } Object.assign(ctx, { doc }); root.NexusStyles.themeElement(host, root.NexusThemes.resolve(ctx.settings, ctx.prefersDark)); host.style.background = 'transparent';
        const index = root.NexusViewsTools.searchIndex(ctx), saved = ctx.data.bookmarks.find((b) => b.url === page.url), set = (patch) => ask({ type: 'nxSettings', patch });
        const mark = () => ask({ type: 'nxOp', ...(saved ? { name: 'removeBookmark', args: { id: saved.id } } : { name: 'addBookmark', args: { title: page.title || page.url, url: page.url, courseId: page.courseId || '' } }) });
        const commands = [...(ctx.settings.features.bookmarks && !ctx.restricted && page.url ? [[saved ? 'Remove the bookmark of this page' : 'Bookmark this page', mark]] : []), ['Open Nexus', () => said('open', { view: 'home' })], ['Open Nexus settings', () => ask({ type: 'openPage', path: 'app/app.html#settings' })],
          ...(ctx.settings.features.grades ? [[ctx.settings.grades.hidden ? 'Show grades' : 'Hide grades', () => set({ grades: { hidden: !ctx.settings.grades.hidden } })]] : []),
          ...S.MODES.map((m) => ['Look: ' + S.MODE_INFO[m][0], () => set({ mode: m })]), ['Show original Schoology (this tab)', () => said('original')]];
        let results = [], at = 0;
        const list = h('ul', { role: 'listbox', 'aria-label': 'Results' }), input = h('input', { type: 'search', placeholder: 'Search courses, assignments, files… or type a command', 'aria-label': 'Search Nexus' });
        const choose = (r) => { if (r.run) r.run(); else if (r.url) said('navigate', { url: r.url }); close(); };
        const draw = () => {
          const q = input.value, found = root.NexusSearch.query(index, q, { limit: 8 }).results, cmds = commands.filter(([name]) => name.toLowerCase().includes(q.trim().toLowerCase())).map(([title, run]) => ({ title, extra: 'Command', run }));
          results = [...cmds, ...found]; at = Math.min(at, Math.max(0, results.length - 1));
          U.setChildren(list, results.length ? results.map((r, i) => h('li', { role: 'option', 'aria-selected': String(i === at), on: { click: () => choose(r) } }, h('b', {}, r.title), h('span', { class: 'small muted' }, r.extra || ''), h('span', { class: 'badge' }, root.NexusViewsTools.TYPES[r.type] || r.extra))) : [h('li', { class: 'muted' }, 'Nothing found in what has been collected.')]);
        };
        input.addEventListener('input', () => { at = 0; draw(); });
        input.addEventListener('keydown', (e) => {
          if (e.key === 'Escape') { e.preventDefault(); close(); }
          else if (e.key === 'ArrowDown') { e.preventDefault(); at = Math.min(results.length - 1, at + 1); draw(); }
          else if (e.key === 'ArrowUp') { e.preventDefault(); at = Math.max(0, at - 1); draw(); }
          else if (e.key === 'Enter' && results[at]) { e.preventDefault(); if (input.value.trim() && !results[at].run) ask({ type: 'nxOp', name: 'addSearch', args: { q: input.value } }); choose(results[at]); }
        });
        host.append(h('div', { class: 'palette', on: { click: (e) => { if (e.target.classList.contains('palette')) close(); } } }, h('div', { class: 'box stack', role: 'dialog', 'aria-modal': 'true', 'aria-label': 'Search' }, input, list,
          h('p', { class: 'small muted' }, root.NexusSearch.coverage(ctx.courseViews, ctx.rows, ctx.lastSync && ctx.lastSync.at, ctx.index).text))));
        draw(); said('drawn'); input.focus();
      })();
      return { on: { focus: () => { const i = host.querySelector('input'); if (i) i.focus(); } } };
    }
  }
  root.NexusFrame = { mount };

  // In a page of this extension only: show the ticket, get told whose frame this is, and reach the script on the page. Without a ticket nothing is read or drawn.
  const c = root.chrome, el = root.document && root.document.getElementById('nexus-frame');
  if (!el || !c || !c.runtime || !c.runtime.id) return;
  const send = (message) => new Promise((resolve) => c.runtime.sendMessage(message, (r) => resolve(c.runtime.lastError ? { ok: false, error: c.runtime.lastError.message } : r)));
  const id = root.location.hash.slice(1); root.history.replaceState(null, '', root.location.pathname);
  if (!/^[a-f0-9]{36}$/.test(id)) return;
  (async () => {
    const hello = await send({ type: 'nxFrameHello', id }); if (!hello || !hello.ok) return;
    const line = c.tabs.connect(hello.tab, { frameId: 0, name: 'nexus-frame:' + id }), heard = []; let up = null, waiting = [];
    line.onMessage.addListener((m) => {
      if (m && m.type === 'start' && !up) { line.postMessage({ type: 'here' }); el.classList.add('frame-' + hello.kind); el.classList.toggle('inapp', m.app === true); up = mount({ kind: hello.kind, doc: root.document, host: el, port: { post: (x) => { try { line.postMessage(x); } catch (_) { /* the page is going */ } }, listen: (f) => heard.push(f) }, who: { host: hello.host, userId: hello.userId }, word: hello.scope ? { scope: hello.scope, left: hello.left } : null, start: m, send, area: c.storage.local }); for (const x of waiting) for (const f of heard) f(x); waiting = null; return; }
      if (up) for (const f of heard) f(m); else waiting.push(m);
    });
  })();
})(globalThis);
