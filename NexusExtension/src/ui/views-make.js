// Studio, which every Customize button opens: your own page stands on a stage and the pictures and fine controls of one subject stand beside it. A press
// shows a choice on the page, every step can be taken back, and nothing is written until Done. Leaving it puts back the page it was opened from.
(function (root) {
  'use strict';
  const U = root.NexusUtil, T = () => root.NexusThemes, S = () => root.NexusViewsStudio, W = () => root.NexusWorlds, M = () => root.NexusMedia, L = () => root.NexusLive, copy = (v) => JSON.parse(JSON.stringify(v));
  const TABS = [['themes', 'Themes', 'brush'], ['colors', 'Colors', 'palette'], ['fonts', 'Fonts', 'type'], ['covers', 'Covers', 'image'], ['backgrounds', 'Backgrounds', 'layers'], ['motion', 'Motion', 'play'], ['layout', 'Home', 'home'], ['cards', 'Cards', 'courses'], ['nav', 'Side bar', 'sidebar']], P = () => root.NexusViewsParts, CFG = () => root.NexusSettings;
  /** What a part of the page is about. The first match from the part outward wins. */
  const PARTS = [['.stgbar', 'colors', 'Top bar'], ['.ccard .cover', 'covers', 'Cover'], ['.side,.rail', 'nav', 'Side bar'], ['[data-panel]', 'layout', ''], [':is(h1,h2,h3):not([data-panel] *)', 'fonts', 'Fonts'], ['.ccard,.btn:not([data-panel] *)', 'cards', 'Cards'], ['.page,.main', 'backgrounds', 'Background']];
  const partName = (id) => (id === 'head' ? 'Top of Home' : (P().PARTS[id] || [''])[0]);

  // ---------- the draft
  const open = (ctx, tab, part = '') => {
    if (ctx.ui.make) return; const back = ctx.act.here && ctx.act.here(); ctx.ui.partMenu = null; ctx.ui.studio = null; ctx.ui.make = { ...fresh(tab), part, back };
    if (back && !VIEWS.some((v) => v[0] === back.view)) ctx.act.go('home', {}, true); else ctx.act.rerender();      // Settings is no page to try a look on
  };
  const fresh = (tab) => ({ tab: TABS.some((t) => t[0] === tab) ? tab : 'themes', past: [], next: [], q: '', chip: {}, from: 'nexus', course: '', role: '', n: 24, own: [] });
  const snap = (ctx) => copy(ctx.ui.studio || { themeId: ctx.settings.themeId, tweaks: null, base: ctx.settings.themeId });
  /** Remembers how things stood, so that this step can be taken back. */
  function step(ctx) { const m = ctx.ui.make; if (!m) return; const now = snap(ctx); if (JSON.stringify(m.past[m.past.length - 1]) !== JSON.stringify(now)) m.past.push(now); if (m.past.length > 60) m.past.shift(); m.next = []; }
  function travel(ctx, from, to) { const m = ctx.ui.make; if (!m[from].length) return; m[to].push(snap(ctx)); ctx.ui.studio = m[from].pop(); ctx.act.rerender(); }
  const touched = (ctx) => !!S().preview(ctx);
  // What a choice does to the draft. `patch` is for what is not part of a theme (layout, card detail, motion).
  const setPatch = (ctx, p) => { const st = S().state(ctx); st.patch = copy(st.patch || {}); for (const [key, v] of Object.entries(p)) st.patch[key] = U.isObject(v) && U.isObject(st.patch[key]) ? { ...st.patch[key], ...v } : v; };
  const setTweak = (ctx, values) => { const d = S().draft(ctx); for (const [key, v] of Object.entries(values)) d[key] = key === 'colors' || key === 'background' ? { ...d[key], ...v } : v; };
  /** Another theme. What the student asked to keep comes along; everything else is the theme's own, with the changes made to it before. */
  const setWorld = (ctx, id) => {
    const was = ctx.ui.studio, keys = ctx.settings.keep.flatMap((x) => CFG().KEEPS[x]); let tweaks = null;
    if (keys.length) { const from = now(ctx), to = id === 'system' ? (ctx.prefersDark ? 'nexus-dark' : 'nexus-light') : id; tweaks = copy(ctx.settings.themeTweaks[to] || {}); for (const key of keys) if (from[key]) tweaks[key] = copy(from[key]); else delete tweaks[key]; }
    ctx.ui.studio = { themeId: id, tweaks, base: ctx.settings.themeId, patch: was && was.patch, picks: was && was.picks };
    if (ctx.ui.studio.patch && ctx.ui.studio.patch.customThemes) { ctx.ui.studio.patch = { ...ctx.ui.studio.patch }; delete ctx.ui.studio.patch.customThemes; }      // one from Community that was only tried on is not kept
  };
  /** A theme from Community on the student's own page. It becomes theirs with Done, and is gone without. */
  const tryOn = (ctx, theme) => { const v = T().validate({ ...theme, id: U.uid('theme') }); if (!v.ok) return; step(ctx); const was = ctx.ui.studio; ctx.ui.studio = { themeId: v.theme.id, tweaks: null, base: ctx.settings.themeId, patch: { ...((was || {}).patch || {}), customThemes: [...ctx.settings.customThemes, v.theme] }, picks: was && was.picks }; ctx.act.rerender(); };
  const setPick = (ctx, course, id) => { const st = S().state(ctx); st.picks = { ...st.picks, [course]: id }; };
  // Covers. A collection chosen for all classes dresses every one of them; their own covers can be put back, and an uploaded picture stays among theirs.
  const coverNow = (ctx, c) => { const p = (ctx.ui.studio || {}).picks; return p && c.id in p ? p[c.id] : (c.coverRef || '').replace(/^lib:/, ''); };
  const classes = (ctx) => ctx.courseViews.filter((c) => !c.hidden), ownCovers = (ctx) => classes(ctx).filter((c) => coverNow(ctx, c)), letGo = (ctx) => classes(ctx).filter((c) => c.coverRef && !coverNow(ctx, c));
  const allFollow = ((f) => (ctx) => { step(ctx); f(ctx); ctx.act.rerender(); })((ctx) => { for (const c of ownCovers(ctx)) setPick(ctx, c.id, ''); }), ownAgain = ((f) => (ctx) => { step(ctx); f(ctx); ctx.act.rerender(); })((ctx) => { const st = S().state(ctx), p = { ...st.picks }; for (const c of letGo(ctx)) delete p[c.id]; st.picks = p; });
  /** Says who has a cover of its own, right where a collection is chosen, and gives those back after one was. */
  function coverNote(ctx, k) {
    const { h, btn } = k, m = ctx.ui.make, own = ownCovers(ctx), gone = letGo(ctx), all = classes(ctx).length; if (m.course || !all || (!own.length && !gone.length)) return null;
    const some = (n) => `${n} of your ${all} classes`, kept = gone.some((c) => /^asset:/.test(c.coverRef));
    return h('div', { class: 'mknote', role: 'status' }, own.length
      ? [h('p', {}, h('b', {}, own.length === all ? (all === 1 ? 'Your class has a cover of its own' : 'Every class has a cover of its own') : own.length === 1 ? own[0].name + ' has a cover of its own' : some(own.length) + ' have a cover of their own'), '. Choose a set and every class wears it.'), btn('Use the theme’s set for every class', () => allFollow(ctx), { kind: 'primary' })]
      : [h('p', {}, h('b', {}, 'Every class wears the same set.'), kept ? ' Pictures you uploaded are kept: choose a class, then Yours.' : ''), btn('Put back their own covers', () => ownAgain(ctx), { kind: 'quiet' })]);
  }
  const doing = (f) => (ctx, ...a) => { step(ctx); f(ctx, ...a); ctx.act.rerender(); };
  const patch = doing(setPatch), tweak = doing(setTweak), world = doing(setWorld);
  async function save(ctx) { const st = ctx.ui.studio || {}, tried = ((st.patch || {}).customThemes || []).find((t) => t.id === st.themeId), from = tried && /^nexus:([a-f0-9]{12})$/.exec((tried.about || {}).source || ''); if (touched(ctx)) { await S().apply(ctx); if (from) ctx.act.service('nxCommunity', { action: 'used', id: from[1] }); ctx.act.toast('Saved.'); } close(ctx); }
  /** Studio fades off the page it was opened from: another of Nexus's screens, scrolled as it was, or one of Schoology's own. */
  function close(ctx) {
    const m = ctx.ui.make, back = m && m.back; ctx.ui.make = null; if (!m) return;
    if (m.el) { ctx.doc.defaultView.removeEventListener('resize', m.onresize); m.el.classList.add('bye'); m.el.inert = true; const el = m.el; setTimeout(() => el.remove(), 260); clearTimeout(emptied); emptied = setTimeout(() => { if (!ctx.ui.make) { posters.clear(); stills.clear(); } }, 30e3); }
    if (back && back.leave) { ctx.act.rerender(); back.leave(); return; }
    if (back) ctx.act.comeBack(back); else ctx.act.rerender();
  }
  async function leave(ctx) { if (touched(ctx) && !await ctx.act.confirm('Leave without keeping these changes?')) return; ctx.ui.studio = null; close(ctx); }

  const SHAPES = [['Square', { radius: 0, cardRadius: 0, cardShape: 'plain' }, 'square'], ['Crisp', { radius: 4, cardRadius: 6, cardShape: 'plain' }, 'crisp'], ['Soft', { radius: 9, cardRadius: 12, cardShape: 'plain' }, 'soft'], ['Round', { radius: 18, cardRadius: 26, cardShape: 'plain' }, 'round'], ['Arch', { radius: 9, cardRadius: 12, cardShape: 'arch' }, 'arch']];
  const PAIRS = [['display', 'system'], ['story', 'humanist'], ['tech', 'tech'], ['pixel', 'soft'], ['soft', 'soft'], ['editorial', 'editorial'], ['geometric', 'grotesk'], ['mono', 'mono'], ['typewriter', 'humanist'], ['display', 'soft'], ['story', 'system']];
  const MATERIAL = { classic: 'Clean', minimal: 'Bare', retro: 'Desktop', terminal: 'Console', paper: 'Paper', midnight: 'Outline', pastel: 'Pillow', y2k: 'Gloss', glass: 'Glass', blueprint: 'Blueprint', brutalist: 'Block', neon: 'Neon' };
  const families = () => { const all = Object.entries(W().COVERS), own = (x) => !!x[1].own; return Object.fromEntries([...all.filter(own), ...Object.entries(W().LIVE), ...all.filter((x) => !own(x))]); };
  /** A combination nobody picked by hand, from parts that go together: the colors keep the ground they were made for, so text stays readable. */
  function shuffle(ctx) {
    step(ctx); const any = (l) => l[Math.floor(Math.random() * l.length)], live = Object.keys(W().LIVE), id = any(Object.keys(L().COLORS)), pair = any(PAIRS), still = Math.random() < 0.3, worlds = T().BUILTIN, w = still ? any(worlds) : worlds.find((t) => t.covers === any(live)) || any(worlds.filter((t) => W().LIVE[t.covers]));
    const t = { headingFont: pair[0], font: pair[1], ...any(SHAPES)[1], covers: still ? any(Object.keys(W().COVERS).filter((x) => !W().COVERS[x].own)) : any(live), names: any(T().CHOICES.names), tone: any(T().CHOICES.tone), ...(still ? {} : { colors: L().themeColors(id), paint: id }) };
    ctx.ui.studio = { themeId: w.id, tweaks: t, base: ctx.settings.themeId, patch: ctx.ui.studio && ctx.ui.studio.patch, picks: ctx.ui.studio && ctx.ui.studio.picks }; ctx.act.rerender();
  }
  /** The settings as they would be if saved now. */
  const shown = (ctx) => { const p = S().preview(ctx); return p ? p.settings : ctx.settings; };
  const now = (ctx) => S().current(ctx), wears = (ctx) => T().choices(now(ctx));

  // ---------- a whole Home as a picture: one drawing, cheap enough for a gallery of hundreds
  let emptied = 0; const stills = new Map(), posters = new Map();      // let go a while after Studio closes
  /** A small still of any packaged or living picture; `then` is called when one that had to be loaded is here. */
  function small(doc, id, paint, then) {
    if (/^live-/.test(id)) { const a = root.NexusStage && root.NexusStage.act(id, paint); return a ? root.NexusStage.thumb(a, 240, 150) : null; }
    let e = stills.get(id);
    if (!e) { e = { wait: [] }; stills.set(id, e); const img = doc.createElement('img'); img.onload = () => { const c = e.c = doc.createElement('canvas'); c.width = 240; c.height = 150; const z = Math.max(240 / img.naturalWidth, 150 / img.naturalHeight), w = img.naturalWidth * z, h = img.naturalHeight * z; c.getContext('2d').drawImage(img, (240 - w) / 2, (150 - h) / 2, w, h); e.wait.splice(0).forEach((f) => f()); }; img.onerror = () => { e.c = doc.createElement('canvas'); e.c.width = 240; e.c.height = 150; e.wait.splice(0).forEach((f) => f()); }; img.src = M().url(id, false); }
    if (!e.c) e.wait.push(then); return e.c || null;
  }
  const play = (el, on) => { if (root.NexusStage) root.NexusStage.point(el, on); for (const x of el.querySelectorAll('img')) if (x.__point) x.__point(on); };
  const queue = [], next = () => { try { queue[0](); } finally { queue.shift(); if (queue.length) setTimeout(next); } };      // one after another, so that a page of them opens at once
  function poster(ctx, theme) {
    const doc = ctx.doc, el = doc.createElement('canvas'), key = [theme.id, theme.name, JSON.stringify(theme.colors), theme.headingFont, theme.font, theme.cardRadius, theme.covers, theme.nav, theme.names, theme.cardShape, theme.tone, theme.paint].join('|'), had = posters.get(key);
    el.width = 448; el.height = 280; el.className = 'poster'; if (had) { el.getContext('2d').drawImage(had, 0, 0); return el; }
    const F = T().FONTS; if (root.NexusType) root.NexusType.need(doc, F[theme.headingFont] + F[theme.font]);
    let late = false;
    const load = () => { const gone = draw(el, doc, theme, () => { if (!late) { late = true; setTimeout(() => { late = false; load(); }, 40); } }); if (!gone) { posters.set(key, el); if (posters.size > 160) posters.delete(posters.keys().next().value); } };
    el.style.background = theme.colors.bg; queue.push(() => { load(); if (doc.fonts && doc.fonts.status === 'loading') doc.fonts.ready.then(() => { posters.delete(key); load(); }); }); if (queue.length === 1) setTimeout(next); return el;
  }
  const DUE = [['Essay draft', 'English'], ['Problem set 7', 'Algebra'], ['Cell lab report', 'Biology'], ['Reading notes', 'History'], ['Vocabulary quiz', 'Spanish'], ['Sketchbook', 'Art']], CLASSES = ['Biology', 'English', 'Algebra', 'History', 'Spanish', 'Studio art', 'Physics', 'Music'];
  const HUES = ['#5b8fc7', '#cf6f62', '#d9a441', '#5f9f86', '#9a7fc0', '#c98a5a', '#6fb0c0', '#b8708f'];
  /** Draws it, and says how many of its pictures are still on their way (`later` is called when one is here). */
  function draw(cv, doc, t, later) {
    let gone = 0;
    const g = cv.getContext('2d'), k = cv.width / 1180, H = cv.height / k, c = t.colors, ch = T().choices(t), F = T().FONTS, head = F[t.headingFont], text = F[t.font], paint = L().paintOf(t), hues = t.paint ? L().COLORS[t.paint].hues : HUES, line = L().blend(c.bg, c.text, 0.13);
    const pics = W().pictures(W().familyOf(t)).map(W().pic), first = pics.indexOf('art-' + t.id); if (first > 0) pics.unshift(pics.splice(first, 1)[0]);
    const img = (id) => { const p = small(doc, id, paint, later); if (!p) gone++; return p; }; g.setTransform(k, 0, 0, k, 0, 0); g.globalAlpha = 1;
    const box = (x, y, w, h, r, f) => { g.fillStyle = f; g.beginPath(); g.roundRect(x, y, w, h, Math.min(r, h / 2, w / 2)); g.fill(); };
    const say = (s, x, y, z, f, col, W0 = 400, al = 'left') => { g.font = `${z > 16 ? Math.min(t.headingWeight, 600) : 400} ${z}px ${f}`; g.fillStyle = col; g.textAlign = al; while (s.length > 3 && g.measureText(s).width > W0) s = s.slice(0, -2) + '…'; g.fillText(s, x, y); };
    g.fillStyle = c.bg; g.fillRect(0, 0, 1180, H);
    const b = t.background; if (b.enabled) { g.globalAlpha = b.opacity; if (b.kind === 'color') { g.fillStyle = b.color; g.fillRect(0, 0, 1180, H); } else if (b.kind === 'gradient') { const q = g.createLinearGradient(0, 0, 600, H); q.addColorStop(0, b.color); q.addColorStop(1, b.color2); g.fillStyle = q; g.fillRect(0, 0, 1180, H); } else if (b.kind === 'library' && b.media) { const p = img(b.media); if (p) g.drawImage(p, 0, 0, 1180, H); } g.globalAlpha = 1; }
    const top = ch.nav === 'top' || t.skin === 'retro', fl = ch.nav === 'float', nw = top ? 0 : ch.nav === 'wide' ? 150 : ch.nav === 'slim' ? 62 : 96;
    g.save(); g.beginPath(); if (top) g.rect(0, 0, 1180, 58); else g.roundRect(fl ? 14 : 0, fl ? 14 : 0, fl ? 70 : nw, H - (fl ? 28 : 0), fl ? Math.min(t.cardRadius, 26) : 0); g.clip(); g.fillStyle = c.sidebar; g.fillRect(0, 0, 1180, H);
    if (ch.tone === 'art') { const p = img(pics[0]); if (p) { g.globalAlpha = 0.5; if (top) g.drawImage(p, 0, 40, 240, 12, 0, 0, 1180, 58); else g.drawImage(p, 90, 0, 40, 150, 0, H * 0.35, nw, H * 0.65); g.globalAlpha = 1; } } g.restore();
    for (let i = 0; i < 7; i++) { g.globalAlpha = i ? 0.65 : 1; const col = i ? c.sidebarText : c.accent; if (top) box(150 + i * 90, 24, 52, 10, 5, col); else if (ch.nav === 'wide') { box(24, 78 + i * 46, 14, 14, 5, col); box(48, 81 + i * 46, 60 + (i * 17) % 28, 8, 4, col); } else box((fl ? 49 : nw / 2) - 10, 78 + i * 58, 20, 20, 7, col); } g.globalAlpha = 1;
    const x0 = nw + 40, y0 = top ? 104 : 58, wide = 1180 - x0 - 40; say('Tuesday, March 10', x0, y0, 29, head, c.text); say('Two things due today.', x0, y0 + 27, 16, text, c.textMuted); box(1012, y0 - 26, 128, 40, t.radius, c.accent); say('Customize', 1076, y0, 16, text, T().contrast(c.accent, '#ffffff') > 3.2 ? '#ffffff' : '#1c1a20', 120, 'center');
    let y = y0 + 62; for (let i = 0; i < 7; i++) { const u = wide / 7, h = ch.schedule === 'blocks' ? 34 : 6; g.globalAlpha = i < 2 ? 0.4 : 1; if (h > 6) { g.globalAlpha *= 0.3; box(x0 + i * u, y - 2, u - 8, h + 10, t.radius, hues[(i * 3) % 8]); g.globalAlpha = i < 2 ? 0.5 : 1; } box(x0 + i * u, y - 2, u - 8, 6, 3, i === 3 ? line : hues[(i * 3) % 8]); g.globalAlpha = 1; say(['History', 'Biology', 'English', 'Lunch', 'Algebra', 'Spanish', 'Art'][i], x0 + i * u + (h > 6 ? 8 : 0), y + 27, 15, text, i < 2 ? c.textMuted : c.text, u - 16); } y += 62;
    const side = 236, cols = nw > 100 ? 3 : 4, gap = 18, cw = (wide - side - 38 - gap * (cols - 1)) / cols, chh = cw * 0.66;
    for (let i = 0; i < cols * 2; i++) { const x = x0 + (i % cols) * (cw + gap), yy = y + Math.floor(i / cols) * (chh + 60), p = img(pics[i % pics.length]), r = Math.min(t.cardRadius * 1.1, chh / 2), up = ch.cardShape === 'arch' ? Math.min(cw / 2, chh * 0.78) : r;
      if (ch.names === 'boxed') { box(x - 1, yy - 1, cw + 2, chh + 42, r, line); box(x, yy, cw, chh + 40, r, c.surface); }
      g.save(); g.beginPath(); g.roundRect(x, yy, cw, chh, ch.names === 'boxed' ? [r, r, 0, 0] : [up, up, r, r]); g.clip(); if (p) { const z = Math.max(cw / p.width, chh / p.height); g.drawImage(p, x + (cw - p.width * z) / 2, yy + (chh - p.height * z) / 2, p.width * z, p.height * z); } else { g.fillStyle = hues[i % 8]; g.fillRect(x, yy, cw, chh); } g.restore();
      if (ch.names === 'on') { box(x + 8, yy + chh - 38, cw * 0.62, 30, Math.max(0, r - 4), c.bg); say(CLASSES[i], x + 18, yy + chh - 17, 17, head, c.text, cw * 0.5); } else say(CLASSES[i], x + (ch.names === 'boxed' ? 10 : 0), yy + chh + 25, 17, head, c.text, cw - 12); }
    const sx = 1180 - 40 - side; say('To do', sx, y + 17, 21, head, c.text); DUE.forEach(([a, b2], i) => { const yy = y + 54 + i * 52; g.strokeStyle = hues[i]; g.lineWidth = 3; g.beginPath(); if (t.skin === 'retro' || t.skin === 'terminal' || t.skin === 'brutalist') g.rect(sx + 2, yy - 8, 16, 16); else g.arc(sx + 10, yy, 8, 0, 7); g.stroke(); say(a, sx + 32, yy + 3, 16, text, c.text, side - 34); say(b2, sx + 32, yy + 21, 13, text, c.textMuted, side - 34); });
    return gone;
  }
  const seenAs = (ctx, id) => T().resolve({ ...ctx.settings, themeId: id, overrides: {} }, ctx.prefersDark);
  const posterOf = (ctx, id) => poster(ctx, seenAs(ctx, id));

  // ---------- small drawings of a choice
  const R = (x, y, w, h, r = 2, c = '') => `M${x + r} ${y}h${w - 2 * r}a${r} ${r} 0 0 1 ${r} ${r}v${h - 2 * r}a${r} ${r} 0 0 1 ${-r} ${r}h${-(w - 2 * r)}a${r} ${r} 0 0 1 ${-r} ${-r}v${-(h - 2 * r)}a${r} ${r} 0 0 1 ${r} ${-r}z${c}`;
  const grid = (cols, rows, w, h, gx, gy, x0 = 10, y0 = 7) => Array.from({ length: cols * rows }, (_, i) => R(x0 + (i % cols) * (w + gx), y0 + Math.floor(i / cols) * (h + gy), w, h, 2)).join('');
  const DIA = { square: [R(12, 8, 56, 38, 0)], crisp: [R(12, 8, 56, 38, 3)], soft: [R(12, 8, 56, 38, 8)], round: [R(12, 8, 56, 38, 17)], arch: ['M14 46V30a26 22 0 0 1 52 0v16z'], below: [R(14, 6, 52, 30, 5) + R(14, 41, 30, 5, 2)], on: [R(12, 7, 56, 40, 5), '', R(17, 33, 28, 9, 3)], boxed: [R(16, 8, 48, 26, 2) + R(18, 39, 26, 5, 2), R(12, 4, 56, 46, 5)],
    s: [grid(4, 2, 13, 11, 3, 6, 9, 10)], m: [grid(3, 2, 18, 15, 3, 6, 10, 8)], l: [grid(2, 2, 28, 19, 4, 5, 10, 6)], side: [R(8, 5, 18, 44, 3), R(31, 5, 41, 44, 3)], wide: [R(8, 5, 26, 44, 3), R(39, 5, 33, 44, 3)], slim: [R(8, 5, 9, 44, 3), R(22, 5, 50, 44, 3)], float: [R(13, 12, 10, 30, 5), R(8, 5, 64, 44, 3)], top: [R(8, 5, 64, 9, 3), R(8, 18, 64, 31, 3)], hidden: [R(11, 8, 13, 6, 2), R(8, 5, 64, 44, 3)],
    right: [R(8, 6, 40, 42, 3), R(53, 6, 19, 42, 3)], left: [R(32, 6, 40, 42, 3), R(8, 6, 19, 42, 3)], under: [R(8, 6, 64, 24, 3), R(8, 35, 64, 13, 3)], first: [R(8, 25, 64, 24, 3), R(8, 6, 64, 14, 3)], plainer: [R(8, 8, 42, 9, 2) + R(8, 21, 42, 9, 2) + R(8, 34, 42, 9, 2), R(56, 8, 16, 26, 2)], planner: [R(8, 6, 44, 42, 3), R(57, 6, 15, 12, 2) + R(57, 21, 15, 12, 2) + R(57, 36, 15, 12, 2)], line: [R(8, 12, 20, 4, 2) + R(31, 12, 20, 4, 2) + R(54, 12, 18, 4, 2), R(8, 24, 64, 24, 3)], blocks: [R(8, 7, 20, 12, 2) + R(31, 7, 20, 12, 2) + R(54, 7, 18, 12, 2), R(8, 24, 64, 24, 3)], none: ['', R(8, 8, 64, 40, 3)],
    airy: [grid(2, 2, 26, 15, 10, 10, 9, 7)], usual: [grid(2, 3, 29, 11, 4, 5, 9, 6)], tight: [grid(2, 4, 31, 10, 2, 2, 8, 5)] };
  function dia(doc, name) {
    const NS = 'http://www.w3.org/2000/svg', svg = doc.createElementNS(NS, 'svg'); svg.setAttribute('viewBox', '0 0 80 54'); svg.setAttribute('class', 'dia'); svg.setAttribute('aria-hidden', 'true'); const [on, back, cut] = DIA[name];
    for (const [d, cls] of [[back, 'h'], [on, ''], [cut, 'k']]) if (d) { const p = doc.createElementNS(NS, 'path'); p.setAttribute('d', d); if (cls) p.setAttribute('class', cls); svg.append(p); } return svg;
  }
  /** Drawings for the sheets of the background: made by the same rules as the page. */
  const swatch = (h, c, F, hues) => h('span', { class: 'mksw', style: { background: c.bg } }, h('i', { style: { background: c.sidebar } }), h('b', { style: { color: c.text, 'font-family': F } }, 'Aa'), h('u', {}, hues.map((x) => h('s', { style: { background: x } }))), h('em', { style: { background: c.accent } }));

  // ---------- what each subject offers: { key, name, sub, tags, dark, pic, on(ctx), do(ctx), fav, head }
  const pictures = (list, on, act) => list.map((e) => ({ key: e.id, fav: e.id, name: e.title, tags: `${e.category} ${e.tags || ''} ${e.collection || ''}`, group: e.set || e.collection || '', pic: (ctx) => root.NexusPicture.moving(ctx, e.id, 'mkpic', true), on: (ctx) => on(ctx, e.id), do: (ctx) => act(ctx, e.id) }));
  const art = () => [...L().CATALOG, ...M().ART, ...M().PIXEL], entries = (ids) => ids.map((id) => M().entry(id) && { ...M().entry(id), id }).filter(Boolean);
  /** Where the To do list can stand. Only it and its week move; what else the student arranged stays. */
  const ARRANGE = [['Right', 'right', 1, 0, false], ['Left', 'left', 1, 0, true], ['First', 'first', 0, 0, false], ['Below', 'under', 0, 1, false]];
  const withTodo = (s, col, end) => { const a = CFG().arrangement(s).map((c) => c.filter((x) => x !== 'todo' && x !== 'week')); a[col].splice(end ? a[col].length : a[col][0] === 'progress' ? 1 : 0, 0, 'todo', 'week'); return a; };
  const setArrange = (ctx, [, , col, end, flip]) => { const s = shown(ctx); setPatch(ctx, { dashboard: { ...CFG().arrangePatch(s, withTodo(s, col, end)), ...CFG().showPanel(s, 'todo', true), flip } }); };
  /** What the gallery has answered so far. Without a service there is none, and nothing is asked. */
  const shared = (ctx) => (ctx.service ? root.NexusViewsService.gallery(ctx, ctx.ui.make).items : []);
  const OFFERS = {
    themes: (ctx) => {
      const s = ctx.settings, own = s.customThemes, wear = (id) => ({ on: (c) => S().chosen(c) === id, do: (c) => setWorld(c, id) });
      const one = (t) => { const set = W().familyOf(t), l = L().THEMES.find((x) => x[0] === t.id); return { key: t.id, theme: t.id, name: t.name, sub: l ? l[2] : t.own ? 'Only on this computer' : families()[set].name, tags: `${l ? l[3] : ''} ${t.base} ${families()[set].name}`, dark: t.base === 'dark', group: set, pic: (c) => posterOf(c, t.id), ...wear(t.id) }; };
      if (ctx.ui.make.from === 'community') return shared(ctx).map((x) => {
        const seen = (c) => poster(c, T().resolve({ ...c.settings, themeId: x.theme.id, customThemes: [x.theme], overrides: {}, themeTweaks: {} }, c.prefersDark)), mine = { ...x.theme, about: { ...x.theme.about, by: x.by, from: x.theme.name, source: 'nexus:' + x.id, license: x.license } };
        return { key: `c:${x.at || ''}${x.id}`, head: x.head, name: x.theme.name, sub: x.by ? 'By ' + x.by : 'By a student', tags: `${x.tags} ${ctx.ui.make.q || ''}`, dark: x.theme.base === 'dark', pic: seen, on: () => false, quiet: true, do: (c) => root.NexusViewsService.theme(c, root.NexusKit.make(c.doc), x, seen(c), () => S().adopt(c, mine), c.settings.customThemes.length < T().MAX_CUSTOM ? () => tryOn(c, mine) : null) };
      });
      if (ctx.ui.make.from === 'mine') return own.map((t) => ({ ...one(t), sub: !t.about ? '' : t.about.by ? 'By ' + t.about.by : t.about.from ? 'From ' + t.about.from : '' }));
      const isLive = (x) => !!x.own || !!W().LIVE[x.covers]; return [...T().BUILTIN.filter(isLive).sort((a, b) => !!b.own - !!a.own).map(one), ...T().BUILTIN.filter((x) => !isLive(x)).map(one), { key: 'system', theme: 'system', name: 'Match my system', sub: 'Light by day, dark by night', tags: 'plain simple automatic', group: 'horizon', pic: (c) => posterOf(c, 'system'), ...wear('system') }];
    },
    colors: (ctx) => {
      const F = T().FONTS[now(ctx).headingFont], same = (a, b) => ['bg', 'accent', 'sidebar', 'text'].every((x) => !b[x] || a[x] === b[x]);
      return [...Object.entries(L().COLORS).map(([id, c]) => { const l = L().themeColors(id); return { key: 'color-' + id, fav: 'color-' + id, name: c.name, tags: c.tags, dark: !!c.dark, pic: (x) => swatch(root.NexusKit.make(x.doc).h, l, F, c.hues.slice(0, 5)), on: (x) => same(now(x).colors, l), do: (x) => setTweak(x, { colors: { ...l }, paint: id }) }; }),
        ...[...ctx.settings.palettes, ...T().PALETTES].map((p) => { const own = ctx.settings.palettes.includes(p), full = { ...now(ctx).colors, ...p.colors }; return { key: 'color-' + p.id, fav: 'color-' + p.id, name: p.name, tags: own ? 'mine yours' : p.base || '', dark: (p.base || '') === 'dark', pic: (x) => swatch(root.NexusKit.make(x.doc).h, full, F, [full.accent, full.surface2 || full.surface, full.textMuted || full.text]), on: (x) => same(now(x).colors, p.colors), do: (x) => { setTweak(x, { colors: p.colors }); const d = S().draft(x); delete d.paint; },
          bin: own ? async (x) => { if (await x.act.confirm('Delete the colors “' + p.name + '”?')) x.act.settings({ palettes: x.settings.palettes.filter((y) => y.id !== p.id) }); } : null }; })];
    },
    fonts: (ctx) => {
      const F = T().FONTS, role = ctx.ui.make.role; if (root.NexusType) root.NexusType.need(ctx.doc, Object.values(F).join());
      const show = (a, b) => (x) => { const { h } = root.NexusKit.make(x.doc); return h('span', { class: 'mktype' }, h('b', { style: { 'font-family': F[a] } }, 'Tuesday'), h('span', { style: { 'font-family': F[b] } }, 'Chapter 12 reading notes')); };
      const each = Object.entries(T().FONT_NAMES).map(([id, name]) => ({ key: 'font-' + id, name, pic: show(id, id), on: (x) => { const t = now(x); return role === 'head' ? t.headingFont === id : role === 'text' ? t.font === id : t.headingFont === id && t.font === id; }, do: (x) => setTweak(x, role === 'head' ? { headingFont: id } : role === 'text' ? { font: id } : { headingFont: id, font: id }) }));
      return role ? each : [...PAIRS.filter(([a, b]) => a !== b).map(([a, b], i) => ({ head: i ? '' : 'Pairs', key: a + '-' + b, name: T().FONT_NAMES[a], sub: 'with ' + T().FONT_NAMES[b], pic: show(a, b), on: (x) => now(x).headingFont === a && now(x).font === b, do: (x) => setTweak(x, { headingFont: a, font: b }) })), ...each.map((e, i) => ({ ...e, head: i ? '' : 'One for everything' }))];
    },
    covers: (ctx) => {
      const m = ctx.ui.make;
      if (!m.course) return Object.entries(families()).map(([id, f]) => ({ key: 'set-' + id, name: f.name, sub: f.art.length + ' pictures', tags: f.art.join(' '), pic: (x) => { const { h } = root.NexusKit.make(x.doc); return h('span', { class: 'mktrio' }, f.art.slice(0, 3).map((n, i) => { const p = root.NexusPicture.moving(x, W().pic(n), 'mkpic', true); if (i) { p.__point = null; if (p.dataset.live) p.dataset.still = ''; } return p; })); }, on: (x) => shown(x).dashboard.defaultArt !== 'lines' && W().familyOf(now(x)) === id, do: (x) => { if (shown(x).dashboard.defaultArt === 'lines') setPatch(x, { dashboard: { defaultArt: '' } }); setTweak(x, { covers: id }); for (const c of ownCovers(x)) setPick(x, c.id, ''); } }));
      const c = ctx.courseViews.find((x) => x.id === m.course), worn = (x) => coverNow(x, x.courseViews.find((y) => y.id === m.course) || {});
      const mine = m.own.map((p) => ({ key: 'asset:' + p.id, name: p.name || 'Your picture', tags: 'mine yours upload', pic: (x) => { const i = x.doc.createElement('img'); i.alt = ''; i.className = 'mkpic'; i.src = p.url; return i; }, on: (x) => worn(x) === 'asset:' + p.id, do: (x) => setPick(x, c.id, 'asset:' + p.id) }));
      if (m.chip.covers === 'own') return mine;
      const ways = Object.keys(M().COLORWAYS), list = m.chip.covers === 'recent' ? entries(ctx.settings.media.recent) : m.chip.covers === 'fav' ? entries(ctx.settings.media.favorites) : m.chip.covers === 'pattern' ? M().CATALOG : [...art(), ...M().CATALOG.filter((e) => e.colorway === ways[0])];
      return [{ key: 'theme', name: 'From the theme', sub: 'Changes with it', pic: (x) => { const id = W().wear(now(x), x.courseViews.map((v) => v.id), x.courseViews.map((v) => v.coverRef || '').filter((r) => /^lib:(art|live|own)-/.test(r)).map((r) => r.slice(4)))[m.course]; return root.NexusPicture.moving(x, id, 'mkpic', true); }, on: (x) => !worn(x), do: (x) => setPick(x, m.course, ''), tags: 'default' }, ...(m.chip.covers ? [] : mine), ...pictures(list, (x, id) => worn(x) === id, (x, id) => setPick(x, c.id, id))];
    },
    backgrounds: (ctx) => {
      const { h } = root.NexusKit.make(ctx.doc), b0 = (x) => now(x).background, off = (x) => !b0(x).enabled;
      const plain = T().TEXTURES.map((t) => ({ key: 'paper-' + t, group: 'plain', name: t === 'none' ? 'Plain' : t[0].toUpperCase() + t.slice(1), tags: 'simple paper', pic: (x) => { const th = { ...now(x), texture: t, background: { ...now(x).background, enabled: false } }, el = h('span', { class: 'nx mksheet' }); root.NexusStyles.themeElement(el, th); return el; }, on: (x) => off(x) && now(x).texture === t, do: (x) => { setTweak(x, { texture: t, background: { enabled: false } }); } }));
      const kind = (id, name, pic, more) => ({ key: 'bg-' + id, group: 'plain', name, tags: 'simple', pic, on: (x) => !off(x) && b0(x).kind === id, do: (x) => setTweak(x, { background: { enabled: true, kind: id, ...more } }) });
      return [...plain, kind('gradient', 'Two colors', (x) => h('span', { class: 'mksheet', style: { background: `linear-gradient(${b0(x).angle}deg,${b0(x).color},${b0(x).color2})` } }), { opacity: 1 }), kind('color', 'One color', (x) => h('span', { class: 'mksheet', style: { background: b0(x).color } }), { opacity: 1 }),
        ...(ctx.background ? [kind('picture', 'Your picture', (x) => h('span', { class: 'mksheet', style: { background: `url("${x.background}") center/cover` } }), {})] : []),
        ...pictures(ctx.ui.make.chip.backgrounds === 'fav' ? entries(ctx.settings.media.favorites) : art(), (x, id) => !off(x) && b0(x).kind === 'library' && b0(x).media === id, (x, id) => { const was = b0(x); setTweak(x, { background: { enabled: true, kind: 'library', media: id, animate: true, opacity: was.enabled && was.kind === 'library' ? was.opacity : now(x).base === 'dark' ? 0.3 : 0.2 } }); })];
    },
    cards: () => {
      const names = [['below', 'Below'], ['on', 'On the cover'], ['boxed', 'In a card']], sizes = [['s', 'Small', 200, 112], ['m', 'Medium', 250, 132], ['l', 'Large', 330, 184]];
      return [...SHAPES.map(([name, v, d], i) => ({ head: i ? '' : 'Shape', key: 'shape-' + d, name, pic: (x) => dia(x.doc, d), on: (x) => now(x).radius === v.radius && now(x).cardRadius === v.cardRadius && wears(x).cardShape === v.cardShape, do: (x) => setTweak(x, v) })),
        ...names.map(([id, name], i) => ({ head: i ? '' : 'Course name', key: 'name-' + id, name, pic: (x) => dia(x.doc, id), on: (x) => wears(x).names === id, do: (x) => setTweak(x, { names: id }) })),
        ...sizes.map(([id, name, w, tall], i) => ({ head: i ? '' : 'Size', key: 'size-' + id, name, pic: (x) => dia(x.doc, id), on: (x) => now(x).cardMin === w && shown(x).dashboard.coverHeight === tall, do: (x) => { setTweak(x, { cardMin: w }); setPatch(x, { dashboard: { coverHeight: tall } }); } })),
        ...Object.entries(MATERIAL).map(([id, name], i) => ({ head: i ? '' : 'Material', key: 'skin-' + id, name, pic: (x) => { const { h } = root.NexusKit.make(x.doc), el = h('span', { class: 'nx mkmat' }, h('span', { class: 'card' }, h('b', {}, 'Aa'), h('span', { class: 'btn primary' }, 'Go'), h('span', { class: 'btn' }, 'No'))); root.NexusStyles.themeElement(el, { ...now(x), skin: id, names: '', nav: '' }); return el; }, on: (x) => now(x).skin === id, do: (x) => setTweak(x, { skin: id }) }))];
    },
    nav: () => {
      const style = [['side', 'Sidebar'], ['wide', 'Wide'], ['slim', 'Icons only'], ['float', 'Floating'], ['top', 'Top bar'], ['hidden', 'Hidden']], on = (x) => { const l = shown(x).nav.layout; return l === 'hidden' ? 'hidden' : l === 'compact' ? 'slim' : wears(x).nav; };
      return [...style.map(([id, name], i) => ({ head: i ? '' : 'Style', key: 'nav-' + id, name, pic: (x) => dia(x.doc, id), on: (x) => on(x) === id, do: (x) => { setPatch(x, { nav: { layout: id === 'hidden' ? 'hidden' : 'full' } }); if (id !== 'hidden') setTweak(x, { nav: id }); } })),
        ...[['quiet', 'Color'], ['art', 'Artwork']].map(([id, name], i) => ({ head: i ? '' : 'Fill', key: 'tone-' + id, name, pic: (x) => { const { h } = root.NexusKit.make(x.doc); return id === 'art' ? root.NexusPicture.moving(x, W().pic(W().pictures(W().familyOf(now(x)))[0]), 'mkpic', true) : h('span', { class: 'mksheet', style: { background: now(x).colors.sidebar } }); }, on: (x) => wears(x).tone === id, do: (x) => setTweak(x, { tone: id }) }))];
    },
    layout: () => {
      const day = (x) => (shown(x).dashboard.showPeriod ? wears(x).schedule : 'none');
      return [...[['recommended', 'Recommended', 'right'], ['simple', 'Simple', 'plainer'], ['planner', 'Planner', 'planner']].map(([id, name, d], i) => ({ head: i ? '' : 'Start from', key: 'home-' + id, name, pic: (x) => dia(x.doc, d), on: (x) => CFG().homeNow(shown(x)) === id, do: (x) => setPatch(x, { dashboard: CFG().homePatch(shown(x), id) }) })),
        ...ARRANGE.map((a, i) => ({ head: i ? '' : 'To-do list', key: 'at-' + a[1], name: a[0], pic: (x) => dia(x.doc, a[1]), on: (x) => { const s = shown(x); return CFG().shows(s, 'todo') && !!s.dashboard.flip === a[4] && JSON.stringify(CFG().arrangement(s)) === JSON.stringify(withTodo(s, a[2], a[3])); }, do: (x) => setArrange(x, a) })),
        ...[['line', 'Lines'], ['blocks', 'Blocks'], ['none', 'Hidden']].map(([id, name], i) => ({ head: i ? '' : 'Today’s schedule', key: 'day-' + id, name, pic: (x) => dia(x.doc, id), on: (x) => day(x) === id, do: (x) => { setPatch(x, { dashboard: { showPeriod: id !== 'none' } }); if (id !== 'none') setTweak(x, { schedule: id }); } })),
        ...[['compact', 'Tight', 'tight'], ['comfortable', 'Standard', 'usual'], ['spacious', 'Airy', 'airy']].map(([id, name, d], i) => ({ head: i ? '' : 'Spacing', key: 'air-' + id, name, pic: (x) => dia(x.doc, d), on: (x) => now(x).density === id, do: (x) => setTweak(x, { density: id }) }))];
    },
    motion: () => [],
  };

  // ---------- the fine controls beside the pictures
  const seg = (k, label, items, on, pick) => k.h('div', { class: 'mkrow' }, k.h('span', { class: 'mklabel' }, label), k.h('div', { class: 'seg', role: 'group', 'aria-label': label }, items.map(([v, t]) => k.chip(t, on === v, () => pick(v)))));
  const sw = (k, label, on, pick) => k.h('label', { class: 'mkrow mkswitch' }, k.h('span', { class: 'mklabel' }, label), k.h('input', { type: 'checkbox', class: 'switch', checked: on, on: { change: (e) => pick(e.target.checked) } }));
  const num = (ctx, k, t) => (key, show) => S().slider(ctx, k, T().NUMBERS[key][3], key, t[key], T().NUMBERS[key], show);
  const px = (v) => v + ' px', pc = (v) => Math.round(v * 100) + '%';
  /** A slider of something that is not part of a theme. It moves the page while it is dragged and is one step back. */
  const slide = (ctx, k, label, value, lo, hi, by, to, css) => { const { h } = k, out = h('span', { class: 'small muted' }, px(value)); return h('label', { class: 'field sl' }, h('span', {}, label), h('input', { type: 'range', min: lo, max: hi, step: by, value, 'aria-label': label, on: { input: (e) => { out.textContent = px(+e.target.value); for (const x of e.target.closest('.nx').querySelectorAll('.ccard .cover')) x.style.setProperty(css, e.target.value + 'px'); }, change: (e) => patch(ctx, to(+e.target.value)) } }), out); };
  /** What the student changed on this theme, each with its own way back. */
  const NAMES = { background: 'Background', texture: 'Paper', font: 'Text font', headingFont: 'Heading font', density: 'Spacing', skin: 'Material', covers: 'Covers', names: 'Course name', cardShape: 'Card shape', nav: 'Side bar style', tone: 'Side bar fill', schedule: 'Schedule lines' };
  function changed(ctx) {
    const st = ctx.ui.studio, d = (st && st.tweaks) || ctx.settings.themeTweaks[S().targetId(ctx)] || {}, colors = Object.keys(d.colors || {}), list = [];
    if (colors.length > 3) list.push(['Colors', [...colors.map((c) => 'colors.' + c), 'paint']]); else for (const c of colors) list.push([S().COLOR_NAMES[c] || c, ['colors.' + c]]);
    for (const key of Object.keys(d)) if (key !== 'colors' && key !== 'paint') list.push([NAMES[key] || (T().NUMBERS[key] || [])[3] || key, [key]]);
    return list;
  }
  function changes(ctx, k) {
    const list = changed(ctx), back = (keys) => S().reset(ctx, keys);
    if (!list.length) return null;
    return S().section(ctx, k, 'changes', `Your changes to ${now(ctx).name} (${list.length})`, [k.h('div', { class: 'chips' }, list.map(([name, keys]) => k.h('button', { type: 'button', class: 'chip', title: 'Back to the theme’s own', 'aria-label': 'Undo: ' + name, on: { click: () => back(keys) } }, name, k.ico('close', 12)))), k.btn('Undo all of them', () => { step(ctx); S().state(ctx).tweaks = {}; ctx.act.rerender(); }, { kind: 'quiet flush' })]);
  }
  const KEEP_NAMES = { colors: 'Colors', fonts: 'Fonts', covers: 'Covers', background: 'Background', cards: 'Card shape and material', nav: 'Side bar', spacing: 'Spacing' };
  const keeping = (ctx, k) => S().section(ctx, k, 'keep', 'Keep when I change theme' + (ctx.settings.keep.length ? ` (${ctx.settings.keep.length})` : ''), [k.h('p', { class: 'small muted' }, 'Covers you picked for a course always stay, and so does your Home layout.'), ...Object.entries(KEEP_NAMES).map(([id, name]) => sw(k, name, ctx.settings.keep.includes(id), (v) => ctx.act.settings({ keep: v ? [...ctx.settings.keep, id] : ctx.settings.keep.filter((x) => x !== id) })))]);
  /** The looks before this one. Choosing one is a change like any other: seen first, kept with Done. */
  function before(ctx, k) {
    const all = T().allThemes(ctx.settings.customThemes), list = ctx.settings.looks.map((l) => [l, l.themeId === 'system' ? 'Match my system' : (all.find((t) => t.id === l.themeId) || {}).name]).filter((x) => x[1]);
    return list.length ? S().section(ctx, k, 'before', 'Earlier looks', k.h('div', { class: 'mkpast' }, list.map(([l, name]) => k.btn([k.h('span', {}, name), k.h('span', { class: 'small muted' }, new Date(l.at).toLocaleDateString(undefined, { month: 'short', day: 'numeric' }) + ', ' + new Date(l.at).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }))], () => { step(ctx); ctx.ui.studio = { themeId: l.themeId, tweaks: copy(l.tweaks), base: ctx.settings.themeId, patch: copy({ dashboard: l.dashboard, nav: l.nav }) }; ctx.act.rerender(); }, { kind: 'quiet' })))) : null;
  }
  const FINE = {
    themes: (ctx, k, t) => [k.h('h3', {}, 'Your look'), S().mineBody(ctx, k, t), changes(ctx, k), keeping(ctx, k), before(ctx, k), k.btn('Back to the standard look', () => { step(ctx); ctx.ui.studio = { themeId: 'system', tweaks: {}, base: ctx.settings.themeId, patch: (ctx.ui.studio || {}).patch, picks: (ctx.ui.studio || {}).picks }; ctx.act.rerender(); }, { kind: 'quiet flush' })],
    colors: (ctx, k, t) => {
      const { h, btn } = k, name = h('input', { type: 'text', maxlength: 40, placeholder: 'Name', 'aria-label': 'Name for these colors' });
      return [h('h3', {}, 'Your own'), ['bg', 'sidebar', 'topBar', 'accent', 'text', 'surface', 'sidebarText'].map((c) => S().colorRow(ctx, k, t, c)), S().section(ctx, k, 'more', 'Every other color', ['surface2', 'textMuted', 'border', 'navActive', 'link', 'positive', 'warning', 'danger'].map((c) => S().colorRow(ctx, k, t, c))),
        T().warnings(t).map((w) => h('p', { class: 'notice small', role: 'status' }, w)), h('div', { class: 'row' }, name, btn('Save these colors', () => { const p = { id: U.uid('pal'), name: name.value.trim() || 'My colors', colors: t.colors }; ctx.act.settings({ palettes: [...ctx.settings.palettes, p] }); }))];
    },
    fonts: (ctx, k, t) => { const n = num(ctx, k, t); return [k.h('h3', {}, 'Size and weight'), n('fontScale', pc), n('headingWeight'), n('bodyWeight'), n('tracking', (v) => v.toFixed(3)), seg(k, 'Under the date', [['friendly', 'A sentence'], ['plain', 'Numbers']], shown(ctx).voice, (v) => patch(ctx, { voice: v }))]; },
    covers: (ctx, k) => {
      const { h, btn } = k, m = ctx.ui.make, s = shown(ctx), c = ctx.courseViews.find((x) => x.id === m.course), d = s.dashboard;
      if (c) return [h('h3', {}, c.name), h('p', { class: 'small muted' }, 'Use your own picture or GIF, paste a link, or move and brighten the picture that is there.'), btn([k.ico('camera', 16), 'Upload or adjust'], () => root.NexusViewsCover.open(ctx, c)), h('p', { class: 'small muted' }, 'Color, icon and name of a course are in its ⋯ menu.')];
      return [h('h3', {}, 'All covers'), slide(ctx, k, 'Height', d.coverHeight, 60, 320, 4, (v) => ({ dashboard: { coverHeight: v } }), '--nx-cover-h'), sw(k, 'Plain color covers instead', d.defaultArt === 'lines', (v) => patch(ctx, { dashboard: { defaultArt: v ? 'lines' : '' } })), h('p', { class: 'small muted' }, 'Choose a class above to change only that one.')];
    },
    backgrounds: (ctx, k, t) => [k.h('h3', {}, 'Background'), S().backgroundBody(ctx, k, t, true)],
    cards: (ctx, k, t) => {
      const n = num(ctx, k, t), s = shown(ctx), d = s.dashboard;
      return [k.h('h3', {}, 'Details'), seg(k, 'Cards show', [['next', 'Next thing'], ['tasks', 'Checklist'], ['none', 'Name only']], d.cardDetail, (v) => patch(ctx, { dashboard: { cardDetail: v } })),
        s.features.grades ? sw(k, 'Grades on cards', s.grades.cards, (v) => patch(ctx, { grades: { cards: v } })) : null, sw(k, 'Course codes', d.showCodes, (v) => patch(ctx, { dashboard: { showCodes: v } })),
        n('cardMin', px), n('cardRadius', px), n('radius', px), n('borderWidth', px), n('shadow', (v) => ['None', 'Soft', 'Medium', 'Strong'][v]), n('surfaceAlpha', pc), n('blur', px), n('control', pc)];
    },
    nav: (ctx, k, t) => { const s = shown(ctx), n = num(ctx, k, t); const set = (p) => patch(ctx, p); return [k.h('h3', {}, 'In the bar'), P().navList(k, s, set), P().navOptions(k, s, set), n('navWidth', px), k.h('h3', {}, 'On Schoology’s own pages'), seg(k, 'Look', CFG().MODES.map((v) => [v, CFG().MODE_INFO[v][0]]), s.mode, (v) => patch(ctx, { mode: v })), seg(k, 'Page size', [0.9, 1, 1.1, 1.2].map((z) => [z, pc(z)]), s.page.zoom, (v) => patch(ctx, { page: { zoom: v } })), sw(k, 'Rounded corners', s.page.rounded, (v) => patch(ctx, { page: { rounded: v } })), sw(k, 'School logo', s.page.schoolLogo, (v) => patch(ctx, { page: { schoolLogo: v } })), sw(k, 'School’s own colors on the top bar', s.page.schoolBar, (v) => patch(ctx, { page: { schoolBar: v } }))]; },
    layout: (ctx, k, t) => {
      const { h } = k, s = shown(ctx), d = s.dashboard, n = num(ctx, k, t), m = ctx.ui.make, set = (p) => patch(ctx, p), pick = (id) => { m.part = id; ctx.act.rerender(); }, more = { tweak: (v) => tweak(ctx, v), theme: t, goTo: (id) => goTab(ctx, id) }, top = m.part === 'head';
      return [h('h3', {}, 'What stands where'), h('div', { class: 'ptlist' }, h('div', { class: 'ptrow' + (top ? ' open' : '') }, h('div', { class: 'ptline' }, h('button', { type: 'button', class: 'ptname', 'aria-expanded': String(top), on: { click: () => pick(top ? '' : 'head') } }, k.ico('home', 16), h('span', {}, 'Date, sentence and buttons'))), top ? h('div', { class: 'ptopts' }, P().options(k, 'head', s, set)) : null)),
        P().homeList(k, s, set, { open: m.part, onOpen: pick, ...more }), h('p', { class: 'small muted' }, 'You can also press a part on the page, or drag it.'), seg(k, 'Side column', [['narrow', 'Narrow'], ['normal', 'Standard'], ['wide', 'Wide']], d.side, (v) => patch(ctx, { dashboard: { side: v } })), n('contentWidth', px)];
    },
    motion: (ctx, k) => { const i = shown(ctx).images; return [k.h('h3', {}, 'Animated artwork'), seg(k, 'Plays', [['system', 'Always'], ['hover', 'Under the pointer'], ['never', 'Paused']], i.animate === 'always' ? 'system' : i.animate, (v) => patch(ctx, { images: { animate: v === 'system' && root.NexusStage && root.NexusStage.reduced() ? 'always' : v } })), seg(k, 'Speed', [[0.5, 'Slow'], [1, 'Normal'], [1.6, 'Lively']], i.speed, (v) => patch(ctx, { images: { speed: v } })), k.h('p', { class: 'small muted' }, root.NexusStage && root.NexusStage.reduced() && i.animate === 'system' ? 'Reduced motion is on for your computer, so the pictures are paused. “Always” plays them anyway.' : 'Pictures only move when you can see them. The pause button on Home stops them too.')]; },
  };

  // ---------- the tools
  const PLAIN = [['', 'All'], ['fav', 'Favorites'], ['light', 'Light'], ['dark', 'Dark']], sets = () => Object.entries(families()).map(([id, f]) => [id, f.name]);
  const CHIPS = { themes: (m) => (m.from === 'community' ? PLAIN.filter((x) => x[0] !== 'fav') : PLAIN), colors: () => PLAIN, covers: (m) => (m.course ? [['', 'All'], ['fav', 'Favorites'], ['own', 'Yours'], ['recent', 'Recent'], ['pattern', 'Patterns']] : null), backgrounds: () => [['', 'All'], ['fav', 'Favorites'], ['plain', 'Simple']] };
  /** The collections stand in a list of their own: a row of a dozen names runs off the edge of any window. */
  const SETS = { themes: (m) => m.from === 'nexus', covers: (m) => !!m.course, backgrounds: () => true };
  const LOVES = { themes: 'themes', colors: 'favorites', covers: 'favorites', backgrounds: 'favorites' };
  const loved = (ctx, o) => (o.theme ? ctx.settings.media.themes.includes(o.theme) : !!o.fav && ctx.settings.media.favorites.includes(o.fav));
  function love(ctx, o, b) {
    const key = o.theme ? 'themes' : 'favorites', id = o.theme || o.fav, l = ctx.settings.media[key], on = l.includes(id); ctx.settings.media = { ...ctx.settings.media, [key]: on ? l.filter((x) => x !== id) : [id, ...l] };
    b.setAttribute('aria-pressed', String(!on)); b.setAttribute('aria-label', (on ? 'Add to favorites: ' : 'Remove from favorites: ') + o.name); ctx.act.settings({ media: { ...ctx.settings.media } });
  }
  const inFamily = (o, id) => o.group === id || (W().COVERS[id] ? W().COVERS[id].art.includes(o.key.replace(/^art-/, '')) : false);
  function list(ctx) {
    const m = ctx.ui.make, chip = m.chip[m.tab] || '', words = m.q.toLowerCase().split(/\s+/).filter(Boolean);
    return OFFERS[m.tab](ctx).filter((o) => { const all = `${o.name} ${o.sub || ''} ${o.tags || ''}`.toLowerCase(); if (!words.every((w) => all.includes(w))) return false;
      if (!chip || !CHIPS[m.tab] || ['recent', 'pattern', 'own'].includes(chip)) return true; if (chip === 'fav') return loved(ctx, o); if (chip === 'light') return !o.dark; if (chip === 'dark') return !!o.dark; return inFamily(o, chip); });
  }
  function panel(ctx, k) {
    const m = ctx.ui.make; if (!m) return null; if (!m.past) Object.assign(m, fresh(m.tab), m); m.ctx = ctx; if (!m.back && ctx.act.here) m.back = ctx.act.here();
    if (!m.el) { build(ctx, k, m); if (ctx.act.pictures) ctx.act.pictures().then((l) => { m.own = l; if (l.length && ctx.ui.make === m && m.tab === 'covers') C(m).act.rerender(); }).catch(() => {}); }
    refresh(ctx, k, m); return m.el;
  }

  // ---------- the stage: the page as it would be, every screen of it, beside the tools, or above them where there is no room beside
  const HINT = 'Press any part of your page to change it', VIEWS = [['home', 'Home'], ['courses', 'Courses'], ['assignments', 'Assignments'], ['calendar', 'Calendar'], ['grades', 'Grades']];
  function big(ctx, k) {
    const m = ctx.ui.make; if (!m || ctx.restricted) return null;
    if (!m.stage) { const page = k.h('div', { class: 'nx stgpage making' }); m.stage = { page, el: k.h('div', { class: 'stg', role: 'region', 'aria-label': 'Your page' }, page) }; }
    return m.stage;
  }
  /** What the tools of Studio wear: plain Nexus, light or dark as chosen, or as the page beside them is. The ground decides, not what the theme calls itself: its colors may have been changed. */
  const isDark = (theme) => { const m = /^#([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})/i.exec(theme.colors.bg); return m ? m.slice(1).reduce((n, x, i) => n + parseInt(x, 16) * [0.299, 0.587, 0.114][i], 0) < 128 : theme.base === 'dark'; };
  const neutral = (ctx, theme) => { const want = ctx.settings.studioLook, dark = want === 'auto' ? isDark(theme) : want === 'dark'; return T().resolve({ ...ctx.settings, themeId: dark ? 'nexus-dark' : 'nexus-light', themeTweaks: {}, overrides: {} }, dark); };
  const LOOKS = [['auto', 'Match theme'], ['light', 'Light'], ['dark', 'Dark']];
  function stage({ page }, kids) { const y = page.scrollTop, x = page.scrollLeft; U.setChildren(page, kids); page.scrollTop = y; page.scrollLeft = x; }
  /** Schoology's own bar over the page, in the colors it will have. A drawing of it: the real one belongs to the school's page and is covered here. */
  function schoolBar(k, settings, page) {
    if (settings.mode !== 'redesigned' || settings.page.schoolBar) return page; const { h } = k;
    return h('div', { class: 'stgmain' }, h('div', { class: 'stgbar' }, ['Courses', 'Groups', 'Resources', 'Grades'].map((x) => h('span', {}, x)), h('i', {}), ['search', 'courses', 'calendar', 'mail', 'bell'].map((x) => k.ico(x, 20)), h('b', {})), page);
  }
  /** On Schoology's page the bar is not part of this screen, so the stage draws it, from the same drawing. */
  function beside(ctx, k, theme, settings, page, view) {
    const main = schoolBar(k, settings, page);
    const l = settings.nav.layout, n = T().choices(theme).nav, layout = l !== 'full' ? l : n === 'slim' ? 'compact' : n === 'side' ? 'full' : n; if (layout === 'hidden') return main;
    const { h } = k, sign = (icon, name) => h('button', { type: 'button', class: 'ritem' }, k.ico(icon, 22), h('span', {}, name));
    return h('div', { class: 'stgcols ' + layout }, root.NexusKit.rail(k, { ...ctx, settings }, { layout, cur: view, more: false, onMore: () => {}, go: () => {}, href: () => '#', course: () => '#', art: T().choices(theme).tone === 'art' ? root.NexusPicture.behind(ctx, theme) : null, foot: [sign('brush', 'Customize'), sign('settings', 'Settings'), sign('chat', 'Feedback')] }), main);
  }
  function fit(m, W0) {
    const w = W0.innerWidth, H = W0.innerHeight, stacked = w < 700, slim = w < 1000, col = Math.round(slim ? Math.max(270, Math.min(340, w * 0.4)) : Math.max(352, Math.min(460, w * 0.3))), left = stacked ? 0 : (slim ? 54 : 144) + col, gap = slim ? 12 : 20, { el, page } = m.stage;
    const wide = w - left - 2 * gap, tall = stacked ? Math.round(H * 0.38) : H - 104, pw = Math.max(w, stacked ? 900 : 0), z = m.actual ? 1 : wide / pw;      // under 900 px the page itself would fold into its phone shape
    m.el.classList.toggle('slim', slim && !stacked); m.el.classList.toggle('stacked', stacked); m.el.style.setProperty('--col', col + 'px'); m.el.style.setProperty('--stage', tall + 24 + 'px');
    Object.assign(el.style, { left: left + gap + 'px', top: stacked ? '64px' : '68px', width: wide + 'px', height: tall + 'px' }); Object.assign(page.style, { width: pw + 'px', height: Math.round(tall / z) + 'px', transform: z === 1 ? 'none' : `scale(${z})` }); page.style.setProperty('--stgh', Math.round(tall / z) + 'px'); el.classList.toggle('actual', !!m.actual);
  }
  const C = (m) => m.ctx;
  function build(ctx, k, m) {
    const { h, btn, ico } = k, W0 = ctx.doc.defaultView;
    m.size = () => { if (m.stage && m.el.isConnected && !m.el.classList.contains('bye')) { fit(m, W0); if (root.NexusStage) root.NexusStage.front(null); } };
    m.undo = btn(ico('undo', 16), () => travel(C(m), 'past', 'next'), { kind: 'quiet icon', aria: 'Undo', title: 'Undo' }); m.redo = btn(ico('undo', 16), () => travel(C(m), 'next', 'past'), { kind: 'quiet icon flip', aria: 'Redo', title: 'Redo' });
    m.tabs = h('div', { class: 'mktabs', role: 'tablist', 'aria-label': 'What to change' }, TABS.map(([id, name, sign]) => h('button', { type: 'button', role: 'tab', class: id === 'layout' ? 'mkbreak' : '', 'data-tab': id, title: name, 'aria-label': name, on: { click: () => goTab(C(m), id) } }, ico(sign, 17), h('span', {}, name))));
    m.bar = h('span', { class: 'mkbar' });
    m.onresize = () => { clearTimeout(m.later); m.later = setTimeout(() => { if (m.el.isConnected) C(m).act.rerender(); else W0.removeEventListener('resize', m.onresize); }, 120); }; W0.addEventListener('resize', m.onresize);
    m.tools = h('div', { class: 'mktools' }); m.cards = h('div', { class: 'mkcards', role: 'tabpanel' }); m.fine = h('div', { class: 'mkset' });
    m.el = h('aside', { class: 'mk full', role: 'region', 'aria-label': 'Studio', on: { keydown: (e) => {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'z' && !/^(text|number|search)$/.test(e.target.type || '')) { e.preventDefault(); travel(C(m), ...(e.shiftKey ? ['next', 'past'] : ['past', 'next'])); }
      if (e.key === 'Escape') { e.stopPropagation(); leave(C(m)); }
      if (/^Arrow(Left|Right)$/.test(e.key) && e.target.getAttribute('role') === 'tab') { const i = TABS.findIndex((x) => x[0] === m.tab), n = TABS[(i + (e.key === 'ArrowRight' ? 1 : TABS.length - 1)) % TABS.length][0]; goTab(C(m), n); m.tabs.querySelector(`[data-tab=${n}]`).focus(); } } } },
    h('div', { class: 'mkhead' }, m.tabs, h('span', { class: 'mkhint' }, HINT), h('span', { class: 'acts' }, h('b', { class: 'mktitle' }, 'Studio'), m.bar, m.undo, m.redo, btn('Cancel', () => leave(C(m)), { kind: 'quiet' }), btn('Done', () => save(C(m)), { kind: 'primary' }))), m.tools, h('div', { class: 'mkmain' }, m.cards, m.fine));
  }
  /** The bar over the stage: which screen stands on it, how large, and the page as it is kept. */
  function overStage(ctx, k, m) {
    const { h, chip } = k, again = () => ctx.act.rerender(), can = root.NexusKit.visibleNav(ctx.settings.features).map((n) => n[0]);
    const view = (ctx.doc.defaultView && root.NexusKit.parseHash(ctx.doc.defaultView.location.hash) || {}).view || m.view || 'home';
    U.setChildren(m.bar, h('select', { 'aria-label': 'Studio’s own look', title: 'Studio’s own look', on: { change: (e) => { ctx.settings.studioLook = e.target.value; ctx.act.settings({ studioLook: e.target.value }); again(); } } }, LOOKS.map(([id, name]) => h('option', { value: id, selected: id === ctx.settings.studioLook }, id === 'auto' ? 'Studio: match theme' : 'Studio: ' + name.toLowerCase()))), h('select', { 'aria-label': 'Which screen to look at', on: { change: (e) => { m.view = e.target.value; C(m).act.go(e.target.value, {}); } } }, VIEWS.filter((v) => can.includes(v[0])).map(([id, name]) => h('option', { value: id, selected: id === view }, name))),
      h('div', { class: 'seg mksize', role: 'group', 'aria-label': 'Size of the page' }, chip('Whole page', !m.actual, () => { m.actual = false; again(); }), chip('Actual size', !!m.actual, () => { m.actual = true; again(); })),
      h('div', { class: 'seg', role: 'group', 'aria-label': 'Compare' }, chip('Before', !!m.before, () => { m.before = true; again(); }), chip('After', !m.before, () => { m.before = false; again(); })));
  }
  function goTab(ctx, id, course, part) { const m = ctx.ui.make; m.before = false; if (part !== undefined) m.part = part; if (m.tab !== id) m.q = ''; m.tab = id; if (course !== undefined) m.course = course; m.n = 24; ctx.act.rerender(); }
  function refresh(ctx, k, m) {
    Promise.resolve().then(() => m.size()); overStage(ctx, k, m); m.undo.disabled = !m.past.length; m.redo.disabled = !m.next.length;
    for (const b of m.tabs.children) { const on = b.dataset.tab === m.tab; b.setAttribute('aria-selected', String(on)); b.tabIndex = on ? 0 : -1; }
    const t = now(ctx), key = [m.tab, m.from, m.course, m.role, m.chip[m.tab], m.tab === 'themes' ? m.look + '/' + changed(ctx).length : '', ctx.settings.customThemes.map((x) => x.id + x.name).join(), ctx.settings.palettes.length, ctx.background ? ctx.background.length : 0, m.tab === 'covers' ? [t.covers, m.own.length, classes(ctx).map((c) => coverNow(ctx, c) ? 1 : c.coverRef ? 2 : 0).join('')].join() : '', m.chip[m.tab] === 'fav' ? ctx.settings.media.favorites.length + ctx.settings.media.themes.length : ''].join('|');
    m.el.classList.toggle('nolook', m.tab === 'themes' && !m.look);
    if (key !== m.key) { const y = m.was === m.tab + m.from + m.chip[m.tab] ? m.cards.scrollTop : 0; m.was = m.tab + m.from + m.chip[m.tab]; m.key = key; m.el.dataset.tab = m.tab; tools(ctx, k, m); cards(ctx, k, m); m.cards.scrollTop = y; } else { const tone = [t.colors.bg, t.colors.accent, t.colors.sidebar, t.headingFont, t.covers, t.paint, t.texture].join(); if (tone !== m.tone && ['backgrounds', 'cards', 'nav', 'covers', 'fonts'].includes(m.tab) && !m.held) { const y = m.cards.scrollTop; cards(ctx, k, m); m.cards.scrollTop = y; } m.tone = tone; }
    for (const [o, b] of m.shown) b.setAttribute('aria-pressed', String(!!o.on(ctx)));
    if (!m.held) { const y = m.fine.scrollTop, all = () => [...m.fine.querySelectorAll('button,input,select,summary')], a = (m.el.getRootNode() || ctx.doc).activeElement, at = a && m.fine.contains(a) ? all().indexOf(a) : -1; U.setChildren(m.fine, FINE[m.tab](ctx, k, t)); m.fine.scrollTop = y; if (at >= 0 && all()[at]) all()[at].focus({ preventScroll: true }); if (m.tab === 'layout' && m.part !== m.partWas) { m.partWas = m.part; const o = m.fine.querySelector('.ptrow.open'); if (o) Promise.resolve().then(() => o.scrollIntoView({ block: 'nearest' })); } }
  }
  function tools(ctx, k, m) {
    const { h, ico } = k, again = () => C(m).act.rerender(), chips = CHIPS[m.tab] && CHIPS[m.tab](m), kids = [];
    if (CHIPS[m.tab]) kids.push(h('label', { class: 'mkseek' }, ico('search', 14), h('input', { type: 'search', value: m.q, placeholder: 'Search ' + m.tab, 'aria-label': 'Search ' + m.tab, on: { input: (e) => { m.q = e.target.value; m.n = 24; cards(C(m), k, m); } } })));
    if (m.tab === 'themes') kids.push(h('div', { class: 'seg', role: 'group', 'aria-label': 'Made by' }, [['nexus', 'By Nexus'], ['mine', 'Yours'], ...(root.NexusUtil.STORE && !ctx.service ? [] : [['community', 'Community']])].map(([id, name]) => k.chip(name, m.from === id, () => { m.from = id; again(); }))));
    if (m.tab === 'fonts') kids.push(h('div', { class: 'seg', role: 'group', 'aria-label': 'Use for' }, [['', 'Everything'], ['head', 'Headings'], ['text', 'Text']].map(([id, name]) => k.chip(name, m.role === id, () => { m.role = id; again(); }))));
    if (m.tab === 'covers') kids.push(h('label', { class: 'mkfor' }, 'For ', h('select', { 'aria-label': 'Which class', on: { change: (e) => { m.course = e.target.value; again(); } } }, h('option', { value: '', selected: !m.course }, 'all classes'), ctx.courseViews.filter((c) => !c.hidden).map((c) => h('option', { value: c.id, selected: c.id === m.course }, c.name + (coverNow(ctx, c) ? ' (own cover)' : ''))))));
    if (m.tab === 'covers') kids.push(m.course ? k.btn('Change all covers at once', () => { m.course = ''; again(); }) : null, coverNote(ctx, k));
    if (m.tab === 'backgrounds') { const file = h('input', { type: 'file', accept: 'image/png,image/jpeg,image/webp', 'aria-label': 'Background picture', on: { change: (e) => S().ownBackground(C(m), e.target.files[0]) } }); kids.push(h('label', { class: 'mkup' }, ico('camera', 15), 'Upload', file)); }
    if (chips) kids.push(h('div', { class: 'mkchips', role: 'group', 'aria-label': 'Show' }, chips.map(([id, name]) => h('button', { type: 'button', 'aria-pressed': String((m.chip[m.tab] || '') === id), on: { click: () => { m.chip[m.tab] = id; m.n = 24; again(); } } }, id === 'fav' ? ico('heart', 13) : null, name))));
    if (SETS[m.tab] && SETS[m.tab](m)) { const at = m.chip[m.tab] || '', all = sets(), mine = all.some((x) => x[0] === at); kids.push(h('select', { class: 'mkset1' + (mine ? ' on' : ''), 'aria-label': 'Collection', on: { change: (e) => { m.chip[m.tab] = e.target.value; m.n = 24; again(); } } }, h('option', { value: '', selected: !mine }, 'All collections'), all.map(([id, name]) => h('option', { value: id, selected: id === at }, name)))); }
    if (m.tab === 'themes' && m.from === 'community' && ctx.service) kids.push(...root.NexusViewsService.galleryTools(ctx, k, m, again));
    if (m.tab === 'themes' && (m.from !== 'community' || !ctx.service)) { const n = changed(ctx).length; kids.push(h('div', { class: 'mkend' }, k.btn('Surprise me', () => shuffle(C(m)), { kind: 'quiet mklucky', title: 'A combination you have not seen' }), h('button', { type: 'button', class: 'mklook', 'aria-expanded': String(!!m.look), on: { click: () => { m.look = !m.look; again(); } } }, 'Save or share', n ? h('span', { class: 'count' }, String(n)) : null, ico(m.look ? 'close' : 'more', 14)))); }
    m.tools.hidden = !kids.length; U.setChildren(m.tools, U.kids(kids));
  }
  function galleryNote(ctx, { h, btn }, m) {
    const g = m.shared || {}; if (g.state === 'failed') return h('div', { class: 'mknone' }, h('b', {}, 'The gallery could not be opened.'), h('p', {}, g.error), btn('Try again', () => g.again()));
    return h('p', { class: 'mknone', role: 'status' }, g.state !== 'ready' ? 'Looking…' : m.q || g.tag || m.chip.themes ? 'Nothing like that yet.' : 'No themes here yet. Make one, save it, and publish it from Save or share.');
  }
  function cards(ctx, k, m) {
    const { h, ico } = k, all = list(ctx), W0 = ctx.doc.defaultView; m.shown = []; if (m.io) m.io.disconnect(); if (m.more) m.more.disconnect();
    m.io = W0.IntersectionObserver ? new W0.IntersectionObserver((es) => { let any = false; for (const e of es) if (e.isIntersecting) { m.io.unobserve(e.target); fillCard(m, e.target); any = true; } if (any && root.NexusStage) root.NexusStage.adopt(m.cards); }, { root: m.cards, rootMargin: '260px' }) : null;
    const card = (o) => {
      const b = h('button', { type: 'button', class: 'mkpick', 'aria-pressed': String(!!o.on(ctx)), 'aria-label': o.name, on: { click: () => { const c = C(m); if (!o.do) return; if (!o.quiet) step(c); o.do(c); if (!o.quiet) c.act.rerender(); } } }), heart = o.theme || o.fav ? h('button', { type: 'button', class: 'mkfav', 'aria-pressed': String(loved(ctx, o)), 'aria-label': (loved(ctx, o) ? 'Remove from favorites: ' : 'Add to favorites: ') + o.name, on: { click: (e) => love(C(m), o, e.currentTarget) } }, ico('heart', 16)) : null;
      const el = h('div', { class: 'mkcard', on: { pointerenter: (e) => { if (e.pointerType !== 'touch') play(el, true); }, pointerleave: () => play(el, false), focusin: () => play(el, true), focusout: () => play(el, false) } }, b, h('p', {}, h('b', {}, o.name), o.sub ? h('span', {}, o.sub) : null), heart, o.bin ? k.btn('×', () => o.bin(C(m)), { kind: 'quiet mkbin', aria: 'Delete ' + o.name }) : null);
      el.__fill = () => { const p = o.pic(C(m)); if (p) b.append(p); }; m.shown.push([o, b]); if (m.io) m.io.observe(el); else fillCard(m, el); return el;
    };
    const part = all.slice(0, m.n), rows = []; for (const o of part) { if (o.head || !rows.length) rows.push([o.head || '', []]); rows[rows.length - 1][1].push(card(o)); }
    const empty = m.tab === 'motion' ? null : m.tab === 'themes' && m.from === 'community' && ctx.service ? galleryNote(ctx, k, m) : m.tab === 'themes' && m.from === 'community' ? h('div', { class: 'mknone' }, h('b', {}, 'Themes from other students will be here.'), h('p', {}, 'The gallery isn’t open yet. For now you can save a theme as a file and send it to someone, or import one, with Save or share.'))
      : m.tab === 'themes' && m.from === 'mine' && !m.q ? h('div', { class: 'mknone' }, h('b', {}, 'Nothing saved yet.'), h('p', {}, 'Change whatever you want and then press Save or share. It’ll be saved here.')) : h('p', { class: 'mknone' }, m.chip[m.tab] === 'fav' && !m.q ? 'Tap a heart to keep something here.' : 'Nothing by that name.');
    const next = m.tab === 'themes' && m.from === 'community' && all.length <= m.n && m.shared && m.shared.more;
    const more = next ? h('button', { type: 'button', class: 'btn quiet mkmore', on: { click: () => { m.n += 24; next(); } } }, 'More') : all.length > m.n ? h('button', { type: 'button', class: 'btn quiet mkmore', on: { click: () => { m.n += 24; const y = m.cards.scrollTop; cards(C(m), k, m); m.cards.scrollTop = y; } } }, 'More') : null;
    U.setChildren(m.cards, all.length ? rows.map(([title, l]) => [title ? h('h3', {}, title) : null, h('div', { class: 'mkgrid' }, l)]) : empty, more, h('span', { class: 'sr', role: 'status' }, all.length ? all.length + ' to choose from' : ''));
    if (more && W0.IntersectionObserver) { m.more = new W0.IntersectionObserver((es) => { if (es.some((e) => e.isIntersecting)) more.click(); }, { root: m.cards, rootMargin: '300px' }); m.more.observe(more); }
  }
  function fillCard(m, el) { if (el.__fill) { const f = el.__fill; el.__fill = null; f(); } }

  /** While Studio is open the page answers to being pointed at instead of being used. Set up once for each host. */
  function wire(ctx, host) {
    host.classList.toggle('making', !!ctx.ui.make); host.__make = ctx;
    if (ctx.ui.make) { for (const el of host.querySelectorAll('[data-panel]')) { el.draggable = el.dataset.panel !== 'head'; el.classList.toggle('picked', ctx.ui.make.tab === 'layout' && ctx.ui.make.part === el.dataset.panel); } const c = ctx.ui.make.tab === 'covers' && ctx.ui.make.course && [...host.querySelectorAll('.ccard')].find((x) => x.dataset.course === ctx.ui.make.course); if (c) c.classList.add('picked');
      if (ctx.ui.make.tab === 'covers') { const own = new Set(ownCovers(ctx).map((x) => x.id)); for (const x of host.querySelectorAll('.stg .ccard')) x.classList.toggle('ownc', own.has(x.dataset.course)); } }
    if (host.__wired) return; host.__wired = true;
    // The small menus of Home close when something else is pressed.
    host.addEventListener('click', (e) => { const c = host.__make; if (c && c.ui.partMenu && !(e.target.closest && e.target.closest(`[data-panel=${c.ui.partMenu}] .partmenu`))) { c.ui.partMenu = null; setTimeout(() => c.act.rerender(), 0); } }, true);
    host.addEventListener('keydown', (e) => { const c = host.__make; if (e.key === 'Escape' && c && c.ui.partMenu) { e.stopPropagation(); const id = c.ui.partMenu; c.ui.partMenu = null; c.act.rerender(); const b = host.querySelector(`[data-panel=${id}] .partbtn`); if (b) b.focus(); } });
    const inside = (e) => { const c = host.__make; return c && c.ui.make && e.target.closest && e.target.closest('.page,.main,.side,.stg') && !e.target.closest('.mk,.modal,[role=dialog],.playart') ? c : null; };
    const part = (el) => { for (let x = el; x && x !== host; x = x.parentElement) for (const [sel, tab, name] of PARTS) if (x.matches(sel)) return [x, tab, name || partName(x.dataset.panel), x.dataset.panel]; return null; };
    host.addEventListener('click', (e) => { const c = inside(e); if (!c) return; e.preventDefault(); e.stopPropagation(); const p = part(e.target); if (p) { const card = p[1] === 'covers' && p[0].closest('.ccard'); goTab(c, p[1], card ? card.dataset.course : undefined, p[3]); } }, true);
    host.addEventListener('pointerover', (e) => { for (const x of host.querySelectorAll('[data-mk]')) x.removeAttribute('data-mk'); const c = inside(e), p = c && part(e.target); if (p) p[0].setAttribute('data-mk', p[2]); tag(p); });
    const label = host.ownerDocument.createElement('span'); label.className = 'mktag'; label.setAttribute('aria-hidden', 'true');
    const tag = (p) => { if (!p) return label.remove(); const r = p[0].getBoundingClientRect(), box = p[0].closest('.stg'), b = box ? box.getBoundingClientRect() : { left: 0, top: 0 }; label.textContent = p[2]; Object.assign(label.style, { left: Math.max(b.left, r.left) + 8 + 'px', top: Math.max(b.top, r.top) + 8 + 'px' }); if (label.parentNode !== host) host.append(label); };
    host.addEventListener('scroll', () => label.remove(), true);
    let held = '';
    host.addEventListener('dragstart', (e) => { const c = host.__make, p = c && c.ui.make && e.target.closest && e.target.closest('[data-panel]:not([data-panel=head])'); if (!p || e.target.closest('.ccard')) return; held = p.dataset.panel; e.dataTransfer.effectAllowed = 'move'; e.dataTransfer.setData('text/plain', held); }, true);
    host.addEventListener('dragover', (e) => { if (held && e.target.closest && e.target.closest('[data-panel],.maincol,.aside')) e.preventDefault(); });
    host.addEventListener('dragend', () => { held = ''; });
    host.addEventListener('drop', (e) => {
      const c = host.__make, over = held && e.target.closest('[data-panel]:not([data-panel=head])'); if (!over || over.dataset.panel === held) { held = ''; return; } e.preventDefault(); e.stopPropagation();
      const s = shown(c), a = root.NexusSettings.arrangement(s).map((col) => col.filter((x) => x !== held)), at = a.findIndex((col) => col.includes(over.dataset.panel)), r = over.getBoundingClientRect(), i = a[at].indexOf(over.dataset.panel) + (e.clientY > r.top + r.height / 2 ? 1 : 0);
      a[at].splice(i, 0, held); held = ''; patch(c, { dashboard: { arrange: { ...s.dashboard.arrange, [root.NexusSettings.homeLayout(s)]: a } } });
    });
  }
  root.NexusMakeStyles = `
.nx .mk{position:fixed;inset:0;z-index:2147482500;color:var(--nx-text);background:color-mix(in srgb,var(--nx-bg) 94%,var(--nx-text));display:grid;grid-template-columns:144px var(--col,368px) minmax(0,1fr);grid-template-rows:52px auto minmax(0,1fr);animation:nx-in .2s ease-out}@keyframes nx-in{from{opacity:0}}.nx .mk.bye{opacity:0;transition:opacity .22s ease-in;animation:none}
.nx.making .page,.nx.making .main{cursor:default}
.nx .mkhead .acts{display:flex;white-space:nowrap;align-items:center}.nx .mkhead .acts .primary{margin-left:8px;min-width:68px;padding:5px 14px}.nx .mk .btn.icon{width:34px;height:34px;padding:0}.nx .mk .btn.icon:disabled{opacity:.3}.nx .mk .flip svg{transform:scaleX(-1)}
.nx .mktabs{display:flex;scrollbar-width:none}.nx .mktabs button{flex:none;background:none;border:0;padding:5px 10px;border-radius:9px;cursor:pointer;color:var(--nx-text-muted)}.nx .mktabs button:hover{color:var(--nx-text);background:var(--nx-raise)}.nx .mktabs button[aria-selected=true]{color:var(--nx-text);background:var(--nx-line)}
.nx .mktools{display:flex;align-items:center;gap:10px;padding:8px 18px 2px;flex:none;min-width:0}.nx .mktools[hidden]{display:none}.nx .mktools>*{flex:none}.nx .mktools .mkseek{flex:0 1 150px}.nx .mktools .seg{margin:0}
.nx .mkseek{display:flex;align-items:center;gap:8px;height:29px;width:150px;padding:0 12px;min-width:104px;border-radius:10px;background:var(--nx-line);color:var(--nx-text-muted)}.nx .mkseek input{flex:1;width:100%;min-width:0;border:0;background:none;outline:0;padding:0;box-shadow:none;color:var(--nx-text)}.nx .mkseek input::placeholder{color:var(--nx-text-muted)}.nx .mkseek:focus-within{box-shadow:0 0 0 2px var(--nx-accent)}
.nx .mktools .mkchips{display:flex;flex-wrap:wrap;gap:2px}.nx .mkchips button{flex:none;display:flex;gap:5px;align-items:center;padding:4px 9px;border:0;border-radius:20px;background:none;color:var(--nx-text-muted);cursor:pointer;white-space:nowrap}.nx .mkchips button:hover{background:var(--nx-raise);color:var(--nx-text)}.nx .mkchips button[aria-pressed=true]{background:var(--nx-text);color:var(--nx-bg)}
.nx .mktools .mkset1{height:29px;border:0;border-radius:9px;background:var(--nx-line);color:var(--nx-text);max-width:170px;cursor:pointer}.nx .mktools .mkset1.on{background:var(--nx-text);color:var(--nx-bg)}
.nx .mkend{display:flex;gap:4px;margin-left:auto}.nx .mklucky{padding:4px 10px}.nx .mklook{display:flex;align-items:center;gap:7px;height:29px;padding:0 11px;border:0;border-radius:9px;background:none;color:var(--nx-text);cursor:pointer;box-shadow:inset 0 0 0 1px var(--nx-line);transition:background .15s}.nx .mklook:hover,.nx .mklook[aria-expanded=true]{background:var(--nx-line)}.nx .mklook .count{min-width:17px;padding:0 5px;border-radius:9px;background:var(--nx-accent);color:var(--nx-on-accent);font-size:.8em;line-height:17px;text-align:center}
.nx .mk.nolook .mkset{display:none}
.nx .mkhint{margin:0 auto;color:var(--nx-text-muted);font-size:.92em;white-space:nowrap}
.nx .mktag{position:fixed;z-index:2147482502;padding:2px 8px;border-radius:7px;background:var(--nx-accent);color:var(--nx-on-accent);font-size:12px;line-height:18px;pointer-events:none;animation:nx-in .12s}
.nx .mkfor{color:var(--nx-text-muted)}.nx .mkfor select{border:0;background:var(--nx-line);color:var(--nx-text);height:29px;border-radius:9px;max-width:220px;margin-left:5px}
.nx .mkup{display:flex;gap:7px;align-items:center;height:29px;padding:0 12px;border-radius:10px;box-shadow:inset 0 0 0 1px var(--nx-line);cursor:pointer}.nx .mkup:hover{background:var(--nx-raise)}.nx .mkup input{position:absolute;width:1px;height:1px;opacity:0;padding:0}.nx .mkup:focus-within{outline:2px solid var(--nx-focus)}
.nx .mkmain{flex:1;min-height:0;display:grid;grid-template-columns:minmax(0,1fr) 262px}.nx .mk[data-tab=motion] .mkmain{grid-template-columns:minmax(0,520px)}.nx .mk[data-tab=motion] .mkcards{display:none}
.nx .mkcards{overflow:hidden auto;overscroll-behavior:contain;padding:8px 18px 30px;scrollbar-width:thin;scrollbar-color:color-mix(in srgb,var(--nx-text) 22%,transparent) transparent}
.nx .mkcards h3{font-family:var(--nx-font);font-weight:400;color:var(--nx-text-muted);font-size:.94em;margin:16px 0 9px}.nx .mkcards h3:first-child{margin-top:2px}
.nx .mkgrid{--c:132px;display:grid;grid-template-columns:repeat(auto-fill,minmax(var(--c),1fr));gap:18px 18px;padding-top:3px}.nx .mk[data-tab=themes] .mkgrid{--c:194px}.nx .mk[data-tab=fonts] .mkgrid{--c:164px}.nx .mk:is([data-tab=cards],[data-tab=nav],[data-tab=layout]) .mkgrid{grid-template-columns:repeat(auto-fill,102px)}.nx .mk:is([data-tab=nav],[data-tab=layout]) .mkmain{grid-template-columns:minmax(0,1fr) 372px}.nx .mk[data-tab=covers] .mkgrid:has(.mktrio){--c:180px}
.nx .mkcard{position:relative;min-width:0;display:grid;grid-template-columns:minmax(0,1fr) auto;align-content:start}.nx .mkcard .mkpick{grid-column:1/-1}.nx .mkpick{display:block;width:100%;aspect-ratio:16/10;padding:0;border:0;border-radius:11px;overflow:hidden;position:relative;background:var(--nx-raise);color:inherit;cursor:pointer;box-shadow:0 0 0 1px var(--nx-line);transition:transform .25s cubic-bezier(.3,1.4,.5,1),box-shadow .15s}.nx .mkcard:hover .mkpick{transform:translateY(-3px);box-shadow:0 0 0 1px var(--nx-line),0 12px 22px -14px rgba(0,0,0,.5)}.nx .mkpick[aria-pressed=true]{box-shadow:0 0 0 2px var(--nx-bg),0 0 0 4px var(--nx-accent)!important}.nx .mkpick:active{transform:scale(.985)!important}.nx .mkpick::after{content:"";position:absolute;right:8px;top:8px;width:20px;height:20px;border-radius:50%;background:var(--nx-accent) no-repeat center/12px url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 12 12' fill='none' stroke='white' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'%3E%3Cpath d='M2.500 6.500l2.300 2.300 4.700-5'/%3E%3C/svg%3E");box-shadow:0 0 0 2px var(--nx-bg);opacity:0;transform:scale(.4);transition:opacity .15s,transform .25s cubic-bezier(.3,1.7,.5,1)}.nx .mkpick[aria-pressed=true]:not(:has(.dia,.mkmat))::after{opacity:1;transform:none}
.nx .mkpic,.nx .poster{width:100%;height:100%;object-fit:cover;display:block}.nx .mk[data-tab=fonts] .mkpick{aspect-ratio:16/8.5}
.nx .mkcard p{margin:7px 0 0 2px;line-height:1.3}.nx .mkcard p b{display:block;font-weight:500;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.nx .mkcard p span{display:-webkit-box;-webkit-box-orient:vertical;-webkit-line-clamp:2;overflow:hidden;color:var(--nx-text-muted);font-size:.9em;line-height:1.35;text-wrap:pretty}
.nx .mkfav{margin:2px -5px 0 0;width:28px;height:28px;display:grid;place-items:center;border:0;background:none;cursor:pointer;color:color-mix(in srgb,var(--nx-text) 42%,transparent);transition:transform .25s cubic-bezier(.3,1.8,.5,1),color .15s}.nx .mkfav:hover{color:var(--nx-accent);transform:scale(1.16)}.nx .mkfav[aria-pressed=true]{color:var(--nx-accent)}.nx .mkfav[aria-pressed=true] svg{fill:currentColor}
.nx .mkbin{position:absolute;right:6px;top:6px;padding:0;width:26px;height:26px;background:var(--nx-bg)}.nx .mkmore{margin:18px auto 0;display:flex}.nx .mknone{color:var(--nx-text-muted);max-width:46ch;padding:14px 0}.nx .mknone b{color:var(--nx-text)}
.nx .mksw{display:grid;grid-template-columns:18% 1fr auto;height:100%;position:relative;text-align:left}.nx .mksw b{font-weight:500;font-size:22px;padding:10px 0 0 13px}.nx .mksw u{position:absolute;left:calc(18% + 13px);bottom:13px;display:flex;gap:5px}.nx .mksw s{width:14px;height:14px;border-radius:9px}.nx .mksw em{width:24px;height:9px;border-radius:9px;margin:19px 13px 0 0}
.nx .mktype{height:100%;padding:14px 16px;display:grid;align-content:center;text-align:left;color:var(--nx-text)}.nx .mktype b{font-size:27px;font-weight:500;line-height:1.25}
.nx .mktrio{display:grid;grid-template-columns:2fr 1fr;grid-template-rows:1fr 1fr;gap:3px;height:100%}.nx .mktrio>:first-child{grid-row:1/3}
.nx .mksheet{display:block;height:100%;min-height:0;background-color:var(--nx-bg)}.nx .mkmat{display:grid;height:100%;min-height:0;padding:12px;background:var(--nx-bg)}.nx .mkmat .card{display:flex;gap:5px;align-items:center;justify-content:center;padding:4px!important;pointer-events:none}.nx .mkmat .btn{padding:2px 7px;font-size:11px}.nx .mkmat .btn+.btn{display:none}
.nx .dia{width:100%;height:100%;padding:6px}.nx .dia path{fill:color-mix(in srgb,var(--nx-text) 60%,var(--nx-bg))}.nx .dia .k{fill:var(--nx-bg)}.nx .dia .h{fill:var(--nx-line)}.nx .mkpick[aria-pressed=true] .dia path:not(.k):not(.h){fill:var(--nx-accent)}
.nx .mkset{overflow:hidden auto;overscroll-behavior:contain;padding:8px 18px 24px 18px;margin-top:4px;border-left:1px solid var(--nx-line);display:flex;flex-direction:column;gap:10px;scrollbar-width:thin;scrollbar-color:color-mix(in srgb,var(--nx-text) 22%,transparent) transparent}.nx .mk[data-tab=motion] .mkset{border:0;padding-left:22px}.nx .mkset>*{flex:none}.nx .mkset h3{font-size:1.05em}
.nx .mkrow{display:flex;justify-content:space-between;align-items:center;gap:6px 12px;flex-wrap:wrap}.nx .mkrow .seg{flex:none;margin:0}.nx .mkswitch{cursor:pointer}
.nx .mkset .colorrow input.hex{width:82px}.nx .mkset .resetgap{display:none}.nx .mkset .field.sl{display:grid;grid-template-columns:1fr auto;gap:2px 8px}.nx .mkset .field.sl input{grid-column:1/-1;width:100%;order:3}
.nx.making [data-mk]{outline:2px solid var(--nx-accent);outline-offset:4px;border-radius:min(var(--rl),12px);cursor:pointer}.nx.making .side[data-mk]{outline-offset:-3px}.nx.making :is(.ccard,[data-panel]).picked{outline:2px solid var(--nx-accent);outline-offset:6px;border-radius:min(var(--rl),12px)}.nx.making [data-panel]{cursor:grab}.nx.making :is(.page,.main,.side) :is(a,button){cursor:pointer}.nx.making .today .cactions,.nx.making .headacts .make,.nx.making .menubtn{visibility:hidden}
/* Studio */
.nx .mkpast{display:flex;flex-direction:column}.nx .mkpast .btn{justify-content:space-between;padding:7px 0}.nx .mk .chip .ico{margin-left:6px;opacity:.6}.nx .mkset .adv .stack{display:flex;flex-direction:column;gap:9px}.nx .mkset .adv .stack>*{margin:0}
.nx .full .mkhead{display:contents}.nx .full .mkhead .acts{grid-area:1/1/2/4;margin:0;padding:0 20px 0 18px;gap:4px;background:var(--nx-bg);box-shadow:0 1px 0 var(--nx-line)}.nx .full .mktitle{display:block;width:126px;font-size:1.1em}.nx .full .mkbar:not([hidden]){display:flex;gap:10px;align-items:center;margin:0 auto 0 calc(var(--col,368px) + 20px)}.nx .mkbar select{height:30px;border:0;border-radius:8px;background:var(--nx-line);color:inherit;padding:0 8px}.nx .mkbar .seg{margin:0;flex-wrap:nowrap}
.nx .full .mktabs{grid-area:2/1/4/2;flex-direction:column;align-items:stretch;gap:1px;margin:0;padding:14px 8px;overflow:hidden auto}.nx .full .mktabs button{text-align:left;padding:8px 10px;display:flex;gap:10px;align-items:center}.nx .full .mktabs button .ico{display:block;flex:none;opacity:.75}.nx .full .mktabs button[aria-selected=true]{background:var(--nx-bg);box-shadow:0 0 0 1px var(--nx-line);font-weight:500}.nx .full .mktabs button[aria-selected=true] .ico{color:var(--nx-accent);opacity:1}
.nx .full .mkhint{position:fixed;bottom:9px;left:calc(144px + var(--col,368px));right:0;text-align:center}.nx .full .mktabs .mkbreak{margin-top:17px}.nx .full .mktabs .mkbreak::before{content:"";position:absolute;left:10px;right:10px;top:-9px;height:1px;background:var(--nx-line)}.nx .full .mktabs button{position:relative}
.nx .full .mktools{grid-area:2/2/3/3;padding:14px 16px 8px;flex-wrap:wrap;gap:9px 8px;background:var(--nx-bg);border-left:1px solid var(--nx-line)}.nx .full .mktools[hidden]{display:none}.nx .full .mktools .mkseek{flex:1 1 130px;order:-2}.nx .full .mktools .mkset1{order:-1;max-width:150px}.nx .full .mktools .mkchips{flex:1 0 100%;margin-left:-4px}.nx .full .mkend{position:fixed;left:145px;width:calc(var(--col,368px) - 2px);bottom:0;height:48px;margin:0;padding:0 16px;align-items:center;justify-content:space-between;background:var(--nx-bg);border-top:1px solid var(--nx-line);z-index:1}.nx .full .mkend .mklucky{margin-left:-10px}.nx .mk.full[data-tab=themes] .mkmain{padding-bottom:48px}
.nx .mk.full .mkmain{grid-area:3/2/4/3;grid-template-columns:minmax(0,1fr);grid-template-rows:minmax(0,1fr) auto;background:var(--nx-bg);border:solid var(--nx-line);border-width:0 1px}.nx .full .mktools[hidden]+.mkmain{grid-row:2/4}
.nx .full .mkcards{padding:8px 16px 24px}.nx .full[data-tab=themes] .mkset{max-height:min(48vh,400px)}.nx .full .mkset{max-height:min(40vh,340px);margin:0;padding:12px 16px 16px;border:0;border-top:1px solid var(--nx-line)}.nx .mk.full .mkgrid{--c:148px;gap:18px 14px}
.nx .mk.full:is([data-tab=layout],[data-tab=nav],[data-tab=cards],[data-tab=motion]) .mkmain{display:flex;flex-direction:column;overflow:hidden auto}.nx .mk.full:is([data-tab=layout],[data-tab=nav],[data-tab=cards],[data-tab=motion]) :is(.mkcards,.mkset){flex:none;overflow:visible;max-height:none}.nx .mk.full:is([data-tab=layout],[data-tab=nav]) .mkset{order:-1;border:0;padding-top:16px}.nx .mk.full:is([data-tab=cards],[data-tab=nav],[data-tab=layout]) .mkgrid{grid-template-columns:repeat(3,1fr)}
.nx .stg{position:fixed;z-index:2147482501;overflow:hidden;border-radius:10px;box-shadow:0 0 0 1px var(--nx-line),0 26px 60px -30px rgba(0,0,0,.55)}.nx .stg.actual{overflow:auto}.nx .stgpage{position:absolute;left:0;top:0;transform-origin:0 0;overflow:hidden auto;scrollbar-width:thin;border-radius:0}.nx .actual .stgpage{overflow:visible auto}
.nx .stgcols{display:grid;grid-template-columns:84px minmax(0,1fr);min-height:100%}.nx .stgcols.compact{grid-template-columns:52px minmax(0,1fr)}.nx .stgcols.wide{grid-template-columns:var(--nx-nav-w,192px) minmax(0,1fr)}.nx .stgcols.top{display:block}.nx .stgcols>.rail{position:sticky;top:0;height:var(--stgh);z-index:3}.nx .stgcols.top>.rail{height:56px}.nx .stgcols.float>.rail{height:auto;max-height:calc(var(--stgh) - 24px);align-self:start;top:12px}.nx .stgcols .page{width:100%}.nx .stgmain{min-width:0}.nx .stgbar{display:flex;align-items:center;gap:30px;height:56px;padding:0 24px;background:var(--nx-top);color:var(--nx-top-text);cursor:pointer}.nx .stgbar i{flex:1}.nx .stgbar b{width:28px;height:28px;border-radius:50%;background:color-mix(in srgb,var(--nx-top-text) 28%,transparent)}
.nx .stg .shell{min-height:var(--stgh)}.nx .stg .side{height:var(--stgh)}.nx .stg .nav-top .side{height:auto}.nx .stg .nav-float .side{height:min(calc(var(--stgh) - 32px),680px)}.nx.making .stg :is(.page,.main){padding-bottom:48px}
.nx .mktools .mknote{flex:1 0 100%;order:9;display:grid;gap:9px;padding:11px 12px;border-radius:10px;background:color-mix(in srgb,var(--nx-accent) 10%,var(--nx-bg));line-height:1.4}.nx .mknote p{margin:0}.nx .mknote b{font-weight:500}.nx .mknote .btn{justify-self:start}.nx .mknote .btn.quiet{padding-left:0}
.nx.making .stg .ccard.ownc{position:relative}.nx.making .stg .ccard.ownc::after{content:"Own cover";position:absolute;left:8px;top:8px;z-index:3;padding:3px 9px;border-radius:8px;background:var(--nx-bg);color:var(--nx-text);font:500 13px/18px var(--nx-font);box-shadow:0 1px 5px rgba(0,0,0,.35);pointer-events:none}
@media (max-width:1240px){.nx .full .mkbar:not([hidden]){margin:0 0 0 auto}}@media (max-width:1100px){.nx .mkbar .mksize{display:none}}
.nx .mk.slim{grid-template-columns:54px var(--col) minmax(0,1fr)}.nx .slim .mktitle{width:auto}.nx .slim .mktabs{padding:12px 7px}.nx .slim .mktabs button{justify-content:center;padding:10px 0}.nx .slim .mktabs button span,.nx .stacked .mktabs button .ico{display:none}.nx .slim .mkhint,.nx .stacked .mkhint{display:none}.nx .slim .mkend{left:55px}.nx .slim .mkhead .acts{padding:0 12px}
.nx .mk.stacked{grid-template-columns:minmax(0,1fr);grid-template-rows:52px var(--stage) auto auto minmax(0,1fr)}.nx .stacked .mkhead .acts{grid-area:1/1/2/2;padding:0 10px}.nx .stacked .mktitle,.nx .stacked .mkbar select{display:none}.nx .stacked .mktabs{grid-area:3/1/4/2;flex-direction:row;padding:6px 10px;overflow:auto hidden;background:var(--nx-bg)}.nx .stacked .mktabs button{flex:none}.nx .stacked .mktabs .mkbreak{margin:0}.nx .stacked .mktabs .mkbreak::before{display:none}.nx .stacked .mktools{grid-area:4/1/5/2;padding:8px 12px;border:0}.nx .mk.stacked .mkmain{grid-area:5/1/6/2;border:0;display:flex;flex-direction:column;overflow:hidden auto}.nx .mk.stacked :is(.mkcards,.mkset){flex:none;overflow:visible;max-height:none}.nx .stacked .mktools[hidden]+.mkmain{grid-row:4/6}.nx .stacked .mkend{position:static;width:auto;height:auto;border:0;padding:0}
@media (prefers-reduced-motion:reduce){.nx .mk{animation:none}.nx .mkcard:hover .mkpick{transform:none}}
`;
  root.NexusViewsMake = { LOOKS, big, neutral, stage, beside, ARRANGE, open, step, panel, wire, shuffle, poster, posterOf, patch, tweak, TABS };
})(globalThis);
