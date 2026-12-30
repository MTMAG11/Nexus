// Dashboard, assignments, courses, calendar.
(function (root) {
  'use strict';
  const { make, dueLabel, ago } = root.NexusKit;
  const A = root.NexusAssignments;

  const SECTION_NAMES = { upcoming: 'Coming up', overdue: 'Overdue according to Schoology', recentGrades: 'Recent grades', courses: 'Courses', bookmarks: 'Bookmarks', recent: 'Recently opened' };

  function status(ctx, k) {
    const { h, btn, badge } = k;
    const st = root.NexusKit.syncState(ctx);
    const busy = st.kind === 'refreshing' || st.kind === 'stalled';
    return h('div', { class: 'row between', 'data-nx-status': 'home' },
      h('p', { class: 'muted small', role: 'status' }, st.kind === 'never' ? 'Nothing has been read yet. Open Schoology and refresh.' : st.text,
        st.stale ? badge('may be out of date', 'warn') : null),
      ctx.needsLogin ? badge('sign in to Schoology to refresh', 'warn') : null,
      btn(busy ? 'Refreshing…' : 'Refresh', () => ctx.act.refresh('quick'), { disabled: busy || !ctx.origin, title: ctx.origin ? 'Checks Schoology for recent work' : 'Open your Schoology home page once first' }));
  }

  function rowItem(ctx, k, r, opts = {}) {
    const { h, badge, dot, link } = k;
    const note = ctx.data.notes[r.key];
    return h('li', {},
      opts.check === false ? dot(r.courseColor) : h('input', { type: 'checkbox', checked: r.completedLocal, 'aria-label': `Mark "${r.title}" done`, title: 'Your own mark. This does not submit anything to Schoology.',
        on: { change: (e) => root.NexusViewsToday.finish(ctx, [r], e.target.checked) } }),
      h('div', { class: 'grow' },
        h('div', { class: 'title' }, r.url ? link(r.title, new URL(r.url, ctx.origin || 'https://x.invalid').href, { same: false }) : r.title),
        h('div', { class: 'small muted row' }, dot(r.courseColor), r.courseName, '·', dueLabel(r.due),
          r.submission === 'submitted' ? badge('Submitted (Schoology)', 'ok') : null, r.submission === 'late' ? badge('Submitted late (Schoology)', 'warn') : null,
          root.NexusAssignments.labels(r, ctx.settings.grades.hidden).map(([t, kind]) => badge(t, kind)), note ? badge('Has note') : null)));
  }

  function dashboard(ctx, params) {
    const k = make(ctx.doc); const { h, btn, empty, dot, link } = k;
    const A_ = A; const now = ctx.now;
    const customizing = !!(params && params.customize);
    const sections = {
      upcoming: () => {
        const list = A_.select(ctx.rows, { view: 'upcoming', offset: ctx.offset }, 'due', now).filter((r) => r.due && r.due.date <= addDays(A_.nowKey(now, ctx.offset).slice(0, 10), 7)).slice(0, 10);
        return list.length ? h('ul', { class: 'list' }, list.map((r) => rowItem(ctx, k, r))) : empty(ctx.rows.length ? 'Nothing due in the next 7 days that Schoology has shown.' : 'No assignments collected yet.');
      },
      overdue: () => {
        const list = A_.select(ctx.rows, { view: 'overdue', offset: ctx.offset }, 'due', now).slice(0, 10);
        return list.length ? h('ul', { class: 'list' }, list.map((r) => rowItem(ctx, k, r))) : empty('Schoology is not showing anything overdue.');
      },
      recentGrades: () => {
        const list = ctx.rows.filter((r) => r.grade).sort((a, b) => b.seenAt - a.seenAt).slice(0, 6);
        return list.length ? h('ul', { class: 'list' }, list.map((r) => rowItem(ctx, k, r, { check: false }))) : empty('No grades have been read yet.');
      },
      courses: () => ctx.courseViews.filter((c) => !c.hidden).length ? h('div', { class: 'grid' }, ctx.courseViews.filter((c) => !c.hidden).map((c) => courseCard(ctx, k, c, false))) : empty('No courses collected yet.'),
      bookmarks: () => ctx.data.bookmarks.length ? h('ul', { class: 'list' }, ctx.data.bookmarks.slice(0, 6).map((b) => h('li', {}, h('div', { class: 'grow' }, link(b.title, b.url), b.label ? h('span', { class: 'badge' }, b.label) : null)))) : empty('No bookmarks yet. Bookmark a page from the Nexus button on any Schoology page.'),
      recent: () => ctx.data.recent.length ? h('ul', { class: 'list' }, ctx.data.recent.slice(0, 6).map((r) => h('li', {}, h('div', { class: 'grow' }, link(r.title || r.url, r.url), h('span', { class: 'small muted' }, ' ' + ago(r.at)))))) : empty('Pages you open in Schoology will appear here.'),
    };
    const { order, hidden } = ctx.settings.dashboard;
    const move = (key, d) => { const o = [...order]; const i = o.indexOf(key); const j = i + d; if (j < 0 || j >= o.length) return; [o[i], o[j]] = [o[j], o[i]]; ctx.act.settings({ dashboard: { order: o } }); };
    const toggle = (key) => ctx.act.settings({ dashboard: { hidden: hidden.includes(key) ? hidden.filter((x) => x !== key) : [...hidden, key] } });
    return h('div', { class: 'stack' },
      h('div', { class: 'head' }, h('div', {}, h('h1', {}, 'Home'), status(ctx, k)),
        btn(customizing ? 'Done customizing' : 'Customize', () => ctx.act.go('home', { customize: !customizing }))),
      order.filter((key) => customizing || !hidden.includes(key)).map((key) => h('section', { class: 'card', 'aria-label': SECTION_NAMES[key] },
        h('div', { class: 'row between' }, h('h2', {}, SECTION_NAMES[key]),
          customizing ? h('div', { class: 'row' }, btn('Up', () => move(key, -1), { aria: `Move ${SECTION_NAMES[key]} up` }), btn('Down', () => move(key, 1), { aria: `Move ${SECTION_NAMES[key]} down` }),
            btn(hidden.includes(key) ? 'Show' : 'Hide', () => toggle(key))) : (key === 'upcoming' || key === 'courses') ? btn('See all', () => ctx.act.go(key === 'courses' ? 'courses' : 'assignments'), { kind: 'quiet' }) : null),
        hidden.includes(key) ? empty('Hidden. It is still here when you show it again.') : sections[key]())));
  }

  const addDays = (date, n) => { const [y, m, d] = date.split('-').map(Number); const t = new Date(y, m - 1, d + n); return `${t.getFullYear()}-${String(t.getMonth() + 1).padStart(2, '0')}-${String(t.getDate()).padStart(2, '0')}`; };

  const EMPTY = { upcoming: 'Nothing coming up.', starred: 'Press the star on anything to keep it first here and on Home.', overdue: 'Nothing missing or overdue.', review: 'Nothing to check.', completed: 'Nothing marked done yet. Press the circle beside a task when you finish it.', today: 'Nothing due today.' };
  const MAIN_VIEWS = ['upcoming', 'overdue', 'review', 'completed', 'all'];      // the first and the last always; one between them only while something is in it

  /** Rows under the day they fall on. Past work and long lists are not split into many tiny groups. */
  function grouped(ctx, list, sort, lead) {
    const T = root.NexusViewsToday, today = A.nowKey(ctx.now, ctx.offset).slice(0, 10), groups = [];
    const name = (r) => {
      if (sort === 'due' && lead && r.priority) return 'Prioritized';
      if (sort === 'course') return r.courseName;
      if (sort !== 'due') return '';
      if (!r.due) return 'No date';
      const d = r.due.date;
      if (r.pastDue || d < today) return 'Earlier';
      if (d === today) return 'Today';
      if (d === T.addDays(today, 1)) return 'Tomorrow';
      return d < T.addDays(today, 7) ? T.dateOf(d, { weekday: 'long' }) : 'Later';
    };
    for (const r of list) {
      const n = name(r);
      let g = groups.find((x) => x.name === n);
      if (!g) groups.push(g = { name: n, rows: [] });
      g.rows.push(r);
    }
    return groups;
  }

  function assignments(ctx, params) {
    const k = make(ctx.doc); const { h, btn, empty } = k;
    const p = { view: 'upcoming', sort: 'due', courseId: '', text: '', ...(params || {}) };
    const go = (patch) => ctx.act.go('assignments', { ...p, ...patch }, true);
    const counts = A.counts(ctx.rows, ctx.now);
    const list = A.select(ctx.rows, { view: p.view, offset: ctx.offset, courseIds: p.courseId ? [p.courseId] : [], text: p.text }, p.sort, ctx.now);
    if (p.view === 'upcoming' && p.sort === 'due') list.sort((a, b) => b.priority - a.priority);      // a stable sort: the rest keeps its order
    const shown = list.slice(0, 300), stale = p.view === 'review' ? list.filter((r) => r.state === 'unverified') : [];
    const body = !ctx.rows.length ? empty('Nothing has been collected from Schoology yet. Open Schoology and press Refresh.')
      : !list.length ? empty(p.text || p.courseId ? 'Nothing matches. Try another view or clear the filters.' : EMPTY[p.view] || 'Nothing here.')
      : h('div', { class: 'ledger' }, stale.length > 1 ? h('div', { class: 'row between bulk' }, h('span', { class: 'muted' }, 'Past work Schoology has not confirmed either way.'), btn(`Mark all ${stale.length} done`, () => root.NexusViewsToday.finish(ctx, stale, true), { title: 'Your own mark, only in Nexus. It can be undone' })) : null, grouped(ctx, shown, p.sort, p.view === 'upcoming').map((g, i, all) => { const folds = ctx.ui.folds = ctx.ui.folds || {}, id = 'work:' + g.name, far = all.length > 2 && g.rows.length > 8 && ['Later', 'Earlier', 'No date'].includes(g.name), open = !g.name || (folds[id] === undefined ? !far : folds[id]);
        return h('div', { class: 'grp' + (g.name === 'Today' ? ' hot' : '') + (g.name ? '' : ' plain') + (open ? '' : ' shut') }, g.name ? h('h3', {}, h('button', { type: 'button', 'aria-expanded': String(open), on: { click: () => { folds[id] = !open; ctx.act.rerender(); } } }, h('span', {}, g.name), h('span', { class: 'n' }, String(g.rows.length)), k.ico('down', 14))) : null,
          open ? h('ul', { class: 'list' }, g.rows.map((r) => root.NexusViewsToday.workRow(ctx, k, r, true, p.sort === 'due' ? g.name : ''))) : null); }));
    const tab = (id) => h('button', { type: 'button', 'aria-pressed': String(p.view === id), on: { click: () => go({ view: id }) } }, A.VIEWS[id].label, h('span', { class: 'n' }, ` ${counts[id]}`));
    const main = MAIN_VIEWS.filter((id) => ['upcoming', 'all', p.view].includes(id) || counts[id]), others = Object.keys(A.VIEWS).filter((id) => !main.includes(id));
    return h('div', { class: 'work' },
      h('div', { class: 'head' }, h('h1', {}, 'Assignments', k.help('A tick is your own note. Only Schoology knows whether work was submitted, and Nexus never submits anything.')), status(ctx, k)),
      h('div', { class: 'workbar' }, h('div', { class: 'views', role: 'group', 'aria-label': 'View' }, main.map(tab),
        h('select', { class: 'moreviews' + (others.includes(p.view) ? ' on' : ''), 'aria-label': 'More views', on: { change: (e) => e.target.value && go({ view: e.target.value }) } },
          h('option', { value: '', selected: !others.includes(p.view) }, 'More'), others.map((id) => h('option', { value: id, selected: p.view === id }, `${A.VIEWS[id].label} (${counts[id]})`)))),
      h('div', { class: 'filters' },
        h('input', { type: 'search', value: p.text, placeholder: 'Find by title', 'aria-label': 'Filter by title', on: { change: (e) => go({ text: e.target.value }) } }),
        h('select', { 'aria-label': 'Course', on: { change: (e) => go({ courseId: e.target.value }) } }, h('option', { value: '' }, 'All courses'),
          ctx.courseViews.map((c) => h('option', { value: c.id, selected: c.id === p.courseId }, c.name))),
        h('select', { 'aria-label': 'Sort', on: { change: (e) => go({ sort: e.target.value }) } }, [['due', 'By due date'], ['course', 'By course'], ['title', 'By title'], ['recent', 'Recently seen']].map(([v, t]) => h('option', { value: v, selected: p.sort === v }, t))))),
      body, list.length > 300 ? h('p', { class: 'muted small' }, `Showing the first 300 of ${list.length}.`) : null,
      null);
  }

  function courseCard(ctx, k, c, manage) {
    const { h, btn, field } = k;
    const open = ctx.origin ? `${ctx.origin}/course/${c.id}/materials` : '';
    const count = ctx.rows.filter((r) => r.courseId === c.id).length;
    const ids = ctx.courseViews.map((x) => x.id);
    const move = (d) => { const i = ids.indexOf(c.id); const j = i + d; if (j < 0 || j >= ids.length) return; [ids[i], ids[j]] = [ids[j], ids[i]]; ctx.act.op('reorderCourses', { ids }); };
    return h('div', { class: 'card', style: { 'border-top': `4px solid ${c.color}` } },
      h('div', { class: 'row between' }, h('h3', {}, (c.icon ? c.icon + ' ' : '') + c.name), c.pinned ? k.badge('Pinned') : null),
      c.nickname ? h('p', { class: 'small muted' }, 'Schoology calls this: ' + c.original) : null,
      h('p', { class: 'small muted' }, `${count} assignment${count === 1 ? '' : 's'} collected`),
      h('div', { class: 'row' }, open ? k.link('Open in Schoology', open) : null, btn('Assignments', () => ctx.act.go('assignments', { courseId: c.id, view: 'all' })), btn('Grades', () => ctx.act.go('grades', { courseId: c.id }))),
      manage ? h('div', { class: 'stack', style: { 'margin-top': '10px' } },
        h('div', { class: 'row' },
          field('Nickname (only here)', h('input', { type: 'text', value: c.nickname, maxlength: 60, placeholder: c.original, on: { change: (e) => ctx.act.op('setCourse', { id: c.id, patch: { nickname: e.target.value.trim() } }) } })),
          field('Color', h('input', { type: 'color', value: c.color, on: { change: (e) => ctx.act.op('setCourse', { id: c.id, patch: { color: e.target.value } }) } })),
          field('Icon', h('input', { type: 'text', value: c.icon, maxlength: 2, size: 3, placeholder: '📘', on: { change: (e) => ctx.act.op('setCourse', { id: c.id, patch: { icon: e.target.value.trim() } }) } }))),
        h('div', { class: 'row' }, btn(c.pinned ? 'Unpin' : 'Pin', () => ctx.act.op('setCourse', { id: c.id, patch: { pinned: !c.pinned } })),
          btn(c.hidden ? 'Show' : 'Hide', () => ctx.act.op('setCourse', { id: c.id, patch: { hidden: !c.hidden } }), { title: 'Hides it here only. Schoology is unchanged.' }),
          btn('Move up', () => move(-1)), btn('Move down', () => move(1)))) : null);
  }

  function courses(ctx) {
    const k = make(ctx.doc); const { h, empty } = k;
    const D = root.NexusViewsDashboard;
    return h('div', { class: 'courses' },
      h('div', { class: 'head' }, h('div', { class: 'row' }, h('h1', {}, 'Courses', k.help('Names, colors, pictures and order are yours and stay on this device. Schoology never changes.')), null)),
      ctx.courseViews.length ? D.courseGrid(ctx, k, true) : empty('No courses have been read yet. Open your Schoology home page, then refresh.'),
      D.hiddenList(ctx, k, ctx.courseViews.filter((c) => c.hidden)),
      null);
  }

  function calendar(ctx, params) {
    const k = make(ctx.doc); const { h, btn, empty } = k;
    const [by, bm, bd] = A.nowKey(ctx.now, ctx.offset).slice(0, 10).split('-').map(Number); const base = new Date(by, bm - 1, bd); const off = (params && params.month) || 0;
    const first = new Date(base.getFullYear(), base.getMonth() + off, 1);
    const days = new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate();
    const key = (d) => `${first.getFullYear()}-${String(first.getMonth() + 1).padStart(2, '0')}-${String(d).padStart(2, '0')}`;
    const byDay = new Map();
    for (const r of ctx.rows) if (r.due && !r.courseHidden) { if (!byDay.has(r.due.date)) byDay.set(r.due.date, []); byDay.get(r.due.date).push(r); }
    const cells = [];
    for (let i = 0; i < first.getDay(); i++) cells.push(h('div', { 'aria-hidden': 'true' }));
    for (let d = 1; d <= days; d++) {
      const list = byDay.get(key(d)) || [];
      const isToday = key(d) === A.nowKey(ctx.now, ctx.offset).slice(0, 10);
      cells.push(h('div', { class: 'day' + (isToday ? ' today' : ''), role: 'group', 'aria-label': `${first.toLocaleString(undefined, { month: 'long' })} ${d}: ${list.length} due` },
        h('div', { class: 'num' }, String(d)),
        list.slice(0, 3).map((r) => h('div', { class: 'ev', style: { '--c': r.courseColor }, title: `${r.title}, ${r.courseName}` }, r.title)),
        list.length > 3 ? h('div', { class: 'small muted' }, `+${list.length - 3} more`) : null));
    }
    return h('div', { class: 'stack' },
      h('div', { class: 'head' }, h('h1', {}, first.toLocaleString(undefined, { month: 'long', year: 'numeric' })),
        h('div', { class: 'row' }, btn('Previous', () => ctx.act.go('calendar', { month: off - 1 })), btn('This month', () => ctx.act.go('calendar', { month: 0 })), btn('Next', () => ctx.act.go('calendar', { month: off + 1 })))),
      ctx.rows.length ? h('div', { class: 'month' }, ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'].map((d) => h('div', { class: 'wd' }, d)), cells) : empty('Nothing collected yet.'));
  }

  root.NexusViewsHome = { dashboard, assignments, courses, calendar, rowItem, status, courseCard };
})(globalThis);
