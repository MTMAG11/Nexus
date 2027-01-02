// The Appearance Studio and the cover library. Changes are previewed on screen and written once, when you press Apply.
(function (root) {
  'use strict';
  const U = root.NexusUtil;
  const T = () => root.NexusThemes;
  const M = () => root.NexusMedia;
  const copy = (v) => JSON.parse(JSON.stringify(v));

  const COLOR_NAMES = { accent: 'Accent', bg: 'App background', surface: 'Cards', surface2: 'Secondary surface', text: 'Text', textMuted: 'Secondary text', border: 'Borders',
    sidebar: 'Sidebar', sidebarText: 'Sidebar text', topBar: 'Top bar', navActive: 'Selected in sidebar', link: 'Links', positive: 'Success', warning: 'Warning', danger: 'Error' };
  const SECTIONS = {
    type: ['Type', ['font', 'headingFont', 'fontScale', 'headingWeight', 'bodyWeight', 'tracking']],
    layout: ['Layout and density', ['density', 'contentWidth', 'navWidth', 'cardMin', 'control']],
    shape: ['Corners and borders', ['radius', 'cardRadius', 'borderWidth']],
    surface: ['Shadows, transparency and texture', ['shadow', 'surfaceAlpha', 'blur', 'texture']],
  };

  // ---------- preview state
  const clean = (ctx) => ({ themeId: ctx.settings.themeId, tweaks: null, base: ctx.settings.themeId });
  const state = (ctx) => (ctx.ui.studio = ctx.ui.studio || clean(ctx));
  /** A theme made with artwork brings its own accent, so one chosen for every theme before gives way to it. */
  const overridesFor = (ctx, id) => { const o = { ...ctx.settings.overrides }, t = T().builtin(id); if (id !== ctx.settings.themeId && t && root.NexusViewsLibrary.artOf(t)) delete o.accent; return o; };
  /** What is shown while you have not applied yet: { settings, draft }, or null. */
  function preview(ctx) {
    const st = ctx.ui.studio;
    // Nothing to preview when the theme was applied or changed somewhere else since this screen was opened.
    if (!st || (!st.tweaks && !st.patch && !st.picks && (st.themeId === ctx.settings.themeId || st.base !== ctx.settings.themeId))) return null;
    const base = st.patch ? root.NexusSettings.merge(ctx.settings, st.patch) : ctx.settings;
    return { settings: { ...base, themeId: st.themeId, overrides: overridesFor(ctx, st.themeId) }, draft: st.tweaks || undefined };
  }
  /** The theme as it would look now, preview included. */
  function current(ctx) {
    const p = preview(ctx);
    return p ? T().resolve(p.settings, ctx.prefersDark, p.draft) : T().resolve(ctx.settings, ctx.prefersDark);
  }
  const targetId = (ctx) => { const st = state(ctx); return st.themeId === 'system' ? (ctx.prefersDark ? 'nexus-dark' : 'nexus-light') : st.themeId; };
  /** The draft of this theme's changes, started from what is saved. */
  function draft(ctx) {
    const st = state(ctx);
    if (!st.tweaks) st.tweaks = copy((ctx.settings.themeTweaks || {})[targetId(ctx)] || {});
    return st.tweaks;
  }
  /** Repaints the variables without redrawing the screen, so an open color picker or a slider being dragged stays. */
  function paint(el, ctx) {
    let host = el.closest('.nx'); if (!host) return;
    const root2 = host.getRootNode(), stage = root2.querySelector && root2.querySelector('.stg>.nx'); if (stage) host = stage;      // in Studio the page wears the theme, not the tools
    const theme = current(ctx);
    for (const x of [host, host.querySelector('.themeprev')]) if (x) root.NexusStyles.themeElement(x, theme);
  }
  function change(ctx, el, key, value, done) {
    remember(ctx, done);
    const d = draft(ctx);
    if (key.startsWith('colors.')) d.colors = { ...d.colors, [key.slice(7)]: value };
    else if (key.startsWith('background.')) d.background = { ...d.background, [key.slice(11)]: value };
    else d[key] = value;
    if (done) ctx.act.rerender(); else paint(el, ctx);
  }
  /** In the on-page studio one drag of a slider is one step back, however many values it passed. */
  function remember(ctx, done) { const m = ctx.ui.make; if (!m) return; if (!m.held) root.NexusViewsMake.step(ctx); m.held = !done; }
  function reset(ctx, keys) {
    remember(ctx, true);
    const d = draft(ctx);
    for (const key of keys) {
      if (key.startsWith('colors.')) { if (d.colors) delete d.colors[key.slice(7)]; } else delete d[key];
    }
    ctx.act.rerender();
  }
  const earlier = (ctx) => root.NexusSettings.rememberLook(ctx.settings, ctx.prefersDark);
  async function apply(ctx) {
    const st = state(ctx), id = targetId(ctx);
    const patch = st.patch || {}, was = Object.fromEntries(Object.keys(patch).map((key) => [key, copy(ctx.settings[key])]));
    ctx.ui.studioUndo = { ...was, themeId: ctx.settings.themeId, themeTweaks: ctx.settings.themeTweaks, overrides: ctx.settings.overrides };
    const tweaks = { ...ctx.settings.themeTweaks };
    if (st.tweaks) { const kept = T().tweaks(st.tweaks); if (Object.keys(kept).length) tweaks[id] = kept; else delete tweaks[id]; }
    const overrides = overridesFor(ctx, st.themeId), covers = st.covers ? root.NexusViewsLibrary.dress(ctx, current(ctx)) : {};
    const picks = Object.entries(st.picks || {}).map(([id, art]) => [id, art, ctx.courseViews.find((c) => c.id === id)]).filter((x) => x[2] && (x[2].coverRef || '') !== (!x[1] || /^asset:/.test(x[1]) ? x[1] : 'lib:' + x[1]));
    ctx.ui.studio = null;
    await ctx.act.settings({ ...patch, themeId: st.themeId, themeTweaks: tweaks, overrides, looks: earlier(ctx) });
    for (const [course, art] of Object.entries(covers)) await ctx.act.cover(course, { kind: 'library', id: art });
    for (const [id, art] of picks) await ctx.act.cover(id, /^asset:/.test(art) ? { kind: 'picture', id: art.slice(6), style: {} } : art ? { kind: 'library', id: art, style: {} } : { kind: 'clear', style: {} });      // how the old picture was cropped is not how the new one should be
    ctx.ui.studioUndo.covers = Object.keys(covers); ctx.ui.studioUndo.was = picks.map(([id, , c]) => ({ id, ref: c.coverRef || '', style: c.coverStyle }));
  }
  /** Tries a theme on. Nothing is saved. */
  const choose = (ctx, id) => { const was = ctx.ui.studio; ctx.ui.studio = { themeId: id, tweaks: null, base: ctx.settings.themeId, covers: !!(was && was.covers) }; ctx.act.rerender(); };
  const chosen = (ctx) => (preview(ctx) ? ctx.ui.studio.themeId : ctx.settings.themeId);
  async function undo(ctx) {
    const u = ctx.ui.studioUndo; if (!u) return; ctx.ui.studioUndo = null; ctx.ui.studio = null;
    const { covers = [], was = [], ...look } = u;
    if (was.length) await root.NexusViewsLibrary.putBack(ctx, was);
    for (const id of covers) await ctx.act.cover(id, { kind: 'clear' });
    await ctx.act.settings(look);
  }
  const cancel = (ctx) => { ctx.ui.studio = null; ctx.act.rerender(); };

  /** The home screen in miniature, drawn by the same rules as the real one. It is a sample and says so. */
  function sample(ctx, k, theme) {
    const { h } = k;
    const courses = ctx.courseViews.filter((c) => !c.hidden).slice(0, 4);
    const names = [...courses.map((c) => [c.name, c.color]), ...[['Biology', '#2f7d5b'], ['English', '#be123c'], ['Algebra', '#4338ca'], ['History', '#b45309']]].slice(0, 4);
    const el = h('div', { class: 'nx themeprev', 'aria-hidden': 'true' }, h('div', { class: 'today' },
      h('div', { class: 'now', style: { '--c': names[1][1] } }, h('div', { class: 'lead' }, h('p', { class: 'kicker' }, 'Sample'), h('h1', {}, names[1][0]), h('p', { class: 'sub' }, `Next: ${names[2][0]}`)), h('div', { class: 'left' }, h('b', {}, '12'), h('span', {}, 'min left'))),
      h('div', { class: 'dayline', style: { '--nx-blk': '52px' } }, names.map(([n, c], i) => h('div', { class: 'blk' + (i === 1 ? ' cur' : '') + (i === 0 ? ' past' : ''), style: { left: i * 25 + '%', width: 'calc(25% - 3px)', top: '6px', height: 'var(--nx-blk)', '--c': c } }, i === 1 ? h('i', { style: { width: '55%' } }) : null, h('b', {}, n)))),
      h('section', { class: 'ledger' }, h('div', { class: 'sechead' }, h('h2', {}, 'Due')), [['Today', 'Lab write-up', 0], ['Friday', 'Essay draft', 1]].map(([d, t, i]) => h('div', { class: 'grp' }, h('h3', {}, d), h('ul', {}, h('li', { class: 'wrow', style: { '--c': names[i][1] } }, h('span', { class: 'tick' }), h('span', { class: 't' }, t))))))));
    root.NexusStyles.themeElement(el, theme);
    return el;
  }

  // ---------- controls
  function colorRow(ctx, k, theme, key) {
    const { h, btn } = k;
    const value = theme.colors[key] || (key === 'link' ? theme.colors.accent : theme.colors.sidebar);
    const d = state(ctx).tweaks || (ctx.settings.themeTweaks || {})[targetId(ctx)] || {};
    const hex = h('input', { type: 'text', class: 'hex', value, maxlength: 7, 'aria-label': COLOR_NAMES[key] + ' as hex', on: { change: (e) => { const c = T().normaliseColor(e.target.value); if (c) change(ctx, e.target, 'colors.' + key, c, true); else { e.target.value = value; ctx.act.toast('Write a color as #rrggbb.'); } } } });
    return h('div', { class: 'colorrow' }, h('input', { type: 'color', value, 'aria-label': COLOR_NAMES[key], on: { input: (e) => { hex.value = e.target.value; change(ctx, e.target, 'colors.' + key, e.target.value); }, change: (e) => change(ctx, e.target, 'colors.' + key, e.target.value, true) } }),
      h('span', { class: 'grow' }, COLOR_NAMES[key]), hex,
      d.colors && d.colors[key] ? btn('Reset', () => reset(ctx, ['colors.' + key]), { kind: 'quiet', aria: 'Reset ' + COLOR_NAMES[key] }) : h('span', { class: 'resetgap' }));
  }
  function slider(ctx, k, label, key, value, [lo, hi, , , step], show) {
    const { h } = k;
    const out = h('span', { class: 'small muted' }, show ? show(value) : String(value));
    return h('label', { class: 'field sl' }, h('span', {}, label), h('input', { type: 'range', min: lo, max: hi, step, value, 'aria-label': label,
      on: { input: (e) => { const v = Number(e.target.value); out.textContent = show ? show(v) : String(v); change(ctx, e.target, key, v); }, change: (e) => change(ctx, e.target, key, Number(e.target.value), true) } }), out);
  }
  function select(ctx, k, label, key, value, items) {
    const { h, field } = k;
    return field(label, h('select', { 'aria-label': label, on: { change: (e) => change(ctx, e.target, key, e.target.value, true) } }, items.map(([v, t]) => h('option', { value: v, selected: v === value }, t))));
  }
  const percent = (v) => Math.round(v * 100) + '%';
  const px = (v) => v + ' px';
  const NUMBER_SHOW = { fontScale: percent, surfaceAlpha: percent, control: percent, radius: px, cardRadius: px, borderWidth: px, blur: px, contentWidth: px, navWidth: px, cardMin: px, tracking: (v) => v.toFixed(3), shadow: (v) => ['None', 'Soft', 'Medium', 'Strong'][v] };

  function section(ctx, k, id, title, body, resetKeys) {
    const { h, btn } = k;
    const open = (ctx.ui.studioOpen || {})[id];
    return h('details', { class: 'adv', open: open ? true : null, on: { toggle: (e) => { ctx.ui.studioOpen = { ...ctx.ui.studioOpen, [id]: e.target.open }; } } },
      h('summary', {}, title), h('div', { class: 'stack' }, body, resetKeys ? h('div', {}, btn('Reset this section', () => reset(ctx, resetKeys), { kind: 'quiet' })) : null));
  }

  function numberSection(ctx, k, theme, id) {
    const [title, keys] = SECTIONS[id];
    const body = keys.map((key) => {
      if (key === 'density') return select(ctx, k, 'Density', key, theme.density, [['compact', 'Compact'], ['comfortable', 'Standard'], ['spacious', 'Spacious']]);
      if (key === 'font' || key === 'headingFont') return select(ctx, k, key === 'font' ? 'Text font' : 'Heading font', key, theme[key], Object.entries(T().FONT_NAMES));
      if (key === 'texture') return select(ctx, k, 'Background texture', key, theme.texture, T().TEXTURES.map((t) => [t, t[0].toUpperCase() + t.slice(1)]));
      const n = T().NUMBERS[key];
      return slider(ctx, k, n[3], key, theme[key], n, NUMBER_SHOW[key]);
    });
    return section(ctx, k, id, title, body, keys);
  }

  function colors(ctx, k, theme) {
    const { h, btn } = k; const s = ctx.settings;
    const palettes = [...T().PALETTES, ...s.palettes];
    const use = (p) => { const d = draft(ctx); d.colors = { ...d.colors, ...p.colors }; ctx.act.rerender(); };
    const nameIn = h('input', { type: 'text', maxlength: 40, placeholder: 'Palette name', 'aria-label': 'Palette name' });
    return section(ctx, k, 'colors', 'Colors', [
      h('div', { class: 'colorgrid' }, Object.keys(COLOR_NAMES).map((key) => colorRow(ctx, k, theme, key))),
      h('div', {}, h('div', { class: 'small muted' }, 'Palettes (course colors are never changed)'), h('div', { class: 'chips' }, palettes.map((p) => h('span', { class: 'palchip' },
        h('button', { type: 'button', class: 'chip', on: { click: () => use(p) } }, h('span', { class: 'swatch', 'aria-hidden': 'true' }, ['bg', 'sidebar', 'accent', 'text'].map((c) => h('i', { style: { background: p.colors[c] || 'transparent', height: '12px' } }))), ' ' + p.name),
        s.palettes.includes(p) ? btn('×', async () => { if (await ctx.act.confirm('Delete the palette “' + p.name + '”?')) ctx.act.settings({ palettes: s.palettes.filter((x) => x.id !== p.id) }); }, { kind: 'quiet', aria: 'Delete palette ' + p.name }) : null)))),
      h('div', { class: 'row' }, nameIn, btn('Save these colors as a palette', () => ctx.act.settings({ palettes: [...s.palettes, { id: U.uid('pal'), name: nameIn.value.trim() || 'My palette', colors: theme.colors }] }))),
    ], Object.keys(COLOR_NAMES).map((c) => 'colors.' + c));
  }

  /** A background picture from a file: made smaller here and kept on this device. */
  function shrink(doc, file) {
    if (!/^image\/(png|jpeg|webp)$/.test(file.type)) return Promise.reject(new Error('Choose a PNG, JPEG or WebP picture.'));
    return root.NexusKit.shrinkImage(doc, file, 1600, 1_400_000);
  }

  /** Your own picture behind the pages. The picture is kept at once; that it is shown waits with the rest of the draft. */
  async function ownBackground(ctx, f) {
    if (!f) return;
    try { const url = await shrink(ctx.doc, f), r = await ctx.act.setBackground(url); if (!r || !r.ok) return ctx.act.toast((r && r.error) || 'The picture was not saved.'); remember(ctx, true); const d = draft(ctx); d.background = { ...d.background, enabled: true, kind: 'picture' }; ctx.act.rerender(); } catch (err) { ctx.act.toast(err.message); }
  }
  const background = (ctx, k, theme) => section(ctx, k, 'background', 'Background', backgroundBody(ctx, k, theme), ['background']);
  function backgroundBody(ctx, k, theme, bare) {
    const { h, btn, chip } = k; const b = theme.background;
    const kind = b.enabled ? b.kind : 'none';
    const pick = (v) => { remember(ctx, true); const d = draft(ctx); d.background = { ...d.background, enabled: v !== 'none', ...(v === 'none' ? {} : { kind: v }) }; if (v !== 'none' && b.opacity === 0.25 && (v === 'color' || v === 'gradient')) d.background.opacity = 1; ctx.act.rerender(); };
    const color = (key, label) => h('label', { class: 'row' }, h('input', { type: 'color', value: b[key], 'aria-label': label, on: { change: (e) => change(ctx, e.target, 'background.' + key, e.target.value, true) } }), h('span', {}, label));
    const range = (key, label, lo, hi, step, show) => slider(ctx, k, label, 'background.' + key, b[key], [lo, hi, 0, label, step], show);
    const file = h('input', { type: 'file', accept: 'image/png,image/jpeg,image/webp', 'aria-label': 'Background picture', on: { change: (e) => ownBackground(ctx, e.target.files[0]) } });
    const body = bare ? (b.enabled ? [] : [h('p', { class: 'small muted' }, 'Choose a paper or a picture on the left. A picture stays quiet behind the page: set how strong it is here.')]) : [h('div', { class: 'chips', role: 'group', 'aria-label': 'Background' }, [['none', 'None'], ['library', 'Artwork'], ['picture', 'My picture'], ['gradient', 'Gradient'], ['color', 'One color']].map(([v, t]) => chip(t, v === 'none' ? !b.enabled : kind === v, () => pick(v))))];
    if (kind === 'color') body.push(color('color', 'Color'));
    if (kind === 'gradient') body.push(h('div', { class: 'row' }, color('color', 'From'), color('color2', 'To')), range('angle', 'Direction', 0, 360, 5, (v) => v + '°'));
    if (kind === 'picture') body.push(h('div', { class: 'row' }, file, ctx.background ? btn('Remove picture', async () => { await ctx.act.setBackground(''); pick('none'); }, { kind: 'quiet' }) : h('span', { class: 'small muted' }, 'No picture chosen yet.')));
    if (kind === 'library') body.push(h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: b.animate, on: { change: (e) => change(ctx, e.target, 'background.animate', e.target.checked, true) } }), h('span', {}, 'Let it move (not when animation is off or your system asks for less motion)')),
      bare ? null : root.NexusViewsLibrary.library(ctx, k, { key: 'bgLib', scrolls: true, selected: b.media, onPick: (id) => change(ctx, ctx.doc.body || ctx.doc.documentElement, 'background.media', id, true) }));
    if (kind !== 'none') body.push(range('opacity', 'Strength', 0, 1, 0.05, percent), range('blur', 'Blur', 0, 24, 1, px));
    if (kind === 'picture' || kind === 'library') body.push(h('div', { class: 'row' }, select(ctx, k, 'Fit', 'background.fit', b.fit, [['cover', 'Fill'], ['contain', 'Whole picture']]), select(ctx, k, 'Position', 'background.position', b.position, ['center', 'top', 'bottom', 'left', 'right'].map((p) => [p, p[0].toUpperCase() + p.slice(1)]))));
    return body;
  }

  // ---------- your themes
  const mine = (ctx, k, theme) => section(ctx, k, 'mine', 'Save, share and import', mineBody(ctx, k, theme));
  function mineBody(ctx, k, theme) {
    const { h, btn } = k; const s = ctx.settings;
    const own = s.customThemes.find((t) => t.id === state(ctx).themeId);
    const name = h('input', { type: 'text', maxlength: 40, value: own ? own.name : theme.name + ' (mine)', 'aria-label': 'Theme name' });
    const msg = h('p', { class: 'small', role: 'status' }, ctx.ui.studioMsg || '');
    const say = (text) => { ctx.ui.studioMsg = text; msg.textContent = text; };
    const stored = () => { const t = copy(theme); delete t.builtin; delete t.motion; return t; };
    const add = async (id, title) => {
      if (s.customThemes.length >= NexusThemes.MAX_CUSTOM) return say('You already have ' + NexusThemes.MAX_CUSTOM + ' saved themes. Delete one first.');
      const made = theme.about && (theme.about.by || theme.about.source) ? theme.about : { from: theme.builtin ? theme.name : (theme.about || {}).from || theme.name }, v = T().validate({ ...stored(), id, name: title, about: made });
      if (!v.ok) return say(v.errors.join(' '));
      const patch = state(ctx).patch || {}; ctx.ui.studio = null; ctx.ui.studioMsg = 'Saved “' + v.theme.name + '”.';
      await ctx.act.settings({ ...patch, customThemes: [...s.customThemes, v.theme], themeId: v.theme.id, looks: earlier(ctx) });
    };
    const importer = h('input', { type: 'file', accept: '.json,application/json', 'aria-label': 'Import a theme file', on: { change: async (e) => {
      const f = e.target.files[0]; if (!f) return;
      if (f.size > 200_000) return say('Not imported: that file is too large for a theme.');
      const r = T().importTheme(await f.text());
      if (!r.ok) return say('Not imported: ' + r.errors.join(' '));
      if (s.customThemes.length >= NexusThemes.MAX_CUSTOM) return say('You already have ' + NexusThemes.MAX_CUSTOM + ' saved themes. Delete one first.');
      ctx.ui.studioMsg = 'Imported “' + r.theme.name + '”.'; await adopt(ctx, r.theme);
    } } });
    const rename = () => { const v = T().validate({ ...own, name: name.value }); if (!v.ok) return say(v.errors.join(' ')); ctx.ui.studioMsg = 'Renamed.'; ctx.act.settings({ customThemes: s.customThemes.map((t) => (t.id === own.id ? v.theme : t)) }); };
    const remove = async () => {
      if (!await ctx.act.confirm('Delete the theme “' + own.name + '”? Your courses and data are not affected.')) return;
      const tweaks = { ...s.themeTweaks }; delete tweaks[own.id];
      ctx.ui.studio = null; ctx.ui.studioMsg = 'Deleted.';
      ctx.act.settings({ customThemes: s.customThemes.filter((t) => t.id !== own.id), themeId: 'system', themeTweaks: tweaks });
    };
    const save = async () => { const v = T().validate({ ...stored(), id: own.id, name: own.name }); if (!v.ok) return say(v.errors.join(' ')); const tweaks = { ...s.themeTweaks }; delete tweaks[own.id]; ctx.ui.studio = null; ctx.ui.studioMsg = 'Saved into “' + own.name + '”.'; await ctx.act.settings({ customThemes: s.customThemes.map((t) => (t.id === own.id ? v.theme : t)), themeId: own.id, themeTweaks: tweaks }); };
    return [
      h('div', { class: 'row' }, name, btn('Save as a new theme', () => add(U.uid('theme'), name.value), { kind: 'primary' }), own ? btn('Rename', rename) : null),
      own ? h('div', { class: 'row' }, btn('Save changes into this theme', save), btn('Duplicate', () => add(U.uid('theme'), own.name + ' copy')), btn('Delete theme', remove, { kind: 'danger' }), ctx.service ? btn('Publish', () => (ctx.env === 'page' ? ctx.act.openPage('app/app.html#studio') : root.NexusViewsService.publish(ctx, k, 'themes', own))) : null) : null,
      h('div', { class: 'row' }, btn('Export', () => download(ctx.doc, (theme.name || 'theme').replace(/[^\w-]+/g, '-') + '.nexus-theme.json', T().exportTheme(theme, root.NexusViewsSettings.version())), { title: 'Save this look as a file' }), h('label', { class: 'mkup', title: 'Bring in a theme file' }, 'Import', importer)),
      msg,
    ];
  }
  /** A theme from elsewhere becomes one of the student's own and is worn. */
  async function adopt(ctx, theme) {
    const v = T().validate({ ...theme, id: U.uid('theme') }); if (!v.ok) return ctx.act.toast(v.errors[0]);
    ctx.ui.studio = null; await ctx.act.settings({ customThemes: [...ctx.settings.customThemes, v.theme], themeId: v.theme.id, looks: earlier(ctx) });
  }
  function download(doc, filename, text) {
    const url = URL.createObjectURL(new Blob([text], { type: 'application/json' }));
    const a = doc.createElement('a'); a.href = url; a.download = filename; (doc.body || doc.documentElement).append(a); a.click(); a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  function studio(ctx, k) {
    const { h, btn } = k; const s = ctx.settings;
    const st = state(ctx);
    if (!st.tweaks && st.base !== s.themeId) { st.themeId = st.base = s.themeId; }        // applied or changed elsewhere
    const theme = current(ctx);
    const dirty = !!preview(ctx);
    const warnings = T().warnings(theme);
    const changed = (s.themeTweaks || {})[targetId(ctx)] || Object.keys(s.overrides || {}).length;
    return h('div', { class: 'stack studio' },
      h('div', { class: 'studiogrid' }, h('div', { class: 'stack' }, colors(ctx, k, theme), ['type', 'layout', 'shape', 'surface'].map((id) => numberSection(ctx, k, theme, id)), background(ctx, k, theme), mine(ctx, k, theme)), sample(ctx, k, theme)),
      warnings.length ? h('ul', { class: 'small', role: 'status' }, warnings.map((w) => h('li', { class: 'badge warn' }, w))) : null,
      h('div', { class: 'row' },
        changed || dirty ? btn('Restore this theme’s defaults', async () => { if (!await ctx.act.confirm('Undo every change you made to ' + theme.name + '? Saved themes, palettes and course colors are kept.')) return; const tweaks = { ...s.themeTweaks }; delete tweaks[targetId(ctx)]; ctx.ui.studio = null; ctx.act.settings({ themeTweaks: tweaks, overrides: {} }); }) : null,
        btn('Go back to the standard look', async () => { if (!await ctx.act.confirm('Switch to the standard Nexus look, following your system’s light or dark setting? Your saved themes, changes and data are kept.')) return; ctx.ui.studio = null; const tweaks = { ...s.themeTweaks }; delete tweaks['nexus-light']; delete tweaks['nexus-dark']; ctx.act.settings({ themeId: 'system', overrides: {}, themeTweaks: tweaks }); }, { kind: 'quiet' })));
  }

  root.NexusStudioStyles = `
.nx .studio .applybar{position:sticky;bottom:0;z-index:5;background:var(--nx-surface);border-top:1px solid var(--nx-border);padding:8px 0}
.nx .colorgrid{display:grid;grid-template-columns:repeat(auto-fill,minmax(290px,1fr));gap:6px 18px}
.nx .colorrow{display:flex;gap:8px;align-items:center}.nx .colorrow .grow{flex:1;min-width:0}
.nx .colorrow input.hex{width:86px;font-family:ui-monospace,monospace}.nx .resetgap{width:58px}
.nx .palchip{display:inline-flex;align-items:center}
.nx .adv>.stack{margin-top:10px}
`;

  root.NexusViewsStudio = { adopt, reset, targetId, COLOR_NAMES, ownBackground, studio, preview, current, change, apply, cancel, choose, chosen, undo, state, draft, colorRow, slider, select, section, backgroundBody, mineBody };
})(globalThis);
