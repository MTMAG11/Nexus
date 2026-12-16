// The dashboard: courses first (large cards with covers), a compact To Do beside them, and honest refresh status.
(function (root) {
  'use strict';
  const { make, dueShort: dueLabel, formatHash } = root.NexusKit;
  const A = root.NexusAssignments, U = root.NexusUtil;

  const hrefFor = (ctx, view, params) => `${ctx.origin || ''}/home${formatHash(view, params)}`;
  const courseUrl = (ctx, id, tab) => (ctx.origin ? `${ctx.origin}/course/${id}/${tab}` : '');
  const COVER_COLORS = ['#4338ca', '#0e7490', '#15803d', '#b45309', '#be123c', '#7c3aed', '#0369a1', '#a16207', '#9d174d', '#047857', '#475569', '#c2410c'];

  // ---------- refresh status
  function elapsed(since) { const s = Math.max(0, Math.round((Date.now() - since) / 1000)); return s < 60 ? `${s}s` : `${Math.floor(s / 60)}m ${s % 60}s`; }

  /** What is happening, whether what is shown is saved information, and how the last check ended. No made-up percentages. */
  function status(ctx, k, opts = {}) {
    const { h, btn, badge, ico } = k;
    const st = root.NexusKit.syncState(ctx);
    const busy = st.kind === 'refreshing' || st.kind === 'stalled';
    const parts = [];
    if (busy) {
      parts.push(h('div', { class: 'progressbar', 'aria-hidden': 'true' }, h('span')));
      parts.push(h('span', { class: 'small' }, st.text));
      if (!opts.compact) parts.push(h('span', { class: 'small muted' }, `${elapsed(Date.now() - st.elapsedMs)} · ${st.detail} · you can keep using Nexus`));
      if (st.kind === 'stalled') parts.push(btn('Try again', () => ctx.act.retryRefresh(), { kind: 'quiet', title: 'Stops this attempt and starts a new one' }));
      parts.push(btn('Cancel', () => ctx.act.cancelRefresh(), { kind: 'quiet' }));
    } else {
      parts.push(h('span', { class: 'small muted' }, st.kind === 'indexing' ? `${st.text} · ready to use` : `${st.text}${ctx.rows.length ? ` · ${ctx.rows.length} assignments saved` : ''}`));
      if (st.stale) parts.push(badge('may be out of date', 'warn'));
      if (st.kind === 'login') { parts.push(badge('sign in to Schoology', 'warn')); if (ctx.origin) parts.push(k.link('Open Schoology to sign in', ctx.origin + '/home', { same: false })); }
      if (!opts.compact) {
        parts.push(btn(ico('refresh', 16), () => ctx.act.refresh('quick'), { disabled: !ctx.origin, aria: 'Refresh recent work', title: 'Checks Schoology for recent work (not a full scan)' }));
        if (!opts.quiet) {
        if (st.index) parts.push(h('span', { class: 'small muted' }, st.index));
        if (st.indexStatus === 'running' || st.indexStatus === 'pending') parts.push(btn('Pause', () => ctx.act.index('pause'), { kind: 'quiet' }));
        else if (st.indexStatus === 'paused') parts.push(btn('Resume', () => ctx.act.index('resume'), { kind: 'quiet' }));
        else if (st.indexStatus === 'done' && ctx.index && ctx.index.evicted) parts.push(btn('Read older materials again', () => ctx.act.index('restart'), { kind: 'quiet', title: 'Some older items were removed to save space. This reads the older folders once more.' }));
        else if (!st.indexStatus && ctx.courseViews.length) parts.push(btn('Search older materials', () => ctx.act.index('resume'), { kind: 'quiet', title: 'Reads older folders in the background, a little at a time' }));
        }
        if (!opts.quiet && ctx.env === 'app') parts.push(h('details', { class: 'small' }, h('summary', {}, 'More'), btn('Full scan of all courses', () => { if (ctx.act.confirm('A full scan reads every course and folder, so it can take a long time. You can keep using Nexus meanwhile and cancel at any time. Continue?')) ctx.act.refresh('full'); }, { disabled: !ctx.origin })));
      }
    }
    const missed = !busy && !opts.compact ? root.NexusKit.problems(ctx.lastSync) : [];
    if (missed.length) parts.push(h('details', { class: 'small missed', open: !!ctx.ui.missedOpen, on: { toggle: (e) => { ctx.ui.missedOpen = e.target.open; } } }, h('summary', {}, 'What was missed'),
      h('ul', {}, missed.map((m) => h('li', {}, m.text))), h('p', { class: 'muted' }, 'Everything that was read is kept. Settings, About has diagnostic information you can copy.')));
    return h('div', { class: 'status', role: 'status', 'aria-live': 'polite', 'data-nx-status': 'dashboard' }, parts);
  }

  // ---------- course cards
  function nextDue(ctx, id) {
    const list = ctx.rows.filter((r) => r.courseId === id && r.state === 'upcoming').sort(A.SORTS.due);
    return { next: list[0], week: list.filter((r) => r.instant < ctx.now + 7 * 86400000).length, past: ctx.rows.filter((r) => r.courseId === id && r.pastDue).length };
  }

  // The cover height: this course's own choice, else the dashboard-wide one. Pictures are only sized by the browser, never re-encoded.
  const coverHeight = (ctx, c) => (Number.isFinite(c.coverHeight) ? c.coverHeight : (ctx.settings.dashboard && ctx.settings.dashboard.coverHeight) || 112);
  const PATTERNS = (() => {
    const line = 'fill="none" stroke="#fff" stroke-opacity=".3" stroke-width="1.5"';
    const svg = (body) => 'url("data:image/svg+xml,' + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 200" preserveAspectRatio="xMidYMid slice">' + body + '</svg>') + '")';
    const n = (count, f) => [...Array(count).keys()].map(f).join('');
    return [
      svg(n(9, (i) => `<ellipse cx="300" cy="70" rx="${14 + i * 22}" ry="${10 + i * 16}" transform="rotate(${i * 9} 300 70)" ${line}/>`)),
      svg(n(11, (i) => `<path d="M32 ${24 + i * 16}h${130 + ((i * 7) % 5) * 34}" ${line}/>`)),
      svg(n(12, (i) => `<path d="M0 ${170 - i * 14}Q200 ${170 - i * 14 - 110 + i * 15} 400 ${80 - i * 5}" ${line}/>`)),
      svg(n(7, (i) => `<path d="M${24 + i * 54} 150V74a20 20 0 0 1 40 0v76" ${line}/>`)),
      svg(n(8, (i) => `<path d="M0 ${28 + i * 22}q50 -26 100 0t100 0t100 0t100 0" ${line}/>`)),
      svg(n(6, (i) => n(4, (j) => `<circle cx="${40 + i * 66}" cy="${30 + j * 48}" r="${5 + ((i + j) % 4) * 6}" fill="#fff" fill-opacity="${0.1 + ((i * j) % 3) * 0.07}"/>`))),
    ];
  })();
  const patternFor = (id) => PATTERNS[[...String(id)].reduce((a, ch) => (a * 31 + ch.charCodeAt(0)) >>> 0, 0) % PATTERNS.length];
  function coverStyle(ctx, c) { return { 'background-color': c.color, '--nx-course': c.color, '--nx-cover-h': coverHeight(ctx, c) + 'px', ...(c.cover ? {} : { 'background-image': patternFor(c.id) }) }; }

  /** The next few unfinished tasks of one course, and the ones marked done here. One completion store serves every screen. */
  function cardTasks(ctx, k, c) {
    const { h } = k;
    const mine = ctx.rows.filter((r) => r.courseId === c.id && !r.pastDue);
    const open = mine.filter((r) => r.state === 'upcoming').sort(A.SORTS.due).slice(0, 3);
    const done = mine.filter((r) => r.completedLocal).sort(A.SORTS.due).slice(0, 8);
    const set = (r, v) => { ctx.ui.lastDone = v ? { id: r.id, courseId: c.id, title: r.title } : null; return ctx.act.op('toggleComplete', { id: r.id, done: v }); };
    const line = (r, isDone) => h('li', { class: isDone ? 'done' : '' },
      h('input', { type: 'checkbox', checked: isDone, 'aria-label': (isDone ? 'Mark not done: ' : 'Mark done on this device: ') + r.title, title: 'Marks it done here only. This does not submit anything to Schoology.', on: { change: (e) => set(r, e.target.checked) } }),
      h('span', {}, r.url ? h('a', { href: r.url }, r.title) : r.title, h('span', { class: 'muted' }, ' · ' + dueLabel(r.due))));
    const last = ctx.ui.lastDone && ctx.ui.lastDone.courseId === c.id ? ctx.ui.lastDone : null;
    return h('div', { class: 'stack', style: { gap: '4px' } },
      open.length ? h('ul', { class: 'ctasks', 'aria-label': 'Next up in ' + c.name }, open.map((r) => line(r, false))) : h('p', { class: 'next' }, h('span', { class: 'muted' }, 'Nothing due soon')),
      last ? h('p', { class: 'small', role: 'status' }, `Marked “${last.title}” done here. `, k.btn('Undo', () => { ctx.ui.lastDone = null; ctx.act.op('toggleComplete', { id: last.id, done: false }); }, { kind: 'quiet' })) : null,
      done.length ? h('details', { class: 'cdone' }, h('summary', {}, `Done here (${done.length})`), h('ul', { class: 'ctasks' }, done.map((r) => line(r, true)))) : null);
  }
  const editCover = (ctx, c, file) => root.NexusViewsCover.open(ctx, c, file);

  function cardMenu(ctx, k, c, ids) {
    const { h, btn, field } = k;
    const set = (patch) => ctx.act.op('setCourse', { id: c.id, patch });
    const move = (d) => { const o = [...ids]; const i = o.indexOf(c.id); const j = i + d; if (j < 0 || j >= o.length) return; [o[i], o[j]] = [o[j], o[i]]; ctx.act.op('reorderCourses', { ids: o }); };
    const msg = h('p', { class: 'small', role: 'status' });
    return h('div', { class: 'stack', style: { padding: '12px 14px', 'border-top': '1px solid var(--nx-border)' } },
      h('div', { class: 'swatches', role: 'group', 'aria-label': 'Colour' }, COVER_COLORS.map((col) => h('button', { type: 'button', class: 'swatch-btn', style: { background: col }, 'aria-label': 'Colour ' + col, 'aria-pressed': String(c.color === col), on: { click: () => set({ color: col }) } }))),
      h('div', { class: 'row' }, field('Name (only here)', h('input', { type: 'text', value: c.nickname, maxlength: 60, placeholder: c.original, on: { change: (e) => set({ nickname: e.target.value.trim() }) } })),
        field('Icon', h('input', { type: 'text', value: c.icon, maxlength: 2, size: 3, placeholder: '📘', on: { change: (e) => set({ icon: e.target.value.trim() }) } }))),
      h('div', { class: 'row' }, btn(c.cover ? 'Edit cover…' : 'Add a cover…', () => editCover(ctx, c), { title: 'Choose a picture or GIF, paste a link, adjust it and see a preview' })),
      h('div', { class: 'row' }, field('Cover height (this course)', h('input', { type: 'range', min: 60, max: 320, step: 4, value: coverHeight(ctx, c), 'aria-label': 'Cover height for ' + c.name, on: { change: (e) => set({ coverHeight: Number(e.target.value) }) } })),
        btn('Use the dashboard height', () => set({ coverHeight: null }), { disabled: !Number.isFinite(c.coverHeight), title: 'Remove this course’s own height' })),
      h('div', { class: 'row' }, btn(c.pinned ? 'Unpin' : 'Pin to top', () => set({ pinned: !c.pinned })), btn('Hide', () => set({ hidden: true }), { title: 'Hides it here only. You can restore it below the courses.' }),
        btn('Earlier', () => move(-1)), btn('Later', () => move(1)), btn('Done', () => { ctx.ui.cardMenu = null; ctx.act.rerender(); })), msg);
  }

  /** `manage` draws the card for the Courses screen: what the course is, not its task list. */
  function courseCard(ctx, k, c, ids, manage) {
    const { h, ico, badge } = k;
    const nd = nextDue(ctx, c.id);
    const open = ctx.ui.cardMenu === c.id;
    const mats = courseUrl(ctx, c.id, 'materials');
    const card = h('article', { class: 'ccard', draggable: 'true', 'data-course': c.id, 'aria-label': c.name,
      on: {
        dragstart: (e) => { ctx.ui.dragging = c.id; card.classList.add('dragging'); try { e.dataTransfer.setData('text/plain', c.id); e.dataTransfer.effectAllowed = 'move'; } catch (_) { /* synthetic event */ } },
        dragend: () => { ctx.ui.dragging = null; card.classList.remove('dragging'); },
        dragover: (e) => { const hasFile = e.dataTransfer && Array.from(e.dataTransfer.types || []).includes('Files'); if (hasFile || (ctx.ui.dragging && ctx.ui.dragging !== c.id)) { e.preventDefault(); card.classList.add('drop'); } },
        dragleave: () => card.classList.remove('drop'),
        drop: (e) => {
          e.preventDefault(); card.classList.remove('drop');
          const pic = e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0];
          if (pic && !ctx.ui.dragging) { editCover(ctx, c, pic); return; }
          const from = ctx.ui.dragging; ctx.ui.dragging = null;
          if (!from || from === c.id) return;
          const o = ids.filter((x) => x !== from); o.splice(o.indexOf(c.id), 0, from);
          ctx.act.op('reorderCourses', { ids: o });
        },
      } },
      h('div', { class: 'cover' + (c.cover ? ' img' : ''), style: coverStyle(ctx, c), title: root.NexusViewsCover.note(c) || null },
        root.NexusViewsCover.art(ctx, c),
        c.pinned ? h('span', { class: 'pinned' }, 'Pinned') : null,
        h('button', { type: 'button', class: 'menubtn photobtn', title: 'Edit the cover picture', 'aria-label': 'Edit cover for ' + c.name, on: { click: () => editCover(ctx, c) } }, ico('camera', 18)),
        h('button', { type: 'button', class: 'menubtn', 'aria-label': 'Customize ' + c.name, 'aria-expanded': String(open), on: { click: () => { ctx.ui.cardMenu = open ? null : c.id; ctx.act.rerender(); } } }, ico('more', 18)),
        c.icon ? h('span', { class: 'glyph', 'aria-hidden': 'true' }, c.icon) : null),
      h('div', { class: 'cbody' },
        h('h3', {}, mats ? h('a', { href: mats }, c.name) : c.name),
        c.nickname ? h('p', { class: 'small muted' }, 'Schoology: ' + c.original) : (c.section && ctx.settings.dashboard.showCodes ? h('p', { class: 'small muted' }, c.section) : null),
        manage ? h('p', { class: 'next small muted' }, nd.next ? `${nd.next.title} · ${dueLabel(nd.next.due)}` : 'Nothing due') : cardTasks(ctx, k, c),
        manage && ctx.settings.features.grades && root.NexusModel.officialOf(ctx, c.id) ? h('p', { class: 'cardgrade' }, root.NexusViewsGrades.brief(ctx, c.id).text) : null,
        h('div', { class: 'row' }, nd.week > (manage ? 1 : 3) ? badge(`${nd.week} due this week`) : null, nd.past ? badge(`${nd.past} past due`, 'bad') : null)),
      open ? cardMenu(ctx, k, c, ids) : null,
      h('div', { class: 'cactions' },
        mats ? h('a', { href: mats, title: 'Course materials' }, ico('materials', 16), h('span', {}, 'Materials')) : null,
        h('a', { href: hrefFor(ctx, 'assignments', { courseId: c.id, view: 'all' }), title: 'Assignments in this course' }, ico('assignments', 16), h('span', {}, 'Work')),
        h('a', { href: hrefFor(ctx, 'grades', { courseId: c.id }), title: 'Grades for this course' }, ico('grades', 16), h('span', {}, 'Grades'))));
    return card;
  }

  // ---------- to do
  function todo(ctx, k, onCards = new Set()) {
    const { h, btn } = k;
    const shown = ctx.rows.filter((r) => !r.courseHidden);
    const late = shown.filter((r) => r.pastDue).sort(A.SORTS.due);
    const past = late.slice(-4).reverse();
    const unsure = shown.filter((r) => r.state === 'unverified' || r.state === 'review').length;
    const all = A.select(ctx.rows, { view: 'upcoming', offset: ctx.offset }, 'due', ctx.now);
    const upcoming = all.filter((r) => !onCards.has(r.id)).slice(0, 8);
    const line = (r) => h('li', {},
      h('input', { type: 'checkbox', checked: r.completedLocal, 'aria-label': `Mark "${r.title}" done on this device`, title: 'Marks it done here only. This does not submit anything to Schoology.', on: { change: (e) => ctx.act.op('toggleComplete', { id: r.id, done: e.target.checked }) } }),
      h('div', { class: 'grow' }, h('div', { class: 'title' }, r.url ? h('a', { href: r.url }, r.title) : r.title),
        h('div', { class: 'small muted row' }, k.dot(r.courseColor), r.courseName, '·', dueLabel(r.due), r.official === 'missing' ? k.badge('Missing', 'bad') : null, r.discrepancy ? h('span', { title: A.why(r) }, '· check date') : null)));
    return h('aside', { class: 'card todo', 'aria-label': 'To do' },
      h('h2', {}, 'To do', btn('All', () => ctx.act.go('assignments', { view: 'upcoming' }), { kind: 'quiet' })),
      !ctx.rows.length ? h('p', { class: 'muted' }, 'Assignments appear here after a refresh.') : null,
      past.length ? [h('div', { class: 'grp' }, `Missing or overdue (${late.length})`), h('ul', { class: 'list' }, past.map(line))] : null,
      upcoming.length ? [h('div', { class: 'grp' }, onCards.size ? 'Also coming up' : 'Coming up'), h('ul', { class: 'list' }, upcoming.map(line))]
        : (ctx.rows.length ? h('p', { class: 'muted small' }, all.length ? 'Everything coming up is on its course card.' : 'Nothing coming up that Schoology has shown.') : null),
      unsure ? h('p', { class: 'small muted unsure' }, btn(`${unsure} past item${unsure === 1 ? '' : 's'} with status to check`, () => ctx.act.go('assignments', { view: 'review' }), { kind: 'quiet' })) : null);
  }

  // ---------- GPA (off unless chosen): the same numbers as Grades > GPA
  function gpaPanel(ctx, k) {
    const { h, btn } = k;
    if (!ctx.settings.dashboard.showGpa || !ctx.settings.features.grades || ctx.restricted) return null;
    const { cfg, calc } = root.NexusViewsGrades.gpaSummary(ctx, ctx.courseViews.filter((c) => !c.hidden));
    const value = (n) => (n === null ? '—' : n.toFixed(2));
    const unlinked = (ctx.report && ctx.report.unmatched.length) || 0;
    const figure = (label, n) => h('div', {}, h('div', { class: 'big' }, value(n)), h('div', { class: 'small muted' }, label));
    return h('aside', { class: 'card gpapanel', 'aria-label': 'GPA' },
      h('h2', {}, 'GPA', btn('Details', () => ctx.act.go('grades', { tab: 'gpa' }), { kind: 'quiet', aria: 'Open the GPA calculator' })),
      h('div', { class: 'row' }, figure(cfg.weighted ? 'Unweighted' : 'Calculated by Nexus', calc.unweighted), cfg.weighted ? figure('Weighted', calc.weighted) : null),
      h('p', { class: 'small muted' }, calc.unweighted === null ? 'No course has a grade to count yet.'
        : `${cfg.period || 'All courses'} · ${calc.counted} of ${calc.eligible} courses counted${cfg.weighted ? ' · calculated by Nexus' : ''}`),
      calc.incomplete || unlinked ? h('p', { class: 'small notice' }, [calc.incomplete ? 'Incomplete: some courses have no grade Nexus can count.' : '', unlinked ? `${unlinked} grade report entr${unlinked === 1 ? 'y is' : 'ies are'} not linked to a course.` : ''].filter(Boolean).join(' ')) : null);
  }

  // ---------- the school day, only when a calendar was imported
  function nowText(ctx) {
    if (!ctx.settings.dashboard.showPeriod || !ctx.data.schedule) return null;
    const now = Date.now();
    return root.NexusSchedule.words(ctx.data.schedule, now, A.schoolClock(ctx.items, ctx.settings.sync.timeZone), ctx.courseViews);
  }
  function nowLine(ctx, k) {
    const w = nowText(ctx);
    return w ? k.h('div', { class: 'nowline', 'data-nx-now': '', role: 'group', 'aria-label': 'School day' }, k.h('b', {}, w.main), w.sub ? k.h('span', { class: 'small muted' }, w.sub) : null) : null;
  }

  // ---------- the home screen
  const hiddenList = (ctx, k, hidden) => (hidden.length ? k.h('details', { class: 'hiddenlist' }, k.h('summary', {}, `Hidden courses (${hidden.length})`), k.h('ul', { class: 'list' }, hidden.map((c) => k.h('li', {}, k.h('div', { class: 'grow' }, c.name), k.btn('Restore', () => ctx.act.op('setCourse', { id: c.id, patch: { hidden: false } })))))) : null);

  function courseGrid(ctx, k, manage) {
    const visible = ctx.courseViews.filter((c) => !c.hidden);
    const ids = visible.map((c) => c.id);
    return visible.length ? k.h('div', { class: 'cgrid', role: 'list' }, visible.map((c) => k.h('div', { role: 'listitem', style: { display: 'contents' } }, courseCard(ctx, k, c, ids, manage))))
      : ctx.restricted ? null : k.empty(ctx.courses.length ? 'All courses are hidden. Restore them below.' : 'Your courses appear here after the first refresh. Open your Schoology home page, then press refresh.');
  }

  /** Day Line or Courses First: whichever the student chose (see NexusSettings.homeLayout). */
  function dashboard(ctx) {
    if (root.NexusSettings.homeLayout(ctx.settings) === 'day') return root.NexusViewsToday.today(ctx);
    const k = make(ctx.doc); const { h, btn } = k;
    const visible = ctx.courseViews.filter((c) => !c.hidden);
    const onCards = new Set(visible.flatMap((c) => ctx.rows.filter((r) => r.courseId === c.id && !r.pastDue && r.state === 'upcoming').sort(A.SORTS.due).slice(0, 3).map((r) => r.id)));
    return h('div', { class: 'coursesfirst' }, root.NexusViewsSettings.whatsNew(ctx, k),
      h('div', { class: 'topline' }, status(ctx, k, { quiet: true }),
        ctx.env === 'page' ? btn([k.ico('palette', 16), 'Appearance'], () => { ctx.ui.lookOpen = !ctx.ui.lookOpen; ctx.act.rerender(); }, { kind: 'quiet', title: 'Look, theme and colour' }) : null),
      h('div', { class: 'head' }, h('div', {}, h('p', { class: 'kicker' }, new Date(ctx.now).toLocaleDateString(undefined, { weekday: 'long', month: 'long', day: 'numeric' })), h('h1', {}, 'Your courses'), nowLine(ctx, k)),
        btn('Try Day Line', () => ctx.act.settings({ dashboard: { layout: 'day' } }), { kind: 'quiet', title: 'A home screen built around your school day. You can switch back under Appearance.' })),
      h('div', { class: 'dash' + (sideNeeded(ctx, onCards) ? '' : ' wide') },
        h('div', { class: 'stack' }, courseGrid(ctx, k, false), hiddenList(ctx, k, ctx.courseViews.filter((c) => c.hidden))),
        sideNeeded(ctx, onCards) ? sideColumn(ctx, k, onCards) : null));
  }

  /** The side column is drawn only when it has something the cards do not already say. */
  const sideNeeded = (ctx, onCards) => !!(ctx.settings.dashboard.showGpa && ctx.settings.features.grades) || !ctx.rows.length
    || ctx.rows.some((r) => !r.courseHidden && (r.pastDue || r.state === 'unverified' || r.state === 'review' || (r.state === 'upcoming' && !onCards.has(r.id))));
  function sideColumn(ctx, k, onCards) {
    const gpa = gpaPanel(ctx, k);
    return gpa ? k.h('div', { class: 'stack dashside' }, gpa, todo(ctx, k, onCards)) : todo(ctx, k, onCards);
  }

  root.NexusViewsDashboard = { nowText, dashboard, status, courseCard, courseGrid, hiddenList, todo, hrefFor, courseUrl, COVER_COLORS };
})(globalThis);
