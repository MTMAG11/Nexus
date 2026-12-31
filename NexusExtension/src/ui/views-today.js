// Day Line: the home screen built around the school day. With an imported calendar it draws today's periods (or the
// next school day's once today is over); without one it draws the week's deadlines. Nothing is filled in: a time, a
// room or a period that is not in the file or in Schoology is not shown.
(function (root) {
  'use strict';
  const { make, dueLabel } = root.NexusKit;
  const A = root.NexusAssignments, S = () => root.NexusSchedule;
  const MIN = 60000;

  const clockOf = (ctx) => A.schoolClock(ctx.items, ctx.settings.sync.timeZone);
  // School wall-clock time, written the way this computer writes times.
  const time = (t, clock, short) => {
    const s = new Date(t + clock.at(t)).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit', timeZone: 'UTC' });
    return short ? s.replace(/\s?[AP]\.?M\.?$/i, '') : s;
  };
  const dayName = (wall, opts) => new Date(wall).toLocaleDateString(undefined, { ...opts, timeZone: 'UTC' });
  const addDays = (date, n) => { const [y, m, d] = date.split('-').map(Number); const t = new Date(y, m - 1, d + n); return `${t.getFullYear()}-${String(t.getMonth() + 1).padStart(2, '0')}-${String(t.getDate()).padStart(2, '0')}`; };
  const dateOf = (key, opts) => { const [y, m, d] = key.split('-').map(Number); return new Date(y, m - 1, d).toLocaleDateString(undefined, opts); };
  const todayKey = (ctx) => A.nowKey(ctx.now, ctx.offset).slice(0, 10);

  /** The schedule set up in Nexus comes first; an imported calendar file is used only when there is none for today. */
  const plan = (ctx, now = Date.now()) => {
    if (!ctx.settings.dashboard.showPeriod) return null;
    const own = ctx.cal && root.NexusCalStore.active(ctx.cal).timetables;
    const mine = own && own.length ? root.NexusTimetable.dayPlan(own, now, clockOf(ctx)) : null;
    return mine || (ctx.data.schedule ? S().dayPlan(ctx.data.schedule, now, clockOf(ctx)) : null);
  };
  /** The course a period is: one you chose, one with exactly the period's name, or (from your own schedule) the class with its own color. */
  const courseOf = (ctx, period) => {
    const linked = period.scheduled && period.classId && ctx.cal ? ctx.cal.prefs.links[period.classId.toLowerCase()] : '', co = linked && ctx.courseViews.find((x) => String(x.id) === linked);
    if (co) return co;
    const id = S().courseFor(period.scheduled ? { map: {} } : ctx.data.schedule, period.name, ctx.courseViews);
    const c = ctx.courseViews.find((x) => x.id === id);
    if (c) return c;
    return period.scheduled && period.color && period.kind === 'classPeriod' ? { id: '', name: period.name, color: period.color } : null;
  };
  const label = (ctx, p) => { const c = courseOf(ctx, p); return c ? c.name : p.name; };

  /** Open work, oldest first: what is past due, then what is coming up. */
  function openWork(ctx) {
    const own = myTasks(ctx).filter((r) => !r.courseHidden && !r.completedLocal), byDue = (a, b) => { const k = (r) => (r.due ? r.due.date + (r.due.time || '') : '9'); return k(a) < k(b) ? -1 : k(a) > k(b) ? 1 : 0; };
    const late = [...ctx.rows.filter((r) => !r.courseHidden && r.pastDue && !r.completedLocal), ...own.filter((r) => r.pastDue)].sort(byDue);
    const upcoming = A.select(ctx.rows, { view: 'upcoming', offset: ctx.offset }, 'due', ctx.now).filter((r) => !r.courseHidden && !r.completedLocal && !r.pastDue);
    const soon = own.filter((r) => !r.pastDue); return { late, upcoming: soon.length ? [...upcoming, ...soon].sort(byDue) : upcoming };
  }
  const myTasks = (ctx) => root.NexusProgress.tasks(ctx.data.tasks, ctx.courseViews, A.nowKey(ctx.now, ctx.offset));

  // ---------- what the top of the screen says
  function headline(ctx, p, now) {
    const clock = clockOf(ctx), s = p.state;
    const out = { key: [s.kind, s.current.map((x) => x.start).join(), s.next ? s.next.start : ''].join('|'), color: '', title: '', sub: '', big: '', unit: '' };
    const paint = (period) => { const c = period && courseOf(ctx, period); out.color = c ? c.color : ''; };
    const mins = (t) => Math.max(1, Math.ceil((t - now) / MIN));
    const room = (x) => (x && x.room ? `, ${x.room}` : '');
    const nextText = () => (s.next ? `Next: ${label(ctx, s.next)} at ${time(s.next.start, clock)}${room(s.next)}` : 'Last one today');
    if (s.kind === 'class') {
      const cur = s.current[0]; paint(cur);
      out.title = s.current.map((x) => label(ctx, x)).join(' and ');
      out.sub = (cur.room ? cur.room + ' · ' : '') + nextText();
      out.big = String(mins(s.ends)); out.unit = 'min left';
    } else if (s.kind === 'between' || s.kind === 'before') {
      paint(s.next);
      out.title = s.kind === 'before' ? `First up: ${label(ctx, s.next)}` : s.gap <= 15 * MIN ? 'Passing time' : 'Free time';
      out.sub = s.kind === 'before' ? `Starts at ${time(s.next.start, clock)}${room(s.next)}` : nextText();
      if (s.next.start - now <= 180 * MIN) { out.big = String(mins(s.next.start)); out.unit = s.kind === 'before' ? 'min to go' : 'min until next'; }
    } else if (s.kind === 'after' || s.kind === 'none') {
      out.title = s.kind === 'after' ? 'School’s out' : (s.reason || 'No classes today');
      const n = p.next;
      out.sub = n ? `${n.inDays === 1 ? 'Tomorrow' : dayName(n.wall, { weekday: 'long' })} starts with ${label(ctx, n.periods[0])} at ${time(n.periods[0].start, clock)}` : 'Nothing else on your calendar in the next six weeks';
    }
    return out;
  }

  // ---------- the line
  /** One colored line per class, as wide as the class is long (within reason, so every name has room); the one that is on fills up. */
  function strip(ctx, k, list, now, live) {
    const { h } = k; const clock = clockOf(ctx);
    const start = Math.min(...list.map((p) => p.start)), end = Math.max(...list.map((p) => p.end));
    const long = list.map((p) => p.end - p.start).sort((a, b) => a - b)[Math.floor(list.length / 2)] || 1;
    // A deadline is marked on the line only when its own time falls inside the school day.
    const marks = live ? openWork(ctx).upcoming.filter((r) => r.instant && r.due && r.due.time && r.instant > start && r.instant < end) : [];
    const on = live ? list.find((p) => p.start <= now && now < p.end) : null, waits = live && !on ? list.find((p) => p.start > now) : null;
    const blocks = list.map((p, i) => {
      const c = courseOf(ctx, p), next = list[i + 1];
      const current = live && p.start <= now && now < p.end, past = live && p.end <= now;
      const url = c && c.id && ctx.origin ? `${ctx.origin}/course/${c.id}/materials` : '';
      const name = c ? c.name : p.name, from = time(p.start, clock, true), when = `${from}–${time(p.end, clock, true)}`, own = marks.filter((r) => r.instant >= p.start && r.instant < (next ? next.start : p.end + 1));
      return h('li', { class: 'blk' + (current ? ' cur' : '') + (past ? ' past' : '') + (c ? '' : ' plain'), title: `${name}, ${when}${p.room ? ', ' + p.room : ''}`, 'data-start': String(p.start), 'data-end': String(p.end), 'aria-current': current ? 'time' : null,
        style: { '--c': c ? c.color : 'var(--nx-text-muted)', '--w': (Math.min(1.5, Math.max(0.6, (p.end - p.start) / long)) * (current ? 1.6 : 1)).toFixed(2), '--done': (current ? pos2(now, p) : 0) + '%' } },
        h('b', {}, url ? h('a', { href: url }, name) : name), h('small', {}, current ? `${when}${p.room ? ' · ' + p.room : ''}` : from),
        own.map((r) => h('span', { class: 'duemark', style: { '--c': r.courseColor }, title: `${r.title}, ${dueLabel(r.due)}` }, `${r.title} due ${time(r.instant, clock)}`)),
        p === on || (p === waits && now > start) ? h('span', { class: 'nowmark', title: time(now, clock) }) : null);
    });
    return h('ol', { class: 'dayline', 'aria-label': live ? 'Today’s classes' : 'Classes that day', 'data-from': String(start), 'data-to': String(end) }, blocks);
  }
  const pos2 = (now, p) => Math.min(100, Math.max(0, ((now - p.start) / (p.end - p.start)) * 100));

  // ---------- panels: Home is made of these, in both layouts, so a thing looks and behaves the same wherever it is
  const on = (ctx, id) => root.NexusSettings.shows(ctx.settings, id), dots = (ctx, k, id) => root.NexusViewsParts.menu(ctx, k, id);
  /** The student's own mark, for one thing or several, from any screen. It says so, says that Schoology was told nothing, and can be taken back. */
  function finish(ctx, rows, done, from) {
    if (done && root.NexusViewsProgress) root.NexusViewsProgress.ticked(ctx, rows, from);
    const set = (v) => Promise.all(rows.map((r) => (r.task ? ctx.act.op('setTask', { id: r.id, patch: { doneAt: v ? Date.now() : 0 } }) : ctx.act.op('toggleComplete', { id: r.id, done: v }))));
    if (from) closeUp(from);
    if (done) ctx.act.toast((rows.length > 1 ? `Marked ${rows.length} things done.` : `Marked “${rows[0].title.length > 44 ? rows[0].title.slice(0, 42).trim() + '…' : rows[0].title}” done.`) + (rows.every((r) => r.task) ? '' : ' Nothing was sent to Schoology.'), ['Undo', () => set(false)]);
    return set(done);
  }
  /** The rows below a finished one slide up into its place instead of jumping there. */
  function closeUp(from) {
    const W = from.ownerDocument.defaultView, host = from.closest('.nx'); if (!host || !W.MutationObserver || root.NexusKit.still(from)) return;
    const box = from.getBoundingClientRect(), leaf = from.cloneNode(true); leaf.removeAttribute('data-id'); leaf.setAttribute('aria-hidden', 'true'); leaf.inert = true; leaf.classList.add('leaf'); Object.assign(leaf.style, { left: box.left + 'px', top: box.top + 'px', width: box.width + 'px', height: box.height + 'px' });
    const room = ['.todo', '.work'].find((x) => from.closest(x));      // it leaves from where it stood, and looks as it did
    const rows = () => [...host.querySelectorAll('.wrow[data-id]')], was = new Map(rows().map((el) => [el.dataset.id, el.getBoundingClientRect().top])), id = from.dataset.id;
    const seen = new W.MutationObserver(() => {
      const now = rows(); if (now.length === was.size && now.some((el) => el.dataset.id === id && !el.closest('details'))) return; stop();
      if (box.width && !now.some((el) => el.dataset.id === id)) { ((room && host.querySelector(room)) || host).append(leaf); leaf.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'translateX(26px)' }], { duration: 230, easing: 'cubic-bezier(.4,0,.8,.4)', fill: 'forwards' }).finished.then(() => leaf.remove(), () => leaf.remove()); }
      for (const el of now) { const by = was.get(el.dataset.id) - el.getBoundingClientRect().top; if (Math.abs(by) > 1 && Math.abs(by) < 400) el.animate([{ transform: `translateY(${by}px)` }, { transform: 'none' }], { duration: 260, easing: 'cubic-bezier(.2,.8,.2,1)' }); }
    }), stop = () => { seen.disconnect(); W.clearTimeout(late); }, late = W.setTimeout(() => stop(), 1500);
    seen.observe(host, { childList: true, subtree: true });
  }
  const plural = (n, one, many) => `${n} ${n === 1 ? one : many || one + 's'}`;

  /** "Today", "Tomorrow", a weekday within the week, otherwise the date; with the time when it says something. */
  function whenText(ctx, r) {
    if (!r.due) return 'No due date';
    const today = todayKey(ctx);
    const day = r.due.date === today ? 'Today' : r.due.date === addDays(today, 1) ? 'Tomorrow'
      : r.due.date > today && r.due.date < addDays(today, 7) ? dateOf(r.due.date, { weekday: 'long' }) : dateOf(r.due.date, { weekday: 'short', month: 'short', day: 'numeric' });
    const t = r.due.time && r.due.time !== '23:59' ? new Date(2000, 0, 1, ...r.due.time.split(':').map(Number)).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }) : '';
    return t ? `${day}, ${t}` : day;
  }

  function workRow(ctx, k, r, full, group, flag, bare) {
    const { h } = k;
    // Under a heading that names the day, the day is already said; only a time is left to add.
    const said = whenText(ctx, r);
    const when = group && (said === group || said.startsWith(group + ', ')) ? said.slice(group.length + 2) : said;
    return h('li', { class: 'wrow', 'data-id': r.id, style: { '--c': r.courseColor } },
      h('input', { type: 'checkbox', class: 'tick', checked: r.completedLocal, 'aria-label': `Mark "${r.title}" done`, title: r.completedLocal ? 'You marked this done. Press to put it back.' : 'Mark done, only in Nexus. This does not submit it.', on: { change: (e) => finish(ctx, [r], e.target.checked, e.target.closest('.wrow')) } }),
      h('div', { class: 'what' },
        h('span', { class: 't' }, r.url ? h('a', { href: new URL(r.url, ctx.origin || 'https://x.invalid').href }, r.title) : r.title),
        h('span', { class: 'meta' }, bare ? null : h('span', { class: 'cname', title: r.courseName }, r.courseName), when ? h('span', {}, when) : null,
          full ? [r.submission === 'submitted' ? k.badge('Submitted (Schoology)', 'ok') : null, r.submission === 'late' ? k.badge('Submitted late (Schoology)', 'warn') : null,
            A.labels(r, ctx.settings.grades.hidden).map(([t, kind]) => k.badge(t, kind)), ctx.data.notes[r.key] ? k.badge('Has note') : null]
            : [r.official === 'missing' ? k.badge('Missing', 'bad') : flag && r.pastDue ? k.badge('Overdue', 'bad') : null, r.discrepancy ? h('span', { class: 'badge warn', title: A.why(r) }, 'Check date') : null,
              ctx.data.notes[r.key] ? k.badge('Has note') : null])),
      r.priority || r.starred || !(r.completedLocal || A.isFinished(r)) ? k.star(r, ctx.act.op) : null, full ? more(ctx, k, r) : null);
  }

  /** The rest of one assignment, under its row: when it is due in full, why it stands where it does, the student's note, and the way to it. */
  function more(ctx, k, r) {
    const { h, btn, ico } = k, folds = ctx.ui.folds = ctx.ui.folds || {}, id = 'row:' + r.id, open = !!folds[id], why = A.why(r), note = (ctx.data.notes[r.key] || {}).text || '';
    return [h('button', { type: 'button', class: 'rowfold', 'aria-expanded': String(open), 'aria-label': `Details: ${r.title}`, title: 'Details', on: { click: () => { folds[id] = !open; ctx.act.rerender(); } } }, ico('down', 15)),
      open ? h('div', { class: 'wmore' }, h('p', {}, root.NexusKit.dueLabel(r.due), why ? h('span', { class: 'muted' }, ' · ' + why) : null),
        ctx.settings.features.notes ? h('textarea', { rows: 2, value: note, placeholder: 'Your private note', 'aria-label': 'Note for ' + r.title, on: { change: (e) => { if (e.target.value !== note) ctx.act.op('setNote', { key: r.key, text: e.target.value }); } } }, note) : null,
        h('div', { class: 'row' }, r.url ? h('a', { class: 'btn', href: new URL(r.url, ctx.origin || 'https://x.invalid').href }, 'Open in Schoology') : null,
          ctx.settings.features.grades && !ctx.settings.grades.hidden && r.courseId ? btn('Course grade', () => ctx.act.go('grades', { tab: 'course', courseId: r.courseId }), { kind: 'quiet' }) : null)) : null];
  }

  /** A class's color as text on this theme's cards: moved toward black or white only as far as it takes to be read. */
  let ground = { of: null };
  function inkOf(ctx, color) {
    if (ground.of !== ctx.settings || ground.dark !== ctx.prefersDark) ground = { of: ctx.settings, dark: ctx.prefersDark, colors: root.NexusThemes.resolve(ctx.settings, ctx.prefersDark).colors, inks: {} };
    const hex = /^#[0-9a-f]{6}$/i; if (!hex.test(color || '')) return 'var(--nx-text)';
    return ground.inks[color] || (ground.inks[color] = hex.test(ground.colors.surface || '') ? root.NexusLive.readable(color, ground.colors.surface, 4.8) : 'var(--nx-text)');
  }

  /** One thing in the to-do list: a card with its class's color along the edge, the class, the name, when it is due, and the circle that marks it done. */
  function card(ctx, k, r, flag) {
    const { h, btn, ico } = k, by = A.isFinished(r) && !r.completedLocal, d = r.due, time = d && d.time ? new Date(2000, 0, 1, ...d.time.split(':').map(Number)).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }) : '';
    const when = d ? `${dateOf(d.date, { month: 'short', day: 'numeric' })}${time && !(r.task && d.time === '23:59') ? ' at ' + time : ''}` : 'No due date';
    return h('li', { class: 'wrow card', 'data-id': r.id, style: { '--c': r.courseColor, '--ink': inkOf(ctx, r.courseColor) } },
      h('div', { class: 'what' }, h('span', { class: 'cname', title: r.courseName }, r.courseName), h('span', { class: 't', title: r.title }, r.url ? h('a', { href: new URL(r.url, ctx.origin || 'https://x.invalid').href }, r.title) : r.title),
        h('span', { class: 'meta' }, h('span', {}, d ? h('b', {}, 'Due ') : null, when), by ? k.badge('Schoology: handed in', 'ok') : r.official === 'missing' ? k.badge('Missing', 'bad') : flag && r.pastDue ? k.badge('Overdue', 'bad') : null,
          r.discrepancy ? h('span', { class: 'badge warn', title: A.why(r) }, 'Check date') : null, ctx.data.notes[r.key] ? k.badge('Has note') : null)),
      h('div', { class: 'cardend' }, h('input', { type: 'checkbox', class: 'tick', checked: r.completedLocal || by, disabled: by, 'aria-label': `Mark "${r.title}" done`, title: by ? 'Schoology shows this as handed in.' : r.completedLocal ? 'You marked this done. Press to put it back.' : r.task ? 'Mark done.' : 'Mark done, only in Nexus. This does not submit it.', on: { change: (e) => finish(ctx, [r], e.target.checked, e.target.closest('.wrow')) } }),
        r.task ? btn(ico('edit', 14), () => { ctx.ui.taskForm = r.id; ctx.act.rerender(); }, { kind: 'quiet icon', aria: `Edit "${r.title}"` }) : r.priority || r.starred || !(r.completedLocal || A.isFinished(r)) ? k.star(r, ctx.act.op) : null));
  }

  /** Adding a task of one's own, or changing one. Enter saves, Escape leaves. */
  function taskForm(ctx, k) {
    const { h, btn } = k, id = ctx.ui.taskForm, was = (id !== 'new' && (ctx.data.tasks || {})[id]) || null, shut = () => { ctx.ui.taskForm = null; ctx.act.rerender(); };
    const title = h('input', { type: 'text', maxlength: '200', placeholder: 'What needs doing?', 'aria-label': 'Task', value: was ? was.title : '' }), date = h('input', { type: 'date', 'aria-label': 'Due date', value: was ? was.date : todayKey(ctx) }), time = h('input', { type: 'time', 'aria-label': 'Due time', value: was ? was.time : '' });
    const course = h('select', { 'aria-label': 'Class' }, h('option', { value: '' }, 'No class'), ctx.courseViews.filter((c) => !c.hidden).map((c) => h('option', { value: c.id, selected: !!was && was.courseId === String(c.id) }, c.name)));
    const save = async () => { if (!title.value.trim()) { title.focus(); return; } const patch = { title: title.value, date: date.value, time: time.value, courseId: course.value }; ctx.ui.taskForm = null; title.blur(); await ctx.act.op('setTask', { id: was ? id : 't' + Date.now().toString(36) + Math.random().toString(36).slice(2, 7), patch }); ctx.act.rerender(); };
    const drop = async () => { const back = { ...was }; ctx.ui.taskForm = null; await ctx.act.op('setTask', { id, gone: true }); ctx.act.rerender(); ctx.act.toast('Task deleted.', ['Undo', () => ctx.act.op('setTask', { id, patch: back })]); };
    const form = h('form', { class: 'taskform', on: { submit: (e) => { e.preventDefault(); save(); }, keydown: (e) => { if (e.key === 'Escape') { e.stopPropagation(); shut(); } } } }, title, h('div', { class: 'taskwhen' }, date, time), course,
      h('div', { class: 'row' }, h('button', { type: 'submit', class: 'btn primary' }, was ? 'Save' : 'Add'), btn('Cancel', shut, { kind: 'quiet' }), was ? btn('Delete', drop, { kind: 'quiet' }) : null));
    if (!ctx.ui.make) ctx.doc.defaultView.requestAnimationFrame(() => { if (title.isConnected) title.focus({ preventScroll: true }); });
    return form;
  }

  /** Every unfinished thing, by when it is due. Course cards repeating some of it is intended: they answer "for this course". */
  function todoPanel(ctx, k) {
    const { h, btn, ico } = k, today = todayKey(ctx), wish = ctx.settings.dashboard.todo, ROOM = wish.rows;      // rows it shows before it sends you to Assignments
    const work = openWork(ctx), rest = (r) => !r.priority;
    // What the student prioritized stands first, whenever it is due, and is not repeated under its day.
    const gold = ctx.rows.filter((r) => !r.courseHidden && r.priority).sort(A.SORTS.due);
    const week = addDays(today, 7), tomorrow = addDays(today, 1);
    const late = wish.late ? work.late.filter(rest) : [], upcoming = work.upcoming.filter((r) => rest(r) && (wish.later || !r.due || r.due.date < week));
    const groups = [];
    let room = Math.max(4, ROOM - gold.length);
    const add = (name, list, opts = {}) => {
      if (!list.length) return;
      const shown = list.slice(0, Math.max(0, Math.min(room, opts.max || ROOM)));
      room -= shown.length;
      groups.push({ name, list: shown, more: list.length - shown.length, ...opts });
    };
    add('Missing or overdue', late.slice().reverse(), { max: 4, to: 'overdue', tone: 'bad' });
    if (wish.by === 'course') for (const id of new Set(upcoming.map((r) => r.courseId))) { const list = upcoming.filter((r) => r.courseId === id); add(list[0].courseName || 'Other', list, { to: 'upcoming', course: true }); }
    else {
    add('Today', upcoming.filter((r) => r.due && r.due.date === today), { to: 'upcoming', tone: 'hot' });
    add('Tomorrow', upcoming.filter((r) => r.due && r.due.date === tomorrow), { to: 'upcoming' });
    add('This week', upcoming.filter((r) => r.due && r.due.date > tomorrow && r.due.date < week), { to: 'upcoming' });
    add('Later', upcoming.filter((r) => r.due && r.due.date >= week), { to: 'upcoming' });
    add('No due date', upcoming.filter((r) => !r.due), { to: 'upcoming' });
    }
    const at = (r) => r.doneAt || +(ctx.data.completed || {})[r.id] || 0, done = wish.done ? [...ctx.rows, ...myTasks(ctx)].filter((r) => !r.courseHidden && (A.isFinished(r) && !r.completedLocal ? r.official !== 'exempt' && r.due && r.due.date >= addDays(today, -7) : r.completedLocal && (!r.pastDue && (!r.due || r.due.date >= today) || ctx.now - at(r) < 7 * 864e5))).sort((a, b) => at(b) - at(a)) : [];      // the last one marked stands first, so that it is easy to put back
    const unsure = ctx.rows.filter((r) => !r.courseHidden && (r.state === 'unverified' || r.state === 'review')).length;
    const open = gold.length + late.length + upcoming.length;
    const hidden = groups.reduce((n, g) => n + g.more, 0);
    const tab = done.length || wish.done ? ctx.ui.todoTab || 'open' : 'open', shut = ctx.ui.grpShut || (ctx.ui.grpShut = new Set());
    const pick = (id, icon, name, n) => h('button', { type: 'button', role: 'tab', 'aria-selected': String(tab === id), 'aria-label': `${name} (${n})`, title: name, on: { click: () => { ctx.ui.todoTab = id; ctx.act.rerender(); } } }, ico(icon, 17));
    const group = (name, title, list, cls, flag) => { const off = shut.has(name); return h('div', { class: 'grp ' + (cls || ''), 'data-nx-group': name }, h('h3', {}, h('button', { type: 'button', 'aria-expanded': String(!off), on: { click: () => { if (off) shut.delete(name); else shut.add(name); ctx.act.rerender(); } } }, h('span', {}, title), ico('down', 15))), off ? null : h('ul', {}, list.map((r) => card(ctx, k, r, flag)))); };
    return h('aside', { class: 'panel todo ledger', 'aria-label': 'To-do list' },
      h('div', { class: 'sechead' }, h('h2', {}, 'To-do list'), h('span', { class: 'acts' }, btn('All assignments', () => ctx.act.go('assignments', { view: 'upcoming' }), { kind: 'quiet' }), dots(ctx, k, 'todo'))),
      wish.done ? h('div', { class: 'todotabs', role: 'tablist', 'aria-label': 'To-do list' }, pick('open', 'assignments', 'To do', open), pick('done', 'check', 'Done', done.length)) : null,
      tab === 'done' ? [h('p', { class: 'tally' }, h('b', {}, String(done.length)), 'Done lately'), h('ul', { class: 'donelist' }, done.slice(0, 12).map((r) => card(ctx, k, r))), h('p', { class: 'quietline' }, btn('All finished work', () => ctx.act.go('assignments', { view: 'completed' }), { kind: 'quiet' }))]
        : [open ? null : h('p', { class: 'calm' }, ico('check', 16), ctx.rows.length ? 'Nothing to do' : 'Nothing collected yet'),
          h('div', { class: 'grps' }, gold.length ? group('Prioritized', 'Prioritized', gold, 'gold', true) : null, groups.filter((g) => g.list.length).map((g) => group(g.name, g.tone === 'bad' ? `${g.name} (${g.list.length + g.more})` : g.name, g.list, g.tone))),
          hidden > 0 ? h('p', { class: 'quietline' }, btn(`${hidden} more in Assignments`, () => ctx.act.go('assignments', { view: late.length > 4 && hidden <= late.length - 4 ? 'overdue' : 'upcoming' }), { kind: 'quiet' })) : null,
          unsure ? h('p', { class: 'quietline' }, btn(`${unsure} past item${unsure === 1 ? '' : 's'} with status to check`, () => ctx.act.go('assignments', { view: 'review' }), { kind: 'quiet' })) : null],
      ctx.ui.taskForm ? taskForm(ctx, k) : h('button', { type: 'button', class: 'btn addtask', on: { click: () => { ctx.ui.taskForm = 'new'; ctx.act.rerender(); } } }, '+ Add task'));
  }

  /** The days ahead: where the deadlines fall, as a strip of days or as a list of names. */
  function weekPanel(ctx, k) {
    const { h, btn } = k, soon = ctx.settings.dashboard.soon, n = weekWork(ctx).inWeek.length;
    return h('section', { class: 'panel', 'aria-label': 'Upcoming deadlines' },
      h('div', { class: 'sechead' }, h('h2', {}, `Next ${soon.days} days`, n ? h('span', { class: 'count' }, String(n)) : null),
        h('span', { class: 'acts' }, ctx.settings.features.assignments ? btn('Calendar', () => ctx.act.go('calendar'), { kind: 'quiet' }) : null, dots(ctx, k, 'week'))), soon.as === 'list' && n ? weekList(ctx, k) : weekDays(ctx, k));
  }
  function weekList(ctx, k) {
    const { h } = k, today = todayKey(ctx), { inWeek } = weekWork(ctx), days = [...new Set(inWeek.map((r) => r.due.date))].sort();
    return h('ul', { class: 'duelist' }, days.map((date) => { const list = inWeek.filter((r) => r.due.date === date), link = (r) => (r.url ? h('a', { href: new URL(r.url, ctx.origin || 'https://x.invalid').href }, r.title) : r.title);
      return h('li', {}, h('span', { class: 'd' + (date === today ? ' now' : '') }, dateOf(date, { weekday: 'short' }), h('b', {}, String(+date.slice(8)))), h('div', {}, list.slice(0, 4).map((r) => h('p', { style: { '--c': r.courseColor }, title: `${r.title}, ${r.courseName}` }, h('i', { 'aria-hidden': 'true' }), h('span', {}, link(r)))), list.length > 4 ? h('p', { class: 'muted small' }, `and ${list.length - 4} more`) : null)); }));
  }
  function weekWork(ctx) {
    const today = todayKey(ctx), { upcoming } = openWork(ctx), days = [...Array(ctx.settings.dashboard.soon.days)].map((_, i) => addDays(today, i)), end = days[days.length - 1];
    return { days, inWeek: upcoming.filter((r) => r.due && r.due.date >= today && r.due.date <= end), after: upcoming.find((r) => r.due && r.due.date > end) };
  }
  function weekDays(ctx, k) {
    const { h } = k; const today = todayKey(ctx);
    const { days, inWeek, after } = weekWork(ctx);
    return h('div', { class: 'weekline' },
      h('div', { class: 'days' }, days.map((date) => {
        const list = inWeek.filter((r) => r.due.date === date);
        const [y, m, d] = date.split('-').map(Number); const wd = new Date(y, m - 1, d).getDay();
        const said = `${dateOf(date, { weekday: 'long', month: 'long', day: 'numeric' })}: ${list.length ? plural(list.length, 'thing') + ' due: ' + list.map((r) => r.title).join(', ') : 'nothing due'}`;
        return h('button', { type: 'button', class: 'wk' + (date === today ? ' today' : '') + (wd === 0 || wd === 6 ? ' weekend' : '') + (list.length ? ' has' : ''), title: said, 'aria-label': said, on: { click: () => ctx.act.go('calendar') } },
          h('span', { class: 'wd' }, dateOf(date, { weekday: 'short' })), h('b', {}, String(d)),
          h('span', { class: 'pips', 'aria-hidden': 'true' }, list.slice(0, 4).map((r) => h('i', { style: { '--c': r.courseColor } })), list.length > 4 ? h('em', {}, '+' + (list.length - 4)) : null));
      })),
      !inWeek.length ? h('p', { class: 'weeknote' }, after ? `${days.length === 7 ? 'A clear week.' : 'Two clear weeks.'} Next: ${after.title}, ${dateOf(after.due.date, { weekday: 'short', month: 'short', day: 'numeric' })}.` : ctx.rows.length ? (days.length === 7 ? 'A clear week.' : 'Two clear weeks.') : 'Deadlines appear here after the first refresh.') : null);
  }

  function gradePanel(ctx, k) {
    const { h, btn } = k;
    const courses = ctx.courseViews.filter((c) => !c.hidden);
    if (!ctx.settings.features.grades || !courses.length || ctx.restricted) return null;
    const G = root.NexusViewsGrades;
    const rows = courses.map((c) => ({ c, g: G.brief(ctx, c.id) }));
    const known = rows.filter((x) => x.g.text !== '—'), unknown = rows.length - known.length;
    return h('section', { class: 'panel graderail', 'aria-label': 'Grades' },
      h('div', { class: 'sechead' }, h('h2', {}, 'Grades'), h('span', { class: 'acts' }, k.eye(ctx), btn('All grades', () => ctx.act.go('grades'), { kind: 'quiet' }), dots(ctx, k, 'grades'))),
      known.length ? h('ul', {}, known.map(({ c, g }) => h('li', { style: { '--c': c.color } }, h('button', { type: 'button', on: { click: () => ctx.act.go('grades', { courseId: c.id }) } },
        h('span', { class: 'dot', 'aria-hidden': 'true' }), h('span', { class: 'n' }, c.name), G.spark(ctx, c, 56, 16), h('span', { class: 'v' + (g.derived ? ' derived' : '') + (g.covered ? ' covered' : ''), title: g.title }, g.text)))))
        : h('p', { class: 'weeknote' }, 'No grades yet. They appear after Nexus has read your grade report.'),
      known.length && unknown ? h('p', { class: 'weeknote' }, `${plural(unknown, 'course')} with no grade yet.`) : null,
      known.some((x) => x.g.assumed) ? h('p', { class: 'weeknote', 'data-nx-scale-hint': '1' }, 'Dotted letters use a standard scale. ', btn('Set your grading scale', () => ctx.act.go('grades', { tab: 'scales' }), { kind: 'quiet' })) : null);
  }

  /** The live school day, or null when there is no readable timetable for it. */
  function nowPanel(ctx, k) {
    const { h, btn } = k; const now = Date.now();
    const p = plan(ctx, now);
    if (!p || ['unreadable', 'ended'].includes(p.state.kind)) return null;
    const hl = headline(ctx, p, now);
    const live = p.today.length && !p.next, list = live ? p.today : p.next ? p.next.periods : [];
    const which = live || !p.next ? 'Today’s' : p.next.inDays === 1 ? 'Tomorrow’s' : dayName(p.next.wall, { weekday: 'long' }) + '’s';
    const date = !live && p.next && p.next.inDays > 1 ? h('span', { class: 'count' }, dayName(p.next.wall, { month: 'long', day: 'numeric' })) : null;
    // On a break the next school day is far off: one line says so, and its classes wait behind its name.
    if (!live && (!p.next || p.next.inDays > 1)) {
      const day = p.next && dayName(p.next.wall, { weekday: 'long' }), open = !!ctx.ui.nextDay;
      return h('section', { class: 'nowpanel away', 'aria-label': 'School schedule' },
        h('div', { class: 'now', 'data-nx-day': hl.key }, h('b', { class: 'lead' }, hl.title), h('span', { class: 'sub' }, hl.sub), h('span', { class: 'acts' }, day && list.length ? h('button', { type: 'button', class: 'btn quiet', 'aria-expanded': String(open), 'aria-label': `${day}’s schedule`, on: { click: () => { ctx.ui.nextDay = !open; ctx.act.rerender(); } } }, day, k.ico('down', 14)) : null, btn('Edit', () => ctx.act.go('settings', { tab: 'schedule' }), { kind: 'quiet', aria: 'Edit your school schedule' }), dots(ctx, k, 'schedule'))),
        p.state.span ? breakLine(ctx, k, p.state) : null, open && list.length ? strip(ctx, k, list, now, live) : null);
    }
    return h('section', { class: 'nowpanel', 'aria-label': which + ' schedule' },
      h('div', { class: 'sechead' }, h('h2', {}, which + ' schedule', date), h('span', { class: 'acts' }, btn('Calendar', () => ctx.act.go('calendar'), { kind: 'quiet', aria: 'Open the calendar' }), btn('Edit', () => ctx.act.go('settings', { tab: 'schedule' }), { kind: 'quiet', aria: 'Edit your school schedule' }), dots(ctx, k, 'schedule'))),
      h('div', { class: 'now', 'data-nx-day': hl.key, style: hl.color ? { '--c': hl.color } : {} },
        h('b', { class: 'lead' }, hl.title), hl.big ? h('span', { class: 'left' }, h('b', {}, hl.big), ' ', h('span', {}, hl.unit)) : null, h('span', { class: 'sub' }, hl.sub)),
      !live && p.state.span ? breakLine(ctx, k, p.state) : null,
      list.length ? strip(ctx, k, list, now, live) : null);
  }
  /** A break as a row of its days, with today marked. */
  function breakLine(ctx, k, state) {
    const { h } = k, [a, b] = state.span, today = todayKey(ctx), days = []; for (let d = a; d <= b && days.length < 60; d = addDays(d, 1)) days.push(d);
    if (days.length < 3) return null;
    const left = days.filter((d) => d > today).length, short = { month: 'short', day: 'numeric' };
    return h('div', { class: 'rest', role: 'img', 'aria-label': `${state.reason}, ${dateOf(a, short)} to ${dateOf(b, short)}. ${left ? plural(left, 'day') + ' left' : 'Last day'}.`, style: { margin: '0 0 16px' } },
      h('small', {}, dateOf(a, short)), days.map((d) => h('i', { class: d === today ? 'on' : d < today ? 'gone' : '' })), h('small', {}, dateOf(b, short)));
  }

  /** The date, what matters today in a line of facts, and the two things you reach for. */
  function header(ctx, k) {
    const { h, btn, ico } = k; const today = todayKey(ctx);
    const { late, upcoming } = openWork(ctx);
    const dueToday = upcoming.filter((r) => r.due && r.due.date === today).length;
    const dueWeek = upcoming.filter((r) => r.due && r.due.date > today && r.due.date < addDays(today, 7)).length;
    const fact = (text, go, tone) => h('button', { type: 'button', class: 'fact' + (tone ? ' ' + tone : ''), on: { click: go } }, text);
    const facts = [];
    if (late.length) facts.push(fact(`${late.length} missing or overdue`, () => ctx.act.go('assignments', { view: 'overdue' }), 'bad'));
    if (ctx.rows.length) {
      facts.push(fact(dueToday ? `${dueToday} due today` : 'Nothing due today', () => ctx.act.go('assignments', { view: 'upcoming' }), dueToday ? 'hot' : ''));
      if (dueWeek) facts.push(fact(`${dueWeek} more this week`, () => ctx.act.go('assignments', { view: 'upcoming' })));
    }
    if (ctx.settings.dashboard.showGpa && ctx.settings.features.grades && !ctx.restricted) {
      const { calc } = root.NexusViewsGrades.gpaSummary(ctx, ctx.courseViews.filter((c) => !c.hidden));
      if (calc.unweighted !== null) facts.push(fact(`GPA ${ctx.settings.grades.hidden ? '•••' : calc.unweighted.toFixed(2)}${calc.incomplete ? ' (incomplete)' : ''}`, () => ctx.act.go('grades', { tab: 'gpa' })));
    }
    const p = plan(ctx);
    if (!ctx.data.schedule && !(ctx.cal && root.NexusCalStore.active(ctx.cal).timetables.length)) facts.push(h('button', { type: 'button', class: 'fact add', on: { click: () => ctx.act.go('settings', { tab: 'schedule' }) } }, '+ Add your timetable'));
    else if (p && ['unreadable', 'ended'].includes(p.state.kind)) facts.push(fact(p.state.kind === 'ended' ? 'Your imported calendar has ended' : 'Your calendar uses an unknown time zone', () => ctx.act.go('settings', { tab: 'appearance', section: 'schedule' }), 'bad'));
    // Travelling: the day shown is the school's; say so when this device is on another day or hour.
    const note = A.clockNote(ctx.now, ctx.offset);
    if (note) {
      const t12 = (hm) => new Date(2000, 0, 1, +hm.slice(0, 2), +hm.slice(3, 5)).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
      const day = (d) => dateOf(d, { weekday: 'short', month: 'short', day: 'numeric' });
      const same = note.school.date === note.device.date;
      facts.unshift(h('span', { class: 'fact schoolclock', 'data-nx-clock-note': '1', title: `Deadlines, the schedule and overdue work follow your school’s clock. Your own events are shown as you wrote them. This device: ${day(note.device.date)}, ${t12(note.device.time)}.` },
        `${t12(note.school.time)} at school`));
    }
    const date = dateOf(today, { weekday: 'long', month: 'long', day: 'numeric' }), talks = ctx.settings.voice !== 'plain';
    const doneToday = ctx.rows.some((r) => !r.courseHidden && r.completedLocal && r.due && r.due.date === today);
    const dueTomorrow = upcoming.filter((r) => r.due && r.due.date === addDays(today, 1)).length;
    // The sentence already says what is due; the facts under it are only what it leaves out.
    const shown = talks ? facts.filter((f) => !/(due today|more this week)$/.test(f.textContent)) : facts;
    const said = talks ? root.NexusVoice.headline({ known: ctx.rows.length > 0, late: late.length, today: dueToday, tomorrow: dueTomorrow, week: dueWeek, doneToday }) : '';
    const shownHead = (id) => !ctx.settings.dashboard.head.includes(id), plays = root.NexusPicture.animationOn(ctx.settings, ctx.doc.defaultView), still = plays ? 'Pause artwork' : 'Play artwork';
    return h('div', { class: 'pagehead' + (talks ? ' talks' : '') },
      h('div', { class: 'headsay' }, h('div', { class: 'headline' }, said ? h('p', { class: 'dateline' }, date) : null, h('div', { class: 'facts' }, shown), root.NexusViewsDashboard.status(ctx, k, { quiet: true })), h('h1', {}, said || date)),
      h('div', { class: 'headacts' },
        ctx.settings.features.search && shownHead('search') ? btn([ico('search', 17), h('span', { class: 'lbl' }, 'Search')], () => ctx.act.go('search'), { kind: 'find', aria: 'Search', title: 'Courses, assignments, files, bookmarks and notes' }) : null,
        ctx.settings.features.grades && !ctx.restricted && (shownHead('eye') || ctx.settings.grades.hidden) ? k.eye(ctx) : null,
        !shownHead('art') ? null : btn(ico(plays ? 'pause' : 'play', 17), () => ctx.act.settings({ images: { animate: plays ? 'never' : 'always' } }), { kind: 'icon playart', aria: still, title: still }),
        btn([ico('brush', 17), 'Customize'], () => { if (!ctx.ui.make) root.NexusViewsMake.open(ctx); }, { kind: 'primary make', title: 'Themes, colors, fonts, covers, backgrounds and layout, tried on this page' })));
  }

  const topline = (ctx, k) => k.h('div', { class: 'topline' }, root.NexusViewsDashboard.status(ctx, k, { quiet: true }));

  /**
   * Two columns that each run at their own length, so a tall Grades panel never pushes the courses down. Narrow windows
   * stack them: to do, courses, then the week and grades.
   */
  function columns(h, main, side, flip) {
    const a = main.filter(Boolean), b = side.filter(Boolean);
    return h('div', { class: 'daycols' + (a.length && b.length ? '' : ' one') + (flip ? ' flip' : '') },
      a.length ? h('div', { class: 'maincol' }, a) : null, b.length ? h('div', { class: 'aside' }, b) : null);
  }

  /** The parts that are on, in the places and the order the student gave them: [main column, side column, across the top]. */
  const named = (el, id) => { for (const x of [el].flat()) if (x && x.dataset && !x.dataset.panel) x.dataset.panel = id; return el; };
  const parts = (ctx, k) => ({ schedule: () => nowPanel(ctx, k), progress: () => root.NexusViewsProgress.progressPanel(ctx, k), feedback: () => root.NexusViewsProgress.feedbackPanel(ctx, k), todo: () => todoPanel(ctx, k), week: () => weekPanel(ctx, k), grades: () => gradePanel(ctx, k), gpa: () => root.NexusViewsDashboard.gpaPanel(ctx, k) });
  function arranged(ctx, k, { courses }) {
    const draw = { ...parts(ctx, k), courses };
    return root.NexusSettings.arrangement(ctx.settings).map((col) => col.map((id) => (id === 'courses' || on(ctx, id) ? named(draw[id](), id) : null)).flat().filter(Boolean));
  }

  /** What stands at the right of Home stands beside the other lists too, without what that page already says. */
  const SAID = { courses: ['courses'], assignments: ['todo', 'week'], search: [], library: [] };
  function beside(ctx, view, body) {
    if (!SAID[view]) return body;
    const k = make(ctx.doc), { h, btn, ico } = k, s = ctx.settings, open = s.dashboard.bar, cols = root.NexusSettings.arrangement(s), fit = (id) => id !== 'courses' && !SAID[view].includes(id) && on(ctx, id);
    const own = cols[1].filter(fit), ids = own.length ? own : ['progress', 'todo'].filter(fit), draw = parts(ctx, k), side = open ? ids.map((id) => named(draw[id](), id)).flat().filter(Boolean) : [];
    if (!ids.length || (open && !side.length)) return body;
    const say = open ? 'Hide the side column' : 'Show the side column';
    return h('div', { class: 'withbar' + (open ? '' : ' shut'), 'data-nx-side': s.dashboard.side }, btn(ico('down', 17), () => ctx.act.settings({ dashboard: { bar: !open } }), { kind: 'quiet icon barfold', aria: say, title: say }), columns(h, [body], side, s.dashboard.flip));
  }

  /** Where the page's light stands: it crosses from left to right between six and six, and rests in the middle at night. */
  function sunAt(ctx) { const h = +A.nowKey(ctx.now, ctx.offset).slice(11, 13); return h < 6 || h >= 18 ? '50%' : Math.round(40 + (h - 6) * 1.7) + '%'; }

  /** Home: every part in the place the student gave it. */
  function today(ctx) {
    const k = make(ctx.doc); const { h, btn } = k; const D = root.NexusViewsDashboard;
    const visible = ctx.courseViews.filter((c) => !c.hidden), shown = on(ctx, 'courses');
    const courses = () => [shown || !visible.length ? h('section', { class: 'coursestrip', 'aria-label': 'Your courses' }, D.courseGrid(ctx, k, false)) : null, shown ? D.hiddenList(ctx, k, ctx.courseViews.filter((c) => c.hidden)) : null].filter(Boolean);
    const [wide, narrow, top] = arranged(ctx, k, { courses }), d = ctx.settings.dashboard, head = named(header(ctx, k), 'head');
    // With nothing across the top the side column begins beside the headline, so no row is spent on the headline alone.
    const calm = top.length === 1 && top[0].classList.contains('away'), level = (!top.length || calm) && wide.length && narrow.length;
    const bare = !wide.length && !narrow.length && !top.length;
    return h('div', { class: 'today', 'data-nx-side': d.side, 'data-nx-form': d.form, style: { '--sun': sunAt(ctx) } }, root.NexusViewsSettings.answered(ctx, k), root.NexusViewsSettings.whatsNew(ctx, k), level ? null : head, top.length && !level ? h('div', { class: 'toprow' }, top) : null, columns(h, level ? [head, ...top, ...wide] : wide, narrow, d.flip),
      bare && !ctx.restricted ? h('div', { class: 'bare' }, h('p', { class: 'muted' }, 'Your Home is empty, and that’s fine. Everything is still in the side bar.'), btn('Bring the parts back', () => ctx.act.settings({ dashboard: root.NexusSettings.homePatch(ctx.settings, 'recommended') }), { kind: 'quiet' })) : null);
  }

  /**
   * Keeps an open screen on time: the minutes, the progress and the marker move in place. When the period itself
   * changes, returns false and the caller draws the screen again.
   */
  function tick(ctx, host) {
    const node = host.querySelector('[data-nx-day]');
    if (!node) return true;
    const now = Date.now();
    const p = plan(ctx, now);
    if (!p) return false;
    const hl = headline(ctx, p, now);
    if (hl.key !== node.getAttribute('data-nx-day')) return false;
    const set = (el, t) => { if (el && el.textContent !== t) el.textContent = t; };
    set(node.querySelector('.left b'), hl.big);
    const line = host.querySelector('.dayline');
    if (!line) return true;
    const cur = line.querySelector('.blk.cur');
    if (cur) cur.style.setProperty('--done', pos2(now, { start: Number(cur.dataset.start), end: Number(cur.dataset.end) }) + '%');
    return true;
  }

  root.NexusViewsToday = { inkOf, beside, columns, arranged, today, tick, header, topline, on, todoPanel, weekPanel, gradePanel, myTasks, nowPanel, openWork, whenText, workRow, finish, addDays, dateOf };
})(globalThis);
