// Settings › School schedule: set up the school day once (periods, times, rotation, days off, terms) and the calendar
// and Home's Day Line use it. Every edit saves at once through the calendar store; nothing here talks to Schoology.
// The same schedule can be shared with Nexus Desk (see calendarSync), but it is fully useful without it.
(function (root) {
  'use strict';
  const T = root.NexusTimetable;
  const MIN = 60000;
  const DAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  const KINDS = [['classPeriod', 'Class'], ['lunch', 'Lunch'], ['breakTime', 'Break'], ['advisory', 'Advisory'], ['free', 'Free period'], ['passing', 'Passing time'], ['other', 'Other']];
  const PALETTE = ['#2f7d5b', '#be123c', '#4338ca', '#b45309', '#7c3aed', '#0e7490', '#a21caf', '#4d7c0f', '#c2410c', '#1d4ed8'];
  const clone = (v) => JSON.parse(JSON.stringify(v));
  const pad = (n) => String(n).padStart(2, '0');
  const hhmm = (m) => `${pad(Math.floor(m / 60) % 24)}:${pad(m % 60)}`;
  const minutes = (s) => { const m = /^(\d{1,2}):(\d{2})$/.exec(s || ''); return m ? +m[1] * 60 + +m[2] : null; };
  const todayIso = (ctx) => root.NexusAssignments.todayDate(ctx.now, ctx.offset);
  const dateText = (s) => { const [y, m, d] = s.split('-').map(Number); return new Date(y, m - 1, d).toLocaleDateString(undefined, { month: 'short', day: 'numeric', year: 'numeric' }); };
  const timeText = (m) => new Date(2000, 0, 1, Math.floor(m / 60) % 24, m % 60).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
  const low = (s) => String(s || '').toLowerCase();

  /** A time from a list, every five minutes; the end of something says how long that makes it. Any other minute can be typed. */
  function timePick(h, label, value, onPick, from) {
    const list = new Set([value]); for (let m = from === undefined ? 300 : from + 5; m < 1440; m += 5) list.add(m);
    const text = (m) => (from === undefined || m <= from ? timeText(m) : `${timeText(m)} · ${m - from} min`);
    return h('select', { 'aria-label': label, 'data-time': hhmm(value), on: { change: (e) => {
      if (e.target.value !== '') { onPick(+e.target.value); return; }
      const typed = h('input', { type: 'time', value: hhmm(value), 'aria-label': label, on: { change: (x) => { const m = minutes(x.target.value); if (m !== null) onPick(m); } } });
      e.target.replaceWith(typed); typed.focus();
    } } }, [...list].sort((a, b) => a - b).map((m) => h('option', { value: String(m), selected: m === value }, text(m))), h('option', { value: '' }, 'Another time…'));
  }

  function pane(ctx, k) {
    const { h, btn } = k;
    const ui = ctx.ui.sched = ctx.ui.sched || {};
    const cal = ctx.cal;
    const live = root.NexusCalStore.active(cal).timetables;
    const roots = live.filter((t) => !t.parentID || !live.some((p) => low(p.id) === low(t.parentID)));
    const say = (text) => { ctx.ui.schedNote = text; };
    const save = (t) => ctx.act.cal('saveTimetable', { timetable: t });
    // The screen is not drawn again while someone types, so what it shows can be older than what is stored. Each change is
    // therefore made to the stored schedule, one after the other; made to the one on screen it would undo the change before it.
    const change = (t, fn) => {
      const run = async () => { const r = await ctx.act.cal('readTimetable', { id: t.id }); if (!r || !r.ok) return r; const c = clone(r.timetable), was = r.links || {}, links = { ...was }; fn(c, links);
        const moved = [...new Set([...Object.keys(was), ...Object.keys(links)])].filter((id) => was[id] !== links[id]).map((id) => [id, links[id] || null]);
        return ctx.act.cal('saveTimetable', { timetable: c, links: Object.fromEntries(moved) }); };
      return (ui.queue = (ui.queue || Promise.resolve()).then(run, run));
    };
    const out = h('div', { class: 'stack schedpane' });
    if (!roots.length || ui.creating) { out.append(setup(ctx, k, ui, save, roots.length > 0)); }
    else {
      const sel = roots.find((t) => low(t.id) === low(ui.id)) || roots.find((t) => { const d = todayIso(ctx); return t.start <= d && (!t.end || d <= t.end); }) || roots[0];
      ui.id = sel.id;
      out.append(h('div', { class: 'row between' },
        roots.length > 1 ? h('select', { 'aria-label': 'Schedule', on: { change: (e) => { ui.id = e.target.value; ctx.act.redraw(); } } }, roots.map((t) => h('option', { value: t.id, selected: t.id === sel.id }, t.name)))
          : h('span', { class: 'small muted' }, 'Shown on Home and in Calendar.', k.help('You only have to set up your periods, times and days off once. It stays on this device and doesn’t get sent to Schoology.')),
        btn('Add another schedule', () => { ui.creating = true; ctx.act.redraw(); }, { kind: 'quiet' })));
      out.append(overview(ctx, k, sel, live, change, save), periodsCard(ctx, k, sel, change), timesCard(ctx, k, sel, change), offCard(ctx, k, sel, change), termsCard(ctx, k, sel, live, save, change), removeCard(ctx, k, sel));
    }
    const imported = importedNote(ctx, k); if (imported) out.append(imported);
    if (ctx.ui.schedNote) out.append(h('p', { class: 'small', role: 'status' }, ctx.ui.schedNote));
    return out;
  }

  // ---------- creating the first schedule
  function setup(ctx, k, ui, save, hasOthers) {
    const { h, btn, field } = k;
    const f = ui.form = ui.form || { kind: 'alternatingDays', name: 'School year', start: '', end: '', periods: 7, rotationLength: 3, firstStart: '08:00', periodMinutes: 50, gap: 5, weekdays: [2, 3, 4, 5, 6] };
    const today = todayIso(ctx), y = +today.slice(0, 4);
    if (!f.start) { f.start = (+today.slice(5, 7) >= 7 ? `${y}-08-25` : `${y - 1}-08-25`); f.end = (+today.slice(5, 7) >= 7 ? `${y + 1}-06-12` : `${y}-06-12`); }
    const shapes = [['fixedDaily', 'Same every day', 'Every school day has the same periods.'], ['weekly', 'Different each weekday', 'Monday is not Tuesday.'], ['alternatingDays', 'A / B days', 'Two day types that alternate.'], ['rotation', 'Rotating days', 'Three or more day types in turn.'], ['alternatingWeeks', 'Alternating weeks', 'A week 1 and a week 2.']];
    const input = (key, type, extra = {}) => h('input', { type, value: String(f[key]), ...extra, on: { change: (e) => { f[key] = type === 'number' ? Math.max(extra.min || 0, Math.min(extra.max || 999, Math.floor(+e.target.value) || 0)) : e.target.value; } } });
    const problem = h('p', { class: 'warn small', role: 'alert' });
    const school = field('School', h('select', { on: { change: (e) => { f.preset = e.target.value; ctx.act.redraw(); } } }, h('option', { value: '', selected: !f.preset }, 'Not listed: set it up myself'), T.PRESETS.map((x) => h('option', { value: x.id, selected: f.preset === x.id }, x.name)), f.plan ? h('option', { value: 'shared', selected: f.preset === 'shared' }, f.plan.school.name) : null));
    const find = ctx.service ? btn('Find your school', () => root.NexusViewsService.schools(ctx, k, (plan) => { f.plan = plan; f.preset = 'shared'; ctx.act.redraw(); })) : null;
    const create = async () => {
      if (f.preset) {
        const r = await save({ ...(f.preset === 'shared' ? T.fromPlan(f.plan, today) : T.fromPreset(f.preset, today)), name: f.name.trim() || 'School year' });
        if (r && r.ok) { ui.creating = false; ui.form = null; ui.id = r.id; ctx.ui.schedNote = 'Schedule created. Next, choose your classes.'; ctx.act.redraw(); }
        return;
      }
      if (!f.start || !f.end || f.end < f.start) { problem.textContent = 'The last day must come after the first day.'; return; }
      const t = T.starter({ kind: f.kind, name: f.name.trim() || 'School year', start: f.start, end: f.end, periods: f.periods, rotationLength: f.rotationLength, firstStart: minutes(f.firstStart) ?? 480, periodMinutes: f.periodMinutes, gap: f.gap, schoolWeekdays: f.weekdays });
      const r = await save(t);
      if (r && r.ok) { ui.creating = false; ui.form = null; ui.id = r.id; ctx.ui.schedNote = 'Schedule created. Next, name your classes and check the times.'; ctx.act.redraw(); }
    };
    return h('div', { class: 'card stack' }, h('h2', {}, hasOthers ? 'Another schedule' : 'Set up your schedule'), find ? h('div', { class: 'grid2 end' }, school, h('div', { class: 'row' }, find)) : school, f.preset ? field('Name', input('name', 'text', { maxlength: 80 })) : [
      h('div', { class: 'layoutpicks', role: 'group', 'aria-label': 'Shape of the school week' }, shapes.map(([id, name, line]) => h('button', { type: 'button', class: 'layoutpick', 'aria-pressed': String(f.kind === id), on: { click: () => { f.kind = id; ctx.act.redraw(); } } }, h('b', {}, name), h('small', {}, line)))),
      f.kind === 'rotation' ? field('Days in the rotation', input('rotationLength', 'number', { min: 2, max: 10 })) : null,
      h('div', { class: 'grid2' }, field('Name', input('name', 'text', { maxlength: 80 })), field('Periods a day', h('select', { on: { change: (e) => { f.periods = +e.target.value; } } }, Array.from({ length: 14 }, (_, i) => h('option', { value: String(i + 1), selected: f.periods === i + 1 }, String(i + 1)))))),
      h('div', { class: 'grid2' }, field('First day of school', input('start', 'date')), field('Last day of school', input('end', 'date'))),
      h('div', { class: 'grid3' }, field('First bell', timePick(h, 'First bell', minutes(f.firstStart) ?? 480, (m) => { f.firstStart = hhmm(m); })), field('Minutes per period', input('periodMinutes', 'number', { min: 10, max: 180 })), field('Minutes between', input('gap', 'number', { min: 0, max: 60 }))),
      h('div', { class: 'row', role: 'group', 'aria-label': 'School days' }, h('span', { class: 'small muted' }, 'School days'), DAYS.map((n, i) => k.chip(n, f.weekdays.includes(i + 1), () => { const s = new Set(f.weekdays); if (s.has(i + 1)) s.delete(i + 1); else s.add(i + 1); if (s.size) f.weekdays = [...s].sort(); ctx.act.redraw(); })))],
      problem,
      h('div', { class: 'row' }, btn('Create schedule', create, { kind: 'primary' }), hasOthers ? btn('Cancel', () => { ui.creating = false; ctx.act.redraw(); }, { kind: 'quiet' }) : null));
  }

  // ---------- what the schedule is
  function overview(ctx, k, t, live, change, save) {
    const { h, btn, field } = k;
    const edit = (fn) => change(t, fn);
    const resolved = T.resolved(t, live);
    const len = (resolved.rotationDays || []).length;
    const rot = resolved.pattern === 'rotation' && len > 1;
    const today = todayIso(ctx), inYear = today >= t.start && (!t.end || today <= t.end);
    const cur = rot && inYear ? T.rotationPosition(resolved, T.parse(today)) : null;
    const who = (resolved.rotationDays || []);
    const posDate = ctx.ui.sched.posDate || today;
    const nameField = field('Name', h('input', { type: 'text', value: t.name, maxlength: 80, on: { change: ({ target: { value } }) => edit((c) => { c.name = value.trim() || c.name; }) } }));
    const closureField = rot ? field('A day with no school', h('select', { on: { change: ({ target: { value } }) => edit((c) => { c.defaultClosure = value; }) } },
      h('option', { value: 'pause', selected: t.defaultClosure !== 'keep' }, 'Waits: next school day keeps same type'), h('option', { value: 'keep', selected: t.defaultClosure === 'keep' }, 'Counts: rotation moves on')), 'Default for new days off') : null;
    const fill = field('Fill in from a school', h('select', { on: { change: async ({ target }) => { const p = T.PRESETS.find((x) => x.id === target.value); if (!p) return;
      if (await ctx.act.confirm(`Use the timetable of ${p.name}? It replaces the days, periods, times and dates here. Your classes and days off stay.`)) { ctx.ui.sched.tpl = null; edit((c) => { Object.assign(c, T.fromPreset(p.id, today, c)); }); } else target.value = ''; } } }, h('option', { value: '' }, 'Choose…'), T.PRESETS.map((x) => h('option', { value: x.id }, x.name))));
    const others = ctx.service ? h('div', { class: 'row' }, btn('Find your school', () => root.NexusViewsService.schools(ctx, k, async (plan) => {
      if (!T.sameYear(t, plan, today)) { const year = root.NexusSchoolPlan.year(plan); if (!await ctx.act.confirm(`That one is for ${year}, so it goes next to this one. Nothing here changes.`)) return; const r = await save({ ...T.fromPlan(plan, today), name: 'School year ' + year }); if (r && r.ok) { ctx.ui.sched.id = r.id; ctx.act.redraw(); } return; }
      if (!await ctx.act.confirm(`Use the timetable of ${plan.school.name}? It replaces the days, periods, times and dates here. Your classes and days off stay.`)) return; ctx.ui.sched.tpl = null; let was = null;
      const r = await edit((c) => { was = clone(c); Object.assign(c, T.fromPlan(plan, today, c)); }); if (r && r.ok) ctx.act.toast('Your schedule changed.', ['Undo', () => edit((c) => { for (const n of Object.keys(c)) delete c[n]; Object.assign(c, was); })]);
    })),
      btn('Share this one with your school', () => (ctx.env === 'page' ? ctx.act.openPage('app/app.html#settings?' + encodeURIComponent(JSON.stringify({ tab: 'schedule' }))) : root.NexusViewsService.publish(ctx, k, 'schedules', t)), { kind: 'quiet' })) : null;
    return h('div', { class: 'card stack' }, h('h2', {}, 'This schedule'), fill, others,
      closureField ? h('div', { class: 'grid2' }, nameField, closureField) : nameField,
      h('div', { class: 'grid2' }, field('First day', h('input', { type: 'date', value: t.start, on: { change: ({ target: { value } }) => value && edit((c) => { c.start = value; }) } })), field('Last day', h('input', { type: 'date', value: t.end || '', on: { change: ({ target: { value } }) => edit((c) => { if (value) c.end = value; else delete c.end; }) } }))),
      h('div', { class: 'row', role: 'group', 'aria-label': 'School days' }, h('span', { class: 'small muted' }, 'School days'), DAYS.map((n, i) => k.chip(n, (t.schoolWeekdays || []).includes(i + 1), () => edit((c) => { const s = new Set(c.schoolWeekdays || []); if (s.has(i + 1)) s.delete(i + 1); else s.add(i + 1); c.schoolWeekdays = [...s].sort(); })))),
      rot ? h('div', { class: 'stack' },
        h('p', {}, h('b', {}, cur === null ? 'Set rotation day' : `Today is ${who[cur].label}`), k.help('If the rotation doesn’t match your school, pick a date you know and what day type it was, and it’ll count from there.')),
        h('div', { class: 'row' }, h('span', { class: 'small muted' }, 'On'), h('input', { type: 'date', value: posDate, 'aria-label': 'Date', on: { change: (e) => { ctx.ui.sched.posDate = e.target.value; } } }),
          h('span', { class: 'small muted' }, 'it is'), h('select', { 'aria-label': 'Day', on: { change: (e) => { ctx.ui.sched.pos = +e.target.value; } } }, who.map((d, i) => h('option', { value: i, selected: i === (ctx.ui.sched.pos ?? (cur ?? 0)) }, d.label))),
          btn('Set', () => edit((c) => { const date = ctx.ui.sched.posDate || today; c.anchors = (c.anchors || []).filter((a) => a.date !== date).concat({ id: T.uuid(), date, position: ctx.ui.sched.pos ?? (cur ?? 0) }); })))) : null);
  }

  // ---------- periods and classes
  function periodsCard(ctx, k, t, change) {
    const { h, btn } = k;
    const edit = (fn) => change(t, fn);
    const periods = t.periods || [];
    const classOf = (p) => (t.classes || []).find((c) => low(c.id) === low(p.classID));
    const links = (ctx.cal && ctx.cal.prefs.links) || {};
    const linkOf = (cls) => (cls ? links[low(cls.id)] || '' : '');
    const courses = (ctx.courseViews || []).filter((c) => !c.hidden || Object.values(links).includes(String(c.id)));
    const courseText = (c) => (c.section && courses.some((x) => x !== c && x.name === c.name) ? `${c.name} (${c.section})` : c.name);
    const elsewhere = (c, p, cls, l) => c.periods.some((x) => x !== p && low(x.classID) === low(cls.id)) || (c.templates || []).some((d) => (d.blocks || []).some((b) => low(b.classID) === low(cls.id))) || cls.courseID || l[low(cls.id)];
    /** The period is one of the student's courses: name and color come from it. A name typed before becomes that course and keeps its room. */
    const setCourse = (c, l, label, co) => {
      const p = c.periods.find((x) => x.label === label); if (!p) return;
      const id = String(co.id), mine = c.classes.find((x) => low(x.id) === low(p.classID));
      let cls = c.classes.find((x) => l[low(x.id)] === id);
      if (!cls && mine && !elsewhere(c, p, mine, l)) cls = mine;
      if (!cls) { cls = { id: T.uuid(), room: '', teacher: '', notes: '' }; c.classes.push(cls); }
      cls.name = co.name; if (co.color) cls.colorHex = co.color; else cls.colorHex = cls.colorHex || PALETTE[0];
      l[low(cls.id)] = id; p.classID = cls.id;
    };
    const setClass = (c, l, label, name) => {
      const p = c.periods.find((x) => x.label === label); if (!p) return;
      name = name.trim();
      if (!name) { delete p.classID; return; }
      let cls = c.classes.find((x) => low(x.name) === low(name));            // the same class in several periods is one class
      const mine = c.classes.find((x) => low(x.id) === low(p.classID));
      if (!cls && mine && !elsewhere(c, p, mine, l)) { mine.name = name; return; }      // a new name for the same class keeps its color and room
      if (!cls) { cls = { id: T.uuid(), name, colorHex: PALETTE.find((q) => !c.classes.some((x) => low(x.colorHex) === q)) || PALETTE[c.classes.length % PALETTE.length], room: '', teacher: '', notes: '' }; c.classes.push(cls); }
      p.classID = cls.id;
    };
    const hex = (cls) => { const co = courses.find((x) => String(x.id) === linkOf(cls)), v = (co && co.color) || cls.colorHex; return /^#[0-9a-f]{6}$/i.test(v) ? v : '#4338ca'; };
    const typeName = (p, cls) => h('input', { type: 'text', class: 'perclass', value: cls ? cls.name : '', placeholder: 'Class', maxlength: 60, 'aria-label': `Class for period ${p.label}`, on: { change: ({ target: { value } }) => edit((c, l) => setClass(c, l, p.label, value)) } });
    const classPick = (p, cls) => {
      if (!courses.length) return typeName(p, cls);
      const id = linkOf(cls), course = courses.find((x) => String(x.id) === id);
      const own = (t.classes || []).filter((x) => !courses.some((co) => String(co.id) === linkOf(x)) && periods.some((q) => low(q.classID) === low(x.id)));
      return h('select', { class: 'perclass', 'aria-label': `Class for period ${p.label}`, on: { change: (e) => {
        const v = e.target.value;
        if (v === 'type') { const input = typeName(p, course ? null : cls); e.target.replaceWith(input); input.focus(); return; }
        edit((c, l) => { const x = c.periods.find((q) => q.label === p.label); if (!x) return; if (!v) delete x.classID; else if (v.startsWith('own:')) x.classID = v.slice(4); else setCourse(c, l, p.label, courses.find((co) => 'course:' + co.id === v)); });
      } } }, h('option', { value: '', selected: !cls }, cls ? 'No class' : 'Choose a class…'),
        h('optgroup', { label: 'My courses' }, courses.map((co) => h('option', { value: 'course:' + co.id, selected: co === course }, courseText(co)))),
        own.length ? h('optgroup', { label: 'Other classes' }, own.map((x) => h('option', { value: 'own:' + x.id, selected: !course && x === cls }, x.name))) : null,
        h('option', { value: 'type' }, 'Type a name…'));
    };
    const rows = periods.map((p, i) => {
      const cls = classOf(p);
      return h('li', { class: 'perrow' },
        h('span', { class: 'perlabel' }, periodName(p)),
        classPick(p, cls),
        cls ? h('input', { type: 'color', value: hex(cls), 'aria-label': `Color for ${cls.name}`, on: { change: ({ target: { value } }) => { const co = courses.find((x) => String(x.id) === linkOf(cls)); if (co) ctx.act.op('setCourse', { id: co.id, patch: { color: value } }); else edit((c) => { const x = c.classes.find((q) => q.id === cls.id); if (x) x.colorHex = value; }); } } }) : h('span'),
        cls ? h('input', { type: 'text', class: 'perroom', value: cls.room || '', placeholder: 'Room', maxlength: 40, 'aria-label': `Room for ${cls.name}`, on: { change: ({ target: { value } }) => edit((c) => { const x = c.classes.find((q) => q.id === cls.id); if (x) x.room = value.trim(); }) } }) : h('span'),
        h('span', { class: 'row nogap' },
          btn('↑', () => edit((c) => { if (i > 0) { const a = c.periods[i - 1].classID, b = c.periods[i].classID; if (b) c.periods[i - 1].classID = b; else delete c.periods[i - 1].classID; if (a) c.periods[i].classID = a; else delete c.periods[i].classID; } }), { kind: 'quiet', aria: `Swap period ${p.label} with the one before`, disabled: i === 0 }),
          btn('↓', () => edit((c) => { if (i < c.periods.length - 1) { const a = c.periods[i].classID, b = c.periods[i + 1].classID; if (b) c.periods[i].classID = b; else delete c.periods[i].classID; if (a) c.periods[i + 1].classID = a; else delete c.periods[i + 1].classID; } }), { kind: 'quiet', aria: `Swap period ${p.label} with the one after`, disabled: i === periods.length - 1 })));
    });
    const paste = h('textarea', { rows: 4, placeholder: 'One class per line, in period order', 'aria-label': 'Classes in order' });
    const fillOrder = () => { const lines = paste.value.split('\n').map((s) => s.trim()).filter(Boolean).slice(0, 14); if (!lines.length) return; edit((c, l) => { lines.forEach((name, i) => { if (c.periods[i]) setClass(c, l, c.periods[i].label, name); }); }); };
    const fromCourses = () => edit((c, l) => { const list = T.everydayPeriods(c); courses.filter((x) => !x.hidden).slice(0, list.length).forEach((co, i) => setCourse(c, l, list[i].label, co)); });
    return h('div', { class: 'card stack' }, h('h2', {}, 'Periods and classes', k.help('You only set each period once and it’s used on every day that has it. If you pick a course it keeps its name and color.')),
      periods.length ? h('ul', { class: 'perlist' }, rows) : h('p', { class: 'muted' }, 'This schedule has no periods yet.'),
      h('div', { class: 'row' },
        btn('Add a period', () => edit((c) => addPeriod(c)), { kind: 'quiet' }), periods.length > 1 ? btn(`Remove ${periodName(periods[periods.length - 1])}`, () => edit((c) => removeLastPeriod(c)), { kind: 'quiet' }) : null,
        courses.length ? btn('Fill from my courses, in order', fromCourses, { kind: 'quiet', title: 'Copies course names and colors into the periods. You can still change them.' }) : null),
      h('details', { class: 'fillbox' }, h('summary', {}, 'Type or paste several at once'), h('div', { class: 'stack' }, paste, h('div', { class: 'row' }, btn('Fill periods in order', fillOrder)))));
  }
  const periodName = (p) => p.name || (String(p.label).length <= 2 ? 'Period ' + p.label : p.label);
  function addPeriod(c) {
    const label = String((c.periods || []).reduce((n, p) => Math.max(n, /^\d+$/.test(p.label) ? +p.label : 0), 0) + 1);
    c.periods.push({ label });
    for (const tpl of (c.templates || []).filter((x) => !x.special)) {
      const last = (tpl.blocks || []).slice().sort((a, b) => b.endMinute - a.endMinute)[0];
      const start = last ? last.endMinute + 5 : 480; tpl.blocks.push({ id: T.uuid(), label: 'Period ' + label, kind: 'classPeriod', startMinute: Math.min(start, 1380), endMinute: Math.min(start + 50, 1439), period: label });
    }
  }
  function removeLastPeriod(c) {
    const p = c.periods.pop(); if (!p) return;
    for (const tpl of c.templates || []) tpl.blocks = (tpl.blocks || []).filter((b) => b.period !== p.label);
  }

  // ---------- times of each day
  function timesCard(ctx, k, t, change) {
    const { h, btn } = k;
    const edit = (fn) => change(t, fn);
    const ui = ctx.ui.sched;
    // A special schedule used again and again (three weeks in January) has bells to set too; one made for a single date does not belong here.
    const templates = (t.templates || []).filter((x) => !x.special || (t.exceptions || []).filter((e) => low(e.templateID) === low(x.id)).length > 1);
    if (!templates.length) return h('div', { class: 'card stack' }, h('h2', {}, 'Times'), h('p', { class: 'muted' }, 'This schedule has no day types.'));
    const cur = templates.find((x) => low(x.id) === low(ui.tpl)) || templates[0];
    const sorted = (cur.blocks || []).slice().sort((a, b) => a.startMinute - b.startMinute || a.endMinute - b.endMinute);
    const links = (ctx.cal && ctx.cal.prefs.links) || {};
    const className = (p) => { const x = (t.classes || []).find((q) => low(q.id) === low(p.classID)), co = x && (ctx.courseViews || []).find((c) => String(c.id) === links[low(x.id)]); return co ? co.name : x ? x.name : ''; };
    const periodText = (p) => { const n = periodName(p), c = className(p); return c ? `${n} · ${c}` : n; };
    const clashes = T.overlaps(cur.blocks);
    const clash = (b) => (clashes[b.id] ? h('p', { class: 'clash', role: 'note' }, 'Overlaps ' + clashes[b.id].map((x) => { const o = cur.blocks.find((q) => q.id === x.id); return `${T.effective(t, o).block.label} by ${x.minutes} min`; }).join(', ')) : null);
    const periodPick = (b) => h('select', { class: 'blklabel', 'aria-label': 'Period', on: { change: (e) => { const to = e.target.value; edit((c) => { const x = findBlock(c, cur.id, b.id); if (x) T.setPeriod(x, to); }); } } },
      (t.periods || []).map((p) => h('option', { value: p.label, selected: low(p.label) === low(b.period) }, periodText(p))));
    const blockRow = (b) => h('li', { class: 'blkrow' + (clashes[b.id] ? ' clashing' : '') },
      b.kind === 'classPeriod' ? ((t.periods || []).some((p) => low(p.label) === low(b.period)) && !b.classID ? periodPick(b) : h('span', { class: 'blklabel' }, T.effective(t, b).cls ? `${T.effective(t, b).block.label} · ${T.effective(t, b).cls.name}` : b.label)) : h('input', { type: 'text', class: 'blklabel', value: b.label, maxlength: 40, 'aria-label': 'Name', on: { change: ({ target: { value } }) => edit((c) => { const x = findBlock(c, cur.id, b.id); if (x) x.label = value.trim() || x.label; }) } }),
      h('div', { class: 'blk-times' },
        timePick(h, `${b.label} starts`, b.startMinute, (m) => edit((c) => { const x = findBlock(c, cur.id, b.id); if (x) { const len = x.endMinute - x.startMinute; x.startMinute = m; x.endMinute = Math.min(1439, m + len); } })),
        timePick(h, `${b.label} ends`, b.endMinute, (m) => edit((c) => { const x = findBlock(c, cur.id, b.id); if (x && m > x.startMinute) x.endMinute = m; }), b.startMinute)),
      btn(k.ico('close', 14), () => edit((c) => { const tpl = c.templates.find((x) => low(x.id) === low(cur.id)); tpl.blocks = tpl.blocks.filter((x) => x.id !== b.id); if (b.kind === 'classPeriod' && b.period) { /* the period stays in the list; only this day loses it */ } }), { kind: 'quiet', aria: `Remove ${b.label}` }), clash(b));
    const kindSel = h('select', { 'aria-label': 'Add' }, KINDS.filter((x) => x[0] !== 'classPeriod').map(([v, n]) => h('option', { value: v }, n)));
    const missing = cur.special ? [] : T.everydayPeriods(t).filter((p) => !(cur.blocks || []).some((b) => b.period === p.label));
    return h('div', { class: 'card stack' }, h('h2', {}, 'Times', k.help('When each period starts and ends. You can add lunch, advisory or anything else.')),
      templates.length > 1 ? h('div', { class: 'row' }, h('span', { class: 'small muted' }, 'Day'), k.tabs(templates.map((x) => [x.id, Object.keys(T.overlaps(x.blocks)).length ? `${x.name} · overlap` : x.name]), cur.id, (id) => { ui.tpl = id; ctx.act.redraw(); }, 'Day')) : null,
      h('ul', { class: 'blklist' }, sorted.map(blockRow)),
      h('div', { class: 'row between' },
        h('div', { class: 'row' }, kindSel, btn('Add to this day', () => edit((c) => { const tpl = c.templates.find((x) => low(x.id) === low(cur.id)); const last = (tpl.blocks || []).slice().sort((a, b) => b.endMinute - a.endMinute)[0]; const start = Math.min(1380, last ? last.endMinute : 720); const kind = kindSel.value; tpl.blocks.push({ id: T.uuid(), label: (KINDS.find((x) => x[0] === kind) || [0, 'Other'])[1], kind, startMinute: start, endMinute: start + 30 }); }), { kind: 'quiet' }),
          missing.length ? btn(`Put back ${missing.map((p) => 'period ' + p.label).join(', ')}`, () => edit((c) => { const tpl = c.templates.find((x) => low(x.id) === low(cur.id)); for (const p of missing) { const last = (tpl.blocks || []).slice().sort((a, b) => b.endMinute - a.endMinute)[0]; const s = last ? last.endMinute + 5 : 480; tpl.blocks.push({ id: T.uuid(), label: 'Period ' + p.label, kind: 'classPeriod', startMinute: Math.min(s, 1380), endMinute: Math.min(s + 50, 1439), period: p.label }); } }), { kind: 'quiet' }) : null),
        !cur.special && templates.filter((x) => !x.special).length > 1 ? btn('Use these times on every day', async () => { const days = T.copyTimes(t, cur.id).filter((x) => !x.special && low(x.id) !== low(cur.id)).map((x) => `${x.name}: ${T.periodsOf(x).join(' ')}`);
          if (!await ctx.act.confirm(`Use ${cur.name}’s times on every day? Periods will be:\n${days.join('\n')}`)) return; edit((c) => { c.templates = T.copyTimes(c, cur.id); }); }, { kind: 'quiet' }) : null));
  }
  const findBlock = (c, tplId, blockId) => { const tpl = c.templates.find((x) => low(x.id) === low(tplId)); return tpl && tpl.blocks.find((b) => b.id === blockId); };

  // ---------- days off, early dismissals and corrections
  function offCard(ctx, k, t, change) {
    const { h, btn, field } = k;
    const edit = (fn) => change(t, fn);
    const ui = ctx.ui.sched; const f = ui.off = ui.off || { kind: 'closed', name: '', start: '', end: '', rotation: '', template: '', position: 0 };
    const rt = T.resolved(t, root.NexusCalStore.active(ctx.cal).timetables);
    const exceptions = (t.exceptions || []).slice().sort((a, b) => a.start.localeCompare(b.start));
    const templates = (rt.templates || []);
    const rotation = (rt.rotationDays || []);
    const what = (e) => e.kind === 'closed' ? 'No school' : e.kind === 'special' ? `Different day${(templates.find((x) => low(x.id) === low(e.templateID)) || {}).name ? ': ' + templates.find((x) => low(x.id) === low(e.templateID)).name : ''}` : `Counts as ${(rotation[e.position] || {}).label || 'another day'}`;
    const list = exceptions.map((e) => h('li', { class: 'offrow' }, h('span', { class: 'offname' }, h('b', {}, e.name || what(e)), e.name && e.name !== what(e) ? h('small', { class: 'muted' }, ' · ' + what(e)) : null),
      h('span', { class: 'small muted' }, e.start === e.end ? dateText(e.start) : `${dateText(e.start)} – ${dateText(e.end)}`),
      e.kind !== 'positionOverride' && rotation.length > 1 ? h('span', { class: 'small muted' }, e.rotation === 'keep' ? 'rotation moves on' : 'rotation waits') : h('span'),
      btn(k.ico('close', 14), () => edit((c) => { c.exceptions = c.exceptions.filter((x) => x.id !== e.id); }), { kind: 'quiet', aria: `Remove ${e.name || 'this day'}` })));
    const problem = h('p', { class: 'warn small', role: 'alert' });
    const add = () => {
      if (!f.start) { problem.textContent = 'Choose a date.'; return; }
      const end = f.end && f.end >= f.start ? f.end : f.start;
      const eff = f.rotation || t.defaultClosure || 'pause';
      const ex = { id: T.uuid(), start: f.start, end, name: f.name.trim() || (f.kind === 'closed' ? 'No school' : f.kind === 'special' ? 'Special schedule' : 'Correction'), kind: f.kind, rotation: eff, createdAt: Date.now() };
      if (f.kind === 'special') { ex.templateID = f.template || (templates[0] && templates[0].id); if (!ex.templateID) { problem.textContent = 'Make a day type first.'; return; } }
      if (f.kind === 'positionOverride') { ex.position = +f.position || 0; ex.rotation = 'keep'; }
      ui.off = { kind: f.kind, name: '', start: '', end: '', rotation: f.rotation, template: f.template, position: f.position };
      edit((c) => { c.exceptions = (c.exceptions || []).concat(ex); });
    };
    const date = (key, label) => h('input', { type: 'date', value: f[key], 'aria-label': label, on: { change: (e) => { f[key] = e.target.value; } } });
    return h('div', { class: 'card stack' }, h('h2', {}, 'Days off and special days', k.help('Holidays, snow days, early dismissals and days with a different schedule.')),
      exceptions.length ? h('ul', { class: 'offlist' }, list) : h('p', { class: 'muted small' }, 'None yet.'),
      h('div', { class: 'stack addoff' },
        f.kind === 'closed' ? h('div', { class: 'row', role: 'group', 'aria-label': 'Breaks' }, T.usualBreaks(k.today ? k.today() : T.iso(Math.floor((Date.now() - new Date().getTimezoneOffset() * 60000) / 86400000))).filter((b) => !exceptions.some((e) => low(e.name) === low(b.name) && e.end >= b.start && e.start <= b.end))
          .map((b) => k.chip(b.name, f.name === b.name && f.start === b.start, () => { f.name = b.name; f.start = b.start; f.end = b.end; ctx.act.redraw(); }))) : null,
        h('div', { class: 'row', role: 'group', 'aria-label': 'Kind' }, [['closed', 'No school'], ['special', 'Different schedule'], ...(rotation.length > 1 ? [['positionOverride', 'Counts as another day']] : [])].map(([id, n]) => k.chip(n, f.kind === id, () => { f.kind = id; ctx.act.redraw(); }))),
        h('div', { class: 'grid2' }, field('Name', h('input', { type: 'text', value: f.name, maxlength: 60, placeholder: f.kind === 'closed' ? 'Winter break' : f.kind === 'special' ? 'Early dismissal' : 'Make-up day', on: { input: (e) => { f.name = e.target.value; } } })),
          h('div', { class: 'grid2' }, field('From', date('start', 'First day')), field('To', date('end', 'Last day')))),
        f.kind === 'special' ? field('Uses the times of', h('select', { on: { change: (e) => { f.template = e.target.value; } } }, templates.map((x) => h('option', { value: x.id, selected: low(x.id) === low(f.template) }, x.name)))) : null,
        f.kind === 'positionOverride' ? field('That day follows', h('select', { on: { change: (e) => { f.position = +e.target.value; } } }, rotation.map((d, i) => h('option', { value: i, selected: i === +f.position }, d.label)))) : null,
        f.kind !== 'positionOverride' && rotation.length > 1 ? field('The rotation', h('select', { on: { change: (e) => { f.rotation = e.target.value; } } }, h('option', { value: '', selected: !f.rotation }, `Use the schedule’s choice (${t.defaultClosure === 'keep' ? 'moves on' : 'waits'})`), h('option', { value: 'pause', selected: f.rotation === 'pause' }, 'Waits for the next school day'), h('option', { value: 'keep', selected: f.rotation === 'keep' }, 'Moves on as if the day happened'))) : null,
        problem, h('div', { class: 'row' }, btn('Add', add, { kind: 'primary' }))));
  }

  // ---------- terms
  const STARTS = { twoSemesters: ['Semester 1', 'Semester 2'], threeTrimesters: ['Trimester 1', 'Trimester 2', 'Trimester 3'], fourQuarters: ['Quarter 1', 'Quarter 2', 'Quarter 3', 'Quarter 4'] };
  function termsCard(ctx, k, t, live, save, change) {
    const { h, btn, field } = k;
    const terms = live.filter((x) => low(x.parentID) === low(t.id)).sort((a, b) => a.start.localeCompare(b.start));
    const ui = ctx.ui.sched; const f = ui.term = ui.term || { name: '', start: '', end: '', restart: false, own: false };
    const editTerm = change;
    const split = async (kind) => {
      const names = STARTS[kind], a = T.parse(t.start), b = T.parse(t.end || T.iso(a + 270));
      const span = Math.max(names.length, b - a + 1);
      for (let i = 0; i < names.length; i++) {
        const s = a + Math.floor(span * i / names.length), e = a + Math.floor(span * (i + 1) / names.length) - 1;
        await save({ id: T.uuid(), name: names[i], start: T.iso(s), end: T.iso(e), parentID: t.id, inherits: true, pattern: 'rotation', cycleWeeks: 1, schoolWeekdays: [], classes: [], activities: [], templates: [], periods: [], exceptions: [], rotationDays: [], weeklyTemplates: {}, anchors: [], createdAt: 0, modifiedAt: 0 });
      }
    };
    const own = (parent, term) => {            // a term with its own days starts as a copy of the year's, with fresh ids
      const map = {}; const fresh = (id) => (map[low(id)] = T.uuid());
      term.ownDays = true; term.pattern = parent.pattern; term.cycleWeeks = parent.cycleWeeks; term.schoolWeekdays = parent.schoolWeekdays.slice(); term.defaultClosure = parent.defaultClosure;
      term.templates = (parent.templates || []).map((x) => ({ ...clone(x), id: fresh(x.id), blocks: (x.blocks || []).map((b) => ({ ...clone(b), id: T.uuid() })) }));
      term.rotationDays = (parent.rotationDays || []).map((d) => ({ ...clone(d), id: T.uuid(), templateID: d.templateID ? map[low(d.templateID)] : undefined }));
      term.weeklyTemplates = Object.fromEntries(Object.entries(parent.weeklyTemplates || {}).map(([key, id]) => [key, map[low(id)]]));
      term.anchors = [{ id: T.uuid(), date: term.start, position: 0 }];
    };
    const addTerm = async () => {
      if (!f.start || !f.end || f.end < f.start) { ctx.ui.schedNote = 'A term needs a first and a last day.'; ctx.act.redraw(); return; }
      const rp = T.resolved(t, live);
      const term = { id: T.uuid(), name: f.name.trim() || 'Term', start: f.start, end: f.end, parentID: t.id, inherits: true, restartRotation: f.restart, pattern: 'rotation', cycleWeeks: 1, schoolWeekdays: [], classes: [], activities: [], templates: [], periods: [], exceptions: [], rotationDays: [], weeklyTemplates: {}, anchors: [], createdAt: 0, modifiedAt: 0 };
      if (f.own) own(rp, term);
      ui.term = { name: '', start: '', end: '', restart: false, own: false };
      await save(term);
    };
    return h('div', { class: 'card stack' }, h('h2', {}, 'Terms', k.help('Optional semesters, trimesters or quarters. Terms inherit the year unless given their own day types, and can restart the rotation.')),
      terms.length ? h('ul', { class: 'offlist' }, terms.map((x) => h('li', { class: 'termrow' },
        h('input', { type: 'text', value: x.name, maxlength: 60, 'aria-label': 'Term name', on: { change: (e) => editTerm(x, (c) => { c.name = e.target.value.trim() || c.name; }) } }),
        h('span', { class: 'termdates' }, h('input', { type: 'date', value: x.start, 'aria-label': 'First day', on: { change: (e) => e.target.value && editTerm(x, (c) => { c.start = e.target.value; }) } }), h('input', { type: 'date', value: x.end || '', 'aria-label': 'Last day', on: { change: (e) => e.target.value && editTerm(x, (c) => { c.end = e.target.value; }) } })),
        h('span', { class: 'small muted' }, x.ownDays ? 'own days' : x.restartRotation ? 'restarts rotation' : ''),
        btn(k.ico('close', 14), async () => { if (await ctx.act.confirm(`Remove ${x.name}? The year’s schedule still applies on those days.`)) ctx.act.cal('removeTimetable', { id: x.id }); }, { kind: 'quiet', aria: `Remove ${x.name}` })))) : h('p', { class: 'muted small' }, 'No terms.'),
      !terms.length ? h('div', { class: 'row' }, h('span', { class: 'small muted' }, 'Split the year into'), Object.entries({ twoSemesters: 'Two semesters', threeTrimesters: 'Three trimesters', fourQuarters: 'Four quarters' }).map(([id, n]) => btn(n, () => split(id), { kind: 'quiet' }))) : null,
      h('details', { class: 'fillbox' }, h('summary', {}, 'Add one term'), h('div', { class: 'stack' },
        h('div', { class: 'grid3' }, field('Name', h('input', { type: 'text', value: f.name, maxlength: 60, placeholder: 'Semester 2', on: { input: (e) => { f.name = e.target.value; } } })), field('From', h('input', { type: 'date', value: f.start, on: { change: (e) => { f.start = e.target.value; } } })), field('To', h('input', { type: 'date', value: f.end, on: { change: (e) => { f.end = e.target.value; } } }))),
        h('label', { class: 'row calcheck' }, h('input', { type: 'checkbox', checked: f.restart, on: { change: (e) => { f.restart = e.target.checked; } } }), 'Start the rotation over on its first day'),
        h('label', { class: 'row calcheck' }, h('input', { type: 'checkbox', checked: f.own, on: { change: (e) => { f.own = e.target.checked; } } }), 'Give it its own day types and times (starts as a copy of the year’s)'),
        h('div', { class: 'row' }, btn('Add term', addTerm)))));
  }

  function removeCard(ctx, k, t) {
    const { h, btn } = k;
    return h('div', { class: 'card stack' }, h('h2', {}, 'Remove this schedule'),
      h('p', { class: 'small muted' }, 'Events and other schedules stay.' + (root.NexusUtil.STORE ? '' : ' If you share schedules with Nexus Desk, it is removed there too.')),
      h('div', { class: 'row' }, btn(`Remove “${t.name}”`, async () => {
        if (!await ctx.act.confirm(`Remove “${t.name}” and its terms? Your events stay.`)) return;
        const live = root.NexusCalStore.active(ctx.cal).timetables, kids = live.filter((x) => low(x.parentID) === low(t.id));
        const before = [t, ...kids].map(clone);
        for (const x of [...kids, t]) await ctx.act.cal('removeTimetable', { id: x.id });
        ctx.ui.sched.id = null; ctx.ui.schedNote = `Removed “${t.name}”. `;
        ctx.ui.schedUndo = before; ctx.act.redraw();
      }, { kind: 'danger' }), ctx.ui.schedUndo ? btn('Undo', async () => { for (const x of ctx.ui.schedUndo) await ctx.act.cal('restoreTimetable', { id: x.id }); ctx.ui.schedUndo = null; ctx.ui.schedNote = 'Restored.'; ctx.act.redraw(); }, { kind: 'quiet' }) : null));
  }

  function importedNote(ctx, k) {
    const sched = ctx.data && ctx.data.schedule;
    if (!sched || !(sched.events || []).length) return null;
    return null;
  }

  // ---------- sharing with Nexus Desk
  /** Events and schedules in both places. Nothing is shared until you have seen what would be added. */
  function calendarSync(ctx, k) {
    const { h, btn } = k;
    const box = h('div', { class: 'card stack donesync' }, h('h2', {}, 'Calendar and schedules in both places'));
    const say = h('p', { class: 'small', role: 'status' });
    const body = h('div', { class: 'stack' });
    box.append(body, say);
    if (ctx.env === 'page') { body.append(h('p', { class: 'small muted' }, 'Set this up from Nexus’s own settings page.'), btn('Open Nexus', () => ctx.act.openPage('app/app.html'))); return box; }
    const busy = async (work) => { say.textContent = 'Working…'; const r = await work(); say.textContent = r && !r.ok ? (r.error || 'Nexus Desk did not answer.') : ''; return r; };
    const count = (n, one) => `${n} ${one}${n === 1 ? '' : 's'}`;
    const show = async () => {
      const s = await ctx.act.deskSync('status');
      body.textContent = '';
      if (!s || !s.ok) { body.append(h('p', { class: 'small muted' }, (s && s.error) || 'Not available.')); return; }
      if (!s.account) { body.append(h('p', { class: 'small muted' }, 'Open Schoology while signed in first, so Nexus knows which account this is.')); return; }
      if (!s.linked) { body.append(h('p', { class: 'small muted' }, 'Connect to Nexus Desk above first.')); return; }
      if (!s.calendar && ctx.ui.calPreview) { choose(ctx.ui.calPreview); return; }
      if (!s.calendar) {
        body.append(h('p', { class: 'small' }, 'Events you add and your school schedule appear in both apps, and either can change them.'),
          h('div', { class: 'row' }, btn('Review and turn on', preview, { kind: 'primary' })));
        return;
      }
      const waiting = s.waiting || 0;
      body.append(h('p', { class: 'small', role: 'status' }, waiting ? `Waiting for Nexus Desk: ${count(waiting, 'change')} to send. Open the app.` : 'On. Changes in either place appear in both.'),
        h('div', { class: 'row' }, btn('Sync now', async () => { await busy(() => ctx.act.deskSync('now')); show(); }),
          btn('Turn off', async () => { if (!await ctx.act.confirm('Stop sharing events and schedules? What is in each place stays as it is.')) return; await busy(() => ctx.act.deskSync('calendarOff')); show(); }, { kind: 'quiet' })));
    };
    const preview = async () => { const p = await busy(() => ctx.act.deskSync('calendarPreview')); if (!p || !p.ok) return; ctx.ui.calPreview = p; show(); };
    const choose = (p) => {
      body.textContent = '';
      body.append(h('p', {}, h('b', {}, 'What turning this on will do')),
        h('ul', { class: 'list small' },
          h('li', {}, `${count(p.eventsHere, 'event')} and ${count(p.schedulesHere, 'schedule')} here will be added to Nexus Desk.`),
          h('li', {}, `${count(p.eventsThere, 'event')} and ${count(p.schedulesThere, 'schedule')} in Nexus Desk will be added here.`),
          h('li', {}, 'Nothing is deleted on either side. Events from Apple Calendar or a calendar feed in Desk stay in Desk.')),
        h('div', { class: 'row' }, btn('Turn on', async () => { ctx.ui.calPreview = null; await busy(() => ctx.act.deskSync('calendarOn')); show(); }, { kind: 'primary' }), btn('Cancel', () => { ctx.ui.calPreview = null; show(); })));
    };
    show();
    return box;
  }

  root.NexusViewsSchedule = { pane, calendarSync };
})(globalThis);
