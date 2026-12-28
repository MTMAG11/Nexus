// Course covers: how a picture is drawn (art) and the editor where a student chooses, previews and adjusts it.
// Pictures are drawn as <img> elements with no referrer. Nothing here fetches anything except a link the student pasted
// and approved, and only after they allowed pictures from the internet.
(function (root) {
  'use strict';
  const I = () => root.NexusImages;
  const COLORS = ['#4338ca', '#2563eb', '#0e7490', '#15803d', '#a16207', '#c2410c', '#b91c1c', '#be185d', '#7e22ce', '#475569'];
  const LOAD_MS = 12000;

  /** First frames already painted, so that a redraw shows a held picture at once instead of loading it again. */
  const frames = new Map();
  const copyOf = (doc, cv) => { const n = doc.createElement('canvas'); n.width = cv.width; n.height = cv.height; n.getContext('2d').drawImage(cv, 0, 0); return n; };
  /** On cards a picture waits for the pointer, unless it was asked to move always: a page of pictures all moving at once is hard to read. */
  const waits = (settings) => !settings || !settings.images || settings.images.animate !== 'always';
  /** May covers move? 'system' follows the operating system's reduced-motion setting. */
  function animationOn(settings, win) {
    const mode = settings && settings.images ? settings.images.animate : 'system';
    if (mode === 'always') return true;
    if (mode === 'never') return false;
    try { return !(win && win.matchMedia && win.matchMedia('(prefers-reduced-motion: reduce)').matches); } catch (_) { return true; }
  }
  /**
   * Plays what can be seen and nothing else: `show(true)` when the element is on screen in a page that is being looked at, `show(false)` when
   * it is scrolled away, its panel is closed or the tab is hidden. One observer serves every picture of a page.
   */
  const watchers = new WeakMap();
  function watch(doc, el, show) {
    const W = doc.defaultView; el.__show = (on) => { el.__seen = on; show(on); };
    if (!W || !W.IntersectionObserver) { show(true); return; }
    let io = watchers.get(doc);
    if (!io) {
      const seen = new Set();
      io = new W.IntersectionObserver((entries) => { for (const e of entries) {
        const el2 = e.target; if (e.isIntersecting) seen.add(el2); else { seen.delete(el2); if (!el2.isConnected) io.unobserve(el2); }
        el2.__show(e.isIntersecting && !doc.hidden);
      } });
      doc.addEventListener('visibilitychange', () => { for (const x of seen) if (x.isConnected) x.__show(!doc.hidden); else seen.delete(x); });
      watchers.set(doc, io);
    }
    io.observe(el);
  }
  /** One of our own pictures: a still that plays while it is seen. `playable` can change under it (a setting) without a new element. */
  function moving(ctx, id, cls) {
    const img = ctx.doc.createElement('img'); img.alt = ''; img.decoding = 'async'; img.loading = 'lazy'; img.draggable = false; img.className = cls || '';
    img.src = root.NexusMedia.url(id, false); img.dataset.art = id; img.playable = animationOn(ctx.settings, ctx.doc.defaultView);
    watch(ctx.doc, img, (on) => { const u = root.NexusMedia.url(id, on && img.playable); if (img.getAttribute('src') !== u) img.src = u; });
    return img;
  }
  const mayMove = (src) => /^data:image\/gif/.test(src) || /^https:/.test(src) && !/\.(png|jpe?g)(\?|$)/i.test(src);

  const styled = (el, st) => {
    el.style.objectFit = st.fit; el.style.objectPosition = st.x + '% ' + st.y + '%';
    el.style.transformOrigin = st.x + '% ' + st.y + '%'; el.style.transform = st.zoom === 1 ? '' : 'scale(' + st.zoom + ')';
    el.style.filter = st.brightness === 1 ? '' : 'brightness(' + st.brightness + ')';
  };
  /**
   * The picture layer for a cover: [picture, shade]. Place it first inside a positioned element. When animation is
   * off, the picture is painted once onto a canvas so it stays still; a picture that is already playing cannot be
   * paused, so nothing is "paused" here, the still version is shown instead.
   */
  function art(ctx, c, opts = {}) {
    const doc = ctx.doc, U = root.NexusUtil;
    const given = opts.src !== undefined ? opts.src : c.cover;
    if (!given) return [];
    // A card's picture is still until pointed at (opts.card). One of our own has a still version; any other is held on its first frame.
    const lib = opts.card && /^lib:/.test(c.coverRef || '') ? c.coverRef.slice(4) : '', moves = animationOn(ctx.settings, doc.defaultView), holds = !!opts.card && waits(ctx.settings) && moves;
    const always = lib && moves && !holds;      // "Always" means whenever it can be seen
    const src = (holds || always) && lib ? root.NexusMedia.url(lib, false) : given;
    const st = I().sanitizeStyle(opts.style || c.coverStyle);
    const wrap = doc.createElement('div'); wrap.className = 'cimg'; wrap.setAttribute('aria-hidden', 'true');
    const place = (el) => styled(el, st);
    const img = doc.createElement('img');
    img.alt = ''; img.decoding = 'async'; img.draggable = false;
    if (/^lib:art-/.test(c.coverRef || '') && (root.NexusMedia.art((c.coverRef || '').slice(4)) || {}).pixel) img.dataset.px = '';
    img.setAttribute('referrerpolicy', 'no-referrer');      // an image host is never told which page asked for it
    place(img);
    let settled = false, held = null, on = false;
    if (holds) wrap.__play = (yes) => { on = yes; if (lib) { const now = wrap.querySelector('img') || img, u = yes ? given : src; if (now.getAttribute('src') !== u) now.src = u; } else if (held) root.NexusUtil.setChildren(wrap, yes ? img : held); };
    const failed = () => { if (settled) return; settled = true; wrap.classList.add('failed'); img.removeAttribute('src'); wrap.dataset.state = 'failed'; if (opts.onFail) opts.onFail(); };
    img.addEventListener('error', failed);
    img.addEventListener('load', () => {
      settled = true; wrap.dataset.state = 'loaded';
      if ((holds && !lib || !animationOn(ctx.settings, doc.defaultView)) && mayMove(src) && img.naturalWidth && !held) {
        try {
          const cv = doc.createElement('canvas'); const s = Math.min(1, 640 / Math.max(img.naturalWidth, img.naturalHeight));
          cv.width = Math.max(1, Math.round(img.naturalWidth * s)); cv.height = Math.max(1, Math.round(img.naturalHeight * s));
          cv.getContext('2d').drawImage(img, 0, 0, cv.width, cv.height);     // drawing is allowed for any picture; reading it back is not, and is never done
          place(cv); held = cv; if (holds) { frames.set(src, cv); if (frames.size > 40) frames.delete(frames.keys().next().value); } if (!on) root.NexusUtil.setChildren(wrap, cv); wrap.dataset.state = 'still';
        } catch (_) { /* keep the moving picture */ }
      }
    });
    if (holds && !lib && frames.has(src)) { held = copyOf(doc, frames.get(src)); place(held); wrap.append(held); wrap.dataset.state = 'still'; img.src = src; } else { img.src = src; wrap.append(img); }
    if (always) { img.dataset.art = lib; img.playable = true; watch(doc, img, (yes) => { const u = yes && img.playable ? given : src; if (img.getAttribute('src') !== u) img.src = u; }); }
    const shade = doc.createElement('div'); shade.className = 'cshade'; shade.setAttribute('aria-hidden', 'true');
    shade.style.background = 'rgba(0,0,0,' + st.overlay + ')';
    void U;
    return [wrap, shade];
  }

  /** What a card says when its picture is not being drawn. */
  const note = (c) => (c.coverBlocked === 'remote-off' ? 'Linked picture is off. Allow pictures from the internet in Settings › Appearance.' : c.coverBlocked === 'missing' ? 'This picture is no longer stored. Choose it again.' : '');

  function open(ctx, c, preset) {
    ctx.ui.coverEdit = { id: c.id, source: { kind: 'keep' }, style: I().sanitizeStyle(c.coverStyle), color: c.color, urlInput: c.coverRef && c.coverRef.startsWith('https://') ? c.coverRef : '', status: '', error: '', help: '', busy: false, consent: false, token: 0, applying: false };
    ctx.act.rerender();
    if (preset instanceof ctx.doc.defaultView.File) setTimeout(() => loadFile(ctx, preset), 0);
  }
  const close = (ctx) => { if (ctx.ui.coverEdit) ctx.ui.coverEdit.token++; ctx.ui.coverEdit = null; ctx.act.rerender(); };

  /** Reads a chosen, dropped or pasted file. Nothing is saved until the student presses Save. */
  async function loadFile(ctx, file) {
    const d = ctx.ui.coverEdit; if (!d) return;
    const my = ++d.token; d.busy = true; d.error = ''; d.help = ''; d.status = 'Reading the picture…'; ctx.act.rerender();
    try {
      const dataUrl = await root.NexusKit.shrinkImage(ctx.doc, file, I().LIMITS.staticSide, I().LIMITS.staticChars);
      const ok = I().checkDataUrl(dataUrl);
      if (!ok.ok) throw new Error(ok.error);
      if (d.token !== my) return;
      d.source = { kind: 'data', dataUrl, name: file.name || 'pasted picture', animated: ok.mime === 'image/gif' };
      d.status = ok.mime === 'image/gif' ? 'Animated GIF ready.' : 'Picture ready.';
    } catch (err) { if (d.token !== my) return; d.error = err.message; d.help = /GIF/.test(err.message) ? 'Try a smaller or shorter version, or paste a link to the GIF instead.' : ''; d.status = ''; }
    d.busy = false; ctx.act.rerender();
  }

  /** Tries a pasted link with an ordinary image element, so the student sees it before anything is saved. */
  function checkLink(ctx) {
    const d = ctx.ui.coverEdit; if (!d) return;
    const r = I().parseRemoteUrl(d.urlInput);
    d.error = ''; d.help = '';
    if (!r.ok) { d.error = r.error; d.help = r.help; d.status = ''; ctx.act.rerender(); return; }
    if (!ctx.settings.images.remote && !d.consentGiven) { d.consent = true; d.pending = r.url; ctx.act.rerender(); return; }
    d.consent = false; d.urlInput = r.url;
    const my = ++d.token; d.busy = true; d.status = 'Loading the picture…'; ctx.act.rerender();
    const probe = new ctx.doc.defaultView.Image();
    probe.setAttribute('referrerpolicy', 'no-referrer');
    let done = false;
    const finish = (ok, why) => {
      if (done) return; done = true; clearTimeout(timer); probe.onload = probe.onerror = null;
      if (d.token !== my || ctx.ui.coverEdit !== d) return;
      d.busy = false;
      if (ok) { d.source = { kind: 'url', url: r.url, host: r.host, animated: r.animated }; d.status = 'Loaded from ' + r.host + '.'; d.error = ''; d.help = ''; }
      else { d.status = ''; d.error = why; d.help = 'Some sites block their pictures from being shown elsewhere, links can expire, and Schoology’s own page security may refuse pictures from other sites. Save the picture to your computer and choose the file instead. Your current picture has not been changed.'; }
      ctx.act.rerender();
    };
    const timer = setTimeout(() => { probe.src = ''; finish(false, 'The picture took too long to load (over ' + LOAD_MS / 1000 + ' seconds).'); }, LOAD_MS);
    probe.onload = () => finish(probe.naturalWidth > 0, 'That address did not load as a picture.');
    probe.onerror = () => finish(false, 'That address did not load as a picture. It may not be a direct picture link, or the site may block it.');
    probe.src = r.url;
  }
  const cancelCheck = (ctx) => { const d = ctx.ui.coverEdit; if (!d) return; d.token++; d.busy = false; d.status = 'Cancelled.'; ctx.act.rerender(); };

  async function save(ctx, c) {
    const d = ctx.ui.coverEdit; if (!d || d.applying) return;
    d.applying = true; d.error = ''; d.help = ''; ctx.act.rerender();
    const s = d.source;
    const change = { kind: s.kind === 'data' ? 'data' : s.kind === 'url' ? 'url' : s.kind === 'clear' ? 'clear' : 'keep', style: d.style, color: d.color };
    if (s.kind === 'library' || s.kind === 'picture') { change.kind = s.kind; change.id = s.id; }
    if (s.kind === 'data') change.dataUrl = s.dataUrl; if (s.kind === 'url') change.url = s.url;
    const r = await ctx.act.cover(c.id, change);
    if (!r || !r.ok) { d.applying = false; d.error = (r && r.error) || 'Nexus could not save that.'; d.help = 'Your previous picture is unchanged.'; ctx.act.rerender(); return; }
    if (s.kind === 'library') root.NexusViewsLibrary.used(ctx, s.id);
    ctx.ui.coverEdit = null; ctx.act.rerender(); ctx.act.toast('Course cover saved.');
  }

  /** The editor dialog, or null when closed. */
  function editor(ctx, k) {
    const d = ctx.ui.coverEdit; if (!d) return null;
    const c = ctx.courseViews.find((x) => x.id === d.id);
    if (!c) { ctx.ui.coverEdit = null; return null; }
    const { h, btn, ico } = k, L = root.NexusViewsLibrary;
    const moves = animationOn(ctx.settings, ctx.doc.defaultView);
    const srcOf = (s) => (s.kind === 'data' ? s.dataUrl : s.kind === 'url' ? s.url : s.kind === 'picture' ? s.src : s.kind === 'library' ? root.NexusMedia.url(s.id, moves) : s.kind === 'clear' ? '' : c.cover);
    const set = (patch) => { d.style = I().sanitizeStyle({ ...d.style, ...patch }); restyle(); };
    // The picture is moved by dragging the preview itself. It is only restyled, never loaded again, so it keeps playing.
    const preview = h('div', { class: 'cpreview' });
    const restyle = () => { const pic = preview.querySelector('.cimg img,.cimg canvas'), shade = preview.querySelector('.cshade'); if (pic) styled(pic, d.style); if (shade) shade.style.background = 'rgba(0,0,0,' + d.style.overlay + ')'; };
    preview.addEventListener('pointerdown', (e) => {
      if (!srcOf(d.source)) return;
      const r = preview.querySelector('.cover').getBoundingClientRect(), from = { x: e.clientX, y: e.clientY, px: d.style.x, py: d.style.y }, clamp = root.NexusUtil.clamp;
      try { preview.setPointerCapture(e.pointerId); } catch (_) { /* a pointer that is already gone */ }
      const move = (m) => set({ x: clamp(from.px - (m.clientX - from.x) / r.width * 100, 0, 100), y: clamp(from.py - (m.clientY - from.y) / r.height * 100, 0, 100) });
      const up = () => { for (const [n, f] of [['pointermove', move], ['pointerup', up], ['pointercancel', up]]) preview.removeEventListener(n, f); };
      for (const [n, f] of [['pointermove', move], ['pointerup', up], ['pointercancel', up]]) preview.addEventListener(n, f);
    });
    preview.addEventListener('keydown', (e) => { const by = { ArrowLeft: [-5, 0], ArrowRight: [5, 0], ArrowUp: [0, -5], ArrowDown: [0, 5] }[e.key]; if (by && srcOf(d.source)) { e.preventDefault(); set({ x: d.style.x + by[0], y: d.style.y + by[1] }); } });
    const drawPreview = () => {
      const src = srcOf(d.source);
      // Without a picture of its own the course wears its scene, and that is what the preview has to show.
      const scene = src ? '' : root.NexusViewsDashboard.artFor(ctx, { ...c, cover: '' });
      const cover = h('div', { class: 'cover' + (src ? ' img' : scene ? ' art' : ''), style: { 'background-color': d.color || c.color, ...(scene ? { 'background-image': `url("${root.NexusMedia.url(scene, moves)}")` } : {}) } },
        art(ctx, c, { src, style: d.style }), c.icon && !src && !scene ? h('span', { class: 'glyph', 'aria-hidden': 'true' }, c.icon) : null);
      for (const [n, v] of src ? [['tabindex', '0'], ['role', 'group'], ['aria-label', 'Drag to move the picture; arrow keys work too']] : [['tabindex', '-1'], ['role', 'group'], ['aria-label', 'Preview']]) preview.setAttribute(n, v);
      preview.classList.toggle('can', !!src);
      root.NexusUtil.setChildren(preview, h('article', { class: 'ccard', style: { '--nx-course': d.color || c.color }, 'aria-label': 'Preview of ' + c.name }, cover, h('div', { class: 'cbody' }, h('h3', {}, c.name))));
    };
    const slide = (key, label, min, max, step) => h('label', { class: 'cslide' }, h('span', {}, label), h('input', { type: 'range', min, max, step, value: d.style[key], 'aria-label': label, on: { input: (e) => set({ [key]: Number(e.target.value) }) } }));
    const fileInput = h('input', { type: 'file', accept: 'image/png,image/jpeg,image/webp,image/gif', style: { display: 'none' }, 'aria-label': 'Choose a picture file', on: { change: (e) => { const f = e.target.files[0]; if (f) loadFile(ctx, f); e.target.value = ''; } } });
    const fromClipboard = (e) => {
      const f = e.clipboardData && Array.from(e.clipboardData.files || []).find((x) => /^image\//.test(x.type));
      if (f) { e.preventDefault(); loadFile(ctx, f); return; }
      const text = e.clipboardData && e.clipboardData.getData('text/plain');
      if (text && !/^(INPUT|TEXTAREA)$/.test(e.target.tagName)) { e.preventDefault(); d.urlInput = text.trim(); ctx.act.rerender(); }
    };
    const consent = d.consent ? h('div', { class: 'notice', role: 'alertdialog', 'aria-label': 'Allow pictures from the internet' },
      h('strong', {}, 'Allow pictures from the internet?'),
      h('div', { class: 'row' }, btn('Allow and check the link', async () => { await ctx.act.settings({ images: { remote: true } }); ctx.settings.images.remote = true; d.consent = false; d.consentGiven = true; checkLink(ctx); }), btn('Not now', () => { d.consent = false; ctx.act.rerender(); }, { kind: 'quiet' }))) : null;
    const urlRow = h('div', { class: 'row curl' },
      h('input', { type: 'url', class: 'grow', inputmode: 'url', placeholder: 'Or paste a link', 'aria-label': 'Picture link', value: d.urlInput, maxlength: 2000,
        on: { input: (e) => { d.urlInput = e.target.value; }, keydown: (e) => { if (e.key === 'Enter') { e.preventDefault(); checkLink(ctx); } } } }),
      d.busy && d.source.kind !== 'data' ? btn('Cancel', () => cancelCheck(ctx), { kind: 'quiet' }) : btn('Check link', () => checkLink(ctx), { disabled: d.busy }));
    const controls = h('div', { class: 'stack' }), foot = h('div', { class: 'row between' });
    /** Everything a choice changes, in place: the gallery keeps its scroll and its pictures keep playing. */
    const refresh = () => {
      const has = !!srcOf(d.source);
      drawPreview();
      root.NexusUtil.setChildren(controls,
        has ? h('div', { class: 'cadjust' }, h('div', { class: 'seg', role: 'group', 'aria-label': 'How the picture fits' }, [['cover', 'Fill'], ['contain', 'Whole picture']].map(([f, t]) => k.chip(t, d.style.fit === f, () => { set({ fit: f }); refresh(); }))),
          slide('zoom', 'Zoom', 1, 3, 0.05), slide('brightness', 'Brightness', 0.4, 1.6, 0.05), slide('overlay', 'Shade', 0, 0.7, 0.05)) : null,
        h('div', { class: 'swatches', role: 'group', 'aria-label': 'Course colour' }, COLORS.map((col) => h('button', { type: 'button', class: 'swatch-btn', style: { background: col }, 'aria-label': 'Colour ' + col, 'aria-pressed': String(d.color === col), on: { click: () => { d.color = col; refresh(); } } })),
          root.NexusColorPicker.field(k, { value: COLORS.includes(d.color) ? '' : d.color, fallback: c.color, label: 'Custom course colour', presets: COLORS, recent: (ctx.settings.courseColors || {}).recent || [],
            onLive: (hex) => { if (hex) { d.color = hex; drawPreview(); } }, onApply: (hex) => { d.color = hex; refresh(); }, onReset: () => { d.color = ''; refresh(); },
            onRemember: (list) => ctx.act.settings({ courseColors: { recent: list } }) })),
        d.status ? h('p', { class: 'small', role: 'status' }, d.status) : null,
        d.error ? h('div', { class: 'errorbox', role: 'alert' }, h('p', {}, d.error), d.help ? h('p', { class: 'small' }, d.help) : null) : null,
        d.source.kind === 'keep' && c.coverBlocked ? h('p', { class: 'small muted' }, note(c)) : null);
      root.NexusUtil.setChildren(foot,
        h('div', { class: 'row' }, has ? btn('Remove picture', () => { d.source = { kind: 'clear' }; d.error = ''; d.status = ''; refresh(); }, { kind: 'quiet' }) : null,
          btn('Reset', () => { d.source = { kind: 'clear' }; d.style = I().sanitizeStyle(); d.color = ''; d.error = ''; d.status = ''; refresh(); }, { kind: 'quiet', aria: 'Reset: no picture, no adjustments, the default colour' })),
        h('div', { class: 'row' }, btn('Cancel', () => close(ctx)), btn(d.applying ? 'Saving…' : 'Save', () => save(ctx, c), { kind: 'primary', disabled: d.applying || d.busy })));
    };
    const choose = (source) => { d.token++; d.busy = false; d.source = source; d.error = ''; d.help = ''; d.status = ''; refresh(); };
    const chosen = () => { const s = d.source; return s.kind === 'library' ? s.id : s.kind === 'url' ? s.url : s.kind === 'picture' ? 'asset:' + s.id : s.kind === 'keep' ? (c.coverRef || '').replace(/^lib:/, '') : ''; };
    const zone = h('button', { type: 'button', class: 'dropzone small', 'aria-label': 'Choose a picture, or drop or paste one here', title: 'Or drop or paste one anywhere in this window', on: { click: () => fileInput.click() } }, ico('camera', 18), 'Upload');
    refresh();
    const modal = h('div', { class: 'modal covermodal', role: 'dialog', 'aria-modal': 'true', 'aria-label': 'Course cover for ' + c.name, tabindex: '-1', on: {
      paste: fromClipboard, keydown: (e) => { if (e.key === 'Escape') { e.stopPropagation(); close(ctx); } },
      dragover: (e) => { e.preventDefault(); zone.classList.add('over'); }, dragleave: (e) => { if (!modal.contains(e.relatedTarget)) zone.classList.remove('over'); },
      drop: (e) => { e.preventDefault(); zone.classList.remove('over'); const f = e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0]; if (f) loadFile(ctx, f); } } },
      h('div', { class: 'row between' }, h('h2', {}, 'Course cover'), btn(ico('close', 16), () => close(ctx), { kind: 'quiet', aria: 'Close without saving' })),
      h('div', { class: 'coveredit' },
        L.library(ctx, k, { key: 'coverLib', scrolls: true, selected: chosen, onOwn: (p) => choose({ kind: 'picture', id: p.id, src: p.url }), onRemote: (item) => { d.urlInput = item.url; checkLink(ctx); }, onPick: (id) => choose({ kind: 'library', id }) }),
        h('div', { class: 'cside' }, preview, controls, h('div', { class: 'stack cown' }, fileInput, zone, urlRow, consent))),
      foot);
    const dialog = h('div', { class: 'modalback', on: { mousedown: (e) => { if (e.target === e.currentTarget) close(ctx); } } }, modal);
    return dialog;
  }

  root.NexusViewsCover = { art, editor, open, close, loadFile, checkLink, animationOn, watch, moving, note, COLORS };
})(globalThis);
