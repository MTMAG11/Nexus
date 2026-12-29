// "Make it yours": the page itself is the editor. A panel stands beside your real Home, every change shows on it at once, and pointing at a part
// of the page brings up what can be done with that part. Nothing is written until Save; every step can be taken back.
(function (root) {
  'use strict';
  const U = root.NexusUtil, T = () => root.NexusThemes, S = () => root.NexusViewsStudio, W = () => root.NexusWorlds, copy = (v) => JSON.parse(JSON.stringify(v));
  const TABS = [['worlds', 'Worlds'], ['covers', 'Covers'], ['colour', 'Colour'], ['type', 'Type'], ['shape', 'Shape'], ['layout', 'Layout'], ['backdrop', 'Backdrop']];
  /** What a part of the page is about. The first match from the part outward wins. */
  const PARTS = [['.ccard .cover', 'covers', 'Covers'], ['h1,h2,h3', 'type', 'Type'], ['.dayline .blk,.ccard,.fact,.btn', 'shape', 'Shape'], ['.panel,.nowpanel', 'layout', 'Layout'], ['.page,.main', 'colour', 'Colour']];

  const open = (ctx, tab) => { ctx.ui.lookOpen = false; ctx.ui.make = { tab: tab || 'worlds', past: [], next: [] }; ctx.act.rerender(); };
  const snap = (ctx) => copy(ctx.ui.studio || { themeId: ctx.settings.themeId, tweaks: null, base: ctx.settings.themeId });
  /** Remembers how things stood, so that this step can be taken back. */
  function step(ctx) { const m = ctx.ui.make; if (!m) return; const now = snap(ctx); if (JSON.stringify(m.past[m.past.length - 1]) !== JSON.stringify(now)) m.past.push(now); if (m.past.length > 60) m.past.shift(); m.next = []; }
  function travel(ctx, from, to) { const m = ctx.ui.make; if (!m[from].length) return; m[to].push(snap(ctx)); ctx.ui.studio = m[from].pop(); ctx.act.rerender(); }
  const touched = (ctx) => !!S().preview(ctx);
  /** A choice that is not part of a theme (layout, card detail, motion) waits in the same draft. */
  function patch(ctx, p) { step(ctx); const st = S().state(ctx); st.patch = copy(st.patch || {}); for (const [key, v] of Object.entries(p)) st.patch[key] = U.isObject(v) && U.isObject(st.patch[key]) ? { ...st.patch[key], ...v } : v; ctx.act.rerender(); }
  function tweak(ctx, values) { step(ctx); const d = S().draft(ctx); for (const [key, v] of Object.entries(values)) d[key] = key === 'colors' || key === 'background' ? { ...d[key], ...v } : v; ctx.act.rerender(); }
  function world(ctx, id) { step(ctx); const was = ctx.ui.studio; ctx.ui.studio = { themeId: id, tweaks: null, base: ctx.settings.themeId, patch: was && was.patch }; ctx.act.rerender(); }
  async function save(ctx) { if (touched(ctx)) await S().apply(ctx); ctx.ui.make = null; ctx.act.rerender(); ctx.act.toast('Saved.'); }
  function leave(ctx) { if (touched(ctx) && !ctx.act.confirm('Leave without keeping these changes?')) return; ctx.ui.make = null; ctx.ui.studio = null; ctx.act.rerender(); }

  const PAIRS = [['display', 'system'], ['story', 'humanist'], ['tech', 'tech'], ['pixel', 'soft'], ['soft', 'soft'], ['editorial', 'editorial'], ['geometric', 'grotesk'], ['mono', 'mono'], ['typewriter', 'humanist'], ['display', 'soft'], ['story', 'system']];
  const SHAPES = [['Sharp', { radius: 0, cardRadius: 0 }], ['Crisp', { radius: 4, cardRadius: 6 }], ['Soft', { radius: 8, cardRadius: 14 }], ['Round', { radius: 16, cardRadius: 26 }]];
  /** A combination nobody picked by hand, from parts that go together: the colours keep the ground they were made for, so text stays readable. */
  function shuffle(ctx) {
    step(ctx); const any = (l) => l[Math.floor(Math.random() * l.length)], worlds = T().BUILTIN, w = any(worlds), pals = T().PALETTES.filter((p) => p.base === w.base), pair = any(PAIRS);
    const t = { headingFont: pair[0], font: pair[1], ...any(SHAPES)[1], covers: any(Object.keys(W().COVERS)), ...(Math.random() < 0.45 && pals.length ? { colors: any(pals).colors } : {}) };
    ctx.ui.studio = { themeId: w.id, tweaks: t, base: ctx.settings.themeId, patch: ctx.ui.studio && ctx.ui.studio.patch }; ctx.act.rerender();
  }

  // ---------- the pages of the panel
  const seg = (k, label, items, now, pick) => k.h('div', { class: 'mkrow' }, k.h('span', { class: 'mklabel' }, label), k.h('div', { class: 'seg', role: 'group', 'aria-label': label }, items.map(([v, t]) => k.chip(t, now === v, () => pick(v)))));
  const sw = (k, label, on, pick) => k.h('label', { class: 'mkrow mkswitch' }, k.h('span', { class: 'mklabel' }, label), k.h('input', { type: 'checkbox', class: 'switch', checked: on, on: { change: (e) => pick(e.target.checked) } }));
  const PAGES = {
    worlds: (ctx, k, t) => {
      const { h } = k, m = ctx.ui.make, now = S().chosen(ctx), own = ctx.settings.customThemes;
      const sets = [['', 'All'], ...(own.length ? [['mine', 'Yours']] : []), ['light', 'Light'], ['dark', 'Dark'], ...Object.entries(W().COVERS).map(([id, c]) => [id, c.name])], pick = m.set || '';
      const list = [...own, ...T().BUILTIN].filter((x) => !pick || (pick === 'mine' ? !x.builtin : pick === x.base || pick === W().familyOf(x)));
      return [h('div', { class: 'lchips mkchips', role: 'group', 'aria-label': 'Kinds of world' }, sets.map(([id, name]) => k.chip(name, pick === id, () => { m.set = id; ctx.act.rerender(); }))),
        h('div', { class: 'mkworlds' }, list.map((x) => tile(ctx, k, x, now === x.id))),
        S().section(ctx, k, 'mine', 'Save, share or bring in a world', S().mineBody(ctx, k, t)), h('div', { class: 'row' }, k.btn('Undo my changes to this world', () => { step(ctx); const st = S().state(ctx); st.tweaks = {}; ctx.act.rerender(); }, { kind: 'quiet' }), k.btn('Back to the standard look', () => world(ctx, 'system'), { kind: 'quiet' }))];
    },
    covers: (ctx, k, t) => {
      const { h } = k, now = W().familyOf(t), s = shown(ctx), lines = s.dashboard.defaultArt === 'lines';
      return [h('p', { class: 'small muted' }, 'Every course wears a different picture from the family you pick. A cover you chose yourself always stays.'),
        h('div', { class: 'mkfams' }, Object.entries(W().COVERS).map(([id, c]) => h('button', { type: 'button', class: 'mkfam', 'aria-pressed': String(!lines && now === id), on: { click: () => { if (lines) patch(ctx, { dashboard: { defaultArt: '' } }); tweak(ctx, { covers: id }); } } },
          h('span', { class: 'mkstrip', 'aria-hidden': 'true' }, c.art.slice(0, 3).map((n) => h('i', { style: { 'background-image': `url("${root.NexusMedia.url('art-' + n, false)}")` } }))), h('b', {}, c.name)))),
        seg(k, 'Movement', [['system', 'Always'], ['hover', 'On hover'], ['never', 'Still']], s.images.animate === 'always' ? 'system' : s.images.animate, (v) => patch(ctx, { images: { animate: v } })),
        seg(k, 'Height', [[76, 'Slim'], [112, 'Standard'], [168, 'Tall'], [220, 'Poster']], s.dashboard.coverHeight, (v) => patch(ctx, { dashboard: { coverHeight: v } })),
        sw(k, 'Plain colour covers instead', lines, (v) => patch(ctx, { dashboard: { defaultArt: v ? 'lines' : '' } })),
        h('h3', {}, 'One course at a time'), h('div', { class: 'mkcourses' }, ctx.courseViews.filter((c) => !c.hidden).map((c) => h('button', { type: 'button', class: 'mkcourse', on: { click: () => root.NexusViewsCover.open(ctx, c) } }, h('span', { class: 'dot', style: { background: c.color }, 'aria-hidden': 'true' }), h('span', {}, c.name), k.ico('camera', 15))))];
    },
    colour: (ctx, k, t) => {
      const { h } = k, pals = [...ctx.settings.palettes, ...T().PALETTES];
      return [h('div', { class: 'mkpals' }, pals.map((p) => h('button', { type: 'button', class: 'mkpal', on: { click: () => tweak(ctx, { colors: p.colors }) } }, h('span', { 'aria-hidden': 'true' }, ['bg', 'surface', 'sidebar', 'accent', 'text'].map((c) => h('i', { style: { background: p.colors[c] || 'transparent' } }))), h('b', {}, p.name)))),
        ['accent', 'bg', 'surface', 'text', 'sidebar', 'sidebarText'].map((c) => S().colorRow(ctx, k, t, c)),
        S().section(ctx, k, 'more', 'Every other colour', ['surface2', 'textMuted', 'border', 'navActive', 'link', 'positive', 'warning', 'danger'].map((c) => S().colorRow(ctx, k, t, c))),
        T().warnings(t).map((w) => h('p', { class: 'notice small', role: 'status' }, w))];
    },
    type: (ctx, k, t) => {
      const { h } = k, F = T().FONTS; if (root.NexusType) root.NexusType.need(ctx.doc, Object.values(F).join());
      const pair = ([a, b]) => h('button', { type: 'button', class: 'mkfont', 'aria-pressed': String(t.headingFont === a && t.font === b), on: { click: () => tweak(ctx, { headingFont: a, font: b }) } }, h('b', { style: { 'font-family': F[a] } }, T().FONT_NAMES[a]), h('span', { style: { 'font-family': F[b] } }, a === b ? 'One voice throughout' : 'with ' + T().FONT_NAMES[b]));
      const n = (key, show) => S().slider(ctx, k, T().NUMBERS[key][3], key, t[key], T().NUMBERS[key], show), names = Object.entries(T().FONT_NAMES);
      return [h('div', { class: 'mkfonts' }, PAIRS.map(pair)), n('fontScale', (v) => Math.round(v * 100) + '%'), n('headingWeight'), S().section(ctx, k, 'mix', 'Mix your own', [S().select(ctx, k, 'Headings', 'headingFont', t.headingFont, names), S().select(ctx, k, 'Text', 'font', t.font, names), n('bodyWeight'), n('tracking', (v) => v.toFixed(3))]),
        seg(k, 'Home opens with', [['friendly', 'A sentence'], ['plain', 'The date']], shown(ctx).voice, (v) => patch(ctx, { voice: v }))];
    },
    shape: (ctx, k, t) => {
      const { h } = k, n = (key, show) => S().slider(ctx, k, T().NUMBERS[key][3], key, t[key], T().NUMBERS[key], show), px = (v) => v + ' px';
      const SK = { classic: 'Clean', minimal: 'Bare', retro: 'Desktop', terminal: 'Console', paper: 'Paper', midnight: 'Outline', pastel: 'Pillow', y2k: 'Gloss', glass: 'Glass', blueprint: 'Blueprint', brutalist: 'Block', neon: 'Neon' };
      return [h('div', { class: 'mkshapes' }, SHAPES.map(([name, v]) => h('button', { type: 'button', class: 'mkshape', 'aria-pressed': String(t.radius === v.radius && t.cardRadius === v.cardRadius), on: { click: () => tweak(ctx, v) } }, h('i', { style: { 'border-radius': v.cardRadius + 'px 0 0 0' }, 'aria-hidden': 'true' }), name))),
        h('h3', {}, 'Material'), h('div', { class: 'mkskins' }, Object.entries(SK).map(([id, name]) => k.chip(name, t.skin === id, () => tweak(ctx, { skin: id })))),
        n('cardRadius', px), n('radius', px), n('borderWidth', px), n('shadow', (v) => ['None', 'Soft', 'Medium', 'Strong'][v]), S().section(ctx, k, 'glass', 'Glass and texture', [n('surfaceAlpha', (v) => Math.round(v * 100) + '%'), n('blur', px), S().select(ctx, k, 'Texture', 'texture', t.texture, T().TEXTURES.map((x) => [x, x[0].toUpperCase() + x.slice(1)]))])];
    },
    layout: (ctx, k, t) => {
      const { h } = k, s = shown(ctx), d = s.dashboard, NAMES = { todo: 'To do', week: 'School day and week', grades: 'Grades', courses: 'Courses' }, n = (key, show) => S().slider(ctx, k, T().NUMBERS[key][3], key, t[key], T().NUMBERS[key], show), px = (v) => v + ' px';
      return [seg(k, 'Home leads with', [['day', 'Your day'], ['courses', 'Your courses']], root.NexusSettings.homeLayout(s), (v) => patch(ctx, { dashboard: { layout: v } })),
        h('p', { class: 'small muted' }, 'Drag the panels on the page to move them.'), Object.entries(NAMES).map(([id, name]) => sw(k, name, !d.off.includes(id), (v) => patch(ctx, { dashboard: { off: v ? d.off.filter((x) => x !== id) : [...d.off, id] } }))),
        seg(k, 'Cards show', [['next', 'Next thing'], ['tasks', 'Checklist'], ['none', 'Name only']], d.cardDetail, (v) => patch(ctx, { dashboard: { cardDetail: v } })),
        seg(k, 'Spacing', [['compact', 'Tight'], ['comfortable', 'Standard'], ['spacious', 'Airy']], t.density, (v) => tweak(ctx, { density: v })),
        seg(k, 'Menu', [['full', 'Labels'], ['compact', 'Icons'], ['hidden', 'Hidden']], s.nav.layout, (v) => patch(ctx, { nav: { layout: v } })), n('cardMin', px), n('contentWidth', px),
        ctx.env === 'page' ? S().section(ctx, k, 'native', 'Schoology’s own pages', [seg(k, 'Size', [0.9, 1, 1.1, 1.2].map((z) => [z, Math.round(z * 100) + '%']), s.page.zoom, (v) => patch(ctx, { page: { zoom: v } })), sw(k, 'Rounded corners', s.page.rounded, (v) => patch(ctx, { page: { rounded: v } })), sw(k, 'School logo', s.page.schoolLogo, (v) => patch(ctx, { page: { schoolLogo: v } })), sw(k, 'School’s own colours on the top bar', s.page.schoolBar, (v) => patch(ctx, { page: { schoolBar: v } }))]) : null];
    },
    backdrop: (ctx, k, t) => S().backgroundBody(ctx, k, t),
  };
  /** The settings as they would be if saved now. */
  const shown = (ctx) => { const p = S().preview(ctx); return p ? p.settings : ctx.settings; };
  /** What a world looks like inside a tile: navigation, name in its own type, the first pictures its courses would wear. */
  function scene(ctx, k, seen, name) {
    const { h } = k, c = seen.colors, set = W().pictures(W().familyOf(seen)), art = set.includes(seen.id) ? [seen.id, ...set.filter((n) => n !== seen.id)] : set; if (root.NexusType) root.NexusType.need(ctx.doc, T().FONTS[seen.headingFont]);
    return [h('span', { class: 'mkside', style: { background: c.sidebar }, 'aria-hidden': 'true' }, h('i', { style: { background: c.accent } })),
      h('span', { class: 'mkin' }, h('b', { style: { 'font-family': T().FONTS[seen.headingFont], 'font-weight': seen.headingWeight, color: c.text } }, name), h('span', { class: 'mkpics', 'aria-hidden': 'true' }, art.slice(0, 3).map((n) => h('i', { style: { 'background-image': `url("${root.NexusMedia.url('art-' + n, false)}")`, 'border-radius': Math.min(seen.cardRadius, 10) + 'px' } }))))];
  }
  /** A world in small: its ground, its type and three of the pictures its courses would wear. */
  function tile(ctx, k, t, on) {
    const { h } = k, seen = T().resolve({ ...ctx.settings, themeId: t.id, overrides: {} }, ctx.prefersDark);
    return h('button', { type: 'button', class: 'mkworld', 'aria-pressed': String(on), 'aria-label': t.name, style: { background: seen.colors.bg, color: seen.colors.text, 'border-radius': Math.min(seen.cardRadius, 18) + 'px' }, on: { click: () => world(ctx, t.id) } }, scene(ctx, k, seen, t.name));
  }

  function panel(ctx, k) {
    const m = ctx.ui.make; if (!m) return null; const { h, btn } = k, t = S().current(ctx), dirty = touched(ctx);
    return h('aside', { class: 'mk', role: 'region', 'aria-label': 'Make it yours', on: { keydown: (e) => { if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'z' && !/^(text|number)$/.test(e.target.type || '')) { e.preventDefault(); if (e.shiftKey) travel(ctx, 'next', 'past'); else travel(ctx, 'past', 'next'); } } } },
      h('div', { class: 'mkhead' }, h('h2', {}, 'Make it yours'), h('span', { class: 'acts' }, btn('Undo', () => travel(ctx, 'past', 'next'), { kind: 'quiet', disabled: !m.past.length }), btn('Redo', () => travel(ctx, 'next', 'past'), { kind: 'quiet', disabled: !m.next.length }), btn('Shuffle', () => shuffle(ctx), { title: 'A combination you have not seen' }))),
      h('div', { class: 'mktabs', role: 'tablist', 'aria-label': 'What to change' }, TABS.map(([id, name]) => h('button', { type: 'button', role: 'tab', 'aria-selected': String(m.tab === id), on: { click: () => { m.tab = id; m.top = 0; ctx.act.rerender(); } } }, name))),
      h('div', { class: 'mkbody', role: 'tabpanel', on: { scroll: (e) => { m.top = e.target.scrollTop; } } }, PAGES[m.tab](ctx, k, t)),
      h('div', { class: 'mkfoot' }, btn(dirty ? 'Discard' : 'Close', () => leave(ctx), { kind: 'quiet' }), btn('Save', () => save(ctx), { kind: 'primary', disabled: !dirty })));
  }

  /** While the studio is open the page answers to being pointed at instead of being used. Set up once for each host. */
  function wire(ctx, host) {
    host.classList.toggle('making', !!ctx.ui.make); const body = host.querySelector('.mkbody'); if (body && ctx.ui.make) body.scrollTop = ctx.ui.make.top || 0; host.__make = ctx;
    if (ctx.ui.make) for (const el of host.querySelectorAll('[data-panel]')) el.draggable = true;
    if (host.__wired) return; host.__wired = true;
    const inside = (e) => { const c = host.__make; return c && c.ui.make && e.target.closest && e.target.closest('.page,.main') && !e.target.closest('.mk,.modal,[role=dialog]') ? c : null; };
    const part = (el) => { for (let x = el; x && x !== host; x = x.parentElement) for (const [sel, tab, name] of PARTS) if (x.matches(sel)) return [x, tab, name]; return null; };
    host.addEventListener('click', (e) => { const c = inside(e); if (!c) return; e.preventDefault(); e.stopPropagation(); const p = part(e.target); if (p) { c.ui.make.tab = p[1]; c.ui.make.top = 0; c.act.rerender(); } }, true);
    host.addEventListener('pointerover', (e) => { for (const x of host.querySelectorAll('[data-mk]')) x.removeAttribute('data-mk'); const c = inside(e), p = c && part(e.target); if (p) p[0].setAttribute('data-mk', p[2]); });
    let held = '';
    host.addEventListener('dragstart', (e) => { const c = host.__make, p = c && c.ui.make && e.target.closest && e.target.closest('[data-panel]'); if (!p || e.target.closest('.ccard')) return; held = p.dataset.panel; e.dataTransfer.effectAllowed = 'move'; e.dataTransfer.setData('text/plain', held); }, true);
    host.addEventListener('dragover', (e) => { if (held && e.target.closest && e.target.closest('[data-panel],.maincol,.aside,.dash>.stack')) e.preventDefault(); });
    host.addEventListener('dragend', () => { held = ''; });
    host.addEventListener('drop', (e) => {
      const c = host.__make, over = held && e.target.closest('[data-panel]'); if (!over || over.dataset.panel === held) { held = ''; return; } e.preventDefault(); e.stopPropagation();
      const s = shown(c), a = root.NexusSettings.arrangement(s).map((col) => col.filter((x) => x !== held)), at = a.findIndex((col) => col.includes(over.dataset.panel)), r = over.getBoundingClientRect(), i = a[at].indexOf(over.dataset.panel) + (e.clientY > r.top + r.height / 2 ? 1 : 0);
      a[at].splice(i, 0, held); held = ''; patch(c, { dashboard: { arrange: { ...s.dashboard.arrange, [root.NexusSettings.homeLayout(s)]: a } } });
    });
  }
  root.NexusMakeStyles = `
.nx .mk{position:fixed;top:0;right:0;bottom:0;width:372px;z-index:2147482500;display:flex;flex-direction:column;background:var(--nx-surface);color:var(--nx-text);border-left:1px solid var(--nx-border);box-shadow:-18px 0 50px -30px rgba(0,0,0,.6);animation:nx-mk .22s cubic-bezier(.2,.8,.3,1)}
@keyframes nx-mk{from{transform:translateX(28px);opacity:0}}
.nx.making .page,.nx.making .main{padding-right:396px;max-width:none;cursor:default}
.nx .mkhead{display:flex;justify-content:space-between;align-items:center;padding:16px 16px 8px}.nx .mkhead h2{font-size:1.25em}.nx .mkhead .acts{display:flex;gap:4px}.nx .mkhead .btn{padding:5px 9px}
.nx .mktabs{display:flex;flex-wrap:wrap;gap:2px 4px;padding:0 14px 10px;border-bottom:1px solid var(--nx-border)}.nx .mktabs button{background:none;border:0;padding:5px 9px;border-radius:var(--r);cursor:pointer;color:var(--nx-text-muted)}.nx .mktabs button:hover{color:var(--nx-text);background:var(--nx-hover)}.nx .mktabs button[aria-selected=true]{color:var(--nx-text);background:var(--nx-selected);font-weight:650}
.nx .mkbody{flex:1;min-height:0;overflow:auto;padding:14px 16px 24px;display:flex;flex-direction:column;gap:12px}.nx .mkbody>*{flex:none}.nx .mkbody h3{margin-top:6px}
.nx .mkfoot{display:flex;justify-content:space-between;gap:8px;padding:12px 16px;border-top:1px solid var(--nx-border)}.nx .mkfoot .primary{min-width:120px}
.nx .mkchips{display:flex;gap:6px;overflow:auto;scrollbar-width:none;margin:0 -16px;padding:0 16px}.nx .mkchips .chip{flex:none}
.nx .mkworlds{display:flex;flex-direction:column;gap:10px}
.nx .mkworld{display:flex;text-align:left;border:1px solid color-mix(in srgb,var(--nx-text) 18%,transparent);padding:0;overflow:hidden;cursor:pointer;height:104px;transition:transform .16s,box-shadow .16s}.nx .mkworld:hover{transform:translateY(-2px);box-shadow:0 12px 26px -16px rgba(0,0,0,.7)}.nx .mkworld[aria-pressed=true]{outline:3px solid var(--nx-accent);outline-offset:2px}
.nx .mkside{width:26px;padding-top:10px;display:flex;justify-content:center;flex:none}.nx .mkside i{width:12px;height:12px;border-radius:3px}.nx .mkin{flex:1;min-width:0;padding:10px 12px;display:flex;flex-direction:column;justify-content:space-between}.nx .mkin b{font-size:1.2em;line-height:1.1}
.nx .mkpics{display:grid;grid-template-columns:repeat(3,1fr);gap:6px}.nx .mkpics i,.nx .mkstrip i{height:48px;background-size:cover;background-position:center}
.nx .mkfams{display:grid;grid-template-columns:1fr 1fr;gap:10px}.nx .mkfam{padding:0 0 8px;border:1px solid var(--nx-border);border-radius:var(--r);overflow:hidden;background:none;cursor:pointer;text-align:left}.nx .mkfam b{padding:0 10px;font-size:.92em}.nx .mkstrip{display:grid;grid-template-columns:2fr 1fr 1fr;gap:2px;margin-bottom:7px}
.nx :is(.mkfam,.mkfont,.mkshape,.mkpal)[aria-pressed=true]{border-color:var(--nx-accent);box-shadow:0 0 0 1px var(--nx-accent)}.nx :is(.mkfam,.mkfont,.mkshape,.mkpal):hover{border-color:var(--nx-text-muted)}
.nx .mkrow{display:flex;justify-content:space-between;align-items:center;gap:8px 12px;flex-wrap:wrap}.nx .mkrow .seg{flex:none}.nx .mklabel{font-weight:560}.nx .mkswitch{cursor:pointer;padding:3px 0}
.nx .mkcourses{display:flex;flex-direction:column}.nx .mkcourse{display:flex;gap:9px;align-items:center;background:none;border:0;padding:8px 6px;border-radius:var(--r);cursor:pointer;text-align:left}.nx .mkcourse span:nth-child(2){flex:1}.nx .mkcourse:hover{background:var(--nx-hover)}
.nx .mkpals{display:grid;grid-template-columns:repeat(3,1fr);gap:8px}.nx .mkpal{padding:0 0 6px;border:1px solid var(--nx-border);border-radius:var(--r);overflow:hidden;background:none;cursor:pointer}.nx .mkpal span{display:flex;height:34px;margin-bottom:5px}.nx .mkpal i{flex:1}.nx .mkpal b{font-size:.84em;font-weight:560}
.nx .mkfonts{display:grid;grid-template-columns:1fr 1fr;gap:8px}.nx .mkfont{display:flex;flex-direction:column;gap:3px;padding:12px;border:1px solid var(--nx-border);border-radius:var(--r);background:none;cursor:pointer;text-align:left}.nx .mkfont b{font-size:1.2em;line-height:1.15}.nx .mkfont span{font-size:.82em;color:var(--nx-text-muted)}
.nx .mkshapes{display:grid;grid-template-columns:repeat(4,1fr);gap:8px}.nx .mkshape{padding:12px 0 8px 12px;border:1px solid var(--nx-border);border-radius:var(--r);background:none;cursor:pointer;overflow:hidden;font-size:.88em;text-align:left}.nx .mkshape i{display:block;height:32px;border:3px solid currentColor;border-right:0;border-bottom:0;margin-bottom:8px}.nx .mkskins{display:flex;flex-wrap:wrap;gap:6px}
.nx .mk .colorrow{gap:8px}.nx .mk .resetgap{display:none}
.nx.making [data-mk]{outline:2px solid var(--nx-accent);outline-offset:3px;cursor:pointer}.nx.making [data-panel]{cursor:grab}.nx.making .page a,.nx.making .main a,.nx.making .page button,.nx.making .main button{cursor:pointer}
@media (max-width:900px){.nx .mk{top:auto;left:0;width:auto;height:56vh;border-left:0;border-top:1px solid var(--nx-border);border-radius:16px 16px 0 0}.nx.making .page,.nx.making .main{padding-right:16px;padding-bottom:60vh}@keyframes nx-mk{from{transform:translateY(40px);opacity:0}}}
@media (prefers-reduced-motion:reduce){.nx .mk{animation:none}.nx .mkworld{transition:none}}
`;
  root.NexusViewsMake = { open, step, panel, wire, shuffle, tile, scene, patch, tweak, TABS };
})(globalThis);
