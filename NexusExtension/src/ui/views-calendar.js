// The calendar: month, week, day and agenda over three kinds of things that are kept apart on purpose.
//   * Schoology deadlines (assignments): read-only, drawn as "due" chips. Nothing here can move or change one.
//   * Your school day: classes from your schedule, drawn behind everything as quiet blocks.
//   * Your own events: the only things that can be created, edited, dragged, deleted and undone.
// It works with no Schoology and no Nexus Desk: the schedule and events live in the extension (core/calstore.js).
(function (root) {
  'use strict';
  const E = root.NexusEvents, T = root.NexusTimetable, A = root.NexusAssignments;
  const HOUR = 48;                     // px per hour in the time grid
  const MINUTE = 60000;
  const WEEKDAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  const CATEGORY_NAMES = { personal: 'Personal', school: 'School', work: 'Work', activity: 'Sports and activities', appointment: 'Appointment', other: 'Other' };
  const CATEGORY_COLORS = { personal: '#2E9E83', school: '#5B5BD6', work: '#D9822B', activity: '#C2548B', appointment: '#3B8EDC', other: '#8B8D98' };

  const pad = (n) => String(n).padStart(2, '0');
  const day = (iso) => E.dayOf(iso);
  const iso = (n) => E.dayIso(n);
  const addDays = (s, n) => iso(day(s) + n);
  const monthStart = (s) => `${s.slice(0, 7)}-01`;
  const weekdayOf = (s) => E.weekday(day(s)) - 1;          // 0 = Sunday
  const clockText = (minutes, short) => { const d = new Date(2000, 0, 1, Math.floor(minutes / 60) % 24, minutes % 60); const t = d.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }); return short ? t.replace(/:00(?=\s?[AP]M|$)/i, '').replace(/\s/g, '').toLowerCase() : t; };
  const minutesOf = (stamp) => +stamp.slice(11, 13) * 60 + +stamp.slice(14, 16);
  const dateText = (s, opts) => { const [y, m, d] = s.split('-').map(Number); return new Date(y, m - 1, d).toLocaleDateString(undefined, opts); };
  const weekStartOf = (s, first) => addDays(s, -((weekdayOf(s) - (first === 2 ? 1 : 0) + 7) % 7));
  const clone = (v) => JSON.parse(JSON.stringify(v));

  // ---------- what is on a day
  function setup(ctx) {
    const cal = ctx.cal || root.NexusCalStore.empty();
    const live = root.NexusCalStore.active(cal);
    const hidden = new Set(cal.prefs.hide), hiddenCourses = new Set(cal.prefs.hiddenCourses);
    const courseById = new Map((ctx.courseViews || []).map((c) => [String(c.id), c]));
    return { cal, live, hidden, hiddenCourses, courseById, show: { assignments: !hidden.has('assignments') && ctx.settings.features.assignments && !ctx.restricted, school: !hidden.has('school'), personal: !hidden.has('personal') } };
  }
  const classColor = (S, b) => { const c = b.courseKey && S.courseById.get(String(b.courseKey)); return c ? c.color : b.color || '#8B8D98'; };
  const classHidden = (S, b) => !!(b.courseKey && S.hiddenCourses.has(String(b.courseKey)));

  function itemsOn(ctx, S, date) {
    const out = { school: null, events: [], due: [] };
    if (S.show.school && S.live.timetables.length) {
      const d = T.day(date, S.live.timetables);
      if (d.state !== 'none') out.school = { ...d, blocks: d.blocks.map((b) => { const key = b.classId && S.cal.prefs.links[b.classId.toLowerCase()], c = key && S.courseById.get(key); return c ? { ...b, courseKey: key, title: c.name } : b; }).filter((b) => !classHidden(S, b)) };
    }
    if (S.show.personal) out.events = E.on(S.live.events, date).map((o) => ({ ...o, color: CATEGORY_COLORS[o.event.category] || CATEGORY_COLORS.other }));
    if (S.show.assignments) out.due = ctx.rows.filter((r) => r.due && r.due.date === date && !r.courseHidden && !S.hiddenCourses.has(String(r.courseId)));
    if (S.show.personal && (ctx.googleDays || []).length) out.events = [...out.events, ...root.NexusGoogleDays.apart(E.on(ctx.googleDays, date).map((o) => ({ ...o, color: o.event.color })), out.events, ctx.rows.filter((r) => r.due && r.due.date === date))].sort((a, b) => b.event.allDay - a.event.allDay || (a.start < b.start ? -1 : a.start > b.start ? 1 : 0));
    return out;
  }
  /** The part of an occurrence that falls on one day, in minutes (all-day: the whole day). */
  function slice(o, date) {
    if (o.event.allDay) return { allDay: true, from: 0, to: 1440, first: o.start === date, last: o.end === date };
    const d0 = day(date) * 1440, a = E.wall(o.start) - d0, b = E.wall(o.end) - d0;
    return { allDay: false, from: Math.max(0, a), to: Math.min(1440, Math.max(b, a + 1)), first: a >= 0, last: b <= 1440 };
  }
  /** The minute a deadline is drawn at in the day and week, or null: one at 23:59 means "by the end of the day", so it stays above the hours. */
  const dueMinute = (r) => (r.due.time && r.due.time !== '23:59' ? +r.due.time.slice(0, 2) * 60 + +r.due.time.slice(3, 5) : null);
  const isBanner = (o, date) => o.event.allDay || (!o.event.allDay && o.start.slice(0, 10) !== o.end.slice(0, 10) && slice(o, date).from === 0 && slice(o, date).to === 1440);

  /** Travelling: which clock the highlighted day and the time line follow. Personal events are shown as they were written. */
  function clockLine(api) {
    const n = A.clockNote(api.ctx.now, api.ctx.offset);
    if (!n) return null;
    const t12 = (hm) => clockText(+hm.slice(0, 2) * 60 + +hm.slice(3, 5));
    return api.k.h('p', { class: 'small muted', 'data-nx-clock-note': '1' }, `Today and the time line follow your school’s clock (${dateText(n.school.date, { weekday: 'short', month: 'short', day: 'numeric' })}, ${t12(n.school.time)}); this device is on ${dateText(n.device.date, { weekday: 'short', month: 'short', day: 'numeric' })}, ${t12(n.device.time)}. Your own events appear as you wrote them.`);
  }

  // ---------- the screen
  function view(ctx, params) {
    const k = root.NexusKit.make(ctx.doc || document); const { h, btn } = k;
    const ui = ctx.ui.cal = ctx.ui.cal || {};
    const S = setup(ctx);
    const today = A.todayDate(ctx.now, ctx.offset);
    const mode = ['month', 'week', 'day', 'agenda'].includes(params && params.view) ? params.view : S.cal.prefs.view;
    const date = (params && /^\d{4}-\d{2}-\d{2}$/.test(params.date || '') && params.date) || ui.date || today;
    ui.date = date;
    const go = (patch) => { ui.date = patch.date || date; ctx.act.go('calendar', { view: patch.view || mode, date: patch.date || date }, true); };
    const step = (n) => go({ date: mode === 'month' ? monthStart(addDays(monthStart(date), n > 0 ? 32 : -1)) : addDays(date, n * (mode === 'week' ? 7 : mode === 'agenda' ? 14 : 1)) });
    const api = { ctx, k, S, ui, today, date, mode, go, cal: (op, args) => ctx.act.cal(op, args) };

    const title = mode === 'month' ? dateText(date, { month: 'long', year: 'numeric' })
      : mode === 'day' ? dateText(date, { weekday: 'long', month: 'long', day: 'numeric', year: 'numeric' })
      : (() => { const a = mode === 'week' ? weekStartOf(date, S.cal.prefs.weekStart) : date, b = addDays(a, mode === 'week' ? 6 : 13); return `${dateText(a, { month: 'short', day: 'numeric' })} – ${dateText(b, { month: 'short', day: 'numeric', year: 'numeric' })}`; })();

    const bar = h('div', { class: 'calbar' },
      h('div', { class: 'row calnav' },
        btn(k.ico('back', 16), () => step(-1), { kind: 'quiet', aria: 'Previous' }),
        btn('Today', () => go({ date: today }), { kind: 'quiet', title: 'Go to today (T)' }),
        btn(h('span', { class: 'flip' }, k.ico('back', 16)), () => step(1), { kind: 'quiet', aria: 'Next' }),
        h('h1', { class: 'caltitle', 'aria-live': 'polite' }, title)),
      h('div', { class: 'row' },
        k.tabs([['month', 'Month'], ['week', 'Week'], ['day', 'Day'], ['agenda', 'Agenda']], mode, (id) => go({ view: id }), 'Calendar view'),
        btn('New event', () => openEditor(api, draftAt(api, date, null)), { kind: 'primary', title: 'New event (N)' })));
    const filters = filterBar(api);
    // Whose events these are: an account's own, plus an offer of the older, unclaimed ones. Never assumed.
    const note = ctx.calBlocked ? h('div', { class: 'card', role: 'status' }, h('p', {}, 'Nexus can’t tell which Schoology account this is right now, so it can’t show your calendar. Open Schoology and then come back.'))
      : ctx.calLegacy ? h('div', { class: 'card stack', role: 'status', 'data-nx-legacy-cal': '1' },
        h('b', {}, 'Calendar items from before accounts'),
        h('p', { class: 'small muted' }, `${ctx.calLegacy.events} event${ctx.calLegacy.events === 1 ? '' : 's'} and ${ctx.calLegacy.timetables} schedule${ctx.calLegacy.timetables === 1 ? '' : 's'} were saved before the calendar was kept per Schoology account. Nexus does not know whose they are. Add them to this account only if they are yours; they stay where they are either way.`),
        h('div', { class: 'row' }, btn('Add them to this account', () => ctx.act.cal('claimLegacy'), { kind: 'primary' }), btn('These are not mine', () => ctx.act.cal('dismissLegacy'), { kind: 'quiet' }))) : null;

    const body = mode === 'month' ? monthGrid(api) : mode === 'agenda' ? agenda(api) : timeGrid(api, mode === 'day' ? [date] : Array.from({ length: 7 }, (_, i) => addDays(weekStartOf(date, S.cal.prefs.weekStart), i)));
    const wrap = h('div', { class: 'cal', 'data-mode': mode, tabindex: '-1', on: { keydown: (e) => keys(api, e) } }, bar, clockLine(api), note, filters, body, ui.editor ? editorDialog(api) : null, ui.pick ? scopeDialog(api) : null, ui.quick ? quickPop(api) : null, ui.toast ? toast(api) : null);
    // Scroll the time grid to the morning (or to now) once, and keep its position across redraws.
    queueMicrotask(() => {
      const g = wrap.querySelector('.tgbody'); if (!g) return;
      // First look: the start of what is on (half an hour before it), otherwise the usual start of the day; afterwards your own scroll position stays.
      const top = ui.scroll !== undefined ? ui.scroll : Math.max(0, ((ui.focusMinute === undefined ? S.cal.prefs.dayStart * 60 : ui.focusMinute - 30) - (ui.gridStart || 0) * 60) * HOUR / 60);
      g.scrollTop = top; g.addEventListener('scroll', () => { ui.scroll = g.scrollTop; }, { passive: true });
    });
    return wrap;
  }
  const nowMinutes = (ctx) => { const key = A.nowKey(ctx.now, ctx.offset); return +key.slice(11, 13) * 60 + +key.slice(14, 16); };

  function keys(api, e) {
    const t = e.target; if (t && /^(INPUT|TEXTAREA|SELECT)$/.test(t.tagName)) return;
    if (e.metaKey || e.ctrlKey || e.altKey) return;
    const { go, date, mode, today, ui } = api;
    const map = { t: () => go({ date: today }), n: () => openEditor(api, draftAt(api, date, null)), m: () => go({ view: 'month' }), w: () => go({ view: 'week' }), d: () => go({ view: 'day' }), a: () => go({ view: 'agenda' }),
      ArrowLeft: () => go({ date: addDays(date, mode === 'month' || mode === 'week' ? -7 : -1) }), ArrowRight: () => go({ date: addDays(date, mode === 'month' || mode === 'week' ? 7 : 1) }),
      ArrowUp: () => go({ date: addDays(date, -7) }), ArrowDown: () => go({ date: addDays(date, 7) }), Escape: () => { if (ui.editor || ui.pick || ui.quick) { ui.editor = ui.pick = ui.quick = null; api.ctx.act.redraw && api.ctx.act.redraw(); } } };
    const f = map[e.key] || map[(e.key || '').toLowerCase()];
    if (f) { e.preventDefault(); f(); }
  }

  // ---------- filters
  function filterBar(api) {
    const { k, S, ctx } = api; const { h, chip, btn } = k;
    const set = (id, on) => { const hide = new Set(S.cal.prefs.hide); if (on) hide.delete(id); else hide.add(id); ctx.act.cal('prefs', { patch: { hide: [...hide] } }); };
    const courses = (ctx.courseViews || []).filter((c) => !c.hidden);
    const menu = api.ui.courseMenu ? h('div', { class: 'calmenu', role: 'group', 'aria-label': 'Courses' },
      courses.map((c) => h('label', { class: 'calcheck' }, h('input', { type: 'checkbox', checked: !S.hiddenCourses.has(String(c.id)), on: { change: (e) => { const hide = new Set(S.cal.prefs.hiddenCourses); if (e.target.checked) hide.delete(String(c.id)); else hide.add(String(c.id)); ctx.act.cal('prefs', { patch: { hiddenCourses: [...hide] } }); } } }), k.dot(c.color), c.name))) : null;
    return h('div', { class: 'row calfilters' },
      ctx.settings.features.assignments && !ctx.restricted ? chip('Due dates', S.show.assignments, () => set('assignments', !S.show.assignments)) : null,
      chip('School day', S.show.school, () => set('school', !S.show.school)),
      chip('My events', S.show.personal, () => set('personal', !S.show.personal)),
      courses.length ? h('span', { class: 'calpop' }, btn(S.hiddenCourses.size ? `Courses (${courses.length - S.hiddenCourses.size} of ${courses.length})` : 'All courses', () => { api.ui.courseMenu = !api.ui.courseMenu; ctx.act.redraw && ctx.act.redraw(); }, { kind: 'quiet' }), menu) : null,
      !S.live.timetables.length ? btn('Set up your school schedule', () => ctx.act.go('settings', { tab: 'schedule' }), { kind: 'quiet', title: 'Classes with their real times, rotation and holidays' }) : null);
  }

  // ---------- chips and blocks
  const dueChip = (k, r) => {
    const t = r.due.time && r.due.time !== '23:59' ? ` ${clockText(+r.due.time.slice(0, 2) * 60 + +r.due.time.slice(3, 5), true)}` : '';
    return k.h('a', { class: 'due' + (r.completedLocal || r.state === 'done' ? ' done' : ''), on: { click: (e) => e.stopPropagation() }, href: r.url || null, target: '_blank', rel: 'noopener noreferrer', style: { '--c': r.courseColor }, title: `Due${t}: ${r.title} (${r.courseName}). A Schoology deadline: Nexus never changes it.` },
      k.h('i', { 'aria-hidden': 'true' }), k.h('span', {}, r.title), t ? k.h('small', {}, t.trim()) : null);
  };
  /** A deadline on the hours: its top edge is the minute it is due. Hollow and fixed, so it never reads as something planned. */
  const dueAt = (k, p, startH) => {
    const r = p.r, t = clockText(p.from, true);
    return k.h('a', { class: 'dueat' + (r.completedLocal || r.state === 'done' ? ' done' : ''), href: r.url || null, target: '_blank', rel: 'noopener noreferrer', on: { click: (e) => e.stopPropagation() },
      style: { '--c': r.courseColor, top: ((Math.min(p.from, 1440 - 28) - startH * 60) * HOUR / 60) + 'px', left: `calc(${(p.col / p.cols) * 100}% + 1px)`, width: `calc(${100 / p.cols}% - 3px)` }, title: `Due ${t}: ${r.title} (${r.courseName})` },
      k.h('span', {}, r.title), k.h('small', {}, t));
  };
  const dueMany = (api, p, startH, date) => api.k.h('button', { type: 'button', class: 'dueat', title: 'Open this day', on: { click: (e) => { e.stopPropagation(); api.go({ view: 'day', date }); } },
    style: { '--c': 'currentColor', top: ((Math.min(p.from, 1440 - 28) - startH * 60) * HOUR / 60) + 'px', left: `calc(${(p.col / p.cols) * 100}% + 1px)`, width: `calc(${100 / p.cols}% - 3px)` } },
  api.k.h('span', {}, `${p.many} due`), api.k.h('small', {}, clockText(p.from, true)));
  const eventChip = (api, o, date, opts = {}) => {
    const { k, ui } = api; const e = o.event, sl = slice(o, date);
    const time = e.allDay || opts.noTime ? '' : clockText(minutesOf(o.start), true);
    return k.h('button', { type: 'button', class: 'ev' + (isBanner(o, date) ? ' banner' : '') + (sl.first ? '' : ' cont') + (sl.last ? '' : ' more'), style: { '--c': o.color }, 'data-event': e.id, 'data-occ': o.occurrence, 'data-date': date,
      title: `${e.title}${e.location ? ' · ' + e.location : ''}`, on: { click: (ev) => { ev.stopPropagation(); openOne(api, o); }, pointerdown: (ev) => beginDrag(api, ev, o, date, 'month') } },
      time ? k.h('small', {}, time) : null, k.h('span', {}, e.title));
  };

  // ---------- month
  function monthGrid(api) {
    const { k, S, ctx, ui, date, today } = api; const { h } = k;
    const first = monthStart(date), ws = S.cal.prefs.weekStart;
    const start = weekStartOf(first, ws), rows = Math.ceil(((weekdayOf(first) - (ws === 2 ? 1 : 0) + 7) % 7 + new Date(+first.slice(0, 4), +first.slice(5, 7), 0).getDate()) / 7);
    const names = Array.from({ length: 7 }, (_, i) => WEEKDAYS[(i + (ws === 2 ? 1 : 0)) % 7]);
    const cells = [];
    for (let i = 0; i < rows * 7; i++) {
      const d = addDays(start, i), it = itemsOn(ctx, S, d), inMonth = d.slice(0, 7) === first.slice(0, 7);
      const banners = it.events.filter((o) => isBanner(o, d)), timed = it.events.filter((o) => !isBanner(o, d));
      const lines = [...banners.map((o) => ({ el: eventChip(api, o, d) })), ...it.due.map((r) => ({ el: dueChip(k, r) })), ...timed.map((o) => ({ el: eventChip(api, o, d) }))];
      const room = 3, shown = lines.slice(0, lines.length > room + 1 ? room : lines.length);
      const school = it.school && it.school.state === 'closed' ? h('div', { class: 'closed', title: it.school.exceptionName || 'No school' }, it.school.exceptionName || 'No school')
        : it.school && it.school.state === 'school' ? h('span', { class: 'rot', title: [it.school.label, it.school.exceptionName].filter(Boolean).join(' · ') || 'School day' }, it.school.rotationIndex !== null && it.school.label ? it.school.label.replace(/ day$/i, '') : '') : null;
      cells.push(h('div', { class: 'cell' + (d === today ? ' today' : '') + (inMonth ? '' : ' out') + (d === date ? ' sel' : ''), role: 'gridcell', 'data-date': d, 'aria-label': `${dateText(d, { weekday: 'long', month: 'long', day: 'numeric' })}: ${lines.length} items`,
        on: { click: () => openQuick(api, { start: d, end: d }), dblclick: () => api.go({ view: 'day', date: d }) } },
        h('div', { class: 'cellhead' }, h('button', { type: 'button', class: 'num', title: 'Open this day', on: { click: (e) => { e.stopPropagation(); api.go({ view: 'day', date: d }); } } }, d.slice(8).replace(/^0/, '')), school),
        shown.map((l) => l.el),
        lines.length > shown.length ? h('button', { type: 'button', class: 'moreitems', on: { click: (e) => { e.stopPropagation(); api.go({ view: 'day', date: d }); } } }, `+${lines.length - shown.length} more`) : null));
    }
    return h('div', { class: 'calmonth', role: 'grid', 'aria-label': dateText(date, { month: 'long', year: 'numeric' }), style: { '--rows': String(rows) } },
      names.map((n) => h('div', { class: 'wd', role: 'columnheader' }, n)), cells);
  }

  // ---------- week and day
  /** Lays overlapping blocks side by side. Returns the same items with a column and the number of columns in their cluster. */
  function layout(items) {
    const sorted = items.slice().sort((a, b) => a.from - b.from || b.to - a.to);
    const out = []; let cluster = [], end = -1;
    const flush = () => { const cols = Math.max(1, ...cluster.map((c) => c.col + 1)); for (const c of cluster) c.cols = cols; out.push(...cluster); cluster = []; };
    for (const it of sorted) {
      if (cluster.length && it.from >= end) { flush(); end = -1; }
      const used = new Set(cluster.filter((c) => c.to > it.from).map((c) => c.col)); let col = 0; while (used.has(col)) col++;
      it.col = col; cluster.push(it); end = Math.max(end, it.to);
    }
    flush();
    return out;
  }

  function timeGrid(api, days) {
    const { k, S, ctx, ui, today } = api; const { h } = k;
    const per = days.map((d) => ({ d, it: itemsOn(ctx, S, d) }));
    // Anything that starts earlier or later than the usual day widens the grid so it is never cut off.
    let lo = S.cal.prefs.dayStart * 60, hi = S.cal.prefs.dayEnd * 60;
    for (const { d, it } of per) {
      for (const o of it.events) if (!isBanner(o, d)) { const s = slice(o, d); lo = Math.min(lo, s.from); hi = Math.max(hi, s.to); }
      if (it.school && it.school.state === 'school') for (const b of it.school.blocks) { lo = Math.min(lo, b.startMinute); hi = Math.max(hi, b.endMinute); }
      for (const r of it.due) { const m = dueMinute(r); if (m !== null) { lo = Math.min(lo, m); hi = Math.max(hi, Math.min(1440, m + 30)); } }
    }
    const startH = Math.floor(lo / 60), endH = Math.min(24, Math.ceil(hi / 60)), span = (endH - startH) * HOUR;
    ui.gridStart = startH;
    const firsts = [];
    for (const { d, it } of per) { for (const o of it.events) if (!isBanner(o, d)) firsts.push(slice(o, d).from); if (it.school && it.school.state === 'school') for (const b of it.school.blocks) firsts.push(b.startMinute); }
    ui.focusMinute = firsts.length ? Math.min(...firsts) : undefined;
    const head = h('div', { class: 'tghead' }, h('div', { class: 'gutter' }), per.map(({ d, it }) => {
      const banners = it.events.filter((o) => isBanner(o, d));
      return h('div', { class: 'tgday' + (d === today ? ' today' : ''), 'data-date': d },
        h('button', { type: 'button', class: 'dayname', on: { click: () => api.go({ view: 'day', date: d }) } }, h('span', {}, WEEKDAYS[weekdayOf(d)]), h('b', {}, d.slice(8).replace(/^0/, ''))),
        it.school && it.school.state === 'closed' ? h('div', { class: 'closed' }, it.school.exceptionName || 'No school')
          : it.school && it.school.state === 'school' && (it.school.label || it.school.exceptionName) ? h('div', { class: 'schoolnote', title: 'Your school day' }, [it.school.label, it.school.exceptionName && !String(it.school.label || '').includes(it.school.exceptionName) ? it.school.exceptionName : ''].filter(Boolean).join(' · ')) : null,
        banners.map((o) => eventChip(api, o, d)), it.due.map((r) => dueChip(k, r)));
    }));
    const hours = []; for (let hr = startH; hr < endH; hr++) hours.push(h('div', { class: 'hr', style: { top: ((hr - startH) * HOUR) + 'px' } }, hr === startH ? '' : clockText(hr * 60, true)));
    const cols = per.map(({ d, it }) => {
      const blocks = [];
      if (it.school && it.school.state === 'school') for (const b of it.school.blocks) {
        blocks.push(h('div', { class: 'cls' + (b.kind === 'classPeriod' ? '' : ' quiet'), style: { '--c': classColor(S, b), top: ((b.startMinute - startH * 60) * HOUR / 60) + 'px', height: Math.max(14, (b.endMinute - b.startMinute) * HOUR / 60 - 1) + 'px' }, title: `${b.title} · ${clockText(b.startMinute)}–${clockText(b.endMinute)}${b.room ? ' · ' + b.room : ''}` },
          h('b', {}, b.title), h('small', {}, `${clockText(b.startMinute, true)}–${clockText(b.endMinute, true)}${b.room ? ' · ' + b.room : ''}`)));
      }
      const timed = it.events.filter((o) => !isBanner(o, d)).map((o) => { const sl = slice(o, d); return { o, from: sl.from, to: sl.to, sl }; });
      // Three or more due at one minute share a mark in the week, where each alone would be too narrow to read; the day shows them all.
      const dues = new Map(); for (const r of it.due) { const m = dueMinute(r); if (m !== null) dues.set(m, [...(dues.get(m) || []), r]); }
      for (const [m, rs] of dues) { if (days.length > 1 && rs.length > 2) timed.push({ many: rs.length, from: m, to: m + 30 }); else for (const r of rs) timed.push({ r, from: m, to: m + 30 }); }
      const placed = layout(timed).map((p) => (p.many ? dueMany(api, p, startH, d) : p.r ? dueAt(k, p, startH) : h('button', { type: 'button', class: 'ev blockev' + (p.sl.first ? '' : ' cont') + (p.sl.last ? '' : ' more') + (ui.drag && ui.drag.id === p.o.event.id && ui.drag.occ === p.o.occurrence ? ' dragging' : ''),
        style: { '--c': p.o.color, top: ((p.from - startH * 60) * HOUR / 60) + 'px', height: Math.max(18, (p.to - p.from) * HOUR / 60 - 1) + 'px', left: `calc(${(p.col / p.cols) * 100}% + 1px)`, width: `calc(${100 / p.cols}% - 3px)` },
        'data-event': p.o.event.id, 'data-occ': p.o.occurrence, 'data-date': d, title: `${p.o.event.title} · ${clockText(minutesOf(p.o.start))}–${clockText(minutesOf(p.o.end))}`,
        on: { click: (ev) => { ev.stopPropagation(); openOne(api, p.o); }, pointerdown: (ev) => beginDrag(api, ev, p.o, d, 'grid') } },
        h('b', {}, p.o.event.title), h('small', {}, `${clockText(minutesOf(p.o.start), true)}–${clockText(minutesOf(p.o.end), true)}${p.o.event.location ? ' · ' + p.o.event.location : ''}`), p.sl.last ? h('i', { class: 'grip', 'aria-hidden': 'true' }) : null)));
      const now = d === today ? h('div', { class: 'now', style: { top: ((nowMinutes(ctx) - startH * 60) * HOUR / 60) + 'px' }, 'aria-hidden': 'true' }) : null;
      return h('div', { class: 'tgcol' + (d === today ? ' today' : ''), 'data-date': d, style: { height: span + 'px' },
        on: { pointerdown: (e) => { if (e.target === e.currentTarget) beginDrag(api, e, null, d, 'create'); }, click: (e) => { if (e.target !== e.currentTarget) return; openQuick(api, E.drag({ mode: 'create', grabDay: d, grabMinute: minuteAt(api, e.currentTarget, e.clientY), day: d, minute: null })); } } }, blocks, placed, now);
    });
    const empty = !per.some(({ it }) => it.school || it.events.length || it.due.length);
    return h('div', { class: 'tg' + (days.length === 1 ? ' one' : ''), style: { '--days': String(days.length) } }, head,
      h('div', { class: 'tgbody' }, h('div', { class: 'tgscroll', style: { height: span + 'px' } }, h('div', { class: 'gutter', style: { height: span + 'px' } }, hours), cols)),
      empty ? h('p', { class: 'muted small calhint' }, days.length === 1 ? 'Nothing this day. Click anywhere to add an event.' : 'Nothing this week. Click anywhere to add an event.') : null);
  }

  // ---------- agenda
  function agenda(api) {
    const { k, S, ctx, date, today, ui } = api; const { h } = k;
    const count = ui.agendaDays || 14;
    const rows = [];
    for (let i = 0; i < count; i++) {
      const d = addDays(date, i), it = itemsOn(ctx, S, d);
      const classes = it.school && it.school.state === 'school' ? it.school.blocks.filter((b) => b.kind === 'classPeriod') : [];
      const closed = it.school && it.school.state === 'closed';
      if (!it.events.length && !it.due.length && !classes.length && !closed && i !== 0) continue;
      const line = (time, el, cls) => h('li', { class: 'ag ' + (cls || '') }, h('span', { class: 'time' }, time), el);
      rows.push(h('section', { class: 'agday' + (d === today ? ' today' : '') },
        h('header', {}, h('b', {}, d === today ? 'Today' : d === addDays(today, 1) ? 'Tomorrow' : dateText(d, { weekday: 'long' })), h('span', { class: 'muted' }, dateText(d, { month: 'short', day: 'numeric' })),
          it.school && it.school.state === 'school' && it.school.label ? h('small', { class: 'tag' }, it.school.label) : null, closed ? h('small', { class: 'tag' }, it.school.exceptionName || 'No school') : null),
        h('ul', {},
          it.due.map((r) => line('Due', dueChip(k, r), 'dueline')),
          it.events.map((o) => line(o.event.allDay ? 'All day' : `${clockText(minutesOf(o.start), true)}–${clockText(minutesOf(o.end), true)}`, eventChip(api, o, d, { noTime: true }))),
          classes.map((b) => line(`${clockText(b.startMinute, true)}–${clockText(b.endMinute, true)}`, h('div', { class: 'clsrow', style: { '--c': classColor(S, b) }, title: 'From your school schedule' }, h('i', { 'aria-hidden': 'true' }), h('span', {}, b.title), b.room ? h('small', {}, b.room) : null), 'clsline')),
          !it.events.length && !it.due.length && !classes.length && !closed ? [h('li', { class: 'ag none' }, h('span', { class: 'muted small' }, 'Nothing planned.'))] : null)));
    }
    const nothing = !rows.length;
    return h('div', { class: 'agenda' }, rows.length ? rows : h('p', { class: 'muted' }, 'Nothing for the next two weeks.'),
      h('div', { class: 'row' }, k.btn('Show two more weeks', () => { ui.agendaDays = count + 14; ctx.act.redraw && ctx.act.redraw(); }, { kind: 'quiet' })),
      nothing ? h('p', { class: 'muted small' }, 'Add an event with New event, or set up your school schedule in Settings.') : null);
  }

  // ---------- creating, editing, deleting
  function draftAt(api, date, minute, allDay) {
    const start = minute === null || minute === undefined ? `${date}T09:00` : `${date}T${pad(Math.floor(minute / 60))}:${pad(minute % 60)}`;
    const end = E.fromWall(E.wall(start) + 60);
    return allDay ? { title: '', allDay: true, start: date, end: date, category: 'personal', location: '', notes: '', recurrence: null, isNew: true } : { title: '', allDay: false, start, end, category: 'personal', location: '', notes: '', recurrence: null, isNew: true };
  }
  function fromOccurrence(api, o) {
    const e = o.event;
    const d = { ...clone(e), start: o.start, end: o.end, occurrence: o.occurrence, series: e.recurrence ? { start: e.start, end: e.end } : null, isNew: false };
    return { ...d, opened: clone(d) };                  // what Save compares with: only what was changed here is written, so what arrives meanwhile stays
  }
  const redraw = (api) => { api.ctx.act.redraw && api.ctx.act.redraw(); };
  /** An event from Google is only shown here. Its own page is where it can be changed. */
  function openOne(api, o) { if (!o.event.google) openEditor(api, fromOccurrence(api, o)); else if (o.event.link) root.open(o.event.link, '_blank', 'noopener'); }
  function openEditor(api, d) { api.ui.editor = d; api.ui.quick = null; redraw(api); }
  function openQuick(api, { start, end }) { const allDay = start.length === 10; api.ui.quick = { ...draftAt(api, start.slice(0, 10), null, allDay), start, end }; redraw(api); }

  function quickPop(api) {
    const { k, ui } = api; const { h, btn } = k; const q = ui.quick;
    const input = h('input', { type: 'text', class: 'q-title', placeholder: q.allDay ? `Add to ${dateText(q.start, { weekday: 'long', month: 'short', day: 'numeric' })}` : `Add at ${clockText(minutesOf(q.start))}`, maxlength: 200, 'aria-label': 'Event title' });
    const save = async () => { const title = input.value.trim(); if (!title) return; const r = await api.cal('saveEvent', { event: { ...q, title, isNew: undefined } }); ui.quick = null; if (r && r.ok) note(api, `Added “${title}”`, { remove: [r.id] }); redraw(api); };
    queueMicrotask(() => input.focus());
    return h('div', { class: 'quick', role: 'dialog', 'aria-label': 'Quick event' },
      input, h('div', { class: 'row' }, btn('Add', save, { kind: 'primary' }), btn('More options', () => openEditor(api, { ...q, title: input.value.trim() }), { kind: 'quiet' }), btn('Cancel', () => { ui.quick = null; redraw(api); }, { kind: 'quiet' })));
  }

  function editorDialog(api) {
    const { k, ui } = api; const { h, btn, field } = k; const d = ui.editor;
    const close = () => { ui.editor = null; redraw(api); };
    const set = (patch) => { Object.assign(d, patch); };
    const timed = !d.allDay;
    const part = (s, i) => (i === 0 ? s.slice(0, 10) : s.slice(11, 16) || '09:00');
    const when = (which) => {
      const date = h('input', { type: 'date', value: d[which].slice(0, 10), 'aria-label': which === 'start' ? 'Start date' : 'End date', on: { change: (e) => { if (e.target.value) { set({ [which]: e.target.value + (d.allDay ? '' : 'T' + (d[which].slice(11, 16) || '09:00')) }); fixEnd(which); redraw(api); } } } });
      const time = d.allDay ? null : h('input', { type: 'time', value: d[which].slice(11, 16), step: 300, 'aria-label': which === 'start' ? 'Start time' : 'End time', on: { change: (e) => { if (e.target.value) { set({ [which]: d[which].slice(0, 10) + 'T' + e.target.value }); fixEnd(which); redraw(api); } } } });
      return h('div', { class: 'row nowrap' }, date, time);
    };
    // Moving the start carries the end along; an end before the start is pulled back to the start.
    const fixEnd = (which) => { if (which === 'start' && d.__len !== undefined) { d.end = d.allDay ? iso(day(d.start) + d.__len) : E.fromWall(E.wall(d.start) + d.__len); } if (d.allDay ? d.end < d.start : E.wall(d.end) < E.wall(d.start)) d.end = d.start; };
    d.__len = d.allDay ? day(d.end) - day(d.start) : E.wall(d.end) - E.wall(d.start);
    const rule = d.recurrence;
    const freq = h('select', { 'aria-label': 'Repeat', on: { change: (e) => { const f = e.target.value; set({ recurrence: f ? { frequency: f, interval: (rule && rule.interval) || 1, ...(f === 'weekly' ? { weekdays: [weekdayOf(d.start) + 1] } : {}) } : null }); redraw(api); } } },
      [['', 'Does not repeat'], ['daily', 'Every day'], ['weekdays', 'Every weekday'], ['weekly', 'Every week'], ['monthly', 'Every month'], ['yearly', 'Every year']].map(([v, t]) => h('option', { value: v, selected: (rule ? rule.frequency : '') === v }, t)));
    const unit = rule ? ({ daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' })[rule.frequency] : null;
    const repeat = rule ? h('div', { class: 'stack' },
      unit ? h('div', { class: 'row' }, h('span', {}, 'Every'), h('input', { type: 'number', min: 1, max: 99, value: String(rule.interval || 1), class: 'tiny', 'aria-label': 'Interval', on: { change: (e) => { rule.interval = Math.min(99, Math.max(1, Math.floor(+e.target.value) || 1)); } } }), h('span', {}, unit + ((rule.interval || 1) > 1 ? 's' : ''))) : null,
      rule.frequency === 'weekly' ? h('div', { class: 'row', role: 'group', 'aria-label': 'Repeat on' }, WEEKDAYS.map((n, i) => k.chip(n, (rule.weekdays || []).includes(i + 1), () => { const set2 = new Set(rule.weekdays || []); if (set2.has(i + 1)) set2.delete(i + 1); else set2.add(i + 1); if (!set2.size) set2.add(weekdayOf(d.start) + 1); rule.weekdays = [...set2].sort(); redraw(api); }))) : null,
      h('div', { class: 'row' }, h('span', {}, 'Ends'), h('select', { 'aria-label': 'Ends', on: { change: (e) => { if (e.target.value === 'never') delete rule.until; else rule.until = rule.until || addDays(d.start.slice(0, 10), 90); redraw(api); } } },
        h('option', { value: 'never', selected: !rule.until }, 'Never'), h('option', { value: 'on', selected: !!rule.until }, 'On')),
        rule.until ? h('input', { type: 'date', value: rule.until, 'aria-label': 'Last day', on: { change: (e) => { if (e.target.value) rule.until = e.target.value; } } }) : null)) : null;
    const title = h('input', { type: 'text', value: d.title, maxlength: 200, placeholder: 'Title', class: 'q-title', 'aria-label': 'Title', on: { input: (e) => { d.title = e.target.value; } } });
    const problem = h('p', { class: 'warn small', role: 'alert' });
    const save = async () => {
      if (!d.title.trim()) { problem.textContent = 'Give the event a title.'; title.focus(); return; }
      const event = { ...d, title: d.title.trim() }; for (const key of ['__len', 'isNew', 'series', 'occurrence', 'opened']) delete event[key];
      const ruled = d.isNew || JSON.stringify(d.recurrence) !== JSON.stringify(d.opened.recurrence);
      if (ruled && d.recurrence && d.recurrence.frequency === 'weekly') event.recurrence = { weekStart: api.S.cal.prefs.weekStart, ...d.recurrence };      // which weeks "every other week" means belongs to the rule once it is made
      const patch = d.isNew ? null : E.patchOf(event, d.opened);
      if (patch && !Object.keys(patch).length) return close();
      if (!d.isNew && d.series) { ui.pick = { kind: 'save', d, patch }; ui.editor = null; redraw(api); return; }
      const before = !d.isNew ? clone(api.S.cal.events[d.id]) : null;
      const r = d.isNew ? await api.cal('saveEvent', { event: { ...event, id: undefined } }) : await api.cal('editRepeat', { id: d.id, scope: 'all', patch });
      ui.editor = null;
      if (r && r.ok) note(api, d.isNew ? `Added “${event.title}”` : `Saved “${event.title}”`, d.isNew ? { remove: [r.id] } : { restore: [before] });
      redraw(api);
    };
    const remove = () => {
      if (d.series) { ui.pick = { kind: 'remove', d }; ui.editor = null; redraw(api); return; }
      const before = clone(api.S.cal.events[d.id]);
      ui.editor = null; api.cal('removeEvent', { id: d.id }).then(() => { note(api, `Deleted “${d.title}”`, { restore: [before] }); redraw(api); });
    };
    queueMicrotask(() => { if (d.isNew && !d.title) title.focus(); });
    return h('div', { class: 'modalback', on: { mousedown: (e) => { if (e.target === e.currentTarget) close(); } } },
      h('div', { class: 'modal evmodal', role: 'dialog', 'aria-modal': 'true', 'aria-label': d.isNew ? 'New event' : 'Edit event', tabindex: '-1', on: { keydown: (e) => { if (e.key === 'Escape') { e.stopPropagation(); close(); } else if (e.key === 'Enter' && e.target.tagName === 'INPUT' && e.target.type === 'text') { e.preventDefault(); save(); } } } },
        h('div', { class: 'sechead' }, h('h2', {}, d.isNew ? 'New event' : 'Edit event'), btn(k.ico('close', 16), close, { kind: 'quiet', aria: 'Close' })),
        h('div', { class: 'stack' }, title,
          h('label', { class: 'row calcheck' }, h('input', { type: 'checkbox', checked: d.allDay, on: { change: (e) => { const on = e.target.checked; set(on ? { allDay: true, start: d.start.slice(0, 10), end: d.end.slice(0, 10) } : { allDay: false, start: d.start.slice(0, 10) + 'T09:00', end: d.start.slice(0, 10) + 'T10:00' }); redraw(api); } } }), 'All day'),
          h('div', { class: 'whenrow' }, field('Starts', when('start')), field('Ends', when('end'))),
          field('Repeat', freq), repeat,
          h('div', { class: 'grid2' }, field('Kind', h('select', { 'aria-label': 'Kind', on: { change: (e) => { d.category = e.target.value; } } }, E.CATEGORIES.map((c) => h('option', { value: c, selected: d.category === c }, CATEGORY_NAMES[c])))),
            field('Place', h('input', { type: 'text', value: d.location, maxlength: 200, on: { input: (e) => { d.location = e.target.value; } } }))),
          field('Notes', h('textarea', { rows: 3, maxlength: 4000, on: { input: (e) => { d.notes = e.target.value; } } }, d.notes || '')),
          problem,
          h('div', { class: 'row between' }, d.isNew ? h('span') : btn('Delete', remove, { kind: 'danger' }), h('div', { class: 'row' }, btn('Cancel', close, { kind: 'quiet' }), btn(d.isNew ? 'Add event' : 'Save', save, { kind: 'primary' }))))));
  }

  /** "Which events?" for a repeating one: this repeat, this and the ones after it, or the whole series. */
  function scopeDialog(api) {
    const { k, ui } = api; const { h, btn } = k; const p = ui.pick;
    const close = () => { ui.pick = null; redraw(api); };
    const e = api.S.cal.events[p.d.id]; const before = clone(e);
    const run = async (scope) => {
      ui.pick = null;
      if (p.kind === 'remove') {
        await api.cal('removeEvent', { id: e.id, occurrence: p.d.occurrence, scope });
        note(api, `Deleted “${e.title}”`, { restore: [before] });
      } else {
        const r = await api.cal('editRepeat', { id: e.id, occurrence: p.d.occurrence, scope, patch: p.patch });
        note(api, `Saved “${e.title}”`, { restore: [before], remove: r && r.id && r.id !== e.id ? [r.id] : [] });
      }
      redraw(api);
    };
    return h('div', { class: 'modalback', on: { mousedown: (ev) => { if (ev.target === ev.currentTarget) close(); } } },
      h('div', { class: 'modal scope', role: 'dialog', 'aria-modal': 'true', 'aria-label': 'Which events?', tabindex: '-1', on: { keydown: (ev) => { if (ev.key === 'Escape') close(); } } },
        h('h2', {}, p.kind === 'remove' ? 'Delete which events?' : 'Change which events?'),
        h('div', { class: 'stack' }, btn('This event only', () => run('this'), { kind: 'primary' }), btn('This and following events', () => run('following')), btn('All events in the series', () => run('all')), btn('Cancel', close, { kind: 'quiet' }))));
  }

  // ---------- undo
  function note(api, text, undo) { api.ui.toast = { text, undo, at: Date.now() }; clearTimeout(api.ui.toastTimer); api.ui.toastTimer = setTimeout(() => { api.ui.toast = null; redraw(api); }, 9000); }
  function toast(api) {
    const { k, ui } = api; const t = ui.toast;
    return k.h('p', { class: 'undo caltoast', role: 'status' }, t.text + '. ', t.undo ? k.btn('Undo', async () => {
      ui.toast = null;
      if (t.undo.restore && t.undo.restore.length) await api.cal('setEntities', { events: t.undo.restore });
      for (const id of t.undo.remove || []) await api.cal('removeEvent', { id });
      redraw(api);
    }, { kind: 'quiet' }) : null);
  }

  // ---------- dragging
  const gridStart = (api) => (api.ui.gridStart === undefined ? api.S.cal.prefs.dayStart : api.ui.gridStart);
  /** Minutes after midnight at a height on the screen, in one day's column. */
  const minuteAt = (api, column, y) => (y - column.getBoundingClientRect().top) / HOUR * 60 + gridStart(api) * 60;

  /**
   * Press and drag: one of your own events moves by what the pointer moves, its lower edge changes the end, and empty time
   * draws a new event. Escape puts everything back. A click with no movement opens the editor. What a drag means is E.drag.
   */
  function beginDrag(api, ev, o, date, where) {
    if (ev.button !== 0 || (ev.pointerType === 'touch') || (o && o.event.google)) return;
    const el = ev.currentTarget, from = { x: ev.clientX, y: ev.clientY };
    const mode = where === 'create' ? 'create' : where === 'grid' && ev.target.classList.contains('grip') ? 'end' : 'move';
    const timed = where !== 'month' && !(o && o.event.allDay);
    const doc = el.ownerDocument, rootNode = el.getRootNode();
    // The page may draw itself again during a drag (a notice fades, a sync ends), so the day is looked up, never held on to.
    const ownDay = timed ? el.closest('.tgcol').getAttribute('data-date') : null;
    const own = () => (ownDay ? rootNode.querySelector(`.tgcol[data-date="${ownDay}"]`) : null);
    const grabMinute = timed ? minuteAt(api, own(), ev.clientY) : null;
    let moved = false, result = null;
    const under = (x, y) => (rootNode.elementsFromPoint ? rootNode.elementsFromPoint(x, y) : doc.elementsFromPoint(x, y)).find((n) => n.getAttribute && n.getAttribute('data-date') && ['tgcol', 'cell', 'tgday'].some((c) => n.classList.contains(c))) || null;
    const move = (m) => {
      if (!moved && Math.hypot(m.clientX - from.x, m.clientY - from.y) < 5) return;
      if (!moved) { moved = true; try { el.setPointerCapture(ev.pointerId); } catch (_) { /* a synthetic press has no pointer */ } if (o) el.classList.add('dragging'); }
      const body = timed && rootNode.querySelector('.tgbody'), mine = own();
      if (body) { const r = body.getBoundingClientRect(); if (m.clientY > r.bottom - 20) body.scrollTop += 12; else if (m.clientY < r.top + 20) body.scrollTop -= 12; }
      const column = mode === 'move' ? under(m.clientX, m.clientY) : mine; if (!column) return;
      const day = column.getAttribute('data-date');
      result = E.drag({ mode, start: o && o.start, end: o && o.end, grabDay: date, grabMinute, day, minute: mine ? minuteAt(api, mine, m.clientY) : null });
      ghost(api, el, column, day, result);
    };
    const finish = () => {
      for (const [n, f] of heard) doc.removeEventListener(n, f, true); doc.removeEventListener('keydown', escape, true);
      el.classList.remove('dragging'); const g = rootNode.querySelector('.ghost'); if (g) g.remove();
    };
    const escape = (e) => { if (e.key !== 'Escape' || !moved) return; e.preventDefault(); e.stopPropagation(); finish(); doc.addEventListener('pointerup', () => suppressClick(el), { capture: true, once: true }); };
    const up = () => {
      finish();
      if (!moved || !result) return;
      suppressClick(el);
      if (mode === 'create') openQuick(api, result); else apply(api, o, result);
    };
    // On the document: a quick pull leaves the event before it counts as a drag.
    const heard = [['pointermove', move], ['pointerup', up], ['pointercancel', finish]];
    for (const [n, f] of heard) doc.addEventListener(n, f, true);
    doc.addEventListener('keydown', escape, true);
  }
  /** The click that ends a drag goes to whatever holds both ends of it, the event or the day behind, so it is stopped before any. */
  const suppressClick = (el) => { const d = el.ownerDocument, stop = (e) => { e.stopPropagation(); e.preventDefault(); }; d.addEventListener('click', stop, { capture: true, once: true }); setTimeout(() => d.removeEventListener('click', stop, { capture: true }), 0); };
  /** Shows where the event would land, with its new times. */
  function ghost(api, el, column, day, result) {
    const rootNode = el.getRootNode(), cal = rootNode.querySelector('.cal'); let g = rootNode.querySelector('.ghost');
    if (!g) { g = el.ownerDocument.createElement('div'); g.className = 'ghost'; g.style.setProperty('--c', getComputedStyle(el).getPropertyValue('--c') || 'var(--nx-accent)'); cal.append(g); }
    const r = column.getBoundingClientRect(), host = cal.getBoundingClientRect();
    g.style.left = (r.left - host.left + 2) + 'px'; g.style.width = (r.width - 4) + 'px';
    if (column.classList.contains('tgcol') && result.start.length > 10) {
      const zero = E.dayOf(day) * 1440, first = gridStart(api) * 60, a = Math.max(first, E.wall(result.start) - zero), b = Math.min(1440, E.wall(result.end) - zero);
      g.style.top = (r.top - host.top + (a - first) * HOUR / 60) + 'px'; g.style.height = Math.max(18, (b - a) * HOUR / 60) + 'px';
      g.textContent = `${clockText(minutesOf(result.start), true)}–${clockText(minutesOf(result.end), true)}`;
    } else { g.style.top = (r.top - host.top + 28) + 'px'; g.style.height = '20px'; g.textContent = ''; }
  }
  async function apply(api, o, result) {
    const e = o.event, ui = api.ui, before = clone(e);
    if (result.start === o.start && result.end === o.end) return;
    if (e.recurrence) { ui.pick = { kind: 'save', d: fromOccurrence(api, o), patch: { ...result, allDay: e.allDay } }; redraw(api); return; }
    const r = await api.cal('editRepeat', { id: e.id, scope: 'all', patch: { ...result, allDay: e.allDay } });
    if (r && r.ok) note(api, `Moved “${e.title}”`, { restore: [before] });
    redraw(api);
  }

  root.NexusViewsCalendar = { view, itemsOn, slice, layout, setup, CATEGORY_COLORS };
})(globalThis);
