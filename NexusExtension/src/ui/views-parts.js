// The parts of Home and the places in the side bar: what each is called, what it can do, and the controls that move it, size it, put it away and bring it
// back. The same rows serve the small menu on Home, Customize and Settings, so a part is changed the same way wherever a student meets it.
(function (root) {
  'use strict';
  const S = () => root.NexusSettings;
  const PARTS = {
    schedule: ['Today’s schedule', 'calendar', 'The school day as one line, once you have a timetable.'], progress: ['Assignment progress', 'check', 'How much of what is due is done, for each class.'], todo: ['To-do list', 'assignments', 'Every unfinished assignment, grouped by when it is due.'],
    week: ['Upcoming deadlines', 'calendar', 'The days ahead and what is due on them.'], grades: ['Grades', 'grades', 'Current grades and their direction.'], feedback: ['Recent feedback', 'grades', 'New grades and corrections. Teachers’ written comments are not read.'], gpa: ['GPA', 'grades', 'The same numbers as Grades, GPA.'], courses: ['Course cards', 'courses', 'Your courses with their pictures.'],
  };
  const COLUMNS = [[2, 'top', 'Across the top'], [0, 'main', 'Main column'], [1, 'side', 'Side column']];
  /** A part that belongs to a tool which is off is not offered. */
  const offered = (s, id) => !((id === 'grades' || id === 'gpa' || id === 'feedback') && !s.features.grades);

  // ---------- small controls
  const seg = (k, label, items, on, pick) => k.h('div', { class: 'mkrow' }, k.h('span', { class: 'mklabel' }, label), k.h('div', { class: 'seg', role: 'group', 'aria-label': label }, items.map(([v, t]) => k.chip(t, on === v, () => pick(v)))));
  const sw = (k, label, on, pick) => k.h('label', { class: 'mkrow mkswitch' }, k.h('span', { class: 'mklabel' }, label), k.h('input', { type: 'checkbox', class: 'switch', checked: on, on: { change: (e) => pick(e.target.checked) } }));

  /**
   * What one part can do. `set(patch)` changes the settings: at once on Home and in Settings, in the draft inside Customize.
   * `tweak` changes the theme and is there only in Customize; `goTo` opens another of its subjects.
   */
  function options(k, id, s, set, { tweak, theme, goTo } = {}) {
    const d = s.dashboard, todo = (p) => set({ dashboard: { todo: { ...d.todo, ...p } } }), head = (x, on) => set({ dashboard: { head: on ? d.head.filter((y) => y !== x) : [...d.head, x] } });
    if (id === 'head') return [seg(k, 'Under the date', [['friendly', 'A sentence'], ['plain', 'Numbers']], s.voice, (v) => set({ voice: v })),
      s.features.search ? sw(k, 'Search', !d.head.includes('search'), (v) => head('search', v)) : null, s.features.grades ? sw(k, 'Hide grades', !d.head.includes('eye'), (v) => head('eye', v)) : null, sw(k, 'Pause artwork', !d.head.includes('art'), (v) => head('art', v))];
    if (id === 'schedule') return tweak ? [seg(k, 'Drawn as', [['line', 'Lines'], ['blocks', 'Blocks']], root.NexusThemes.choices(theme).schedule, (v) => tweak({ schedule: v }))] : [];
    if (id === 'progress') {
      const p = d.progress, put = (x) => set({ dashboard: { progress: { ...p, ...x } } }), V = root.NexusViewsProgress;
      // Switching confetti on shows it once, so that it can be judged. No work is touched by that.
      const paper = sw(k, 'Confetti', p.confetti, (v) => { if (v) V.throwPaper(paper, V.middle(paper.querySelector('input')), ['#e4572e', '#f3a712', '#2e86ab', '#4c9f70', '#a0669e']); put({ confetti: v }); });
      return [seg(k, 'Ring', [['full', 'Circle'], ['half', 'Half'], ['off', 'Off']], p.ring, (v) => put({ ring: v })), seg(k, 'Timeframe', [['week', 'Week'], ['two', '2 weeks'], ['month', 'Month']], p.span, (v) => put({ span: v })),
        sw(k, 'List the classes', p.classes, (v) => put({ classes: v })), paper, p.confetti && V.quiet() ? k.h('p', { class: 'small muted' }, 'Your computer asks for less motion, so none is shown.') : null];
    }
    if (id === 'week') return [seg(k, 'Shown as', [['days', 'Days'], ['list', 'List']], d.soon.as, (v) => set({ dashboard: { soon: { ...d.soon, as: v } } })), seg(k, 'Timeframe', [[7, '7 days'], [14, '14 days']], d.soon.days, (v) => set({ dashboard: { soon: { ...d.soon, days: v } } }))];
    if (id === 'todo') return [seg(k, 'Group by', [['day', 'Day'], ['course', 'Course']], d.todo.by, (v) => todo({ by: v })), seg(k, 'Length', [[6, 'Short'], [14, 'Standard'], [40, 'Long']], d.todo.rows, (v) => todo({ rows: v })),
      sw(k, 'Missing and overdue', d.todo.late, (v) => todo({ late: v })), sw(k, 'Later than this week', d.todo.later, (v) => todo({ later: v })), sw(k, 'Marked done', d.todo.done, (v) => todo({ done: v }))];
    if (id === 'grades') return [seg(k, 'Written as', [['original', 'As posted'], ['percent', '%'], ['letter', 'Letter'], ['both', 'Both']], s.grades.display, (v) => set({ grades: { display: v } })), sw(k, 'Hide all grades', s.grades.hidden, (v) => set({ grades: { hidden: v } }))];
    if (id === 'courses') return [seg(k, 'Shown as', [['cards', 'Cards'], ['list', 'List']], d.form, (v) => set({ dashboard: { form: v } })), seg(k, 'Under the name', [['next', 'Next thing'], ['tasks', 'Checklist'], ['none', 'Nothing']], d.cardDetail, (v) => set({ dashboard: { cardDetail: v } })), s.features.grades ? sw(k, 'Grades on cards', s.grades.cards, (v) => set({ grades: { cards: v } })) : null, s.features.grades ? seg(k, 'GPA card', [['', 'Off'], ['first', 'First'], ['last', 'Last']], d.gpaCard, (v) => set({ dashboard: { gpaCard: v } })) : null,
      sw(k, 'Colors that match the theme', d.tint, (v) => set({ dashboard: { tint: v } })), sw(k, 'Course codes', d.showCodes, (v) => set({ dashboard: { showCodes: v } })), goTo ? k.btn('Size, shape and names', () => goTo('cards'), { kind: 'quiet flush' }) : null];
    return [];
  }

  /** Every part of Home, where it stands. `open` is the part whose options are shown under it. */
  function homeList(k, s, set, { open = '', onOpen, ...more } = {}) {
    const { h, btn, ico } = k, cols = S().arrangement(s), move = (id, how) => set({ dashboard: S().arrangePatch(s, S().movePanel(s, id, how)) });
    const row = (id, c, list, i) => {
      const [name, icon] = PARTS[id], on = S().shows(s, id), can = options(k, id, s, set, more).some(Boolean), is = open === id, b = (dir, label, dead) => btn(ico(dir, 15), () => move(id, dir), { kind: 'quiet icon', aria: `${label}: ${name}`, title: label, disabled: dead || !on });
      return h('div', { class: 'ptrow' + (on ? '' : ' off') + (is ? ' open' : ''), 'data-nx-panel': id },
        h('div', { class: 'ptline' }, h('button', { type: 'button', class: 'ptname', disabled: !can || !onOpen, 'aria-expanded': can && onOpen ? String(is) : null, on: { click: () => onOpen(is ? '' : id) } }, ico(icon, 16), h('span', {}, name)),
          h('span', { class: 'ptmoves' }, b('up', 'Move up', i === 0), b('down', 'Move down', i === list.length - 1),
            h('select', { 'aria-label': 'Place of ' + name, title: 'Where it stands', disabled: !on, on: { change: (e) => move(id, e.target.value) } }, COLUMNS.map(([n, v, t]) => h('option', { value: v, selected: n === c }, ({ top: 'Top', main: 'Main', side: 'Side' })[v])))),
          h('input', { type: 'checkbox', class: 'switch', checked: on, 'aria-label': 'Show ' + name, on: { change: (e) => set({ dashboard: S().showPanel(s, id, e.target.checked) }) } })),
        is && can ? h('div', { class: 'ptopts' }, options(k, id, s, set, more)) : null);
    };
    return h('div', { class: 'ptlist' }, COLUMNS.map(([c, , title]) => { const list = cols[c].filter((id) => offered(s, id)), live = list.filter((id) => S().shows(s, id)); return [h('h4', {}, title), list.length ? list.map((id) => row(id, c, live, live.indexOf(id))) : h('p', { class: 'small muted' }, 'Nothing here.'),
      c === 1 ? sw(k, 'Beside Courses and Assignments too', s.dashboard.bar, (v) => set({ dashboard: { bar: v } })) : null]; }));
  }

  /** The side bar: the order of its places, and which of them wait under More. */
  function navList(k, s, set) {
    const { h, btn, ico } = k, all = root.NexusKit.navPlan(s, true), away = s.nav.hidden, list = S().placeOrder(s).map((id) => [...all.shown, ...all.more].find((x) => x[0] === id)).filter(Boolean);
    return h('div', { class: 'ptlist' }, list.map(([id, name, icon], i) => {
      const on = !away.includes(id), go = (by, label, dead) => btn(ico(by < 0 ? 'up' : 'down', 15), () => { const next = list[i + by][0]; const o = S().placeOrder(s).filter((x) => x !== id); o.splice(o.indexOf(next) + (by > 0 ? 1 : 0), 0, id); set({ nav: { order: o } }); }, { kind: 'quiet icon', aria: `${label}: ${name}`, title: label, disabled: dead });
      return h('div', { class: 'ptrow' + (on ? '' : ' off'), 'data-nx-place': id }, h('div', { class: 'ptline' }, h('span', { class: 'ptname' }, ico(icon, 16), h('span', {}, name)), h('span', { class: 'ptmoves' }, go(-1, 'Move up', i === 0), go(1, 'Move down', i === list.length - 1)),
        h('input', { type: 'checkbox', class: 'switch', checked: on, 'aria-label': 'Show ' + name + ' in the bar', on: { change: (e) => set({ nav: { hidden: e.target.checked ? away.filter((x) => x !== id) : [...away, id] } }) } })));
    }));
  }
  const navOptions = (k, s, set) => [k.h('p', { class: 'small muted' }, 'What you switch off waits under More in the bar. Home, Customize, Settings and Feedback always stay.'),
    seg(k, 'Course shortcuts', [['none', 'None'], ['pinned', 'Pinned'], ['all', 'All']], s.nav.courses, (v) => set({ nav: { courses: v } })), seg(k, 'Spacing', [[false, 'Standard'], [true, 'Tight']], s.nav.tight, (v) => set({ nav: { tight: v } })),
    s.nav.order.length || s.nav.hidden.length ? k.btn('Standard order', () => set({ nav: { order: [], hidden: [] } }), { kind: 'quiet flush' }) : null];

  // ---------- the menu on Home itself
  /** The "…" of one part: its own options, moving it and hiding it, right where it stands. What is pressed is kept at once, and hiding offers Undo. */
  function menu(ctx, k, id) {
    if (ctx.ui.make) return null;
    const { h, btn, ico } = k, s = ctx.settings, open = ctx.ui.partMenu === id, name = PARTS[id][0], cols = S().arrangement(s), c = cols.findIndex((x) => x.includes(id)), live = cols[c].filter((x) => offered(s, x) && S().shows(s, x)), i = live.indexOf(id);
    const shut = () => { ctx.ui.partMenu = null; }, move = (how) => ctx.act.settings({ dashboard: S().arrangePatch(s, S().movePanel(s, id, how)) }), go = (icon, text, run, dead) => btn([ico(icon, 15), text], run, { kind: 'quiet', disabled: dead });
    const hide = () => { shut(); const was = { off: s.dashboard.off, showPeriod: s.dashboard.showPeriod, showGpa: s.dashboard.showGpa, showFeedback: s.dashboard.showFeedback }; ctx.act.settings({ dashboard: S().showPanel(s, id, false) }); ctx.act.toast(`${name} is off your Home.`, ['Undo', () => ctx.act.settings({ dashboard: was })]); };
    return h('span', { class: 'partmenu' }, h('button', { type: 'button', class: 'btn quiet icon partbtn', 'aria-label': 'Options for ' + name, title: 'Options', 'aria-expanded': String(open), on: { click: () => { ctx.ui.partMenu = open ? null : id; ctx.act.rerender(); } } }, ico('more', 16)),
      open ? h('div', { class: 'partpop', role: 'dialog', 'aria-label': name }, options(k, id, s, (p) => ctx.act.settings(p)),
        h('div', { class: 'partgo' }, go('up', 'Move up', () => move('up'), i <= 0), go('down', 'Move down', () => move('down'), i === live.length - 1), COLUMNS.filter((x) => x[0] !== c).map(([, v, t]) => go('across', { top: 'Move across the top', main: 'Move to the main column', side: 'Move to the side column' }[v], () => move(v))),
          id === 'schedule' ? go('calendar', 'Edit class times', () => { shut(); ctx.act.go('settings', { tab: 'schedule' }); }) : null, go('eyeOff', 'Hide from Home', hide), go('brush', 'Customize Home', () => { shut(); root.NexusViewsMake.open(ctx, 'layout', id); }))) : null);
  }

  root.NexusPartsStyles = `
.nx .ptlist h4{margin:14px 0 4px;font:inherit;font-size:.92em;color:var(--nx-text-muted)}.nx .ptlist h4:first-child{margin-top:0}
.nx .ptrow{border-radius:9px}.nx .ptrow.open{background:var(--nx-line);margin:2px -8px;padding:0 8px}.nx .ptline{display:flex;align-items:center;gap:6px;min-height:36px}
.nx .ptname{flex:1;min-width:0;display:flex;gap:9px;align-items:center;padding:6px 0;border:0;background:none;color:inherit;text-align:left}.nx button.ptname:not(:disabled){cursor:pointer}.nx .ptname span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}.nx .ptname .ico{color:var(--nx-text-muted);flex:none}
.nx button.ptname[aria-expanded]>span::after{content:"";display:inline-block;width:5px;height:5px;margin:0 0 3px 8px;border:solid currentColor;border-width:0 1.3px 1.3px 0;transform:rotate(45deg);opacity:.55}.nx button.ptname[aria-expanded=true]>span::after{transform:rotate(225deg);margin-bottom:0}
.nx .ptrow.off .ptname{opacity:.55}.nx .ptmoves{display:flex;align-items:center;gap:0;flex:none}.nx .ptmoves .btn.icon{width:26px;height:28px;padding:0;background:none}.nx .ptmoves .btn:disabled{opacity:.22}.nx .ptmoves select{height:27px;padding:0 4px;margin:0 6px 0 2px;border:0;border-radius:7px;background:transparent;color:var(--nx-text-muted);font-size:.92em;cursor:pointer}.nx .ptmoves select option{color:var(--nx-text);background:var(--nx-surface)}
.nx .ptrow .ptopts .seg{background:var(--nx-bg)}.nx .ptopts{display:flex;flex-direction:column;gap:9px;padding:4px 0 12px}
.nx .btn.flush{padding-left:0;padding-right:0;align-self:flex-start}
.nx .partmenu{position:relative;display:inline-flex}.nx .sechead .partbtn{width:26px;height:18px;padding:0;margin:0 -5px 0 2px;color:var(--nx-text);opacity:.8;transition:opacity .12s;align-self:center}.nx .partbtn .ico{stroke-width:2.8}.nx .partbtn:hover,.nx .partbtn:focus-visible,.nx .partbtn[aria-expanded=true]{opacity:1!important}
.nx .partpop{position:absolute;right:-6px;top:28px;z-index:40;width:272px;max-width:86vw;padding:13px 14px 8px;display:flex;flex-direction:column;gap:9px;background:var(--nx-surface);color:var(--nx-text);border-radius:12px;box-shadow:0 0 0 1px var(--nx-line),0 18px 44px -14px rgba(0,0,0,.5);font-size:13px;font-weight:400;font-family:var(--nx-font)}
.nx .partpop .seg{flex-wrap:nowrap}.nx .partgo{display:flex;flex-direction:column;margin:2px -8px 0;padding-top:6px;border-top:1px solid var(--nx-line)}.nx .partpop .options:empty+.partgo,.nx .partgo:first-child{border:0;padding:0;margin-top:-6px}
.nx .partgo .btn,.nx .sechead .partgo .btn{justify-content:flex-start;gap:10px;padding:7px 8px;font-size:1em;border-radius:7px;background:none}.nx .sechead .partgo .btn:hover:not(:disabled){background:var(--nx-line);text-decoration:none}.nx .partgo .btn:disabled{display:none}
.nx .aside:not(:only-child) .partpop{right:-6px}.nx .daycols.flip .aside .partpop{right:auto;left:-230px}
`;
  root.NexusViewsParts = { PARTS, COLUMNS, seg, sw, options, homeList, navList, navOptions, menu, offered };
})(globalThis);
