// Assignment progress on Home: a ring for each class, one inside the other, filled as that class's work is finished, with the whole in the middle. What counts
// is worked out in core/progress.js. Nothing here runs on its own: the ring moves once when a count changes, and the confetti is a canvas that is taken away
// again when the last piece has fallen. Finished work is celebrated when it is finished, never because a page was loaded, refreshed, imported or synced.
(function (root) {
  'use strict';
  const P = root.NexusProgress, NS = 'http://www.w3.org/2000/svg', MOVE = 900, RECENT = 3 * 864e5;
  const quiet = () => !!(root.NexusStage && root.NexusStage.reduced());
  const monday = (ctx) => !!(ctx.cal && ctx.cal.prefs && ctx.cal.prefs.weekStart === 2);
  const wish = (ctx) => ctx.settings.dashboard.progress;
  const today = (ctx) => root.NexusAssignments.nowKey(ctx.now, ctx.offset).slice(0, 10);
  const period = (ctx, offset) => P.period(today(ctx), wish(ctx).span, offset, monday(ctx));
  const plural = (n, one, many) => `${n} ${n === 1 ? one : many || one + 's'}`;

  /** What the period is called, and the days it covers. */
  function names(ctx, offset) {
    const { from, to } = period(ctx, offset), T = root.NexusViewsToday, { span } = wish(ctx), md = (d, o) => T.dateOf(d, { month: 'short', day: 'numeric', ...o });
    if (span === 'month') return [offset === 0 ? 'This month' : T.dateOf(from, { month: 'long' }), T.dateOf(from, { month: 'long', year: 'numeric' })];
    const one = span === 'week', near = one ? { '-1': 'Last week', 0: 'This week', 1: 'Next week' } : { '-1': 'Last two weeks', 0: 'These two weeks', 1: 'Next two weeks' };
    return [near[offset] || (offset < 0 ? 'Earlier' : 'Later'), `${md(from)} - ${md(to)}`];
  }

  // ---------- the ring
  function ring(ctx, m, half, was) {
    const doc = ctx.doc, el = (tag, attrs) => { const e = doc.createElementNS(NS, tag); for (const [k, v] of Object.entries(attrs)) e.setAttribute(k, v); return e; };
    const svg = el('svg', { viewBox: half ? '0 0 120 63' : '0 0 120 120', class: 'ring', role: 'img', 'aria-label': m.total ? `${m.done} of ${m.total} done` : 'Nothing due' }), n = Math.max(1, m.courses.length);
    const out = 57, step = Math.min(7.4, (out - 29) / n), wide = Math.min(5, step * 0.68), since = was ? Date.now() - was.at : MOVE;      // however many classes: the numbers in the middle keep their room
    const arc = (cls, c, r, part) => { const all = 2 * Math.PI * r, whole = half ? all / 2 : all, e = el('circle', { cx: 60, cy: 60, r: r.toFixed(2), class: cls, 'stroke-width': wide.toFixed(2), 'stroke-dasharray': `${(whole * part).toFixed(2)} ${all.toFixed(2)}`, transform: `rotate(${half ? 180 : -90} 60 60)` }); if (c) { e.style.setProperty('--c', c.color); const t = el('title', {}); t.textContent = `${c.name}: ${c.done} of ${c.total} done`; e.append(t); } svg.append(e); return e; };
    if (!m.total) arc('track', null, out - wide / 2, 1);
    m.courses.forEach((c, i) => {
      const r = out - wide / 2 - i * step, part = c.done / c.total, before = was && was.done[c.id] !== undefined && was.total[c.id] === c.total ? was.done[c.id] / c.total : part, all = 2 * Math.PI * r, len = (p) => `${(half ? all / 2 : all) * p} ${all}`;
      arc('track', c, r, 1); const fill = arc('fill', c, r, part);
      if (!c.done) fill.setAttribute('visibility', 'hidden');
      if (before !== part && since < MOVE && fill.animate && !quiet()) { fill.removeAttribute('visibility'); fill.animate([{ strokeDasharray: len(before) }, { strokeDasharray: len(part) }], { duration: MOVE, delay: -since, easing: 'cubic-bezier(.3,.9,.3,1)' }).onfinish = () => { if (!c.done) fill.setAttribute('visibility', 'hidden'); }; }
    });
    if (m.all && was && was.whole && since < 1500 && svg.animate && !quiet()) svg.animate([{ transform: 'scale(1)' }, { transform: 'scale(1.07)', offset: 0.35 }, { transform: 'scale(1)' }], { duration: 700, delay: MOVE * 0.7 - since, easing: 'ease-in-out' });
    return svg;
  }

  // ---------- celebrating
  /** Paper slips and dots in the colors given, thrown up from a place on the screen. One canvas, for as long as they fall, and then it is gone. */
  function throwPaper(host, spot, colors, big) {
    const doc = host.ownerDocument, win = doc.defaultView; if (!win || doc.hidden || quiet()) return false;
    const layer = host.getRootNode(), into = layer === doc ? doc.body : layer; for (const old of into.querySelectorAll('canvas.nxpaper')) old.remove();
    const W = win.innerWidth, H = win.innerHeight, dpr = Math.min(2, win.devicePixelRatio || 1), cv = doc.createElement('canvas'), g = cv.getContext('2d'); if (!g) return false;
    cv.className = 'nxpaper'; cv.setAttribute('aria-hidden', 'true'); cv.width = W * dpr; cv.height = H * dpr;
    cv.style.cssText = 'position:fixed;inset:0;width:100vw;height:100vh;pointer-events:none;z-index:2147483600;background:none;border:0;margin:0;display:block'; into.append(cv); g.scale(dpr, dpr);
    const rnd = (a, b) => a + Math.random() * (b - a), n = big ? 120 : 26, life = big ? 3000 : 1500;
    // Everything finished comes from both lower corners of the window; one thing finished comes from where it was ticked.
    const bits = Array.from({ length: n }, (_, i) => { const left = i % 2, a = big ? (left ? rnd(-1.25, -0.75) : rnd(-2.4, -1.9)) : rnd(-2.5, -0.65), v = big ? rnd(0.75, 1.35) * Math.min(1.25, H / 760) : rnd(0.2, 0.5);
      return { x: big ? (left ? -8 : W + 8) : spot.x, y: big ? H * 0.82 : spot.y, vx: Math.cos(a) * v, vy: Math.sin(a) * v, w: rnd(4, 7), h: rnd(7, 13), spin: rnd(-0.006, 0.006), turn: rnd(0, 6), flip: rnd(0.004, 0.011), wait: big ? rnd(0, 260) : 0, dot: Math.random() < 0.25, c: colors[i % colors.length] }; });
    let start = 0, last = 0;
    const step = (t) => {
      if (!cv.isConnected) return; if (!start) start = last = t; const age = t - start, dt = Math.min(34, t - last); last = t; if (age > life || doc.hidden) { cv.remove(); return; }
      g.clearRect(0, 0, W, H); g.globalAlpha = Math.min(1, (life - age) / 450);
      for (const b of bits) { if (age < b.wait) continue; b.vy += 0.00115 * dt; b.vx *= 1 - 0.0011 * dt; if (b.vy > 0.28) b.vy = 0.28; b.x += b.vx * dt + Math.sin((age + b.turn * 300) / 240) * 0.35; b.y += b.vy * dt; b.turn += b.spin * dt;
        g.save(); g.translate(b.x, b.y); g.rotate(b.turn); g.fillStyle = b.c; if (b.dot) { g.beginPath(); g.arc(0, 0, b.w * 0.55, 0, 7); g.fill(); } else { g.scale(1, Math.cos(age * b.flip + b.w)); g.fillRect(-b.w / 2, -b.h / 2, b.w, b.h); } g.restore(); }
      win.requestAnimationFrame(step);
    };
    win.requestAnimationFrame(step); return true;
  }
  const PAPER = ['#8b7cf6', '#f472b6', '#60a5fa', '#fbbf24', '#fb923c', '#34d399'];
  const palette = (ctx, rows) => [...new Set(rows.map((r) => r.courseColor))].filter((c) => /^#/.test(c)).concat(PAPER);
  const middle = (el) => { const b = el.getBoundingClientRect(); return { x: b.left + b.width / 2, y: b.top + b.height / 2 }; };
  /** Everything of a period finished is worth more than one thing, but only once for the same work. */
  const wholeKey = (m) => `${m.from}|${m.to}|${m.total}`;

  /**
   * The student ticked these. Called before anything is stored, so what is new can be told from what was done already. Work Schoology calls Missing does not
   * become finished by a tick, and a thing that was ticked, put back and ticked again is not celebrated twice.
   */
  function ticked(ctx, rows, from) {
    if (!P || !root.NexusSettings.shows(ctx.settings, 'progress') || ctx.ui.make) return;
    const seen = ctx.ui.cheered || (ctx.ui.cheered = new Set()), fresh = rows.filter((r) => !P.done(r) && r.official !== 'missing' && !seen.has(r.id)); if (!fresh.length) return;
    const ids = new Set(fresh.map((r) => r.id)), after = P.measure([...ctx.rows, ...root.NexusViewsToday.myTasks(ctx)].map((r) => (ids.has(r.id) ? { ...r, state: 'done' } : r)), period(ctx, 0)), here = fresh.some((r) => P.counts(r) && r.due.date >= after.from && r.due.date <= after.to);
    for (const id of ids) seen.add(id);
    const all = here && after.all && !seen.has(wholeKey(after)); if (all) seen.add(wholeKey(after));
    ctx.ui.wholeAt = all ? Date.now() : 0;
    if (!wish(ctx).confetti) return;
    const box = from && from.querySelector('.tick') || from; if (box || all) throwPaper(box || root.NexusViewsProgress.lastHost, box ? middle(box) : null, palette(ctx, all ? ctx.rows.filter((r) => r.due && r.due.date >= after.from && r.due.date <= after.to && !r.courseHidden) : fresh), all);
  }

  /** Hand-ins Nexus saw happen on Schoology since it last said so: they are taken out of the count shown first, so that the ring is seen to fill. */
  function handedIn(ctx, m, days) {
    if (ctx.restricted || ctx.ui.make || ctx.doc.hidden || !ctx.act.cheered) return null;
    if (!ctx.cheered) { ctx.cheered = Date.now(); ctx.act.cheered(ctx.cheered); return null; }      // the first time here: nothing before now is news
    const news = P.news(ctx.items, Math.max(ctx.cheered, Date.now() - RECENT)), last = Math.max(0, ...news.map((i) => i.handedAt)); if (!last) return null;
    ctx.cheered = last; ctx.act.cheered(last);
    const seen = ctx.ui.cheered || (ctx.ui.cheered = new Set()), ids = new Set(news.map((i) => String(i.schoologyId))), rows = ctx.rows.filter((r) => ids.has(String(r.id)) && !r.completedLocal && !seen.has(r.id) && P.counts(r)); if (!rows.length) return null;
    for (const r of rows) seen.add(r.id);
    const inside = rows.filter((r) => r.due.date >= days.from && r.due.date <= days.to), done = Object.fromEntries(m.courses.map((c) => [c.id, c.done - inside.filter((r) => String(r.courseId) === c.id).length]));
    const whole = inside.length > 0 && m.all && !seen.has(wholeKey(m)); if (whole) seen.add(wholeKey(m));
    return { rows, whole, was: { done, total: Object.fromEntries(m.courses.map((c) => [c.id, c.total])), at: Date.now(), whole } };
  }

  // ---------- the part of Home
  function progressPanel(ctx, k) {
    const { h, btn, ico } = k, w = wish(ctx), offset = ctx.ui.progressAt || 0, days = period(ctx, offset), m = P.measure([...ctx.rows, ...root.NexusViewsToday.myTasks(ctx)], days, ctx.courseViews), [name, range] = names(ctx, offset);
    const key = `${days.from}|${days.to}|${w.span}`, shown = ctx.ui.ringShown, snap = { key, done: Object.fromEntries(m.courses.map((c) => [c.id, c.done])), total: Object.fromEntries(m.courses.map((c) => [c.id, c.total])) };
    const news = offset ? null : handedIn(ctx, m, days);
    if (news) ctx.ui.ringMove = { key, ...news.was };
    else if (!shown && m.done && !ctx.ui.make) ctx.ui.ringMove = { key, done: Object.fromEntries(m.courses.map((c) => [c.id, 0])), total: snap.total, at: Date.now(), whole: false };      // the first time it is seen, it fills
    else if (shown && shown.key === key && !ctx.ui.make && JSON.stringify(shown.done) !== JSON.stringify(snap.done)) ctx.ui.ringMove = { ...shown, at: Date.now(), whole: Date.now() - (ctx.ui.wholeAt || 0) < 4000 };
    if (!ctx.ui.make) ctx.ui.ringShown = snap;
    const move = ctx.ui.ringMove && ctx.ui.ringMove.key === key ? ctx.ui.ringMove : null, go = (by) => { ctx.ui.progressAt = by ? Math.max(-26, Math.min(26, offset + by)) : 0; ctx.act.rerender(); };
    const next = m.total ? null : P.nextAfter(ctx.rows, days.to), T = root.NexusViewsToday, view = (id, v) => ctx.act.go('assignments', { view: v, ...(id ? { courseId: id } : {}) });
    const said = [m.handed ? `${m.handed} confirmed by Schoology` : '', m.marked ? `${m.marked} marked done by you` : '', m.late ? `${m.late} overdue` : '', m.unknown ? `${m.unknown} to check` : ''].filter(Boolean).join(', ');
    const count = h('div', { class: 'ringsay', title: said }, h('b', {}, `${Math.floor((m.done / Math.max(1, m.total)) * 100)}%`), h('span', {}, `${m.done}/${m.total}`)), list = w.classes ? m.courses.slice(0, 10) : [];
    const span = h('select', { 'aria-label': 'Timeframe', on: { change: (e) => { ctx.ui.progressAt = 0; ctx.act.settings({ dashboard: { progress: { ...w, span: e.target.value } } }); } } }, [['week', 'Week'], ['two', '2 weeks'], ['month', 'Month']].map(([v, t]) => h('option', { value: v, selected: w.span === v }, t)));
    const panel = h('section', { class: 'panel progress', 'aria-label': 'Assignment progress', 'data-nx-ring': w.ring },
      h('div', { class: 'sechead' }, h('h2', {}, 'Progress'), h('span', { class: 'acts' }, root.NexusViewsParts.menu(ctx, k, 'progress'))),
      h('div', { class: 'span' }, span, h('div', { class: 'when' }, btn(ico('arrow', 16), () => go(-1), { kind: 'quiet icon back', aria: 'Earlier' }),
        h('button', { type: 'button', class: 'days', disabled: !offset, 'aria-live': 'polite', title: offset ? 'Back to now' : name, on: { click: () => go(0) } }, range), btn(ico('arrow', 16), () => go(1), { kind: 'quiet icon', aria: 'Later' }))),
      !m.total ? [ctx.rows.length && w.ring !== 'off' ? h('div', { class: 'ringbox rest' }, ring(ctx, { total: 0, done: 0, courses: ctx.courseViews.filter((c) => !c.hidden).slice(0, 8).map((c) => ({ id: c.id, name: c.name, color: c.color, done: 0, total: 1 })) }, w.ring === 'half', null), h('div', { class: 'ringsay' }, ico('check', 22), h('span', {}, 'Nothing due'))) : null, ctx.rows.length && w.ring !== 'off' && !(next && offset >= 0) ? null : h('p', { class: 'weeknote' }, ctx.rows.length ? (w.ring === 'off' ? `Nothing ${days.to < today(ctx) ? 'was' : 'is'} due in these days. ` : '') + (next && offset >= 0 ? `Next: ${next.title}, ${T.dateOf(next.due.date, { weekday: 'short', month: 'short', day: 'numeric' })}.` : '') : 'Your progress shows up here after the first refresh.')]
        : [h('div', { class: 'ringbox' }, w.ring === 'off' ? null : ring(ctx, m, w.ring === 'half', move), count),
          list.length ? [h('ul', { class: 'ringkey' }, list.map((c) => h('li', { style: { '--c': c.color } }, h('button', { type: 'button', on: { click: () => view(c.id, 'all') } }, h('i', { 'aria-hidden': 'true' }), h('span', { class: 'n' }, c.name), h('span', { class: 'v' + (c.done === c.total ? ' full' : '') }, `${c.done}/${c.total}`)))),
            m.courses.length > list.length ? h('li', { class: 'muted small' }, `and ${plural(m.courses.length - list.length, 'more class', 'more classes')}`) : null), h('p', { class: 'ringsum' }, said)] : null]);
    root.NexusViewsProgress.lastHost = panel;
    if (news && w.confetti && ctx.doc.defaultView) ctx.doc.defaultView.requestAnimationFrame(() => { const at = root.NexusViewsProgress.lastHost, box = at.isConnected && at.querySelector('.ringbox'); if (box) throwPaper(at, middle(box), palette(ctx, news.rows), news.whole); });
    return panel;
  }

  /** The latest grades and corrections, from what Schoology's grade report showed between two readings. Teachers' written comments are not read by Nexus, and it says so. */
  function feedbackPanel(ctx, k) {
    const { h, btn, ico } = k; if (!ctx.settings.features.grades || ctx.restricted || (!ctx.settings.features.gradeHistory && !ctx.ui.make)) return null;
    const by = new Map(ctx.courseViews.filter((c) => !c.hidden).map((c) => [c.id, c])), covered = ctx.settings.grades.hidden, seen = new Set(), list = [];
    for (const e of [...(ctx.data.gradeChanges || [])].reverse()) { const id = e.c + '|' + e.n; if (list.length > 4 || !by.has(e.c) || !['graded', 'rescored', 'missing'].includes(e.t) || ctx.now - e.at > 45 * 864e5 || seen.has(id)) continue; seen.add(id); list.push(e); }
    const out = (v) => String(v || '').replace(/^\s*([\d.]+)\s*\/\s*([\d.]+)\s*$/, '$1 out of $2');
    return h('section', { class: 'panel feedback', 'aria-label': 'Recent feedback' },
      h('div', { class: 'sechead' }, h('h2', {}, 'Recent feedback'), h('span', { class: 'acts' }, btn('Grades', () => ctx.act.go('grades'), { kind: 'quiet' }), root.NexusViewsParts.menu(ctx, k, 'feedback'))),
      list.length ? h('ul', {}, list.map((e) => { const c = by.get(e.c), bad = e.t === 'missing'; return h('li', {}, h('button', { type: 'button', title: covered ? e.n : root.NexusInsights.sentence(e), on: { click: () => ctx.act.go('grades', { courseId: c.id }) } }, h('i', { class: bad ? 'bad' : '', 'aria-hidden': 'true' }, ico(bad ? 'info' : 'check', 15)),
        h('span', { class: 'what' }, h('span', { class: 't' }, e.n), h('span', { class: 'meta' }, c.name), h('b', { class: bad ? 'bad' : '' }, bad ? 'Missing' : covered ? 'Graded' : out(e.to)), h('span', { class: 'meta' }, [e.t === 'rescored' ? 'Score changed' : '', root.NexusKit.ago(e.at)].filter(Boolean).join(' · '))))); }))
        : h('p', { class: 'weeknote' }, ctx.settings.features.gradeHistory ? 'Nothing new yet.' : 'This needs grade history, which is off. Turn it on under Grades, History.'));
  }

  root.NexusProgressStyles = `
.nx .aside>.panel>.sechead,.nx :is(.progress,.todo,.feedback)>.sechead{align-items:center;padding-bottom:7px;border-bottom:1px solid var(--nx-border)}
.nx .progress .span{display:flex;align-items:center;justify-content:space-between;gap:8px;margin:0 0 14px}.nx .progress .span select{width:88px;height:32px;padding:0 6px 0 10px;border:1px solid var(--nx-border);border-radius:10px;background:var(--nx-surface);color:var(--nx-text);font:inherit;font-size:.92em;cursor:pointer;appearance:none;-webkit-appearance:none;background-image:linear-gradient(45deg,transparent 46%,currentColor 46% 56%,transparent 56%),linear-gradient(-45deg,transparent 46%,currentColor 46% 56%,transparent 56%);background-size:6px 6px;background-position:right 14px center,right 10px center;background-repeat:no-repeat}
.nx .progress .when{display:flex;align-items:center;min-width:0}.nx .progress .when .btn{width:26px;height:28px;padding:0}.nx .progress .when .back .ico{transform:scaleX(-1)}.nx .progress .days{padding:2px 3px;border:0;background:none;color:var(--nx-text-muted);font:inherit;font-size:.94em;white-space:nowrap;font-variant-numeric:tabular-nums}.nx .progress .days:not(:disabled){cursor:pointer;text-decoration:underline;text-underline-offset:3px}
.nx .ringbox{position:relative;width:176px;max-width:100%;margin:0 auto}.nx .ring{display:block;width:100%;overflow:visible;transform-origin:center}.nx .ring circle{fill:none;stroke:var(--c,var(--nx-line));stroke-linecap:round}.nx .ring .track{stroke:color-mix(in srgb,var(--c,var(--nx-text-muted)) 26%,transparent)}
.nx .ringsay{position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:3px;line-height:1;text-align:center;font-variant-numeric:tabular-nums}.nx .ringsay b{font-size:23px;font-weight:700}.nx .ringsay span{font-size:12px;font-weight:600}
.nx [data-nx-ring=half] .ringbox{width:208px}.nx [data-nx-ring=half] .ringsay{justify-content:flex-end}.nx [data-nx-ring=off] .ringsay{position:static;flex-direction:row;align-items:baseline;gap:9px}.nx [data-nx-ring=off] .ringbox{width:auto}
.nx .ringkey{list-style:none;margin:14px 0 0;padding:0;font-size:.94em}.nx .ringkey button{display:flex;align-items:center;gap:8px;width:100%;padding:3px 0;border:0;background:none;color:inherit;text-align:left;cursor:pointer}.nx .ringkey button:hover .n{text-decoration:underline}.nx .ringkey i{flex:none;width:8px;height:8px;border-radius:50%;background:var(--c)}.nx .ringkey .n{flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}.nx .ringkey .v{font-variant-numeric:tabular-nums;color:var(--nx-text-muted)}.nx .ringkey .v.full{color:var(--nx-positive);font-weight:600}.nx .ringsum{margin:8px 0 0;font-size:.88em;color:var(--nx-text-muted)}
.nx .progress :is(.span,.ringkey){max-width:340px;margin-left:auto;margin-right:auto}
.nx .todotabs{--in:color-mix(in srgb,var(--nx-text) 6%,transparent);display:flex;height:34px;margin:2px 0 12px;border-radius:12px;background:var(--in)}.nx .todotabs button{flex:1;display:grid;place-items:center;border:0;background:none;color:var(--nx-text);opacity:.75;cursor:pointer;border-radius:12px}.nx .todotabs button[aria-selected=true]{position:relative;opacity:1;margin-top:3px;height:31px;border-radius:min(14px,calc(var(--nx-radius,10px) + 4px)) min(14px,calc(var(--nx-radius,10px) + 4px)) 0 0;background:var(--nx-bg)}.nx:is([data-nx-skin=retro],[data-nx-skin=terminal]) .todotabs button[aria-selected=true]{background:var(--nx-surface)}.nx[data-nx-skin=terminal] :is(.when,.cardend) .btn::before,.nx[data-nx-skin=terminal] :is(.when,.cardend) .btn::after,.nx[data-nx-skin=terminal] .todo .grp>h3::before{content:none}.nx .todotabs button:hover{opacity:1}
.nx .todo .tally{display:flex;align-items:center;gap:8px;margin:0 0 10px;padding-bottom:10px;border-bottom:1px solid var(--nx-border);font-size:.86em;font-weight:600;text-transform:uppercase;letter-spacing:.02em}.nx .todo .tally b{min-width:21px;height:21px;padding:0 5px;border:1px solid var(--nx-border);border-radius:11px;display:grid;place-items:center;font-weight:500}
.nx .todo .grp>h3 button{display:flex;align-items:center;justify-content:space-between;width:100%;padding:2px 4px;border:0;background:none;color:inherit;font:inherit;font-weight:600;letter-spacing:.02em;text-transform:uppercase;cursor:pointer}.nx .todo .grp>h3{font-size:.84em;color:var(--nx-text);margin-bottom:6px}.nx .todo .grp>h3 .ico{transition:transform .15s}.nx .todo .grp>h3 [aria-expanded=false] .ico{transform:rotate(-90deg)}
.nx .todo .wrow.card{position:relative;gap:8px;margin:0 0 9px;padding:9px 10px 9px 17px;border:1px solid var(--nx-border);border-radius:min(12px,calc(var(--nx-radius,10px) + 2px));background:var(--nx-surface);overflow:hidden}.nx .todo .wrow.card::before{content:"";position:absolute;left:0;top:0;bottom:0;width:6px;background:var(--c)}
.nx .todo .card .cname{font-size:.86em;font-weight:600;color:var(--ink)}.nx .todo .card .t{font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.nx .todo .card .meta{font-size:.84em}.nx .todo .card .meta b{font-weight:600}
.nx .cardend{flex:none;display:flex;flex-direction:column;align-items:center;gap:6px}.nx .cardend .tick{margin:0;width:16px;height:16px;border-width:1.5px;background:transparent;align-self:center}.nx .cardend .tick:checked{background:var(--c)}.nx .cardend .btn{padding:0;width:20px;height:18px}.nx .todo ul.donelist{margin:0}
.nx .addtask{width:100%;margin-top:4px;padding:8px;justify-content:center;border:1px solid var(--nx-border);border-radius:11px;background:var(--nx-surface);color:var(--nx-text);font-weight:600;box-shadow:0 2.5px 0 color-mix(in srgb,var(--nx-text) 26%,var(--nx-surface))}.nx .addtask:active{transform:translateY(2px);box-shadow:0 .5px 0 color-mix(in srgb,var(--nx-text) 26%,var(--nx-surface))}
.nx .taskform{display:flex;flex-direction:column;gap:8px;margin-top:4px;padding:11px;border:1px solid var(--nx-border);border-radius:12px;background:var(--nx-surface)}.nx .taskform :is(input,select){width:100%;min-width:0;box-sizing:border-box}.nx .taskwhen{display:grid;grid-template-columns:3fr 2fr;gap:8px}
.nx .feedback ul{list-style:none;margin:0;padding:0}.nx .feedback li button{display:flex;align-items:flex-start;gap:9px;width:100%;padding:6px 0;border:0;background:none;color:inherit;text-align:left;cursor:pointer}.nx .feedback li button:hover .t{text-decoration:underline}.nx .feedback i{flex:none;margin-top:1px;color:var(--nx-positive)}.nx .feedback .bad{color:var(--nx-danger)}.nx .feedback .what{flex:1;min-width:0;display:block}.nx .feedback .what>*{display:block;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}.nx .feedback .t{color:var(--nx-accent)}.nx .feedback .what>:is(b,.meta){font-size:.88em;line-height:1.4}.nx .feedback .meta{color:var(--nx-text-muted)}
.nx .duelist{list-style:none;margin:0;padding:0}.nx .duelist li{display:grid;grid-template-columns:44px minmax(0,1fr);gap:10px;padding:6px 0}.nx .duelist .d{font-size:.86em;color:var(--nx-text-muted);line-height:1.25}.nx .duelist .d b{display:block;color:var(--nx-text);font-size:1.25em;font-weight:600;font-variant-numeric:tabular-nums}.nx .duelist .d.now b{color:var(--nx-accent)}.nx .duelist p{margin:0;display:flex;gap:8px;align-items:baseline;min-width:0}.nx .duelist p i{flex:none;width:8px;height:8px;border-radius:50%;background:var(--c)}.nx .duelist a{color:inherit;text-decoration:none}.nx .duelist a:hover{text-decoration:underline}.nx .duelist p span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
`;
  root.NexusViewsProgress = { progressPanel, feedbackPanel, ticked, throwPaper, middle, palette, names, quiet, lastHost: null };
})(globalThis);
