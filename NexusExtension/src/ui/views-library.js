// The appearance library: Themes, Artwork and My Library. Pictures first, few words. A theme is tried on the whole app at once and kept or
// left with one press; a picture is placed on courses or behind the pages from its own large view.
(function (root) {
  'use strict';
  const U = root.NexusUtil;
  const T = () => root.NexusThemes, M = () => root.NexusMedia, A = () => root.NexusArtList, C = () => root.NexusViewsCover;
  const CHUNK = 30;
  const words = (q) => String(q || '').toLowerCase().split(/\s+/).filter(Boolean);
  const has = (text, q) => { const t = text.toLowerCase(); return words(q).every((w) => t.includes(w)); };

  // ---------- themes
  const artOf = (t) => (t.background && t.background.kind === 'library' ? M().art(t.background.media) : null);
  const groupOf = (t) => { const a = artOf(t); return a ? a.collection : t.builtin ? 'nexus' : 'mine'; };
  const HINTS = { paper: 'cream serif book', terminal: 'green mono code', retro: 'windows 90s teal', minimal: 'white simple plain', midnight: 'black blue', rose: 'pink', forest: 'green', ocean: 'blue sea', 'lights-out': 'black oled', pastel: 'soft purple mint', y2k: 'gloss blue chrome',
    glass: 'translucent blue', blueprint: 'blue grid engineering', brutalist: 'bold black yellow', 'nexus-light': 'white plain', 'nexus-dark': 'grey plain' };
  function themeList(ctx, ui) {
    const s = ctx.settings, all = T().allThemes(s.customThemes), fav = s.media.themes || [];
    const list = [...all.filter(artOf), ...all.filter((t) => !artOf(t))];
    const system = { id: 'system', name: 'Match my system', system: true, builtin: true };
    return [system, ...list].filter((t) => {
      const a = t.system ? null : artOf(t), g = t.system ? 'nexus' : groupOf(t);
      if (ui.group === 'favorites' ? !fav.includes(t.id) : ui.group === 'mine' ? t.builtin : ui.group && g !== ui.group) return false;
      if (ui.kind && !t.system && t.base !== ui.kind) return false;
      if (ui.kind && t.system) return false;
      return has(`${t.name} ${t.base || ''} ${a ? a.category + ' ' + a.tags + ' ' + a.title : 'nexus ' + (HINTS[t.id] || '')}`, ui.query);
    });
  }
  function themeTile(ctx, k, t, opts) {
    const { h } = k, s = ctx.settings;
    const theme = T().resolve({ ...s, overrides: {}, themeId: t.id }, ctx.prefersDark), a = artOf(theme);
    const line = (w) => h('i', { style: { width: w } });
    const frame = h('div', { class: 'lt-frame', 'aria-hidden': 'true' });
    root.NexusStyles.themeElement(frame, theme);
    if (a) frame.append(moving(ctx, a.id, 'lt-pic'));
    frame.append(h('div', { class: 'lt-ui' }, h('div', { class: 'lt-side' }, h('b'), h('b'), h('b')),
      h('div', { class: 'lt-main' }, h('strong', {}, 'Today'), h('div', { class: 'lt-card' }, line('70%'), line('45%')), a ? h('div', { class: 'lt-card' }, line('60%'), h('em')) : [h('div', { class: 'lt-two' }, ['#2f7d5b', '#c2410c', '#4338ca'].map((c) => h('span', { style: { '--c': c } }, h('u'), line('70%')))), h('div', { class: 'lt-card' }, line('60%'), h('em'))])));
    if (!a) frame.classList.add('plain');
    const fav = (s.media.themes || []).includes(t.id);
    return h('div', { class: 'lcell' },
      h('button', { type: 'button', class: 'lpick', 'aria-pressed': String(opts.selected === t.id), 'aria-label': 'Theme ' + t.name, on: { click: () => opts.choose(t.id) } }, frame, h('span', { class: 'lname' }, t.name)),
      t.system || opts.plain ? null : star(ctx, k, fav, t.name, () => { const themes = fav ? s.media.themes.filter((x) => x !== t.id) : [t.id, ...(s.media.themes || [])]; return ctx.act.settings({ media: { ...s.media, themes } }); }));
  }

  // ---------- pictures
  const moving = (ctx, id, cls) => C().moving(ctx, id, cls);      // plays while it is on screen
  const star = (ctx, k, on, name, act) => k.h('button', { type: 'button', class: 'medstar', 'aria-pressed': String(on), 'aria-label': (on ? 'Remove from favourites: ' : 'Add to favourites: ') + name, on: { click: act } }, on ? '★' : '☆');

  function pictures(ctx, ui, spec) {
    const media = ctx.settings.media, m = M();
    if (ui.group === 'favorites') return m.find({ ids: media.favorites, query: ui.query });
    if (ui.group === 'recent') return m.find({ ids: media.recent, query: ui.query });
    const ways = Object.entries(m.COLORWAYS), asked = ways.find(([, w]) => words(ui.query).includes(w.name.toLowerCase())), way = asked ? asked[0] : ui.way || ways[0][0];
    const patterns = () => m.CATALOG.filter((e) => e.colorway === way);
    const online = () => m.ONLINE.filter((e) => !spec.still || !e.animated);
    const from = ui.group === 'classic' ? m.PIXEL : ui.group === 'pattern' ? patterns() : ui.group === 'online' ? online() : ui.group ? m.ART.filter((e) => e.collection === ui.group) : [...m.ART, ...m.PIXEL, ...patterns()];
    return from.filter((e) => (!ui.kind || !!e.animated === (ui.kind === 'moving')) && has(`${e.title} ${e.category} ${e.tags || ''} ${e.credit || ''}`, ui.query));
  }
  const picked = (spec) => (typeof spec.selected === 'function' ? spec.selected() : spec.selected);
  /** Marks the pressed picture at once, for a gallery that is not drawn again. */
  function press(b, act) { const g = b.closest('.lgrid'); if (g) for (const x of g.querySelectorAll('.medpick')) x.setAttribute('aria-pressed', String(x === b)); act(); }
  function artTile(ctx, k, e, spec, redraw) {
    const { h } = k, online = !!e.url;
    let img;
    if (online) {
      img = h('img', { alt: '', loading: 'lazy', decoding: 'async', referrerpolicy: 'no-referrer' }); img.src = e.thumb;
    } else img = moving(ctx, e.id);
    const may = online && e.animated && e.kb <= 2500 && C().animationOn(ctx.settings, ctx.doc.defaultView);      // a large file is not fetched just for being pointed at
    const b = h('button', { type: 'button', class: 'lpick medpick', title: e.title, 'aria-pressed': String(picked(spec) === (online ? e.url : e.id)), 'aria-label': e.title + (e.animated ? ', animated' : ''),
      on: { click: () => (online ? spec.onRemote(e) : press(b, () => spec.onPick(e.id))) } }, img, h('span', { class: 'lname over' }, e.title));
    if (may) { b.addEventListener('pointerenter', () => { img.src = e.url; }); b.addEventListener('pointerleave', () => { img.src = e.thumb; }); }
    const media = ctx.settings.media, fav = !online && media.favorites.includes(e.id);
    return h('div', { class: 'lcell wide' }, b,
      online ? h('a', { class: 'small medcredit', href: e.page, target: '_blank', rel: 'noopener noreferrer' }, `${e.credit} · ${e.license}`)
        : star(ctx, k, fav, e.title, async () => { const favorites = fav ? media.favorites.filter((x) => x !== e.id) : [e.id, ...media.favorites]; ctx.settings.media = { ...media, favorites }; redraw(); await ctx.act.settings({ media: { ...media, favorites } }); }));
  }

  // ---------- the parts of a gallery
  /** One row of filters that slides. `groups`: lists of [name, isOn, press]; a thin line stands between lists. */
  function strip(ctx, k, label, groups) {
    const { h } = k, all = [];
    const row = h('div', { class: 'lchips', role: 'group', 'aria-label': label }, groups.flatMap((g, i) => [i ? h('i', { class: 'lsep', 'aria-hidden': 'true' }) : null, ...g.map(([name, on, act, aria]) => {
      const b = h('button', { type: 'button', 'aria-label': aria || null, 'aria-pressed': String(on()), on: { click: () => { act(); sync(); } } }, name); all.push([b, on]); return b; })]));
    const sync = () => { for (const [b, on] of all) b.setAttribute('aria-pressed', String(on())); };
    const atEnd = () => row.scrollLeft + row.clientWidth >= row.scrollWidth - 4;
    const more = h('button', { type: 'button', class: 'lnext', tabindex: '-1', 'aria-label': 'More filters', hidden: true, on: { click: () => row.scrollTo({ left: atEnd() ? 0 : row.scrollLeft + row.clientWidth * 0.7, behavior: 'smooth' }) } }, '›');
    const box = h('div', { class: 'lstrip' }, row, more), W = ctx.doc.defaultView;
    const fit = () => { more.hidden = row.scrollWidth <= row.clientWidth + 4; box.classList.toggle('end', atEnd()); };
    row.addEventListener('scroll', fit, { passive: true });
    if (W && W.ResizeObserver) new W.ResizeObserver(fit).observe(row);
    return box;
  }
  /** Fills a grid as it is scrolled, so a long gallery opens at once. What was shown and how far it was scrolled is kept in `ui`, so a redraw goes unnoticed. */
  function fill(ctx, k, grid, list, draw, empty, ui, scrolls) {
    const back = ui.shown || 0, top = ui.top || 0; let n = 0; U.setChildren(grid);
    const more = () => { for (const e of list.slice(n, n + CHUNK)) grid.append(draw(e)); n += CHUNK; ui.shown = n; if (n >= list.length) end.remove(); else grid.append(end); };
    const end = k.h('button', { type: 'button', class: 'btn lmore', on: { click: more } }, 'More');
    if (!list.length) { grid.append(k.h('p', { class: 'muted' }, empty)); return; }
    do more(); while (n < back && n < list.length);
    const W = ctx.doc.defaultView;
    if (list.length > n && W && W.IntersectionObserver) { const io = new W.IntersectionObserver((es) => { if (!end.isConnected && n >= list.length) io.disconnect(); else if (es.some((e) => e.isIntersecting)) more(); }, { root: scrolls ? grid : null, rootMargin: '600px' }); io.observe(end); }
    if (scrolls) { grid.onscroll = () => { ui.top = grid.scrollTop; }; Promise.resolve().then(() => { grid.scrollTop = top; }); }
  }
  const afresh = (ui) => { ui.shown = 0; ui.top = 0; };
  const searchBox = (k, ui, label, draw) => k.h('input', { type: 'search', class: 'lsearch', value: ui.query, placeholder: 'Search', 'aria-label': label, on: { input: (e) => { ui.query = e.target.value; afresh(ui); draw(); } } });
  const shuffleButton = (k, act) => k.btn(k.ico('refresh', 16), act, { kind: 'quiet', aria: 'Shuffle: show me one' });
  const collections = () => A().collections.map(([id, name]) => [id, name]);
  /** Filters over `ui`: a collection is one of many, a kind can be added to it; pressing one again lets it go. */
  const filters = (ui, draw) => ({ group: ([v, name, aria]) => [name, () => ui.group === v, () => { ui.group = ui.group === v ? '' : v; afresh(ui); draw(); }, aria], kind: ([v, name]) => [name, () => ui.kind === v, () => { ui.kind = ui.kind === v ? '' : v; afresh(ui); draw(); }] });
  const all = (ui, draw) => ['All', () => !ui.group && !ui.kind, () => { ui.group = ''; ui.kind = ''; afresh(ui); draw(); }];

  /** The pictures, for the Artwork page, a course's cover editor and the background. */
  function library(ctx, k, spec) {
    const { h, btn } = k;
    const ui = ctx.ui[spec.key] = ctx.ui[spec.key] || { group: '', query: '', kind: '', way: '' };
    const grid = h('div', { class: 'lgrid art' + (spec.scrolls ? ' scrolls' : ''), role: 'group', 'aria-label': 'Pictures' }), count = h('span', { class: 'sr', role: 'status' });
    const way = h('select', { 'aria-label': 'Colour', on: { change: (e) => { ui.way = e.target.value; draw(); } } }, Object.entries(M().COLORWAYS).map(([v, w]) => h('option', { value: v, selected: v === ui.way }, w.name)));
    function draw() {
      way.hidden = ui.group !== 'pattern';
      const say = (n) => { count.textContent = `${n} picture${n === 1 ? '' : 's'}`; };
      if (ui.group === 'own') {
        ctx.act.pictures().then((list) => { if (ui.group !== 'own') return; const l = list.filter((p) => has(p.name || '', ui.query)); say(l.length);
          fill(ctx, k, grid, l, (p) => { const img = h('img', { alt: '', loading: 'lazy' }); img.src = p.url; const b = h('button', { type: 'button', class: 'lpick medpick', 'aria-label': p.name || 'Your picture', 'aria-pressed': String(picked(spec) === 'asset:' + p.id), on: { click: () => press(b, () => spec.onOwn(p)) } }, img, h('span', { class: 'lname over' }, p.name || '')); return h('div', { class: 'lcell wide' }, b); }, 'Pictures you upload are kept here.', ui, spec.scrolls); }).catch(() => U.setChildren(grid));
        return;
      }
      if (ui.group === 'online' && !ctx.settings.images.remote) {
        count.textContent = '';
        U.setChildren(grid, h('div', { class: 'notice' }, h('p', {}, h('b', {}, 'These pictures are on Wikimedia Commons.')),
          btn('Allow pictures from the internet', async () => { ctx.settings.images.remote = true; draw(); await ctx.act.settings({ images: { remote: true } }); })));
        return;
      }
      const list = pictures(ctx, ui, spec); say(list.length);
      fill(ctx, k, grid, list, (e) => artTile(ctx, k, e, spec, draw), ui.group === 'favorites' ? 'Press the star on a picture to keep it here.' : ui.group === 'recent' ? 'Nothing used yet.' : 'Nothing found. Try another word.', ui, spec.scrolls);
    }
    const f = filters(ui, draw);
    const box = h('div', { class: 'stack library' }, h('div', { class: 'lbar' }, searchBox(k, ui, 'Search pictures', draw),
      strip(ctx, k, 'Filters', [[all(ui, draw), ...[['favorites', '★', 'Favourites'], ['recent', 'Recent'], ...(spec.onOwn ? [['own', 'Mine']] : [])].map(f.group)], [...collections(), ['classic', 'Classic pixels'], ['pattern', 'Patterns'], ...(spec.onRemote ? [['online', 'Paintings and space']] : [])].map(f.group), [['moving', 'Moving'], ['still', 'Still']].map(f.kind)]),
      way, shuffleButton(k, () => { const l = pictures(ctx, ui, spec).filter((e) => !e.url); if (l.length) spec.onPick(l[Math.floor(Math.random() * l.length)].id); }), count), grid);
    draw();
    return box;
  }

  // ---------- the quick panel's themes: the same miniatures as the library, every one of them, worn at a press
  const quick = { group: '', query: '', kind: '', on: null };
  function quickThemes(ctx, k, choose) {
    const s = ctx.settings, grid = k.h('div', { class: 'lgrid mini', role: 'group', 'aria-label': 'Themes' }), first = quick.on !== s.themeId;
    // The theme that is on is there when the panel opens, wherever it stands in the list.
    if (first) { quick.on = s.themeId; quick.group = quick.kind = ''; quick.shown = themeList(ctx, quick).findIndex((t) => t.id === s.themeId) + 5; }
    const draw = () => fill(ctx, k, grid, themeList(ctx, quick), (t) => themeTile(ctx, k, t, { selected: s.themeId, choose: (id) => { quick.on = id; choose(id); }, plain: true }), quick.group ? 'Star a theme in the library and it is here.' : 'Nothing found.', quick, true);
    draw();
    if (first) Promise.resolve().then(() => Promise.resolve()).then(() => { const on = grid.querySelector('[aria-pressed=true]'); if (on) { const a = on.getBoundingClientRect(), b = grid.getBoundingClientRect(); grid.scrollTop += a.top - b.top - 6; } quick.top = grid.scrollTop; });
    const f = filters(quick, draw);
    return k.h('div', { class: 'stack quickthemes' }, strip(ctx, k, 'Which themes', [[all(quick, draw), f.group(['favorites', '★', 'Favourites']), f.kind(['light', 'Light']), f.kind(['dark', 'Dark'])], [...collections(), ['nexus', 'Plain']].map(f.group)]), grid);
  }
  const used = (ctx, id) => ctx.act.settings({ media: { ...ctx.settings.media, recent: [id, ...ctx.settings.media.recent.filter((x) => x !== id)].slice(0, 24) } });

  // ---------- one picture, large
  /** `picture`: { id } from the library, or { asset, src } of your own. */
  function openStage(ctx, picture) { ctx.ui.stage = { ...picture, style: root.NexusImages.sanitizeStyle(), on: {}, pages: false, busy: false }; ctx.act.rerender(); }
  function stage(ctx, k) {
    const d = ctx.ui.stage; if (!d) return null;
    const { h, btn } = k, e = d.id ? M().entry(d.id) : null, src = d.id ? M().url(d.id, C().animationOn(ctx.settings, ctx.doc.defaultView)) : d.src;
    const close = () => { ctx.ui.stage = null; ctx.act.rerender(); };
    const img = ctx.doc.createElement('img'); img.alt = ''; img.src = src; img.draggable = false;
    const place = () => { img.style.objectPosition = `${d.style.x}% ${d.style.y}%`; img.style.transformOrigin = `${d.style.x}% ${d.style.y}%`; img.style.transform = d.style.zoom === 1 ? '' : `scale(${d.style.zoom})`; };
    place();
    const set = (patch) => { d.style = root.NexusImages.sanitizeStyle({ ...d.style, ...patch }); place(); };
    const pic = h('div', { class: 'st-pic', tabindex: '0', role: 'group', 'aria-label': 'Drag to move the picture; arrow keys work too', on: {
      pointerdown: (ev) => { const r = pic.getBoundingClientRect(), from = { x: ev.clientX, y: ev.clientY, px: d.style.x, py: d.style.y }; pic.setPointerCapture(ev.pointerId);
        const move = (m) => set({ x: U.clamp(from.px - (m.clientX - from.x) / r.width * 100, 0, 100), y: U.clamp(from.py - (m.clientY - from.y) / r.height * 100, 0, 100) });
        const up = () => { pic.removeEventListener('pointermove', move); pic.removeEventListener('pointerup', up); pic.removeEventListener('pointercancel', up); };
        pic.addEventListener('pointermove', move); pic.addEventListener('pointerup', up); pic.addEventListener('pointercancel', up); },
      keydown: (ev) => { const by = { ArrowLeft: [-5, 0], ArrowRight: [5, 0], ArrowUp: [0, -5], ArrowDown: [0, 5] }[ev.key]; if (by) { ev.preventDefault(); set({ x: U.clamp(d.style.x + by[0], 0, 100), y: U.clamp(d.style.y + by[1], 0, 100) }); } } } }, img);
    const courses = ctx.courseViews.filter((c) => !c.hidden), chosen = () => courses.filter((c) => d.on[c.id]);
    const apply = async () => {
      if (d.busy) return; d.busy = true; ctx.act.rerender();
      const undo = { courses: chosen().map((c) => ({ id: c.id, ref: c.coverRef || '', style: c.coverStyle })), settings: d.pages ? { themeTweaks: ctx.settings.themeTweaks } : null };
      for (const c of chosen()) {
        const r = await ctx.act.cover(c.id, d.id ? { kind: 'library', id: d.id, style: d.style } : { kind: 'picture', id: d.asset, style: d.style });
        if (!r || !r.ok) { d.busy = false; ctx.act.toast((r && r.error) || 'Nexus could not save that.'); ctx.act.rerender(); return; }
      }
      if (d.pages) {
        const now = T().resolve(ctx.settings, ctx.prefersDark), tweaks = { ...ctx.settings.themeTweaks }, had = tweaks[now.id] || {};
        const b = { ...(had.background || {}), enabled: true, kind: d.id ? 'library' : 'picture', opacity: now.background.enabled ? now.background.opacity : now.base === 'dark' ? 0.25 : 0.16, ...(d.id ? { media: d.id } : {}) };
        if (!d.id) { const r = await ctx.act.setBackground(d.src); if (!r || !r.ok) { d.busy = false; ctx.act.toast((r && r.error) || 'The picture was not saved.'); ctx.act.rerender(); return; } }
        await ctx.act.settings({ themeTweaks: { ...tweaks, [now.id]: { ...had, background: b } } });
      }
      if (d.id) await used(ctx, d.id);
      ctx.ui.stage = null; ctx.ui.artUndo = undo; ctx.act.rerender();
    };
    const n = chosen().length + (d.pages ? 1 : 0);
    const label = h('span', { class: 'small muted' }, d.style.zoom.toFixed(1) + '×');
    return h('div', { class: 'modalback', on: { mousedown: (ev) => { if (ev.target === ev.currentTarget) close(); } } },
      h('div', { class: 'modal stage', role: 'dialog', 'aria-modal': 'true', 'aria-label': e ? e.title : 'Your picture', tabindex: '-1', on: { keydown: (ev) => { if (ev.key === 'Escape') { ev.stopPropagation(); close(); } } } },
        pic,
        h('div', { class: 'row between' }, h('h2', {}, e ? e.title : 'Your picture'), h('label', { class: 'row small' }, 'Zoom', h('input', { type: 'range', min: 1, max: 3, step: 0.1, value: d.style.zoom, 'aria-label': 'Zoom', on: { input: (ev) => { set({ zoom: Number(ev.target.value) }); label.textContent = d.style.zoom.toFixed(1) + '×'; } } }), label)),
        h('div', { class: 'st-on', role: 'group', 'aria-label': 'Put it on' },
          courses.map((c) => h('button', { type: 'button', 'aria-pressed': String(!!d.on[c.id]), on: { click: () => { d.on[c.id] = !d.on[c.id]; ctx.act.rerender(); } } }, h('i', { style: { background: c.color } }), c.name)),
          h('button', { type: 'button', 'aria-pressed': String(d.pages), on: { click: () => { d.pages = !d.pages; ctx.act.rerender(); } } }, k.ico('grid', 13), 'Behind the pages')),
        h('div', { class: 'row between' }, btn('Close', close, { kind: 'quiet' }), btn(d.busy ? 'Saving…' : 'Apply', apply, { kind: 'primary', disabled: !n || d.busy }))));
  }
  async function undoArt(ctx) {
    const u = ctx.ui.artUndo; ctx.ui.artUndo = null; if (!u) return;
    for (const c of u.courses) await ctx.act.cover(c.id, c.ref.startsWith('lib:') ? { kind: 'library', id: c.ref.slice(4), style: c.style } : c.ref.startsWith('asset:') ? { kind: 'picture', id: c.ref.slice(6), style: c.style } : c.ref ? { kind: 'url', url: c.ref, style: c.style } : { kind: 'clear', style: c.style });
    if (u.settings) await ctx.act.settings(u.settings);
    ctx.act.rerender();
  }

  // ---------- trying a theme on
  /** Courses that would get a picture of the theme's collection: only those without one of their own. */
  function dress(ctx, theme) {
    const a = artOf(theme); if (!a) return {};
    const set = M().ART.filter((x) => x.collection === a.collection), start = set.findIndex((x) => x.id === a.id), out = {};
    ctx.courseViews.filter((c) => !c.hidden && !c.coverRef).forEach((c, i) => { out[c.id] = set[(start + 1 + i) % set.length].id; });
    return out;
  }
  /** The bar under every page while something is tried on. */
  function previewBar(ctx, k) {
    const { h, btn } = k, S = root.NexusViewsStudio;
    if (!S.preview(ctx)) {
      const undo = ctx.ui.studioUndo ? S.undo : ctx.ui.artUndo ? undoArt : null;
      return undo ? h('div', { class: 'trybar done', role: 'region', 'aria-label': 'Appearance changed' }, h('span', { role: 'status' }, 'Applied'), btn('Undo', () => undo(ctx)), btn(k.ico('close', 14), () => { ctx.ui.studioUndo = null; ctx.ui.artUndo = null; ctx.act.rerender(); }, { kind: 'quiet', aria: 'Dismiss' })) : null;
    }
    const theme = S.current(ctx), a = artOf(theme), can = Object.keys(dress(ctx, theme)).length;
    const toggle = (label, on, act) => h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: on, on: { change: act } }), h('span', {}, label));
    return h('div', { class: 'trybar', role: 'region', 'aria-label': 'Trying a theme' },
      h('span', { role: 'status', class: 'grow' }, 'Trying ', h('b', {}, theme.name)),
      a && can ? toggle('Course covers too', !!ctx.ui.studio.covers, (e) => { ctx.ui.studio.covers = e.target.checked; ctx.act.rerender(); }) : null,
      a ? toggle('Moving', theme.background.animate, (e) => S.change(ctx, e.target, 'background.animate', e.target.checked, true)) : null,
      ctx.ui.studio.away ? btn('Back to the library', () => { ctx.ui.studio.away = false; ctx.act.go('settings', { tab: 'appearance' }); }, { kind: 'quiet' }) : btn('See it on Home', () => { ctx.ui.studio.away = true; ctx.act.go('home'); }, { kind: 'quiet' }),
      btn('Leave it', () => S.cancel(ctx)), btn('Apply', () => S.apply(ctx), { kind: 'primary' }));
  }

  // ---------- the page
  function page(ctx, k) {
    const { h, btn } = k, S = root.NexusViewsStudio;
    const ui = ctx.ui.lib = ctx.ui.lib || { tab: 'themes', group: '', query: '', kind: '' };
    const tabs = h('div', { class: 'ltabs', role: 'group', 'aria-label': 'Library' }, [['themes', 'Themes'], ['artwork', 'Artwork'], ['mine', 'My Library']].map(([v, t]) => h('button', { type: 'button', 'aria-pressed': String(ui.tab === v), on: { click: () => { ui.tab = v; ctx.act.rerender(); } } }, t)));
    const pickTheme = (id) => S.choose(ctx, id), selected = S.chosen(ctx);
    const body = h('div', { class: 'stack' });
    if (ui.tab === 'themes') {
      const grid = h('div', { class: 'lgrid', role: 'group', 'aria-label': 'Themes' });
      const draw = () => fill(ctx, k, grid, themeList(ctx, ui), (t) => themeTile(ctx, k, t, { selected, choose: pickTheme }), 'Nothing found. Try another word.', ui), f = filters(ui, draw);
      body.append(h('div', { class: 'lbar' }, searchBox(k, ui, 'Search themes', draw),
        strip(ctx, k, 'Filters', [[all(ui, draw), f.group(['favorites', '★', 'Favourites']), f.kind(['light', 'Light']), f.kind(['dark', 'Dark'])], [...collections(), ['nexus', 'Plain']].map(f.group)]),
        shuffleButton(k, () => { const l = themeList(ctx, ui).filter((t) => t.id !== selected && !t.system); if (l.length) pickTheme(l[Math.floor(Math.random() * l.length)].id); })), grid);
      draw();
    } else if (ui.tab === 'artwork') body.append(library(ctx, k, { key: 'artLib', onPick: (id) => openStage(ctx, { id }), onRemote: (e) => root.NexusViewsLibrary.remote(ctx, e) }));
    else body.append(mine(ctx, k, { selected, pickTheme }));
    return h('section', { class: 'card stack applib', 'aria-label': 'Appearance library' }, tabs, body);
  }
  /** A picture from the internet goes on a course through its cover editor, which asks before anything is loaded. */
  function remote(ctx, e) { const c = ctx.courseViews.find((x) => !x.hidden); if (!c) return; C().open(ctx, c); ctx.ui.coverEdit.urlInput = e.url; C().checkLink(ctx); }

  function mine(ctx, k, { selected, pickTheme }) {
    const { h, btn } = k, s = ctx.settings, m = s.media, all = T().allThemes(s.customThemes);
    const part = (title, grid, action) => h('div', { class: 'stack' }, h('div', { class: 'row between' }, h('h3', {}, title), action || null), grid);
    const themes = [...new Set([...s.customThemes.map((t) => t.id), ...(m.themes || [])])].map((id) => all.find((t) => t.id === id)).filter(Boolean);
    const arts = M().find({ ids: [...new Set([...m.favorites, ...m.recent])] });
    const spec = { onPick: (id) => openStage(ctx, { id }) };
    const own = h('div', { class: 'lgrid art', role: 'group', 'aria-label': 'Your pictures' }, h('p', { class: 'muted small' }, 'Loading…'));
    const input = h('input', { type: 'file', accept: 'image/png,image/jpeg,image/webp,image/gif', multiple: true, style: { display: 'none' }, 'aria-label': 'Add your own pictures', on: { change: async (e) => {
      const files = Array.from(e.target.files || []); e.target.value = '';
      for (const f of files) {
        try { const L = root.NexusImages.LIMITS, url = await root.NexusKit.shrinkImage(ctx.doc, f, 1600, L.staticChars * 3); const r = await ctx.act.picture({ add: url, name: f.name }); if (!r || !r.ok) throw new Error((r && r.error) || 'That picture was not saved.'); } catch (err) { ctx.act.toast(err.message); }
      }
      ctx.act.rerender();
    } } });
    ctx.act.pictures().then((list) => {
      if (!own.isConnected) return;
      const inUse = new Map(ctx.courseViews.filter((c) => /^asset:/.test(c.coverRef || '')).map((c) => [c.coverRef.slice(6), c.name]));
      U.setChildren(own, list.length ? list.map((p) => {
        const img = ctx.doc.createElement('img'); img.alt = ''; img.src = p.url; img.loading = 'lazy';
        return h('div', { class: 'lcell wide' }, h('button', { type: 'button', class: 'lpick medpick', 'aria-label': p.name || 'Your picture', on: { click: () => openStage(ctx, { asset: p.id, src: p.url }) } }, img, h('span', { class: 'lname over' }, inUse.get(p.id) || p.name || '')),
          p.kept ? h('button', { type: 'button', class: 'medstar', 'aria-label': 'Delete ' + (p.name || 'this picture'), on: { click: async () => { if (!inUse.has(p.id) && !ctx.act.confirm('Delete this picture?')) return; await ctx.act.picture({ remove: p.id }); ctx.act.rerender(); } } }, '×') : null);
      }) : h('button', { type: 'button', class: 'dropzone', on: { click: () => input.click() } }, k.ico('camera', 22), h('strong', {}, 'Add your own picture or GIF')));
    }).catch(() => U.setChildren(own));
    return h('div', { class: 'stack' },
      part('My pictures', own, h('span', {}, btn('Add pictures', () => input.click()), input)),
      part('My themes', themes.length ? h('div', { class: 'lgrid', role: 'group', 'aria-label': 'My themes' }, themes.map((t) => themeTile(ctx, k, t, { selected, choose: pickTheme }))) : h('p', { class: 'muted small' }, 'Star a theme, or save one you made, and it stays here.')),
      part('Starred and recent artwork', arts.length ? h('div', { class: 'lgrid art', role: 'group', 'aria-label': 'Starred artwork' }, arts.map((e) => artTile(ctx, k, e, spec, () => ctx.act.rerender()))) : h('p', { class: 'muted small' }, 'Star a picture and it stays here.')));
  }

  root.NexusLibraryStyles = `
.nx .applib{gap:14px}
.nx .ltabs{display:flex;gap:18px}
.nx .ltabs button{background:none;border:0;padding:2px 0 6px;font:inherit;font-family:var(--nx-head-font);font-weight:var(--nx-head-weight);font-size:1.45em;color:var(--nx-text-muted);cursor:pointer;border-bottom:3px solid transparent}
.nx .ltabs button[aria-pressed=true]{color:var(--nx-text);border-bottom-color:var(--nx-accent)}
.nx .library{min-width:0;min-height:0}
.nx .lbar{display:flex;gap:10px;align-items:center;min-width:0}.nx .lbar .lsearch{flex:0 1 210px;min-width:120px;padding:7px 13px}
.nx .lstrip{position:relative;flex:1;min-width:0}
.nx .lchips{display:flex;gap:6px;align-items:center;overflow:auto hidden;scrollbar-width:none;overscroll-behavior-x:contain;padding:2px}.nx .lchips>*{flex:none;white-space:nowrap}
.nx .lstrip:not(.end) .lchips{mask-image:linear-gradient(90deg,#000 calc(100% - 56px),transparent calc(100% - 18px))}
.nx .lsep{width:1px;height:18px;background:var(--nx-border);margin:0 3px}
.nx .lnext{position:absolute;right:0;top:50%;translate:0 -50%;width:26px;height:26px;border-radius:50%;border:1px solid var(--nx-border);background:var(--nx-surface);color:inherit;font:600 16px/1 var(--nx-font);cursor:pointer;padding:0 0 2px}.nx .lnext[hidden]{display:none}
.nx .lstrip.end .lnext{rotate:180deg}.nx .lstrip.end .lchips{padding-right:32px}
@media (max-width:640px){.nx .lbar{flex-wrap:wrap}.nx .lbar .lsearch{flex:1 1 60%}.nx .lbar .lstrip{flex:1 0 100%;order:9}.nx .lnext{display:none}}
.nx .lchips button{border:1px solid var(--nx-border);background:var(--nx-surface);color:inherit;border-radius:99px;padding:5px 12px;cursor:pointer;font:inherit;font-size:.9em}
.nx .lchips button[aria-pressed=true]{background:var(--nx-text);border-color:var(--nx-text);color:var(--nx-surface)}
.nx .lgrid{display:grid;gap:14px;grid-template-columns:repeat(auto-fill,minmax(min(230px,100%),1fr))}
.nx .lgrid.art{grid-template-columns:repeat(auto-fill,minmax(min(250px,100%),1fr))}
.nx .lgrid.scrolls,.nx .lgrid.mini{overflow:hidden auto;overscroll-behavior:contain;padding:6px;margin:0 -6px;align-content:start;scrollbar-width:thin}
.nx .coveredit .lgrid.art{grid-template-columns:repeat(auto-fill,minmax(min(200px,45%),1fr));gap:12px;flex:1;min-height:0}
.nx .studio .lgrid.scrolls{max-height:420px;margin:0}
.nx .lgrid.mini{grid-template-columns:repeat(2,minmax(0,1fr));gap:12px 10px;height:clamp(180px,38vh,360px)}
.nx .lgrid.mini .lname{padding-top:5px;font-size:.88em}.nx .lgrid.mini .lt-frame:not(.plain) .lt-ui{margin:0 9%}.nx .quickthemes{gap:10px;min-width:0}
.nx .lcell{position:relative;min-width:0}
.nx .lpick{display:block;width:100%;padding:0;border:0;background:none;color:inherit;font:inherit;text-align:left;cursor:pointer;border-radius:12px}
.nx .lpick:focus-visible{outline:3px solid var(--nx-focus);outline-offset:3px}
.nx .lt-frame,.nx .medpick{position:relative;overflow:hidden;border-radius:12px;box-shadow:0 0 0 1px color-mix(in srgb,var(--nx-text) 14%,transparent);transition:transform .18s ease,box-shadow .18s ease}
.nx .lpick:hover .lt-frame,.nx .medpick:hover{transform:translateY(-2px);box-shadow:0 0 0 1px color-mix(in srgb,var(--nx-text) 14%,transparent),0 12px 26px -12px rgba(0,0,0,.5)}
.nx .lpick[aria-pressed=true] .lt-frame,.nx .medpick[aria-pressed=true]{box-shadow:0 0 0 3px var(--nx-surface),0 0 0 6px var(--nx-accent)}
.nx .lt-frame{aspect-ratio:16/10;background:var(--nx-bg);color:var(--nx-text);font-family:var(--nx-font)}
.nx .lt-pic{position:absolute;inset:0;width:100%;height:100%;object-fit:cover}
.nx .lt-ui{position:absolute;inset:auto 0 0 0;height:54%;display:flex;margin:0 14%;border-radius:calc(var(--nx-radius) + 2px) calc(var(--nx-radius) + 2px) 0 0;overflow:hidden;background:var(--nx-bg);box-shadow:0 10px 30px rgba(0,0,0,.4)}
.nx .lt-frame.plain .lt-ui{inset:0;height:auto;margin:0;border-radius:0;box-shadow:none}
.nx .lt-two{display:grid;grid-template-columns:repeat(3,1fr);gap:6px}.nx .lt-two span{background:var(--nx-surface);border:var(--nx-border-w) solid var(--nx-border);border-radius:min(var(--nx-card-radius),8px);box-shadow:var(--nx-shadow);overflow:hidden;padding-bottom:6px}
.nx .lt-two u{display:block;height:20px;background:var(--c);margin-bottom:6px}.nx .lt-two i{display:block;height:4px;border-radius:2px;background:var(--nx-text);opacity:.7;margin-left:6px}
.nx .lt-side{width:17%;background:var(--nx-sidebar);padding:9px 6px;display:flex;flex-direction:column;gap:6px}
.nx .lt-side b{display:block;height:4px;border-radius:2px;background:var(--nx-sidebar-text);opacity:.45}.nx .lt-side b:first-child{opacity:1;background:var(--nx-accent)}
.nx .lt-main{flex:1;min-width:0;padding:8px 10px;display:flex;flex-direction:column;gap:6px}
.nx .lt-main strong{font-family:var(--nx-head-font);font-weight:var(--nx-head-weight);font-size:13px;line-height:1.1}
.nx .lt-card{background:var(--nx-surface);border:var(--nx-border-w) solid var(--nx-border);border-radius:min(var(--nx-card-radius),10px);box-shadow:var(--nx-shadow);padding:6px 8px;display:flex;gap:4px 8px;flex-wrap:wrap}
.nx .lt-card i{height:4px;border-radius:2px;background:var(--nx-text);opacity:.8}.nx .lt-card i+i{opacity:.4}
.nx .lt-card em{width:26px;height:9px;border-radius:var(--nx-radius);background:var(--nx-accent)}
.nx .lname{display:block;padding:7px 2px 0;font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.nx .lname.over{position:absolute;inset:auto 0 0 0;padding:20px 12px 9px;color:#fff;background:linear-gradient(transparent,rgba(0,0,0,.68));opacity:0;transition:opacity .15s}
.nx .lpick:hover .lname.over,.nx .lpick:focus-visible .lname.over,.nx .lpick[aria-pressed=true] .lname.over{opacity:1}
.nx .medpick img{display:block;width:100%;aspect-ratio:5/2;object-fit:cover;background:var(--nx-surface2)}
.nx .medstar{position:absolute;right:8px;top:8px;width:30px;height:30px;border-radius:50%;border:0;background:rgba(0,0,0,.55);color:#fff;cursor:pointer;font-size:15px;line-height:1;opacity:0;transition:opacity .15s}
.nx .lcell:hover .medstar,.nx .medstar:focus-visible,.nx .medstar[aria-pressed=true]{opacity:1}
@media (hover:none){.nx .lname.over,.nx .medstar{opacity:1}}
.nx .advanced>summary{cursor:pointer}.nx .advanced>summary h2{display:inline}.nx .advanced>.stack{margin-top:14px}
.nx .lmore{grid-column:1/-1;justify-self:center}.nx .lgrid>p,.nx .lgrid>.notice,.nx .lgrid>.dropzone{grid-column:1/-1}
.nx .modal.stage{width:min(860px,94vw);display:flex;flex-direction:column;gap:14px}
.nx .st-pic{aspect-ratio:5/2;overflow:hidden;border-radius:12px;background:var(--nx-surface2);cursor:grab;touch-action:none}.nx .st-pic:active{cursor:grabbing}
.nx .st-pic img{width:100%;height:100%;object-fit:cover;display:block;user-select:none}
.nx .st-on{display:flex;flex-wrap:wrap;gap:8px}
.nx .st-on button{display:inline-flex;align-items:center;gap:7px;border:1px solid var(--nx-border);background:var(--nx-surface);color:inherit;font:inherit;border-radius:99px;padding:6px 13px;cursor:pointer}
.nx .st-on button i{width:10px;height:10px;border-radius:50%}.nx .st-on button[aria-pressed=true]{border-color:var(--nx-accent);box-shadow:inset 0 0 0 1px var(--nx-accent);background:var(--nx-selected)}
.nx .trybar{position:fixed;left:50%;bottom:18px;transform:translateX(-50%);z-index:60;display:flex;flex-wrap:wrap;gap:8px 14px;align-items:center;max-width:min(760px,94vw);background:var(--nx-surface);color:var(--nx-text);border:var(--nx-border-w,1px) solid var(--nx-border);border-radius:calc(var(--nx-card-radius) + 4px);padding:10px 12px 10px 18px;box-shadow:0 14px 44px rgba(0,0,0,.38)}
.nx img[src*="/media/art/"][data-px],.nx .bglayer[data-px]{image-rendering:pixelated}
@media (prefers-reduced-motion:reduce){.nx .lt-frame,.nx .medpick{transition:none}.nx .lpick:hover .lt-frame,.nx .medpick:hover{transform:none}}
`;
  root.NexusViewsLibrary = { themeTile, quickThemes, page, library, stage, openStage, previewBar, dress, used, remote, artOf, themeList, pictures };
})(globalThis);
