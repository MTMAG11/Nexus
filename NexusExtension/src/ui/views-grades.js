// Grades: one workspace with an overview, a page per course (scores, what-ifs), GPA, history and scales.
// Three kinds of number are never mixed up: the OFFICIAL grade (read from Schoology's grade report, or typed in), a CALCULATED estimate (from the scores Schoology showed), and a HYPOTHETICAL result (a what-if). Nothing here
// changes anything in Schoology, and a letter is never turned into a percentage.
(function (root) {
  'use strict';
  const { make, pct, ago } = root.NexusKit;
  const G = root.NexusGrades, B = root.NexusGradebook, U = root.NexusUtil;

  const TABS = [['overview', 'Overview'], ['course', 'Courses'], ['insights', 'Insights'], ['gpa', 'GPA'], ['history', 'History'], ['scales', 'Scales']];
  const scenarioOf = (sim) => ({ changes: sim.changes, added: sim.added, removed: sim.removed });
  const dirty = (sim) => Object.keys(sim.changes).length + sim.added.length + sim.removed.length > 0;
  const gpaState = (ctx) => B.gpaConfig(ctx.data.gpaConfig, ctx.data.gpaCourses, ctx.settings.gpa && ctx.settings.gpa.levels);
  const svgEl = (doc, tag, attrs, kids) => { const e = doc.createElementNS('http://www.w3.org/2000/svg', tag); for (const [k, v] of Object.entries(attrs || {})) e.setAttribute(k, String(v)); for (const c of kids || []) e.append(c); return e; };

  /** What Schoology showed for one course, as far as numbers go: a calculated estimate, or nothing. */
  function estimate(ctx, courseId, periodId) {
    const base = root.NexusModel.gradeCourse(ctx, courseId, periodId);
    const res = G.compute(base);
    return { base, res, scored: base.assignments.filter((a) => a.score !== null).length, lettered: base.assignments.filter((a) => a.score === null && a.gradeText && B.parseGradeText(a.gradeText).kind === 'letter').length };
  }

  /** The official grade of a course, or null. The one place every tab reads it from. */
  const officialOf = (ctx, id, period) => root.NexusModel.officialOf(ctx, id, period);
  /** Grades read from Schoology need no label of their own; the line at the top says where they came from. */
  const sourceLabel = (g) => (g.src === 'schoology' ? '' : 'Entered by you');
  /** One grade in the form chosen in settings. */
  const shown = (ctx, g) => B.show(g, ctx.settings.grades && ctx.settings.grades.display, gpaState(ctx));

  const WHY = { login: 'Schoology asked you to sign in.', denied: 'Schoology did not allow the grade report for this account.', network: 'Schoology could not be reached.', unrecognised: 'The grade report did not look as expected.', 'too-large': 'The grade report was too large to read.', storage: 'It could not be saved: Chrome storage is full.', account: 'The signed-in account could not be confirmed.' };

  /** Where the grades came from, how old they are, and one way to read them again. */
  function reportStatus(ctx, k) {
    const { h, btn } = k;
    const r = ctx.report;
    if (!r) return null;
    const running = r.state && r.state.running && ctx.now - r.state.at < 60000;
    const failed = r.state && !r.state.running && !r.state.ok;
    const text = running ? 'Reading your grade report…'
      : failed ? `${WHY[r.state.why] || 'The grade report could not be read.'}${r.saved ? ` Showing what was read ${ago(r.fetchedAt)}.` : ''}`
      : r.saved ? `Updated ${ago(r.fetchedAt)}` : 'Not read yet';
    return h('div', { class: 'row small muted', role: 'status', 'data-nx-status': 'grades' }, h('span', {}, text),
      btn(k.ico('refresh', 14), () => ctx.act.grades(true), { kind: 'quiet icon', disabled: !!running, aria: 'Refresh grades from Schoology', title: 'Refresh' }));
  }

  /** What stands where grades would, while the student has them hidden. */
  const coveredCard = (ctx, k) => k.h('div', { class: 'card gradescovered', 'data-nx-covered': '1' }, k.h('div', {}, k.h('h2', {}, 'Grades are hidden'), k.h('p', { class: 'small muted' }, 'Nexus still reads them and keeps your history.')),
    k.btn([k.ico('eye', 16), ' Show grades'], () => ctx.act.settings({ grades: { hidden: false } }), { kind: 'primary' }));

  function grades(ctx, params) {
    const k = make(ctx.doc); const { h, tabs, empty } = k;
    const courses = ctx.courseViews.filter((c) => !c.hidden);
    const tab = (params && params.tab) || (params && params.courseId ? 'course' : 'overview');
    const go = (t, extra) => ctx.act.go('grades', { ...(extra || {}), tab: t });
    let body;
    if (!courses.length && tab !== 'scales') body = empty('No courses have been collected yet. Open Schoology and Nexus will find them.');
    else if (ctx.settings.grades.hidden && tab !== 'scales') body = coveredCard(ctx, k);
    else if (tab === 'course') body = courseTab(ctx, k, courses, params);
    else if (tab === 'insights') body = insightsTab(ctx, k, courses, params);
    else if (tab === 'gpa') body = gpaTab(ctx, k, courses);
    else if (tab === 'history') body = historyTab(ctx, k, courses, params);
    else if (tab === 'scales') body = scalesTab(ctx, k);
    else body = overview(ctx, k, courses, go);
    if (!ctx.ui.gradesAsked) { ctx.ui.gradesAsked = true; ctx.act.grades(false); }
    return h('div', { class: 'stack' },
      h('div', { class: 'head' }, h('div', {}, h('h1', {}, 'Grades', k.help('Grades are Schoology’s unless marked. A letter shown beside a Schoology percentage follows your grading scale.')), reportStatus(ctx, k)), ctx.settings.grades.hidden ? null : h('div', { class: 'row' }, k.eye(ctx), k.popup('settings', 'How grades are shown', [k.field('Show grades as', h('select', { 'aria-label': 'Show grades as', on: { change: (e) => ctx.act.settings({ grades: { display: e.target.value } }) } }, B.DISPLAYS.map(([v, t]) => h('option', { value: v, selected: v === ctx.settings.grades.display }, t)))),
        ctx.origin ? h('a', { class: 'btn quiet flush', href: ctx.origin + root.NexusReport.PATH }, 'Schoology’s grade report') : null]))),
      tabs(TABS, TABS.some(([id]) => id === tab) ? tab : 'overview', (t) => go(t, t === 'course' || t === 'history' || t === 'insights' ? { courseId: params && params.courseId } : {}), 'Grades sections'), body);
  }

  // ---------- the categories of a course, each with its work under it
  const periodOf = (rc, base) => rc.periods.find((p) => p.id === base.period) || rc.periods[rc.periods.length - 1];
  const itemGrade = (i) => (i.score !== null && i.max !== null ? `${i.score} / ${i.max}` : i.letter || i.percentShown || i.exception || '—');
  /** `edit` (one course's page) gives a score the field to type another one into. */
  function reportCats(ctx, k, course, base, edit) {
    const { h, badge } = k, rc = root.NexusModel.reportCourse(ctx, course.id);
    if (!rc || !rc.periods.length) return null;
    const p = periodOf(rc, base), said = (c) => (B.describe(c.grade) === 'Not available' ? '—' : B.describe(c.grade)), few = p.categories.reduce((n, c) => n + c.items.length, 0) <= 12;
    const items = (list) => (list.length ? h('ul', { class: 'list scores' }, list.map((i) => h('li', {}, h('div', { class: 'grow' }, i.title || 'Untitled', ' ',
      i.missing ? badge('Missing', 'bad') : null, i.pending ? badge('Grade pending', 'warn') : null, i.rubric ? h('span', { class: 'small muted' }, ' rubric') : null), (edit && edit(i)) || h('span', {}, itemGrade(i))))) : h('p', { class: 'small muted' }, 'Nothing here yet.'));
    const list = [...p.categories.map((c, i) => k.fold(ctx, [edit ? 'try' : 'cat', course.id, p.id, c.id || i].join(':'), c.name || 'Category', items(c.items), { open: !!edit && (!i || few), note: [typeof c.weight === 'number' ? h('span', { class: 'small', title: 'Weight' }, c.weight + '%') : null, h('b', {}, said(c))] })),
      p.items.length ? k.fold(ctx, [edit ? 'try' : 'cat', course.id, p.id, 'none'].join(':'), p.categories.length ? 'Work with no category' : 'Work', items(p.items), { open: !!edit && !p.categories.length, note: String(p.items.length) }) : null].filter(Boolean);
    return list.length ? h('div', { class: 'folds cats', role: 'group', 'aria-label': 'Categories' }, list) : null;
  }

  // ---------- overview
  function overview(ctx, k, courses, go) {
    const { h, badge, dot, btn } = k;
    const cfg = gpaState(ctx);
    const rows = courses.map((c) => {
      const off = officialOf(ctx, c.id), est = estimate(ctx, c.id);
      const view = off ? shown(ctx, off) : null, label = off ? sourceLabel(off) : '';
      const from = off ? (off.src === 'schoology' ? '' : off.at ? `Entered ${ago(off.at)}` : 'Entered earlier') : est.res.percent !== null ? `${est.scored} score${est.scored === 1 ? '' : 's'} read from Schoology` : est.lettered ? `${est.lettered} letter grade${est.lettered === 1 ? '' : 's'} read` : 'No scores read yet';
      const cats = reportCats(ctx, k, c, est.base);
      return h('li', { class: 'gradeRow' }, k.fold(ctx, 'grade:' + c.id, [h('b', {}, c.name), h('span', { class: 'small muted' }, from, off && off.period ? (off.src === 'schoology' ? '' : ' · ') + off.period : '')],
        [cats, h('div', { class: 'row' }, btn('Open and try what-ifs', () => go('course', { courseId: c.id }), { kind: 'quiet flush', aria: 'Open the grade for ' + c.name }))],
        { lead: dot(c.color), note: [spark(ctx, c, 96, 22),
          off ? h('div', { class: 'right' }, h('div', { class: 'big small-big', title: view.note || null }, view.text), label ? badge(label) : null)
          : est.res.percent !== null ? h('div', { class: 'right' }, h('div', { class: 'big small-big muted' }, '≈ ' + pct(est.res.rounded ?? est.res.percent, est.base.rounding.decimals)), badge('Estimate from scores', 'warn'))
          : h('div', { class: 'right' }, h('div', { class: 'big small-big muted' }, '—'))] }));
    });
    const used = courses.filter((c) => officialOf(ctx, c.id)).length;
    // The same calculation as the GPA tab and the dashboard: your credits, levels, exclusions, period and overrides.
    const g = gpaSummary(ctx, courses).calc;
    return h('div', { class: 'overview' },
      h('div', { class: 'gpahero' }, h('div', {}, h('div', { class: 'kicker' }, 'GPA' + (cfg.period ? ' · ' + cfg.period : ''), k.help('Calculated by Nexus from the grades below. It is not an official GPA.')),
        h('div', { class: 'figure' }, g.unweighted === null ? '—' : g.unweighted.toFixed(2)), h('div', { class: 'small muted' }, g.counted ? `${g.counted} of ${g.eligible} courses${g.incomplete ? ' (incomplete)' : ''}` : 'No grades to count yet')),
        h('label', { class: 'check small' }, h('input', { type: 'checkbox', class: 'switch', checked: !!ctx.settings.dashboard.gpaCard, on: { change: (e) => ctx.act.settings({ dashboard: { gpaCard: e.target.checked ? 'first' : '' } }) } }), h('span', {}, 'Card on Home'))),
      h('ul', { class: 'list' }, rows),
      unlinkedCard(ctx, k, courses),
      earlierCard(ctx, k),
      null);
  }

  // ---------- report courses that could not be matched
  const UNLINKED = {
    conflict: 'Its assignments point to a different course than its number or name does.',
    ambiguous: 'More than one course here has this name and section.',
    duplicate: 'Another report entry points to the same course.',
    none: 'Its number, name and section match no course here, and there are not enough shared assignments yet. Searching older materials may settle it.',
  };
  /** Rows exactly as Schoology's report listed them: periods, then categories, then work. Read-only; nothing here is calculated. */
  function recordedRows(k, periods) {
    const { h, badge } = k;
    const itemGrade = (i) => (i.score !== null && i.max !== null ? `${i.score} / ${i.max}` : i.letter || i.percentShown || i.exception || '—');
    const list = (items) => h('ul', { class: 'list' }, items.map((i) => h('li', {}, h('div', { class: 'grow' }, i.title || 'Untitled', ' ', i.missing ? badge('Missing', 'bad') : null), h('span', {}, itemGrade(i)))));
    return periods.map((p) => h('details', {}, h('summary', {}, (p.name || 'No grading period') + ' · ' + B.describe(p.grade)),
      p.categories.filter((c) => c.items.length).map((c) => h('div', { class: 'stack' }, h('div', { class: 'small' }, h('b', {}, c.name || 'Category'), typeof c.weight === 'number' ? ` · ${c.weight}%` : '', ' · ' + B.describe(c.grade)), list(c.items))),
      p.items.length ? h('div', { class: 'stack' }, h('div', { class: 'small' }, h('b', {}, 'Work with no category')), list(p.items)) : null));
  }

  function earlierCard(ctx, k) {
    const { h } = k;
    const list = (ctx.report && ctx.report.earlier) || [];
    if (!list.length) return null;
    const when = (t) => (t ? new Date(t).toLocaleDateString() : 'earlier');
    return h('div', { class: 'card stack', 'data-nx-earlier': '1' }, h('h2', {}, 'Kept from earlier readings'),
      h('ul', { class: 'list' }, list.map((e) => h('li', {}, h('div', { class: 'grow stack' }, h('div', {}, h('b', {}, e.title || 'Untitled course'), h('span', { class: 'small muted' }, ` · ${e.why === 'period' ? 'earlier grading period' : 'course no longer listed'} · last seen ${when(e.lastSeen)}`)), recordedRows(k, e.periods))))));
  }

  function unlinkedCard(ctx, k, courses) {
    const { h, btn } = k;
    const list = (ctx.report && ctx.report.unmatched) || [];
    if (!list.length) return null;
    const free = courses.filter((c) => !ctx.report.matched[c.id]);
    const row = (rc) => {
      const pick = free.length ? h('select', { 'aria-label': `Course for ${rc.title || 'this report entry'}` }, h('option', { value: '' }, 'Choose its course…'),
        free.map((c) => h('option', { value: c.id }, c.original + (c.section ? ` (${c.section})` : '')))) : null;
      const link = async () => {
        const course = free.find((c) => c.id === pick.value);
        if (!course) return;
        if (!await ctx.act.confirm(`Show “${rc.title || 'this entry'}” (${B.describe(rc.grade)}) as the grade of ${course.original}? Only do this if you know they are the same course.`)) return;
        ctx.act.op('linkReport', { reportId: rc.id, courseId: course.id, heading: rc.title, meta: rc.meta, from: ctx.report.fetchedAt });
      };
      return h('li', { 'data-nx-unlinked': rc.why }, h('div', { class: 'grow stack' }, h('div', {}, h('b', {}, rc.title || 'Untitled course')), h('div', { class: 'small muted' }, UNLINKED[rc.why] || UNLINKED.none),
        pick ? h('div', { class: 'row' }, pick, btn('Link', link, { kind: 'quiet' })) : null, recordedRows(k, rc.periods || [])), h('b', {}, shown(ctx, rc.grade).text));
    };
    return h('div', { class: 'card stack' }, h('h2', {}, 'In your grade report, not linked to a course here'),
      h('ul', { class: 'list' }, list.map(row)));
  }

  const HOW = { direct: 'the same number', title: 'its name and section', assessments: 'shared assignments', saved: 'an earlier match', user: 'your choice' };
  function linkNote(ctx, k, course) {
    const { h, btn } = k;
    const how = ctx.report && ctx.report.how[course.id], rc = root.NexusModel.reportCourse(ctx, course.id);
    if (!how || !rc) return null;
    return h('p', { class: 'small muted row' }, `In your grade report as “${rc.title || 'Untitled course'}”, matched by ${HOW[how.method]}.`,
      how.method === 'user' ? btn('Remove link', async () => {
        const link = ctx.data.reportLinks[rc.id];
        const n = link ? (ctx.data.gradeHistory || []).filter((e) => e.c === link.c && e.src === 'schoology' && e.at >= link.from).length : 0;
        if (n && !await ctx.act.confirm(`The ${n} grade history reading${n === 1 ? '' : 's'} recorded for this course because of the link will be set aside, not deleted. They come back with whichever course you link this report course to next.`)) return;
        ctx.act.op('unlinkReport', { reportId: rc.id });
      }, { kind: 'quiet' }) : null);
  }

  // ---------- one course
  function courseTab(ctx, k, courses, params) {
    const { h, btn, field, badge } = k;
    const courseId = (params && params.courseId) || courses[0].id;
    const course = courses.find((c) => c.id === courseId) || courses[0];
    const cfg = ctx.data.gradeConfig[course.id] || {};
    ctx.ui.period = ctx.ui.period || {};
    const est = estimate(ctx, course.id, ctx.ui.period[course.id]), base = est.base, result = est.res;
    const fromReport = base.source === 'report';
    ctx.ui.sim = ctx.ui.sim || {};
    const sim = ctx.ui.sim[course.id] = ctx.ui.sim[course.id] || { changes: {}, added: [], removed: [], name: '' };
    const official = officialOf(ctx, course.id);
    const fromSchool = !!(official && official.src === 'schoology');
    // A report calculation covers one grading period, so it is compared with that period's official grade.
    const periodName = fromReport ? (base.periods.find((p) => p.id === base.period) || {}).name || '' : '';
    const compareWith = fromReport ? officialOf(ctx, course.id, periodName) : official;
    const cmp = G.compareToOfficial(result.percent, compareWith ? compareWith.percent : null);
    const saveCfg = (patch) => ctx.act.op('setGradeConfig', { courseId: course.id, config: { ...cfg, ...patch } });
    const rerender = () => ctx.act.rerender();
    const record = !!ctx.settings.features.gradeHistory;
    const letterOnly = !!(official && official.letter && official.percent === null) || (est.lettered > 0 && est.scored === 0);

    // ----- official grade (typed in; a letter, a percentage, or both)
    const lIn = h('input', { type: 'text', value: official ? official.letter : '', maxlength: 6, size: 5, placeholder: 'e.g. A-', 'aria-label': 'Official letter grade' });
    const pIn = h('input', { type: 'number', step: '0.01', value: official && official.percent !== null ? official.percent : '', placeholder: 'e.g. 91.5', 'aria-label': 'Official percentage' });
    const periods = gpaState(ctx).periods;
    const perSel = periods.length ? h('select', { 'aria-label': 'Grading period' }, h('option', { value: '' }, '—'), periods.map((p) => h('option', { value: p, selected: official && official.period === p }, p))) : null;
    const saveOfficial = () => ctx.act.op('setOfficialGrade', { courseId: course.id, letter: lIn.value, percent: pIn.value === '' ? null : Number(pIn.value), period: perSel ? perSel.value : (official ? official.period : ''), record });
    const conv = official ? shown(ctx, official) : null, aside = conv && [conv.note, conv.converted ? `Schoology gives ${B.describe(official)}. The letter follows your grading scale.` : ''].filter(Boolean).join(' ');
    const headLeft = h('div', {},
      h('div', { class: 'big' }, official ? conv.text : 'Not available', aside ? k.help(aside) : null),
      official ? (sourceLabel(official) ? badge(sourceLabel(official)) : null) : h('p', { class: 'small muted' }, 'No grade read yet.'),
      // With the official grade on screen, the calculation only matters for what-ifs, so it is not headlined.
      fromSchool ? null : h('div', {}, h('div', { class: 'small muted', style: { 'margin-top': '8px' } }, 'Calculated from the scores Schoology showed'),
        h('div', { class: 'big small-big calcbig' }, result.percent === null ? '—' : pct(result.rounded ?? result.percent, base.rounding.decimals), ' ', result.letter && !letterOnly ? badge(result.letter + ' (estimate)', 'warn') : null)));
    const enter = fromSchool ? null : h('div', { class: 'stack' },
      h('div', { class: 'row' }, field('Letter', lIn), field('Percent', pIn), perSel ? field('Period', perSel) : null),
      h('div', { class: 'row' }, btn('Save official grade', saveOfficial, { kind: 'primary' }), official ? btn('Clear', () => ctx.act.op('setOfficialGrade', { courseId: course.id, letter: '', percent: null, record }), { kind: 'quiet' }) : null),
      !cmp.known ? h('p', { class: 'small muted' }, official && official.percent === null ? 'A letter has no percentage to compare with.' : 'Add Schoology’s percentage to compare it with the calculation.')
        : h('p', { class: 'small', role: 'status' }, cmp.matches ? 'Matches Schoology’s grade within half a point.' : `Calculated ${Math.abs(cmp.diff).toFixed(1)} points ${cmp.diff > 0 ? 'above' : 'below'} Schoology’s grade. Schoology’s is the one that counts.`));

    // ----- setup of the calculation
    const catRows = (cfg.categories || []).map((c, i) => h('tr', {},
      h('td', {}, h('input', { type: 'text', value: c.name, maxlength: 60, 'aria-label': 'Category name', on: { change: (e) => { const cs = [...cfg.categories]; cs[i] = { ...c, name: e.target.value }; saveCfg({ categories: cs }); } } })),
      h('td', {}, h('input', { type: 'number', min: 0, max: 100, step: 'any', value: c.weight ?? '', style: { width: '80px' }, 'aria-label': 'Weight percent', on: { change: (e) => { const cs = [...cfg.categories]; cs[i] = { ...c, weight: e.target.value === '' ? undefined : Number(e.target.value) }; saveCfg({ categories: cs }); } } })),
      h('td', {}, h('input', { type: 'number', min: 0, max: 20, step: 1, value: c.dropLowest || 0, style: { width: '64px' }, 'aria-label': 'Drop lowest', on: { change: (e) => { const cs = [...cfg.categories]; cs[i] = { ...c, dropLowest: Number(e.target.value) || 0 }; saveCfg({ categories: cs }); } } })),
      h('td', {}, btn('Remove', () => saveCfg({ categories: cfg.categories.filter((_, j) => j !== i) }), { kind: 'quiet' }))));
    const seenCats = [...new Set(base.assignments.map((a) => a.categoryName).filter(Boolean))].filter((n) => !(cfg.categories || []).some((c) => c.name.toLowerCase() === n.toLowerCase()));
    const setup = k.fold(ctx, 'setup:' + course.id, 'How this course is graded',
      h('div', { class: 'stack' }, linkNote(ctx, k, course),
        h('p', { class: 'small muted' }, fromReport ? 'From your Schoology grade report. Choosing a method here replaces it with your own setup.' : 'Fill in what your syllabus says. Whatever is not set is not applied.'),
        h('div', { class: 'row' },
          field('Method', h('select', { on: { change: (e) => saveCfg({ model: e.target.value }) } }, [['points', 'Total points'], ['weighted', 'Weighted categories']].map(([v, t]) => h('option', { value: v, selected: base.model === v }, t)))),
          field('Decimals', h('select', { on: { change: (e) => saveCfg({ decimals: Number(e.target.value) }) } }, [0, 1, 2].map((v) => h('option', { value: v, selected: base.rounding.decimals === v }, String(v))))),
          field('Missing work', h('select', { on: { change: (e) => saveCfg({ missingPolicy: e.target.value }) } }, [['zero', 'counts as zero'], ['ignore', 'ignored']].map(([v, t]) => h('option', { value: v, selected: base.missingPolicy === v }, t)))),
          field('Letter from', h('select', { on: { change: (e) => saveCfg({ letterOn: e.target.value }) } }, [['rounded', 'rounded grade'], ['raw', 'exact grade']].map(([v, t]) => h('option', { value: v, selected: base.letterOn === v }, t))))),
        base.model === 'weighted' ? h('div', { class: 'stack' },
          h('table', {}, h('thead', {}, h('tr', {}, h('th', {}, 'Category'), h('th', {}, 'Weight %'), h('th', {}, 'Drop lowest'), h('th', {}))), h('tbody', {}, catRows)),
          h('div', { class: 'row' }, btn('Add category', () => saveCfg({ categories: [...(cfg.categories || []), { id: U.uid('c'), name: 'Category', weight: undefined, dropLowest: 0 }] })),
            seenCats.length ? btn(`Add the ${seenCats.length} category name${seenCats.length === 1 ? '' : 's'} Schoology showed`, () => saveCfg({ categories: [...(cfg.categories || []), ...seenCats.map((n) => ({ id: U.uid('c'), name: n, weight: undefined, dropLowest: 0 }))] })) : null)) : null));

    // ----- scores and what-ifs. Letter-only scores are shown as letters and are never averaged.
    const catSelect = (a) => fromReport ? a.categoryName : base.model === 'weighted' ? h('select', { 'aria-label': 'Category for ' + a.name, on: { change: (e) => saveCfg({ assignCat: { ...(cfg.assignCat || {}), [a.id]: e.target.value || undefined } }) } },
      h('option', { value: '' }, '—'), base.categories.map((c) => h('option', { value: c.id, selected: a.categoryId === c.id }, c.name))) : null;
    const rows = base.assignments.map((a) => {
      const gone = sim.removed.includes(a.id);
      const ch = sim.changes[a.id];
      const letter = a.score === null && a.gradeText && B.parseGradeText(a.gradeText).kind === 'letter';
      const input = h('input', { type: 'number', step: 'any', min: 0, style: { width: '80px' }, value: ch && ch.score !== undefined ? ch.score : '', placeholder: a.score === null ? 'score' : String(a.score), 'aria-label': `What-if score for ${a.name}`,
        on: { change: (e) => { if (e.target.value === '') delete sim.changes[a.id]; else sim.changes[a.id] = { score: Number(e.target.value), max: a.max ?? ((ch && ch.max) || 100) }; rerender(); } } });
      const most = a.max === null ? h('input', { type: 'number', step: 'any', min: 0.01, style: { width: '80px' }, value: (ch && ch.max) || 100, 'aria-label': `What-if maximum for ${a.name}`, on: { change: (e) => { const m = Number(e.target.value); if (ch && m > 0) { sim.changes[a.id] = { ...ch, max: m }; rerender(); } } } }) : null;
      return h('tr', { class: ch || gone ? 'sim' : '' }, h('td', {}, a.name), base.model === 'weighted' ? h('td', {}, catSelect(a)) : null,
        h('td', { class: 'num' }, a.score !== null ? `${a.score} / ${a.max}` : letter ? h('span', {}, a.gradeText, ' ', h('span', { class: 'small muted' }, '(letter only)')) : h('span', { class: 'muted' }, 'no grade yet')),
        h('td', {}, letter ? h('span', { class: 'small muted' }, 'needs points') : a.max === null ? h('span', { class: 'row' }, input, h('span', { class: 'small muted' }, 'of'), most) : input),
        h('td', {}, h('input', { type: 'checkbox', checked: gone, 'aria-label': `Leave out ${a.name} in the what-if`, on: { change: (e) => { sim.removed = e.target.checked ? [...sim.removed, a.id] : sim.removed.filter((x) => x !== a.id); rerender(); } } })));
    });
    const newName = h('input', { type: 'text', placeholder: 'Name', maxlength: 60, 'aria-label': 'Hypothetical assignment name' });
    const newScore = h('input', { type: 'number', step: 'any', min: 0, placeholder: 'Score', 'aria-label': 'Hypothetical score' });
    const newMax = h('input', { type: 'number', step: 'any', min: 0.01, placeholder: 'Out of', 'aria-label': 'Hypothetical maximum' });
    const newCat = base.model === 'weighted' ? h('select', { 'aria-label': 'Hypothetical category' }, base.categories.map((c) => h('option', { value: c.id }, c.name))) : null;
    const limited = letterOnly && est.scored === 0;
    const table = fromReport ? null : h('div', { class: 'stack' },
      limited ? h('p', { class: 'notice info small' }, 'This course shows letter grades, not points. A letter does not say what percentage it is, so Nexus will not average or simulate them. You can still add hypothetical assignments with points.') : null,
      rows.length ? h('table', {}, h('thead', {}, h('tr', {}, h('th', {}, 'Assignment'), base.model === 'weighted' ? h('th', {}, 'Category') : null, h('th', { class: 'num' }, 'Score'), h('th', {}, 'What if'), h('th', {}, 'Leave out'))), h('tbody', {}, rows)) : null);

    // ----- the what-if panel: beside the scores, it follows every number typed over one. Nothing of it is stored unless a scenario is saved.
    const byId = new Map(base.assignments.map((a) => [a.id, a])), figure = (r) => (r.percent === null ? '—' : pct(r.rounded ?? r.percent, base.rounding.decimals)), was = (a) => (a.score !== null ? `${a.score}/${a.max}` : a.gradeText || 'no score');
    const live = h('div', { class: 'whatnow', role: 'status' });
    const undo = (name, go) => btn('Undo', () => { go(); rerender(); }, { kind: 'quiet', aria: 'Undo what-if for ' + name });
    let said;
    function paint() { draw(); const now = parseFloat((live.querySelector('.whatbig') || {}).textContent); if (said !== undefined && now !== said && !Number.isNaN(now)) root.NexusKit.roll(live.querySelector('.whatbig b') || live.querySelector('.whatbig'), now > said); said = Number.isNaN(now) ? undefined : now; }
    function draw() {
      if (!dirty(sim)) { U.setChildren(live, h('div', { class: 'whatbig' }, official ? conv.text : figure(result)), h('p', { class: 'small muted' }, base.assignments.length ? 'Type over any score to see what it does.' : 'Add a made-up score to see what it does.')); return; }
      const now = G.compute(G.simulate(base, scenarioOf(sim))), diff = now.percent !== null && result.percent !== null ? Math.round((now.percent - result.percent) * 100) / 100 : null, then = new Map((now.categories || []).map((c) => [c.id, c]));
      const cats = (result.categories || []).map((c) => [c, then.get(c.id)]).filter(([c, n]) => n && n.percent !== c.percent), show = (c) => (c.percent === null || c.percent === undefined ? '—' : pct(c.percent, base.rounding.decimals));
      const line = (name, from, to, go) => h('li', {}, h('span', { class: 'n' }, name), h('span', { class: 'v' }, h('span', { class: 'muted' }, from), from ? ' → ' : '', h('b', {}, to)), undo(name, go));
      U.setChildren(live, h('div', { class: 'whatbig sim' }, h('b', {}, figure(now)), diff === null ? null : h('span', { class: 'whatdiff', 'data-dir': diff > 0 ? 'up' : diff < 0 ? 'down' : 'flat' }, `${diff > 0 ? '+' : diff < 0 ? '−' : ''}${Math.abs(diff)}`)),
        h('p', { class: 'small muted' }, 'hypothetical, from ', figure(result), k.help('Worked out by Nexus from the scores Schoology shows. Rounding, dropped scores and extra credit may work differently.')),
        cmp.known && !cmp.matches ? h('p', { class: 'small notice' }, `From these scores Nexus gets ${figure(result)}, Schoology says ${conv.text}. Read the change, not the total.`) : null,
        cats.length ? h('ul', { class: 'whatlist' }, cats.map(([c, n]) => h('li', {}, h('span', { class: 'n' }, c.name), h('span', { class: 'v' }, h('span', { class: 'muted' }, show(c)), ' → ', h('b', {}, show(n)))))) : null,
        h('ul', { class: 'whatlist' }, Object.entries(sim.changes).filter(([id]) => byId.has(id) && !sim.removed.includes(id)).map(([id, c]) => line(byId.get(id).name, was(byId.get(id)), `${c.score}/${c.max}`, () => { delete sim.changes[id]; })),
          sim.removed.filter((id) => byId.has(id)).map((id) => line(byId.get(id).name, was(byId.get(id)), 'left out', () => { sim.removed = sim.removed.filter((x) => x !== id); })),
          sim.added.map((a) => line(a.name, '', `${a.score}/${a.max}`, () => { sim.added = sim.added.filter((x) => x !== a); }))),
        h('div', { class: 'row' }, btn('Reset what-ifs', () => { sim.changes = {}; sim.added = []; sim.removed = []; rerender(); }), h('input', { type: 'text', placeholder: 'Name', value: sim.name, maxlength: 60, 'aria-label': 'Scenario name', on: { input: (e) => { sim.name = e.target.value; } } }),
          btn('Save', () => ctx.act.op('saveSim', { courseId: course.id, sim: { id: sim.id, name: sim.name || 'Scenario', ...scenarioOf(sim) } }), { kind: 'quiet', aria: 'Save scenario' })));
    }
    /** A score of the report as a field over its fixed maximum. */
    const edit = (i) => {
      const a = byId.get(i.assignmentId || 'g' + i.id); if (!a || (a.score === null && a.gradeText && B.parseGradeText(a.gradeText).kind === 'letter')) return null;
      const ch = () => sim.changes[a.id], box = h('span', { class: 'whatedit' });
      const mark = () => { box.classList.toggle('on', !!ch() || sim.removed.includes(a.id)); box.classList.toggle('gone', sim.removed.includes(a.id)); };
      const max = a.max === null ? h('input', { type: 'number', step: 'any', min: 0.01, value: (ch() && ch().max) || 100, 'aria-label': `What-if maximum for ${a.name}`, on: { input: () => read() } }) : null;
      const score = h('input', { type: 'number', step: 'any', min: 0, value: ch() ? ch().score : a.score ?? '', placeholder: '–', 'aria-label': `What-if score for ${a.name}`, on: { input: () => read(), change: () => { if (score.value === '' && a.score !== null) score.value = a.score; } } });
      function read() { const v = Number(score.value), m = a.max ?? Number(max.value); if (score.value === '' || v < 0 || !(m > 0) || v === a.score) delete sim.changes[a.id]; else sim.changes[a.id] = { score: v, max: m }; mark(); paint(); }
      const skip = h('input', { type: 'checkbox', checked: sim.removed.includes(a.id), 'aria-label': `Leave out ${a.name} in the what-if`, on: { change: (e) => { sim.removed = e.target.checked ? [...sim.removed, a.id] : sim.removed.filter((x) => x !== a.id); mark(); paint(); } } });
      U.setChildren(box, h('label', { class: 'skip', title: 'Leave this out of the what-if' }, skip, 'Skip'), score, max ? ['/', max] : h('span', { class: 'of' }, `/ ${a.max}`)); mark(); return box;
    };
    const saved = ctx.data.sims[course.id] || [];
    paint();

    // ----- target
    const tgt = h('input', { type: 'number', step: 'any', min: 0, max: 200, value: ctx.ui.target || '', style: { width: '90px' }, 'aria-label': 'Target percent' });
    const tmax = h('input', { type: 'number', step: 'any', min: 0.01, value: ctx.ui.tmax || 100, style: { width: '90px' }, 'aria-label': 'Points possible' });
    const tcat = base.model === 'weighted' ? h('select', { 'aria-label': 'Category' }, base.categories.map((c) => h('option', { value: c.id }, c.name))) : null;
    const tout = h('div', { role: 'status', class: 'stack' });
    const calc = () => {
      ctx.ui.target = tgt.value; ctx.ui.tmax = tmax.value;
      const r = G.neededScore(base, Number(tgt.value), { max: Number(tmax.value), categoryId: tcat ? tcat.value : undefined });
      U.setChildren(tout, !r.ok ? h('p', { class: 'notice' }, r.reason) : r.alreadyThere ? h('p', {}, 'You are already at or above that target with the grades Schoology showed, even with a zero on the next one.')
        : r.achievable ? h('p', {}, `You would need ${r.needed.toFixed(1)} out of ${tmax.value} (${(r.needed / Number(tmax.value) * 100).toFixed(1)}%) on one more assignment${tcat ? ' in that category' : ''}.`)
        : h('p', { class: 'notice' }, `That target cannot be reached with one more assignment of ${tmax.value} points. The best it could give is ${pct(r.best)}.`),
        h('ul', { class: 'small muted' }, (r.assumptions || []).map((a) => h('li', {}, '• ' + a))),
        cmp.known && !cmp.matches ? h('p', { class: 'small notice' }, 'The calculation differs from Schoology’s grade, so this is approximate.') : null);
    };
    const target = k.fold(ctx, 'target:' + course.id, 'What score do I need?', h('div', { class: 'stack' }, h('div', { class: 'row' }, field('Target grade %', tgt), field('Next assignment is out of', tmax), tcat ? field('In category', tcat) : null, btn('Calculate', calc, { kind: 'primary' })), tout));

    const mats = ctx.origin ? `${ctx.origin}/course/${course.id}/materials` : '';
    const rc = root.NexusModel.reportCourse(ctx, course.id), cats = reportCats(ctx, k, course, base, fromReport ? edit : null), at = rc && rc.periods.length ? periodOf(rc, base) : null, seen = courseHistory(ctx, k, course);
    const period = rc && rc.periods.length > 1 ? h('select', { 'aria-label': 'Report grading period', on: { change: (e) => { ctx.ui.period[course.id] = e.target.value; ctx.ui.sim[course.id] = null; ctx.act.rerender(); } } },
      rc.periods.map((p) => h('option', { value: p.id, selected: p.id === at.id }, p.name || 'No grading period'))) : at || (official && official.period) ? h('span', { class: 'small muted' }, at ? at.name || '' : official.period) : null;
    const panel = h('aside', { class: 'whatif', 'aria-label': 'What-if' }, h('h2', {}, 'What if?'), live,
      h('div', { class: 'folds' },
        k.fold(ctx, 'whatadd:' + course.id, 'Add a made-up score', h('div', { class: 'whatadd' }, newName, newCat, h('span', { class: 'row' }, newScore, '/', newMax), btn('Add hypothetical assignment', () => {
          const s = Number(newScore.value), m = Number(newMax.value);
          if (!newName.value.trim() || newScore.value === '' || !Number.isFinite(s) || !(m > 0)) return;
          sim.added.push({ id: U.uid('h'), name: newName.value.trim().slice(0, 60), categoryId: newCat ? newCat.value : null, score: s, max: m, status: 'graded' }); rerender();
        }))), target, fromReport ? ((c) => (c ? k.fold(ctx, 'whatcat:' + course.id, 'Change a whole category', c) : null))(catWhatIf(ctx, k, course, base)) : null,
        saved.length ? k.fold(ctx, 'whatsaved:' + course.id, 'Saved what-ifs', h('ul', { class: 'whatlist' }, saved.map((s) => h('li', {}, h('span', { class: 'n' }, s.name), btn('Open', () => { ctx.ui.sim[course.id] = { id: s.id, name: s.name, changes: { ...s.changes }, added: s.added.map((a) => ({ ...a })), removed: [...s.removed] }; rerender(); }, { kind: 'quiet' }),
          btn('Delete', () => ctx.act.op('deleteSim', { courseId: course.id, id: s.id }), { kind: 'quiet' })))), { note: String(saved.length) }) : null));
    // One course: what it is, what it stands at and what that is made of, with the what-if beside it.
    return h('div', { class: 'coursegrade' }, h('div', { class: 'stack' },
      h('div', { class: 'row' },
        h('select', { class: 'pickcourse', 'aria-label': 'Course', on: { change: (e) => ctx.act.go('grades', { tab: 'course', courseId: e.target.value }) } }, courses.map((c) => h('option', { value: c.id, selected: c.id === course.id }, c.name))), period,
        mats ? h('a', { href: mats, class: 'btn quiet icon out', 'aria-label': 'Open this course in Schoology', title: 'Open this course in Schoology' }, k.ico('arrow', 16)) : null),
      headLeft, cats, result.notes.length && !limited && !fromSchool ? h('ul', { class: 'notice small' }, result.notes.map((n) => h('li', {}, n))) : null, table,
      !base.assignments.some((a) => a.score !== null || a.gradeText) ? h('p', { class: 'notice info' }, 'No scores read for this course yet. You can still try some.') : null,
      h('div', { class: 'folds' }, enter ? k.fold(ctx, 'enter:' + course.id, 'Enter the grade Schoology shows', enter, { open: !official }) : null, setup, seen)), panel);
  }

  // ---------- what the course would come to with other category grades
  function catWhatIf(ctx, k, course, base) {
    const { h, badge } = k;
    const R = root.NexusReport, rc = root.NexusModel.reportCourse(ctx, course.id);
    const at = rc && rc.periods.length ? periodOf(rc, base) : null, list = at ? at.categories.filter((c) => typeof c.weight === 'number') : [];
    if (!list.length) return null;
    ctx.ui.cat = ctx.ui.cat || {};
    const key = course.id + ':' + at.id;
    const over = ctx.ui.cat[key] = ctx.ui.cat[key] || {};
    const out = h('p', { class: 'small', role: 'status' });
    const recalc = () => {
      if (!Object.keys(over).length) { U.setChildren(out); return; }
      const r = R.fromCategories(at, over);
      U.setChildren(out, r.percent === null ? 'Nothing to calculate from yet.' : [badge('hypothetical', 'warn'), ` With these category grades, ${at.name || 'this work'} would come to about ${r.percent}%.`,
        k.help('An estimate: rounding, dropped scores and extra credit may work differently.'), r.left.length ? ` Left out (no percentage): ${r.left.join(', ')}.` : '']);
    };
    recalc();
    return h('div', { class: 'stack catwhatif' }, h('div', { class: 'row' }, list.map((c) => k.field(c.name + ' %', h('input', { type: 'number', step: 'any', min: 0, max: 200, style: { width: '92px' }, value: over[c.id] ?? '', placeholder: c.grade && Number.isFinite(c.grade.percent) ? String(c.grade.percent) : '', 'aria-label': 'What-if percentage for ' + c.name,
      on: { input: (e) => { if (e.target.value === '') delete over[c.id]; else over[c.id] = Number(e.target.value); recalc(); } } })))), out);
  }

  /** Score changes this device has seen (assignment level). Context only: it does not say what changed the course grade. */
  function courseHistory(ctx, k, course) {
    const { h } = k;
    if (!ctx.settings.features.gradeHistory) return null;
    const list = ctx.data.history.filter((e) => e.courseId === course.id).slice(-30).reverse();
    return list.length ? k.fold(ctx, 'seen:' + course.id, 'Scores seen on this device', h('ul', { class: 'list' }, list.map((e) => h('li', {}, h('div', { class: 'grow' }, e.title, h('span', { class: 'small muted' }, ' ' + new Date(e.at).toLocaleDateString())), e.from ? `${e.from} → ${e.to}` : `first seen: ${e.to}`))), { note: String(list.length) }) : null;
  }

  // ---------- insights: where a grade comes from
  function insightsTab(ctx, k, courses, params) {
    const { h, field, empty } = k;
    const I = root.NexusInsights;
    const course = courses.find((c) => c.id === (params && params.courseId)) || courses[0];
    let base = root.NexusModel.gradeCourse(ctx, course.id, params && params.period);
    // Unless one was chosen, the latest named grading period is shown, not the bucket for work outside every period.
    if (!(params && params.period) && base.source === 'report' && base.period === '0') {
      const named = base.periods.filter((p) => p.id !== '0').pop();
      if (named) base = root.NexusModel.gradeCourse(ctx, course.id, named.id);
    }
    const periodName = base.source === 'report' ? (base.periods.find((p) => p.id === base.period) || {}).name || '' : '';
    const official = base.source === 'report' ? officialOf(ctx, course.id, periodName) : officialOf(ctx, course.id);
    const pick = (patch) => ctx.act.go('grades', { tab: 'insights', courseId: course.id, period: base.period, ...patch });
    const sourceTip = base.source === 'report'
      ? 'Uses the scores, categories and weights in your Schoology grade report.'
      : 'Uses scores collected from course pages and your own category setup for this course.';
    const controls = h('div', { class: 'row between' },
      h('div', { class: 'row' },
        field('Course', h('select', { 'aria-label': 'Insights course', on: { change: (e) => pick({ courseId: e.target.value, period: '' }) } }, courses.map((c) => h('option', { value: c.id, selected: c.id === course.id }, c.name)))),
        base.periods.length > 1 ? field('Period', h('select', { 'aria-label': 'Insights period', on: { change: (e) => pick({ period: e.target.value }) } }, base.periods.map((p) => h('option', { value: p.id, selected: p.id === base.period }, p.name)))) : null),
      h('span', { class: 'small muted' }, base.source === 'report' ? 'From grade report' : 'From course scores', k.help(sourceTip)));
    const a = I.analyse(base, official ? official.percent : null);
    if (!a) return h('div', { class: 'stack' }, controls, empty('There are no numeric scores to work from for this course. Letter grades are shown as they are and are never turned into numbers.'));
    const n1 = (v) => (Math.round(v * 10) / 10).toFixed(1);
    const percent = (v) => (v === null ? '—' : `${n1(v)}%`);
    const summary = h('div', { class: 'card insights-summary' },
      h('div', { class: 'insights-nums' },
        h('div', { class: 'insights-num' }, h('div', { class: 'small muted' }, 'Calculated'), h('div', { class: 'big' }, percent(a.percent))),
        a.official !== null ? h('div', { class: 'insights-num' }, h('div', { class: 'small muted' }, 'Schoology'), h('div', { class: 'big' }, percent(a.official))) : null),
      h('p', { class: 'small muted', role: 'status' },
        a.matches === true ? 'Worked out from your scores, within half a point of Schoology’s grade.'
          : a.matches === false ? 'Differs from Schoology’s recorded grade; effects below are approximate.'
          : 'No recorded percentage to check against; effects below are approximate.'));
    const table = (title, heads, rows, about, open) => (rows.length ? k.fold(ctx, 'insight:' + title, title,
      h('div', { class: 'tablewrap' }, h('table', {}, h('thead', {}, h('tr', {}, heads.map((t, i) => h('th', { class: i ? 'num' : '' }, t)))), h('tbody', {}, rows.map((r) => h('tr', {}, r.map((v, i) => h('td', { class: i ? 'num' : '' }, v))))))), { about, open }) : null);
    const what = (x) => h('span', {}, x.name, x.category ? h('span', { class: 'small muted' }, ' · ' + x.category) : null);
    const scored = (x) => `${x.earned} / ${x.possible}`;
    const down = table('What pulls this grade down most', ['Work', 'Score', 'Effect on the grade'], a.pulledDown.slice(0, 8).map((x) => [what(x), scored(x), `−${n1(Math.abs(x.effect))} points`]),
      'Compares the grade with and without each score. A low score on small work can matter less than a fair score on heavily weighted work.', true);
    const lowest = table('Lowest scores', ['Work', 'Score', 'Percentage'], a.lowest.slice(0, 5).map((x) => [what(x), scored(x), percent(x.percent)]));
    const cats = base.model === 'weighted' ? table('Categories', ['Category', 'Weight', 'Grade', 'Scores counted', 'Points lost'], a.categories.map((c) => [c.name, c.weight === null ? '—' : `${c.weight}%`,
      c.official ? shown(ctx, c.official).text : c.percent === null ? '—' : `${percent(c.percent)} (calculated)`, `${c.counted} of ${c.listed}`, c.lost === null ? '—' : n1(c.lost)]),
      'Points lost: how many percentage points of the course grade are missing because this category is below 100%.', true) : null;
    const folders = I.byFolder(a.assessments, ctx.items);
    const units = folders.length > 1 ? table('By course folder', ['Folder', 'Points', 'Share earned'], folders.map((f) => [f.name, `${f.earned} / ${f.possible}`, percent(f.percent)]),
      'Grouped by your teacher’s materials folders. Category weights are not applied here, so this is not a course grade.') : null;
    const pair = [down || h('p', { class: 'small muted' }, 'No single score lowers this grade.'), lowest].filter(Boolean);
    return h('div', { class: 'stack' }, controls, summary, h('div', { class: 'folds' }, cats, pair,
      units, k.fold(ctx, 'insight:limits', 'What this leaves out', h('ul', { class: 'bullets small muted' }, a.limits.map((t) => h('li', {}, t))))));
  }

  // ---------- GPA
  function gpaRows(ctx, courses, period) {
    const byCourse = new Map(ctx.data.gpaCourses.filter((r) => r.courseId).map((r) => [r.courseId, r]));
    const rows = courses.map((c) => {
      const ov = byCourse.get(c.id) || {};
      // Schoology's grade for the chosen term, when the report has one by that name; otherwise the course grade.
      const term = period ? officialOf(ctx, c.id, period) : null;
      const off = term || officialOf(ctx, c.id);
      // What the course uses, in this order: a grade you entered for it, Schoology's (or your recorded official) grade,
      // and only then a saved estimate. An estimate is never put in front of a real grade: versions before 1.2 saved
      // estimates here by themselves, and those stay stored but give way as soon as a grade is known.
      const stored = !!(ov.letter || (ov.percent !== null && ov.percent !== undefined));
      const own = stored && !ov.calculated;
      const asInput = (g) => ({ letter: g.letter, percent: g.letter ? null : g.percent });
      const grade = own ? asInput(ov) : off ? asInput(off) : stored ? asInput(ov) : null;
      const source = own ? 'override' : off ? (off.src === 'schoology' ? 'official' : 'recorded') : stored ? 'estimate' : 'none';
      return { key: c.id, courseId: c.id, id: c.id, name: c.name, grade, source, official: off && own && off.src === 'schoology' ? off : null, credits: ov.credits ?? 1, level: ov.level || 'regular', period: term && term.src === 'schoology' ? period : ov.period || '', include: ov.include !== false };
    });
    for (const r of ctx.data.gpaCourses.filter((x) => !x.courseId)) rows.push({ key: r.id, courseId: '', id: r.id, name: r.name || 'Course', grade: r.letter || r.percent !== null ? { letter: r.letter, percent: r.letter ? null : r.percent } : null, source: 'manual', credits: r.credits ?? 1, level: r.level || 'regular', period: r.period || '', include: r.include !== false, manual: true });
    return rows;
  }

  /** The one GPA calculation: the GPA screen and the dashboard panel both show exactly this. */
  function gpaSummary(ctx, courses) {
    const cfg = gpaState(ctx);
    const rows = gpaRows(ctx, courses, cfg.period);
    const calc = B.gpa(rows.map((r) => ({ id: r.id, name: r.name, grade: r.grade, credits: r.credits, level: r.level, period: r.period, include: r.include })), cfg, { period: cfg.period || undefined });
    return { cfg, rows, calc };
  }

  function gpaTab(ctx, k, courses) {
    const { h, btn, field, empty } = k;
    const cfg = gpaState(ctx);
    const saveCfg = (patch) => ctx.act.op('setGpaConfig', { config: { ...cfg, ...patch } });
    const reportPeriods = courses.flatMap((c) => { const rc = root.NexusModel.reportCourse(ctx, c.id); return rc ? rc.periods.filter(root.NexusReport.NAMED).map((p) => p.name) : []; });
    const allPeriods = [...new Set([...reportPeriods, ...cfg.periods])].filter(Boolean);
    const { rows, calc } = gpaSummary(ctx, courses);
    const upsert = (r, patch) => {
      const list = ctx.data.gpaCourses.map((x) => ({ ...x }));
      const i = list.findIndex((x) => (r.manual ? x.id === r.id : x.courseId === r.courseId));
      const merged = { ...(i >= 0 ? list[i] : { id: U.uid('g'), courseId: r.courseId, name: r.name, letter: '', percent: null, credits: 1, level: 'regular', period: '', include: true }), ...patch };
      if (i >= 0) list[i] = merged; else list.push(merged);
      ctx.act.op('setGpaCourses', { courses: list });
    };
    const estimates = new Map(courses.map((c) => [c.id, estimate(ctx, c.id)]));
    const counted = new Map(calc.used.map((u) => [u.id, u]));
    const overridden = rows.filter((r) => r.source === 'override' && r.official);
    // Only the entered grade is removed. Credits, level, period and whether the course counts stay as they are.
    const reset = (ids) => ctx.act.op('setGpaCourses', { courses: ctx.data.gpaCourses.map((x) => (ids.includes(x.courseId) ? { ...x, letter: '', percent: null, calculated: false } : x)) });
    /** Said only when the grade is something other than Schoology's own, or had to be converted to count. */
    const about = (r) => {
      const u = counted.get(r.id);
      const converted = u && u.how === 'percent' && r.grade ? `${r.grade.percent}% counts as ${u.letter} on your scale` : '';
      const what = { override: 'Entered by you', recorded: 'Entered by you', manual: 'Entered by you', estimate: 'Estimated from scores', none: 'No grade yet', official: '' }[r.source];
      return [what, r.official ? `Schoology has ${shown(ctx, r.official).text}` : '', converted].filter(Boolean).join(' · ');
    };
    const hasManual = rows.some((r) => r.manual);
    const fig = (label, val) => h('div', { class: 'gpafig' }, h('div', { class: 'kicker' }, label), h('div', { class: 'figure big' }, val));
    const summary = h('div', { class: 'card gpahero' },
      h('div', { class: 'stack', style: { gap: '6px' } },
        h('div', { class: 'gpafigs' },
          fig(cfg.weighted ? 'Unweighted GPA (calculated)' : 'GPA (calculated)', calc.unweighted === null ? '—' : calc.unweighted.toFixed(2)),
          cfg.weighted ? fig('Weighted GPA (calculated)', calc.weighted === null ? '—' : calc.weighted.toFixed(2)) : null),
        h('p', { class: 'small muted' }, `${calc.counted} of ${calc.eligible} courses`,
          k.help('Not an official GPA or transcript. Calculated from your courses, credits, level bonuses and scales. Check Scales against your school’s policy.'))),
      allPeriods.length ? field('Show', h('select', { 'aria-label': 'GPA period', on: { change: (e) => saveCfg({ period: e.target.value }) } }, h('option', { value: '' }, 'All courses together'), allPeriods.map((p) => h('option', { value: p, selected: p === cfg.period }, p)))) : null);
    const rowEls = rows.map((r, idx) => {
      const est = r.courseId ? estimates.get(r.courseId) : null;
      const gradeEl = h('input', { type: 'text', class: 'gpa-grade', value: r.grade ? (r.grade.letter || (r.grade.percent !== null ? String(r.grade.percent) : '')) : '', maxlength: 8, placeholder: r.source === 'none' ? 'Grade' : '', 'aria-label': 'Grade for ' + r.name,
        on: { change: (e) => { const p = B.parseGradeText(e.target.value); upsert(r, p.kind === 'letter' ? { letter: p.letter, percent: null, calculated: false } : p.kind === 'percent' || p.kind === 'both' ? { letter: p.kind === 'both' ? p.letter : '', percent: p.percent, calculated: false } : { letter: '', percent: null, calculated: false }); } } });
      return h('li', { class: 'gpaRow' + (idx === 0 ? ' first' : '') + (r.include ? '' : ' off') },
        h('input', { type: 'checkbox', checked: r.include, 'aria-label': 'Include ' + r.name, on: { change: (e) => upsert(r, { include: e.target.checked }) } }),
        h('div', { class: 'grow' }, h('b', {}, r.name), h('div', { class: 'small muted' }, about(r),
          r.source === 'override' && r.official ? [' ', btn('Use Schoology grade', () => reset([r.courseId]), { kind: 'quiet', aria: 'Use the Schoology grade for ' + r.name })] : null,
          ' ', est && r.source === 'none' && est.res.percent !== null ? h('a', { href: '#', on: { click: (e) => { e.preventDefault(); upsert(r, { letter: '', percent: Math.round((est.res.rounded ?? est.res.percent) * 100) / 100, calculated: true }); } } }, `Use the ${pct(est.res.rounded ?? est.res.percent, est.base.rounding.decimals)} estimate`) : null)),
        h('div', { class: 'gpaControls' },
          gradeEl,
          cfg.weighted ? h('select', { class: 'gpa-level', 'aria-label': 'Course level for ' + r.name, on: { change: (e) => upsert(r, { level: e.target.value }) } }, cfg.levels.map((l) => h('option', { value: l.id, selected: l.id === r.level }, l.name))) : null,
          cfg.creditsOn ? h('input', { type: 'number', class: 'gpa-credits', min: 0, max: 20, step: 0.25, value: r.credits, 'aria-label': 'Credits for ' + r.name, on: { change: (e) => upsert(r, { credits: Number(e.target.value) }) } }) : null,
          cfg.periods.length ? h('select', { class: 'gpa-period', 'aria-label': 'Period for ' + r.name, on: { change: (e) => upsert(r, { period: e.target.value }) } }, h('option', { value: '' }, 'No period'), cfg.periods.map((p) => h('option', { value: p, selected: p === r.period }, p))) : null,
          hasManual ? h('span', { class: 'gpa-rm' }, r.manual ? btn('Remove', () => ctx.act.op('setGpaCourses', { courses: ctx.data.gpaCourses.filter((x) => x.id !== r.id) }), { kind: 'quiet' }) : null) : null));
    });
    const listHead = rowEls.length ? h('div', { class: 'gpahead', 'aria-hidden': 'true' },
      h('span'), h('span', {}, 'Course'),
      h('div', { class: 'gpaControls' },
        h('span', { class: 'gpa-grade' }, 'Grade'),
        cfg.weighted ? h('span', { class: 'gpa-level' }, 'Level') : null,
        cfg.creditsOn ? h('span', { class: 'gpa-credits' }, 'Credits') : null,
        cfg.periods.length ? h('span', { class: 'gpa-period' }, 'Period') : null,
        hasManual ? h('span', { class: 'gpa-rm' }) : null)) : null;
    const advanced = k.fold(ctx, 'gpa:setup', 'Weighting, credits and periods',
      h('div', { class: 'stack' },
        h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: cfg.weighted, on: { change: (e) => saveCfg({ weighted: e.target.checked }) } }),
          h('span', {}, h('b', {}, 'Weighted GPA'), h('br'), h('span', { class: 'small muted' }, 'Off by default. Turn it on only if your school adds points for some courses.'))),
        cfg.weighted ? h('div', { class: 'stack' },
          cfg.levels.map((l, i) => h('div', { class: 'row gpa-level-row' },
            h('input', { type: 'text', value: l.name, maxlength: 30, 'aria-label': 'Level name', disabled: l.id === 'regular', on: { change: (e) => { const ls = cfg.levels.map((x) => ({ ...x })); ls[i].name = e.target.value.trim() || l.name; saveCfg({ levels: ls }); } } }),
            h('input', { type: 'number', min: 0, max: 4, step: 0.05, value: l.bonus, 'aria-label': 'Bonus points for ' + l.name, disabled: l.id === 'regular', on: { change: (e) => { const ls = cfg.levels.map((x) => ({ ...x })); ls[i].bonus = Number(e.target.value); saveCfg({ levels: ls }); } } }),
            l.id === 'regular' ? h('span', { class: 'small muted' }, 'always no bonus') : btn('Remove', () => saveCfg({ levels: cfg.levels.filter((_, j) => j !== i) }), { kind: 'quiet' }))),
          btn('Add a level', () => saveCfg({ levels: [...cfg.levels, { id: U.uid('lv').replace(/[^\w-]/g, '').slice(0, 18), name: 'New level', bonus: 0 }] }), { kind: 'quiet' })) : null,
        h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: cfg.creditsOn, on: { change: (e) => saveCfg({ creditsOn: e.target.checked }) } }),
          h('span', {}, h('b', {}, 'Courses have different credits'), h('br'), h('span', { class: 'small muted' }, 'Off: every course counts equally.'))),
        h('div', { class: 'stack' }, h('b', {}, 'Academic periods', k.help('Periods in your grade report appear automatically. Add custom names here for courses without a report.')),
          cfg.periods.length ? h('div', { class: 'row' }, cfg.periods.map((p, i) => h('span', { class: 'chip' }, p, ' ', h('button', { type: 'button', class: 'linkbtn', 'aria-label': 'Remove period ' + p, on: { click: () => saveCfg({ periods: cfg.periods.filter((_, j) => j !== i), period: cfg.period === p ? '' : cfg.period }) } }, '×')))) : null,
          (() => { const pi = h('input', { type: 'text', maxlength: 30, placeholder: 'e.g. Semester 1', 'aria-label': 'New academic period' }); return h('div', { class: 'row' }, pi, btn('Add period', () => { const v = pi.value.trim(); if (v && !cfg.periods.includes(v)) saveCfg({ periods: [...cfg.periods, v] }); })); })())));
    const gaps = calc.excluded.filter((e) => e.gap);
    const notices = [
      calc.incomplete ? h('p', { class: 'notice info small', role: 'status' }, `Incomplete: ${gaps.length} course${gaps.length === 1 ? '' : 's'} not counted (${gaps.map((e) => `${e.name}: ${e.why}`).join('; ')}).`) : null,
      calc.used.some((u) => rows.find((r) => r.id === u.id && r.source === 'estimate')) ? h('p', { class: 'notice info small' }, 'Some grades here are estimates from scores, not official grades.') : null,
    ].filter(Boolean);
    return h('div', { class: 'stack' },
      summary, notices,
      h('div', { class: 'card gpalist' }, listHead, rowEls.length ? h('ul', {}, rowEls) : empty('No courses yet.')),
      h('div', { class: 'row between' },
        h('div', { class: 'row' },
          btn('Add a course by hand', () => ctx.act.op('setGpaCourses', { courses: [...ctx.data.gpaCourses, { id: U.uid('g'), courseId: '', name: 'Course', letter: '', percent: null, credits: 1, level: 'regular', period: '', include: true }] }), { kind: 'quiet' }),
          overridden.length > 1 ? btn(`Use Schoology grades for all ${overridden.length}`, async () => { if (await ctx.act.confirm(`Remove the grades you entered for ${overridden.map((r) => r.name).join(', ')} and use Schoology’s? Credits and levels stay.`)) reset(overridden.map((r) => r.courseId)); }, { kind: 'quiet' }) : null),
        btn('Scales…', () => ctx.act.go('grades', { tab: 'scales' }), { kind: 'quiet' })),
      h('div', { class: 'folds' }, advanced, calc.assumptions.length ? k.fold(ctx, 'gpa:how', 'How this is worked out', h('ul', { class: 'bullets small muted' }, calc.assumptions.map((a) => h('li', {}, a)))) : null));
  }

  // ---------- history
  const DASHES = ['', '7 4', '2 3', '10 3 2 3'];
  const SHAPES = ['circle', 'square', 'diamond', 'triangle'];
  const MARKS = 600;                    // how many points get a marker; every reading is still in the line
  const dayStart = (text) => { const t = Date.parse(text + 'T00:00:00'); return Number.isFinite(t) ? t : 0; };

  /** The letter a reading is drawn at: the one Schoology gave, else your own scale's, else none. */
  const letterOf = (p, cfg) => p.letter || (p.percent !== null && B.scaleIsYours(cfg) ? B.letterFor(p.percent, cfg.gradingScale) : '');

  /** When the grade report last said the very grade a line ends on, or 0. That a grade has not changed is something Nexus saw, not something it fills in. */
  function heldUntil(ctx, courseId, period, last) {
    const rep = ctx.report, m = rep && rep.saved && rep.matched ? rep.matched[courseId] : null;
    if (!m || !last || last.gap || last.src !== 'schoology' || !(rep.fetchedAt > last.at)) return 0;
    const g = period ? ((m.periods || []).find((x) => x.name === period) || {}).grade : m.grade;
    const pct = g && Number.isFinite(g.percent) ? Math.round(g.percent * 100) / 100 : null;
    return g && String(g.letter || '').slice(0, 6) === last.letter && pct === last.percent ? rep.fetchedAt : 0;
  }
  const dayText = (at, now) => { const d = new Date(at), same = (x) => d.toDateString() === new Date(x).toDateString(); return same(now) ? 'today' : same(now - 86400000) ? 'yesterday' : d.toLocaleDateString(undefined, { month: 'short', day: 'numeric', ...(d.getFullYear() !== new Date(now).getFullYear() ? { year: 'numeric' } : {}) }); };
  const timeText = (at, now) => dayText(at, now) + ' at ' + new Date(at).toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit' });

  function historyTab(ctx, k, courses, params) {
    const { h, btn, field, empty } = k;
    const on = !!ctx.settings.features.gradeHistory;
    const toggle = h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: on, on: { change: (e) => ctx.act.settings({ features: { gradeHistory: e.target.checked } }) } }),
      h('span', {}, h('b', {}, 'Keep grade history on this device'), h('br'), h('span', { class: 'small muted' }, 'Kept in this browser, separate for each account.' + (U.STORE ? '' : ' It goes to Nexus Desk only if you share your grades with it.'))));
    if (!on) return h('div', { class: 'card stack ghistoff' }, h('h2', {}, 'See where a grade has been'),
      h('p', {}, 'Schoology only shows today’s grade. With history on, Nexus writes down each new grade and the day it saw it, from now on. It cannot look back at what it never saw.'), toggle);
    // once it is on, the switch and clearing sit under the chart; the chart is what you came for
    const pref = ctx.settings.graph;
    const cfg = gpaState(ctx);
    const wanted = (params && params.courseId) || pref.course;
    const everyCourse = wanted === 'all';
    const course = everyCourse ? null : courses.find((c) => c.id === wanted) || courses[0];
    const range = (params && params.range) || pref.range;
    const from = range === '30' ? ctx.now - 30 * 86400000 : range === '90' ? ctx.now - 90 * 86400000 : range === 'custom' && pref.from ? dayStart(pref.from) : 0;
    const to = range === 'custom' && pref.to ? dayStart(pref.to) + 86400000 - 1 : 0;
    const inRange = (e) => (!from || e.at >= from) && (!to || e.at <= to);
    const scope = everyCourse ? courses : [course];
    const stored = ctx.data.gradeHistory || [];
    // The course total and each grading period are separate lines; grades read from Schoology and typed ones are not mixed.
    const periodNames = [...new Set(stored.filter((e) => scope.some((c) => c.id === e.c)).map((e) => e.p))];
    const period = params && periodNames.includes(params.period) ? params.period : periodNames.includes('') ? '' : periodNames[0] || '';
    const save = (patch) => ctx.act.settings({ graph: patch });
    const pick = (patch) => ctx.act.go('grades', { tab: 'history', courseId: everyCourse ? 'all' : course.id, range, period, ...patch });

    const colorFor = (c) => c.color || root.NexusViewsCover.COLORS[courses.indexOf(c) % root.NexusViewsCover.COLORS.length];
    const used = [];
    const series = scope.map((c) => {
      const mine = stored.filter((e) => e.c === c.id && e.p === period);
      const read = mine.some((e) => e.src === 'schoology');
      const history = mine.filter((e) => !read || e.src === 'schoology');
      const data = B.series(history, c.id, { from, to }), last = data.points[data.points.length - 1], held = heldUntil(ctx, c.id, period, last);
      const color = colorFor(c), same = used.filter((x) => x === color).length;
      used.push(color);
      return { course: c, color, dash: DASHES[same % DASHES.length], shape: SHAPES[courses.indexOf(c) % SHAPES.length], history, points: data.points, kind: data.kind, startedAt: data.startedAt, held: held && (!to || held <= to) ? held : 0 };
    }).filter((x) => x.kind !== 'empty');
    const hidden = new Set(everyCourse ? pref.hidden : []);
    const visible = series.filter((x) => !hidden.has(x.course.id));
    const axis = pref.axis !== 'auto' ? pref.axis : ctx.settings.grades.display === 'letter' || (series.length && series.every((x) => x.kind === 'letter')) ? 'letter' : 'percent';
    const value = (p) => (axis === 'percent' ? p.percent : letterOf(p, cfg) || null);
    const drawable = visible.filter((x) => x.points.some((p) => !p.gap && value(p) !== null));
    const left = visible.filter((x) => !drawable.includes(x));

    const dateField = (key, label) => field(label, h('input', { type: 'date', value: pref[key], 'aria-label': label, on: { change: (e) => save({ [key]: e.target.value }) } }));
    const controls = h('div', { class: 'row gcontrols' },
      field('Course', h('select', { 'aria-label': 'History course', on: { change: (e) => { save({ course: e.target.value }); pick({ courseId: e.target.value }); } } }, h('option', { value: 'all', selected: everyCourse }, 'All courses'), courses.map((c) => h('option', { value: c.id, selected: !everyCourse && c.id === course.id }, c.name)))),
      field('Range', h('div', { class: 'seg', role: 'group', 'aria-label': 'History range' }, [['30', '30 days'], ['90', '90 days'], ['all', 'All'], ['custom', 'Dates']].map(([v, t]) => h('button', { type: 'button', 'aria-pressed': String(v === range), class: 'chip', on: { click: () => { save({ range: v }); pick({ range: v }); } } }, t)))),
      range === 'custom' ? [dateField('from', 'From'), dateField('to', 'To')] : null,
      periodNames.length > 1 ? field('Period', h('select', { 'aria-label': 'History period', on: { change: (e) => pick({ period: e.target.value }) } }, periodNames.map((p) => h('option', { value: p, selected: p === period }, p || 'Course total')))) : null,
      field('Show as', h('select', { 'aria-label': 'History scale', on: { change: (e) => save({ axis: e.target.value }) } }, [['percent', 'Percentages'], ['letter', 'Letters']].map(([v, t]) => h('option', { value: v, selected: v === axis }, t)))));

    const legend = everyCourse && series.length ? h('div', { class: 'legend', role: 'group', 'aria-label': 'Courses on the chart' }, series.map((x) => h('label', {},
      h('input', { type: 'checkbox', checked: !hidden.has(x.course.id), on: { change: (e) => save({ hidden: e.target.checked ? pref.hidden.filter((id) => id !== x.course.id) : [...pref.hidden, x.course.id] }) } }),
      key(ctx.doc, x), h('span', {}, x.course.name)))) : null;

    const readings = series.reduce((n, x) => n + x.points.filter((p) => !p.gap).length, 0);
    const first = series.length ? Math.min(...series.map((x) => Math.min(...x.history.map((e) => e.at)))) : 0;
    const readout = h('p', { class: 'small chart-readout', role: 'status' }, '');
    const notes = [];
    if (axis === 'percent' && left.length) notes.push(`Not drawn, because Schoology gave letters only: ${left.map((x) => x.course.name).join(', ')}. No percentage is made up for a letter.`);
    if (axis === 'percent' && !everyCourse && series.length && series[0].kind === 'mixed') notes.push('This course has both percentages and letters. Only percentages are drawn; letters are listed below.');
    if (axis === 'letter') notes.push(B.scaleIsYours(cfg) ? 'Percentages are placed using your grading scale; recorded values are unchanged.' : 'Only letters Schoology gave are drawn. Confirm your scale under Scales to place percentages too.');
    // One course: the grade itself, large, and what is known about it in a sentence. A single reading is not an error; it means nothing has changed.
    const lead = () => {
      const x = series[0], real = x.points.filter((p) => !p.gap), last = real[real.length - 1], start = real[0], now = ctx.now, stamp = (p) => B.show({ letter: p.letter, percent: p.percent }, p.letter ? 'original' : 'both', cfg).text;
      const say = real.length > 1 ? `${stamp(start)} ${dayText(start.at, now)}, ${stamp(last)} since ${dayText(last.at, now)}.` + (x.held ? ` Last checked ${timeText(x.held, now)}.` : '')
        : x.held ? `First seen ${dayText(last.at, now)}, and still the same when Nexus last checked, ${timeText(x.held, now)}. The line moves when the grade does.`
        : `First seen ${timeText(last.at, now)}. The line begins here and moves when the grade does.`;
      return h('div', { class: 'glead', style: { '--c': x.color } }, h('b', { class: 'gnow' }, stamp(last)), h('p', {}, say));
    };
    const chartMeta = everyCourse && series.length ? h('div', { class: 'row between small muted' },
      h('span', {}, `Tracking began ${new Date(first).toLocaleDateString()}`, k.help('Each point is when Nexus saw the grade, not when your teacher changed it.')),
      h('span', {}, `${readings} reading${readings === 1 ? '' : 's'}`)) : null;
    const chart = !series.length ? empty(everyCourse ? 'No grades recorded in this range.' : range === 'all' ? 'No grade for this course yet. The first one your teacher posts starts the line.' : 'Nothing changed in this range. Choose All to see everything recorded.')
      : h('div', { class: 'card stack' }, everyCourse ? null : lead(), drawable.length && (everyCourse || series[0].held || series[0].points.length > 1) ? drawChart(ctx, drawable, cfg, axis, value, readout) : drawable.length ? null : empty(hidden.size ? 'Every course is hidden. Tick one below.' : 'Nothing can be drawn in this form. The readings are listed below.'),
        legend, readout, chartMeta, notes.map((t) => h('p', { class: 'small muted' }, t)));

    const rows = series.filter((x) => !hidden.has(x.course.id)).flatMap((x) => x.history.filter(inRange).map((e) => ({ ...e, name: x.course.name }))).sort((a, b) => b.at - a.at);
    const limit = ctx.ui.historyRows || 40;
    const table = rows.length > (everyCourse ? 0 : 1) ? k.fold(ctx, 'hist:readings', 'Readings', h('div', { class: 'stack' }, h('div', { class: 'tablewrap' }, h('table', { class: 'readings' },
      h('thead', {}, h('tr', {}, h('th', {}, 'Seen'), everyCourse ? h('th', {}, 'Course') : null, h('th', {}, 'Grade'), h('th', {}, 'Period'), h('th', {}, 'Source'))),
      h('tbody', {}, rows.slice(0, limit).map((e) => {
        const view = e.gap ? null : B.show({ letter: e.l, percent: e.pct }, e.l ? 'original' : 'both', cfg);
        return h('tr', {}, h('td', {}, new Date(e.at).toLocaleString()), everyCourse ? h('td', {}, e.name) : null,
          h('td', { class: 'grade-cell' }, e.gap ? h('span', { class: 'muted' }, 'No grade available') : view.text), h('td', {}, e.p || 'Course total'),
          h('td', { class: 'small muted' }, e.src !== 'schoology' ? 'Entered by you' : view && view.converted ? 'Schoology; letter from your scale' : 'Schoology'));
      })))),
      rows.length > limit ? h('div', {}, btn(`Show more (${rows.length - limit} older)`, () => { ctx.ui.historyRows = limit + 200; ctx.act.rerender(); }, { kind: 'quiet' })) : null), { note: String(rows.length) }) : null;

    const changed = (ctx.data.gradeChanges || []).filter((e) => scope.some((c) => c.id === e.c) && (!period || e.p === period) && inRange(e)).slice(-40).reverse();
    const full = stored.length >= B.HISTORY_MAX, keeping = k.fold(ctx, 'hist:keep', 'What is kept', h('div', { class: 'stack' },
      h('div', { class: 'row between' }, toggle,
        btn('Clear all grade history', async () => { if (await ctx.act.confirm('Delete every recorded grade observation on this device for this account?')) ctx.act.op('clearGradeHistory', {}); }, { kind: 'danger' })),
      full ? h('p', { class: 'notice small', role: 'status' }, 'Grade history is full, so nothing new is being recorded. Nothing already recorded is removed. Settings can export a complete backup.') : null,
      (ctx.data.setAside || []).length ? h('div', { class: 'row small' }, h('span', { class: 'muted' }, `${ctx.data.setAside.reduce((n, g) => n + g.history.length, 0)} readings from a course link you removed are kept aside. Linking that report course again brings them back.`),
        btn('Delete them', async () => { if (await ctx.act.confirm('Delete the set-aside grade history readings for good?')) ctx.act.op('deleteSetAside', {}); }, { kind: 'quiet' })) : null), { open: full });
    return h('div', { class: 'stack' }, controls, chart, h('div', { class: 'folds' },
      changed.length ? k.fold(ctx, 'hist:changes', 'Changes in your grade report',
        h('ul', { class: 'list' }, changed.map((e) => h('li', {}, h('div', { class: 'grow' }, everyCourse ? h('b', {}, (courses.find((c) => c.id === e.c) || {}).name + ': ') : null, root.NexusInsights.sentence(e), e.p ? h('span', { class: 'small muted' }, ' · ' + e.p) : null), h('span', { class: 'small muted' }, new Date(e.at).toLocaleDateString())))), { note: String(changed.length), about: 'Dated when Nexus saw them; it cannot tell when or why your teacher made them.' }) : null,
      table, keeping));
  }

  function marker(doc, shape, cx, cy, fill, r = 4, stroke) {
    const base = stroke ? { stroke, 'stroke-width': 1.5 } : {};
    if (shape === 'circle') return svgEl(doc, 'circle', { cx, cy, r, fill, ...base });
    const d = shape === 'square' ? `M${cx - r} ${cy - r}h${2 * r}v${2 * r}h${-2 * r}z` : shape === 'diamond' ? `M${cx} ${cy - r - 1}L${cx + r + 1} ${cy}L${cx} ${cy + r + 1}L${cx - r - 1} ${cy}z` : `M${cx} ${cy - r - 1}L${cx + r + 1} ${cy + r}H${cx - r - 1}z`;
    return svgEl(doc, 'path', { d, fill, ...base });
  }
  /** The line style and marker of a course, so lines are told apart without relying on color. */
  function key(doc, x) {
    const svg = svgEl(doc, 'svg', { viewBox: '0 0 30 10', width: 30, height: 10, 'aria-hidden': 'true' });
    svg.append(svgEl(doc, 'line', { x1: 0, x2: 30, y1: 5, y2: 5, stroke: x.color, 'stroke-width': 2, 'stroke-dasharray': x.dash }), marker(doc, x.shape, 15, 5, x.color, 3.5));
    return svg;
  }

  /**
   * An SVG of the recorded readings only, one line for each course. A grade holds until the next reading (steps), a gap
   * breaks the line. After the last reading it goes on, lightly, only as far as the grade report was seen to say the same.
   */
  function drawChart(ctx, series, cfg, axis, value, readout) {
    const doc = ctx.doc, W = 720, Hh = 264, L = 50, R = 18, T = 16, Bm = 32;
    const all = series.flatMap((x) => x.points.filter((p) => !p.gap && value(p) !== null));
    const svg = svgEl(doc, 'svg', { viewBox: `0 0 ${W} ${Hh}`, role: 'img', 'aria-label': `Grade history of ${series.length === 1 ? series[0].course.name : series.length + ' courses'}. The readings are listed below the chart.`, class: 'gchart', width: '100%' });
    let t0 = Infinity, t1 = -Infinity;
    for (const x of series) for (const p of x.points) { if (p.at < t0) t0 = p.at; if (p.at > t1) t1 = p.at; if (x.held > t1) t1 = x.held; }
    const span = Math.max(1, t1 - t0);
    const x = (at) => (t0 === t1 ? L + (W - L - R) / 2 : L + ((at - t0) / span) * (W - L - R));
    let y, ticks = [];
    if (axis === 'percent') {
      let low = Infinity, high = -Infinity;
      for (const p of all) { if (p.percent < low) low = p.percent; if (p.percent > high) high = p.percent; }
      const lo = Math.floor(low / 5) * 5 - 5; let hi = Math.ceil(high / 5) * 5 + 5;
      if (high <= 100 && hi > 100) hi = 100;        // no room above 100 unless a grade is up there
      if (hi - lo < 10) hi = lo + 10;
      y = (v) => T + (1 - (v - lo) / (hi - lo)) * (Hh - T - Bm);
      const step = hi - lo > 60 ? 20 : hi - lo > 30 ? 10 : 5; for (let v = Math.ceil(lo / step) * step; v <= hi; v += step) ticks.push([v, v + '%']);
    } else {
      const order = [...B.ordinal('', cfg.gpaScale).labels];
      for (const row of [...cfg.gradingScale].sort((a, b) => b.min - a.min)) if (!order.includes(row.letter)) order.push(row.letter);
      const rank = (l) => { const i = order.indexOf(l); return i < 0 ? 99 : i; };
      const ranked = [...new Set(all.map(value))].sort((a, b) => rank(a) - rank(b) || a.localeCompare(b));
      y = (v) => T + (ranked.length === 1 ? 0.5 : ranked.indexOf(v) / (ranked.length - 1)) * (Hh - T - Bm);
      ticks = ranked.map((l) => [l, l]);
    }
    ticks.forEach(([v, label], idx) => {
      svg.append(svgEl(doc, 'line', { x1: L, x2: W - R, y1: y(v), y2: y(v), stroke: 'var(--nx-border, #ccd)', 'stroke-width': 1, ...(idx > 0 ? { 'stroke-dasharray': '3 3', 'stroke-opacity': '.75' } : {}) }));
      const t = svgEl(doc, 'text', { x: L - 8, y: y(v) + 4, 'text-anchor': 'end', 'font-size': 11.5, fill: 'currentColor', 'fill-opacity': '.7' }); t.textContent = label; svg.append(t);
    });
    const perSeries = Math.max(2, Math.floor(MARKS / series.length));
    const tabbable = all.length <= 60;
    for (const line of series) {
      let d = '', pen = false, lastY = 0;
      const drawn = [];
      for (const p of line.points) {
        const v = p.gap ? null : value(p);
        if (v === null || v === '') { pen = false; continue; }
        const px = x(p.at).toFixed(1), py = y(v).toFixed(1);
        d += pen ? `H${px}${py === lastY ? '' : 'V' + py}` : `M${px} ${py}`;
        pen = true; lastY = py; drawn.push(p);
      }
      if (series.length === 1 && drawn.length && !line.points.some((p) => p.gap)) {
        const id = 'nxg' + Math.random().toString(36).slice(2, 8), g = svgEl(doc, 'linearGradient', { id, x1: 0, x2: 0, y1: 0, y2: 1 }), end = line.held ? x(line.held).toFixed(1) : null;
        g.append(svgEl(doc, 'stop', { offset: 0, 'stop-color': line.color, 'stop-opacity': '.26' }), svgEl(doc, 'stop', { offset: 1, 'stop-color': line.color, 'stop-opacity': '0' }));
        svg.append(g, svgEl(doc, 'path', { d: `${d}${end ? 'H' + end : ''}V${Hh - Bm}H${x(drawn[0].at).toFixed(1)}Z`, fill: `url(#${id})` }));
      }
      if (line.held && drawn.length) svg.append(svgEl(doc, 'path', { class: 'gheld', d: `M${x(drawn[drawn.length - 1].at).toFixed(1)} ${lastY}H${x(line.held).toFixed(1)}`, stroke: line.color, 'stroke-width': 2.25, 'stroke-dasharray': '1 6', 'stroke-linecap': 'round', fill: 'none' }));
      svg.append(svgEl(doc, 'path', { class: 'gline', d, fill: 'none', stroke: line.color, 'stroke-width': 2.25, 'stroke-dasharray': line.dash, 'stroke-linejoin': 'round' }));
      const every = Math.max(1, Math.ceil(drawn.length / perSeries));
      drawn.forEach((p, i) => {
        if (i % every && i !== drawn.length - 1) return;
        const c = marker(doc, line.shape, x(p.at), y(value(p)), line.color, 4, 'var(--nx-card, var(--nx-surface))');
        const form = B.show({ letter: p.letter, percent: p.percent }, p.letter ? 'original' : 'both', cfg);
        const text = `${line.course.name}, ${new Date(p.at).toLocaleString()}: ${form.text}${form.converted ? ' (letter from your scale)' : ''}, ${p.src === 'schoology' ? 'read from Schoology' : 'entered by you'}`;
        const tt = svgEl(doc, 'title', {}); tt.textContent = text; c.append(tt);
        if (tabbable) c.setAttribute('tabindex', '0');
        for (const type of ['pointerenter', 'focus']) c.addEventListener(type, () => { readout.textContent = text; readout.classList.add('active'); });
        svg.append(c);
      });
    }
    const d0 = svgEl(doc, 'text', { x: L, y: Hh - 8, 'font-size': 11.5, fill: 'currentColor', 'fill-opacity': '.7' }); d0.textContent = new Date(t0).toLocaleDateString(); svg.append(d0);
    if (t1 - t0 > 3 * 86400000) {
      const dm = svgEl(doc, 'text', { x: (L + W - R) / 2, y: Hh - 8, 'text-anchor': 'middle', 'font-size': 11.5, fill: 'currentColor', 'fill-opacity': '.55' });
      dm.textContent = new Date((t0 + t1) / 2).toLocaleDateString(); svg.append(dm);
    }
    if (t1 > t0) { const d1 = svgEl(doc, 'text', { x: W - R, y: Hh - 8, 'text-anchor': 'end', 'font-size': 11.5, fill: 'currentColor', 'fill-opacity': '.7' }); d1.textContent = new Date(t1).toLocaleDateString(); svg.append(d1); }
    return svg;
  }

  // ---------- scales
  function scaleEditor(ctx, k, spec) {
    const { h, btn, badge } = k;
    const cfg = gpaState(ctx);
    const kind = spec.kind;                          // 'grading' | 'gpa'
    const key = kind === 'gpa' ? 'gpaScale' : 'gradingScale';
    const valueKey = kind === 'gpa' ? 'points' : 'min';
    const presets = kind === 'gpa' ? B.GPA_PRESETS : B.GRADING_PRESETS;
    const draftKey = 'scaleDraft' + kind;
    const rows = (ctx.ui[draftKey] || cfg[key]).map((r) => ({ ...r }));
    const check = kind === 'gpa' ? B.validateGpaScale(rows) : B.validateGradingScale(rows);
    const set = (next) => { ctx.ui[draftKey] = next; ctx.act.rerender(); };
    const save = () => ctx.act.op('setGpaConfig', { config: { ...cfg, [key]: rows, [kind === 'gpa' ? 'gpaSource' : 'gradingSource']: 'custom' } }).then(() => { ctx.ui[draftKey] = null; });
    const source = B.scaleSource(cfg, kind);
    const same = (a, b) => a.length === b.length && a.every((r, i) => r.letter === b[i].letter && (r[valueKey] ?? null) === (b[i][valueKey] ?? null));
    const matching = presets.find((p) => same(rows, p.rows)) || null;
    return k.fold(ctx, 'scale:' + kind, spec.title, h('div', { class: 'stack' },
      h('div', { class: 'row' }, badge('Source: ' + source, (kind === 'gpa' ? cfg.gpaSource : cfg.gradingSource) === 'custom' ? 'ok' : 'warn'),
        // The menu shows the preset the rows now match, or says the scale is custom; it never claims "Start from…" after a choice.
        h('select', { 'aria-label': 'Preset', value: matching ? matching.id : '', on: { change: (e) => { const p = presets.find((x) => x.id === e.target.value); if (p) set(p.rows.map((r) => ({ ...r }))); } } },
          matching ? null : h('option', { value: '', selected: true }, rows.length ? 'Custom scale' : 'Choose a preset…'),
          presets.map((p) => h('option', { value: p.id, selected: matching && matching.id === p.id ? true : null }, p.name)))),
      h('table', {}, h('thead', {}, h('tr', {}, h('th', {}, 'Grade'), h('th', {}, spec.valueLabel), h('th', {}))),
        h('tbody', {}, rows.map((r, i) => h('tr', {},
          h('td', {}, h('input', { type: 'text', value: r.letter, maxlength: 6, size: 5, 'aria-label': 'Grade label', on: { change: (e) => { const n = rows.map((x) => ({ ...x })); n[i].letter = e.target.value.trim(); set(n); } } })),
          h('td', {}, h('input', { type: 'number', step: 'any', value: r[valueKey] ?? '', style: { width: '90px' }, 'aria-label': spec.valueLabel + ' for ' + r.letter, on: { change: (e) => { const n = rows.map((x) => ({ ...x })); n[i][valueKey] = e.target.value === '' ? null : Number(e.target.value); set(n); } } })),
          h('td', {}, btn('Remove', () => set(rows.filter((_, j) => j !== i)), { kind: 'quiet' })))))),
      check.ok ? null : h('ul', { class: 'notice bad small', role: 'alert' }, check.errors.map((e) => h('li', {}, e))),
      h('div', { class: 'row' }, btn('Add a grade', () => set([...rows, { letter: '', [valueKey]: null }]), { kind: 'quiet' }), btn('Save this scale', save, { kind: 'primary', disabled: !check.ok }),
        ctx.ui[draftKey] ? btn('Discard changes', () => { ctx.ui[draftKey] = null; ctx.act.rerender(); }, { kind: 'quiet' }) : null)), { about: spec.help, note: matching ? matching.name : 'Custom', open: !!ctx.ui[draftKey] });
  }

  function scalesTab(ctx, k) {
    const { h } = k;
    const cfg = gpaState(ctx);
    return h('div', { class: 'stack' }, cfg.scaleConfirmed ? null : h('p', { class: 'small muted' }, 'These start as presets. Set them to match your school.'), h('div', { class: 'folds' },
      scaleEditor(ctx, k, { kind: 'grading', title: 'Grading scale: percentage to letter', valueLabel: 'Starts at %', help: 'Used only when a course has a percentage but no letter. A letter from Schoology is never converted into a percentage.' }),
      scaleEditor(ctx, k, { kind: 'gpa', title: 'GPA scale: letter to points', valueLabel: 'Points', help: 'Used by the GPA calculator. Different schools give different points to the same letter.' })),
      h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: cfg.scaleConfirmed, on: { change: (e) => ctx.act.op('setGpaConfig', { config: { ...cfg, scaleConfirmed: e.target.checked } }) } }),
        h('span', {}, h('b', {}, 'These scales match my school'), k.help('Removes the reminder on the GPA screen, and lets Nexus show a letter for a percentage if you ask for letters. No calculation changes.'))));
  }

  /** One course's grade for the home screen, worded exactly as the Grades screen words it. */
  function brief(ctx, courseId) {
    const off = officialOf(ctx, courseId);
    if (!off) return { text: '—', title: 'No official grade yet' };
    if (ctx.settings.grades.hidden) return { text: '•••', covered: true, title: 'Hidden' };
    // Percentage and letter together ("97% – A"): Schoology's own where it reported them, a letter from your scale otherwise.
    const p = B.pair(off, ctx.settings.grades && ctx.settings.grades.display, gpaState(ctx));
    return { text: p.text, derived: p.derived, assumed: p.assumed, title: [sourceLabel(off), p.note].filter(Boolean).join('. ') || null };
  }
  /** The recorded course-total readings as a tiny line; nothing when there are fewer than two. */
  function spark(ctx, c, w, hgt) {
    const list = ((ctx.settings.features.gradeHistory && ctx.data.gradeHistory) || []).filter((e) => e.c === c.id && !e.p && Number.isFinite(e.pct)).slice(-20);
    if (list.length < 2 || ctx.settings.grades.hidden) return ctx.doc.createElement('span');
    const lo = Math.min(...list.map((e) => e.pct)) - 1, hi = Math.max(...list.map((e) => e.pct)) + 1;
    const NS = 'http://www.w3.org/2000/svg';
    const svg = ctx.doc.createElementNS(NS, 'svg'), line = ctx.doc.createElementNS(NS, 'polyline');
    for (const [k, v] of Object.entries({ viewBox: `0 0 ${w} ${hgt}`, width: w, height: hgt, 'aria-hidden': 'true', class: 'spark' })) svg.setAttribute(k, String(v));
    line.setAttribute('points', list.map((e, i) => `${((i * w) / (list.length - 1)).toFixed(1)},${(hgt - ((e.pct - lo) * hgt) / (hi - lo)).toFixed(1)}`).join(' '));
    line.setAttribute('fill', 'none'); line.setAttribute('stroke', c.color); line.setAttribute('stroke-width', '1.5');
    svg.append(line);
    return svg;
  }

  root.NexusViewsGrades = { brief, spark, grades, gpaSummary, gpa: (ctx, params) => grades(ctx, { ...(params || {}), tab: 'gpa' }) };
})(globalThis);
