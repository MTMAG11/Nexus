// Grades: a calculation layer over the scores Schoology showed. It never changes anything in Schoology and the
// "what if" edits are kept apart from the real record. The calculated grade is NOT the official grade.
(function (root) {
  'use strict';
  const { make, pct } = root.NexusKit;
  const G = root.NexusGrades, P = root.NexusGPA, U = root.NexusUtil;

  const letterOptions = () => P.STANDARD_SCALE.map((s) => s.letter);

  /** Applies the in-memory scenario edits to a course for display. */
  const scenarioOf = (sim) => ({ changes: sim.changes, added: sim.added, removed: sim.removed });
  const dirty = (sim) => Object.keys(sim.changes).length + sim.added.length + sim.removed.length > 0;

  function grades(ctx, params) {
    const k = make(ctx.doc); const { h, btn, field, empty, badge, chip } = k;
    const courses = ctx.courseViews.filter((c) => !c.hidden);
    if (!courses.length) return h('div', { class: 'stack' }, h('h1', {}, 'Grades'), empty('No courses have been collected yet.'));
    const courseId = (params && params.courseId) || courses[0].id;
    const course = courses.find((c) => c.id === courseId) || courses[0];
    const cfg = ctx.data.gradeConfig[course.id] || {};
    const base = root.NexusModel.gradeCourse(ctx, course.id);
    const result = G.compute(base);
    ctx.ui.sim = ctx.ui.sim || {};
    const sim = ctx.ui.sim[course.id] = ctx.ui.sim[course.id] || { changes: {}, added: [], removed: [], name: '' };
    const simulated = dirty(sim) ? G.compute(G.simulate(base, scenarioOf(sim))) : null;
    const official = ctx.data.official[course.id];
    const cmp = G.compareToOfficial(result.percent, official);
    const saveCfg = (patch) => ctx.act.op('setGradeConfig', { courseId: course.id, config: { ...cfg, ...patch } });
    const rerender = () => ctx.act.rerender();

    // ----- header
    const head = h('div', { class: 'card' }, h('div', { class: 'row between' },
      h('div', {}, h('div', { class: 'small muted' }, 'Calculated from the scores Schoology showed'), h('div', { class: 'big' }, result.percent === null ? '—' : pct(result.rounded ?? result.percent, base.rounding.decimals), result.letter ? h('span', { class: 'badge', style: { 'margin-left': '8px' } }, result.letter) : null),
        simulated ? h('div', { class: 'sim card', style: { 'margin-top': '6px' } }, h('span', { class: 'small' }, 'If these changes happened: '), h('b', {}, simulated.percent === null ? '—' : pct(simulated.rounded ?? simulated.percent, base.rounding.decimals)), simulated.letter ? ' ' + simulated.letter : '', badge('hypothetical', 'warn')) : null),
      h('div', { class: 'stack' }, field('Official grade shown by Schoology (type it in, optional)', h('input', { type: 'number', step: '0.01', value: official ?? '', placeholder: 'e.g. 91.5', on: { change: (e) => ctx.act.op('setOfficial', { courseId: course.id, percent: e.target.value === '' ? null : Number(e.target.value) }) } })),
        !cmp.known ? h('p', { class: 'small muted' }, 'Add your official grade to see how close this calculation is.')
          : h('p', { class: 'small', role: 'status' }, cmp.matches ? 'This calculation matches your official grade within half a point.' : `This calculation is ${Math.abs(cmp.diff).toFixed(1)} points ${cmp.diff > 0 ? 'above' : 'below'} the official grade. Common reasons: Schoology weights categories differently, drops scores, treats missing work differently, or has grades this extension has not read.`))));

    // ----- setup
    const catRows = (cfg.categories || []).map((c, i) => h('tr', {},
      h('td', {}, h('input', { type: 'text', value: c.name, maxlength: 60, 'aria-label': 'Category name', on: { change: (e) => { const cs = [...cfg.categories]; cs[i] = { ...c, name: e.target.value }; saveCfg({ categories: cs }); } } })),
      h('td', {}, h('input', { type: 'number', min: 0, max: 100, step: 'any', value: c.weight ?? '', style: { width: '80px' }, 'aria-label': 'Weight percent', on: { change: (e) => { const cs = [...cfg.categories]; cs[i] = { ...c, weight: e.target.value === '' ? undefined : Number(e.target.value) }; saveCfg({ categories: cs }); } } })),
      h('td', {}, h('input', { type: 'number', min: 0, max: 20, step: 1, value: c.dropLowest || 0, style: { width: '64px' }, 'aria-label': 'Drop lowest', on: { change: (e) => { const cs = [...cfg.categories]; cs[i] = { ...c, dropLowest: Math.max(0, Math.floor(Number(e.target.value) || 0)) }; saveCfg({ categories: cs }); } } })),
      h('td', {}, btn('Remove', () => saveCfg({ categories: cfg.categories.filter((_, j) => j !== i) }), { kind: 'quiet' }))));
    const seenCats = [...new Set(base.assignments.map((a) => a.categoryName).filter(Boolean))].filter((n) => !(cfg.categories || []).some((c) => c.name.toLowerCase() === n.toLowerCase()));
    const setup = h('details', { class: 'card' }, h('summary', {}, 'How this course is graded'),
      h('div', { class: 'stack', style: { 'margin-top': '10px' } },
        h('p', { class: 'small muted' }, 'Schoology does not tell this extension how your teacher weights the course, so you set it here. Only fill in what your syllabus says.'),
        h('div', { class: 'row' },
          field('Method', h('select', { on: { change: (e) => saveCfg({ model: e.target.value }) } }, [['points', 'Total points'], ['weighted', 'Weighted categories']].map(([v, t]) => h('option', { value: v, selected: base.model === v }, t)))),
          field('Decimals', h('select', { on: { change: (e) => saveCfg({ decimals: Number(e.target.value) }) } }, [0, 1, 2].map((v) => h('option', { value: v, selected: base.rounding.decimals === v }, String(v))))),
          field('Missing work', h('select', { on: { change: (e) => saveCfg({ missingPolicy: e.target.value }) } }, [['zero', 'counts as zero'], ['ignore', 'ignored']].map(([v, t]) => h('option', { value: v, selected: base.missingPolicy === v }, t)))),
          field('Letter from', h('select', { on: { change: (e) => saveCfg({ letterOn: e.target.value }) } }, [['rounded', 'rounded grade'], ['raw', 'exact grade']].map(([v, t]) => h('option', { value: v, selected: base.letterOn === v }, t))))),
        base.model === 'weighted' ? h('div', { class: 'stack' },
          h('table', {}, h('thead', {}, h('tr', {}, h('th', {}, 'Category'), h('th', {}, 'Weight %'), h('th', {}, 'Drop lowest'), h('th', {}))), h('tbody', {}, catRows)),
          h('div', { class: 'row' }, btn('Add category', () => saveCfg({ categories: [...(cfg.categories || []), { id: U.uid('c'), name: 'Category', weight: undefined, dropLowest: 0 }] })),
            seenCats.length ? btn(`Add the ${seenCats.length} category name${seenCats.length === 1 ? '' : 's'} Schoology showed`, () => saveCfg({ categories: [...(cfg.categories || []), ...seenCats.map((n) => ({ id: U.uid('c'), name: n, dropLowest: 0 }))] })) : null)) : null));

    // ----- assignments with what-if edits
    const catSelect = (a) => base.model === 'weighted' ? h('select', { 'aria-label': 'Category for ' + a.name, on: { change: (e) => { /* category assignment is kept per-assignment in the config */ saveCfg({ assignCat: { ...(cfg.assignCat || {}), [a.id]: e.target.value } }); } } },
      h('option', { value: '' }, '—'), base.categories.map((c) => h('option', { value: c.id, selected: a.categoryId === c.id }, c.name))) : null;
    const rows = base.assignments.map((a) => {
      const gone = sim.removed.includes(a.id);
      const ch = sim.changes[a.id];
      const input = h('input', { type: 'number', step: 'any', min: 0, style: { width: '80px' }, value: ch && ch.score !== undefined ? ch.score : '', placeholder: a.score === null ? 'score' : String(a.score), 'aria-label': `What-if score for ${a.name}`,
        on: { change: (e) => { if (e.target.value === '') delete sim.changes[a.id]; else sim.changes[a.id] = { score: Number(e.target.value), max: a.max ?? undefined }; rerender(); } } });
      return h('tr', { class: ch || gone ? 'sim' : '' }, h('td', {}, a.name), base.model === 'weighted' ? h('td', {}, catSelect(a)) : null,
        h('td', { class: 'num' }, a.score === null ? h('span', { class: 'muted' }, 'no grade yet') : `${a.score} / ${a.max}`),
        h('td', {}, a.max === null && !ch ? h('span', { class: 'small muted' }, 'needs a maximum') : input),
        h('td', {}, h('input', { type: 'checkbox', checked: gone, 'aria-label': `Leave out ${a.name} in the what-if`, on: { change: (e) => { sim.removed = e.target.checked ? [...sim.removed, a.id] : sim.removed.filter((x) => x !== a.id); rerender(); } } })));
    });
    const added = sim.added.map((a, i) => h('tr', { class: 'sim' }, h('td', {}, a.name, ' ', badge('hypothetical', 'warn')), base.model === 'weighted' ? h('td', {}, (base.categories.find((c) => c.id === a.categoryId) || {}).name || '—') : null,
      h('td', { class: 'num' }, `${a.score} / ${a.max}`), h('td', {}), h('td', {}, btn('Remove', () => { sim.added.splice(i, 1); rerender(); }, { kind: 'quiet' }))));
    const newName = h('input', { type: 'text', placeholder: 'Name', maxlength: 60, 'aria-label': 'Hypothetical assignment name' });
    const newScore = h('input', { type: 'number', step: 'any', min: 0, placeholder: 'Score', style: { width: '80px' }, 'aria-label': 'Hypothetical score' });
    const newMax = h('input', { type: 'number', step: 'any', min: 0.01, placeholder: 'Out of', style: { width: '80px' }, 'aria-label': 'Hypothetical maximum' });
    const newCat = base.model === 'weighted' ? h('select', { 'aria-label': 'Hypothetical category' }, base.categories.map((c) => h('option', { value: c.id }, c.name))) : null;
    const table = h('div', { class: 'card stack' }, h('h2', {}, 'Scores and what-ifs'),
      h('p', { class: 'small muted' }, 'Type a score in “What if” to see how it would change the grade. Nothing here changes Schoology or your real record.'),
      h('table', {}, h('thead', {}, h('tr', {}, h('th', {}, 'Assignment'), base.model === 'weighted' ? h('th', {}, 'Category') : null, h('th', { class: 'num' }, 'Score'), h('th', {}, 'What if'), h('th', {}, 'Leave out'))), h('tbody', {}, rows, added)),
      h('div', { class: 'row' }, newName, newScore, newMax, newCat, btn('Add hypothetical assignment', () => {
        const s = Number(newScore.value), m = Number(newMax.value);
        if (!newName.value.trim() || !Number.isFinite(s) || !(m > 0)) return;
        sim.added.push({ id: U.uid('h'), name: newName.value.trim().slice(0, 60), categoryId: newCat ? newCat.value : null, score: s, max: m, status: 'graded' }); rerender();
      })),
      // scenarios
      h('div', { class: 'row' }, btn('Reset what-ifs', () => { sim.changes = {}; sim.added = []; sim.removed = []; rerender(); }, { disabled: !dirty(sim) }),
        h('input', { type: 'text', placeholder: 'Scenario name', value: sim.name, maxlength: 60, 'aria-label': 'Scenario name', on: { change: (e) => { sim.name = e.target.value; } } }),
        btn('Save scenario', () => ctx.act.op('saveSim', { courseId: course.id, sim: { id: sim.id, name: sim.name || 'Scenario', ...scenarioOf(sim) } }), { disabled: !dirty(sim) })),
      (ctx.data.sims[course.id] || []).length ? h('ul', { class: 'list' }, ctx.data.sims[course.id].map((s) => h('li', {}, h('div', { class: 'grow' }, s.name), btn('Open', () => { ctx.ui.sim[course.id] = { id: s.id, name: s.name, changes: s.changes, added: s.added, removed: s.removed }; rerender(); }),
        btn('Delete', () => ctx.act.op('deleteSim', { courseId: course.id, id: s.id }), { kind: 'quiet' })))) : null);

    // ----- target
    const tgt = h('input', { type: 'number', step: 'any', min: 0, max: 200, value: ctx.ui.target || '', style: { width: '90px' }, 'aria-label': 'Target percent' });
    const tmax = h('input', { type: 'number', step: 'any', min: 0.01, value: ctx.ui.tmax || 100, style: { width: '90px' }, 'aria-label': 'Points possible' });
    const tcat = base.model === 'weighted' ? h('select', { 'aria-label': 'Category' }, base.categories.map((c) => h('option', { value: c.id }, c.name))) : null;
    const tout = h('div', { role: 'status', class: 'stack' });
    const calc = () => {
      ctx.ui.target = tgt.value; ctx.ui.tmax = tmax.value;
      const r = G.neededScore(base, Number(tgt.value), { max: Number(tmax.value), categoryId: tcat ? tcat.value : undefined });
      tout.replaceChildren(!r.ok ? h('p', { class: 'notice' }, r.reason) : r.alreadyThere ? h('p', {}, 'You are already at or above that target with the grades Schoology showed, even with a zero on the next one.')
        : r.achievable ? h('p', {}, `You would need ${r.needed.toFixed(1)} out of ${tmax.value} (${(r.needed / Number(tmax.value) * 100).toFixed(1)}%) on one more assignment${tcat ? ' in that category' : ''}.`)
        : h('p', { class: 'notice' }, `That target cannot be reached with one more assignment of ${tmax.value} points. The best it could give is ${pct(r.best)}.`),
        h('ul', { class: 'small muted' }, (r.assumptions || []).map((a) => h('li', {}, '• ' + a))));
    };
    const target = h('div', { class: 'card stack' }, h('h2', {}, 'What score do I need?'),
      h('div', { class: 'row' }, field('Target grade %', tgt), field('Next assignment is out of', tmax), tcat ? field('In category', tcat) : null, btn('Calculate', calc, { kind: 'primary' })), tout);

    return h('div', { class: 'stack' },
      h('div', { class: 'head' }, h('div', {}, h('h1', {}, 'Grades'), h('p', { class: 'muted small' }, 'Estimates built from scores Schoology showed. Your official grade is in Schoology.')),
        field('Course', h('select', { on: { change: (e) => ctx.act.go('grades', { courseId: e.target.value }) } }, courses.map((c) => h('option', { value: c.id, selected: c.id === course.id }, c.name))))),
      head, result.notes.length ? h('ul', { class: 'notice small' }, result.notes.map((n) => h('li', {}, n))) : null,
      !base.assignments.some((a) => a.score !== null) ? h('p', { class: 'notice info' }, 'No scores have been read for this course yet. Scores appear after you open the course’s assignments in Schoology or run a full refresh.') : null,
      setup, table, target, history(ctx, k, course));
  }

  /** Grade changes this device has seen, only when the student turned that on. Observed changes, nothing inferred. */
  function history(ctx, k, course) {
    const { h, btn } = k;
    if (!ctx.settings.features.gradeHistory) return h('p', { class: 'small muted' }, 'Grade history is off. You can turn it on in Settings to keep a private list of grade changes seen from now on.');
    const list = ctx.data.history.filter((e) => e.courseId === course.id).slice(-30).reverse();
    return h('div', { class: 'card stack' }, h('h2', {}, 'Grade changes seen on this device'),
      h('p', { class: 'small muted' }, 'Only changes noticed while you used Schoology are listed, so it can miss changes made between visits.'),
      list.length ? h('ul', { class: 'list' }, list.map((e) => h('li', {}, h('div', { class: 'grow' }, e.title, h('span', { class: 'small muted' }, ' ' + new Date(e.at).toLocaleDateString())), e.from ? `${e.from} → ${e.to}` : `first seen: ${e.to}`)))
        : h('p', { class: 'muted' }, 'No changes seen yet.'));
  }

  function gpa(ctx) {
    const k = make(ctx.doc); const { h, btn, field, empty, badge } = k;
    const rows = ctx.data.gpaCourses;
    const levels = { regular: 0, ...ctx.settings.gpa.levels };
    const save = (list) => ctx.act.op('setGpaCourses', { courses: list });
    const calc = P.calculate(rows, { levels });
    const byTerm = P.byTerm(rows, { levels });
    const fill = () => {
      const list = [...rows];
      for (const c of ctx.courseViews.filter((x) => !x.hidden)) {
        if (list.some((r) => r.courseId === c.id)) continue;
        const res = G.compute(root.NexusModel.gradeCourse(ctx, c.id));
        list.push({ id: U.uid('g'), courseId: c.id, name: c.name, letter: res.letter || '', credits: 1, level: 'regular', term: '', include: true, calculated: !!res.letter });
      }
      save(list);
    };
    const edit = (i, patch) => { const list = rows.map((r) => ({ ...r })); list[i] = { ...list[i], ...patch, calculated: false }; save(list); };
    const table = rows.length ? h('table', {}, h('thead', {}, h('tr', {}, h('th', {}, 'Include'), h('th', {}, 'Course'), h('th', {}, 'Grade'), h('th', {}, 'Credits'), h('th', {}, 'Level'), h('th', {}, 'Term'), h('th', {}))),
      h('tbody', {}, rows.map((r, i) => h('tr', {},
        h('td', {}, h('input', { type: 'checkbox', checked: r.include !== false, 'aria-label': 'Include ' + r.name, on: { change: (e) => edit(i, { include: e.target.checked }) } })),
        h('td', {}, h('input', { type: 'text', value: r.name || '', maxlength: 60, 'aria-label': 'Course name', on: { change: (e) => edit(i, { name: e.target.value }) } })),
        h('td', {}, h('select', { 'aria-label': 'Letter grade', on: { change: (e) => edit(i, { letter: e.target.value }) } }, h('option', { value: '' }, '—'), letterOptions().map((l) => h('option', { value: l, selected: r.letter === l }, l))), r.calculated ? badge('calculated') : null),
        h('td', {}, h('input', { type: 'number', min: 0, max: 20, step: 0.25, value: r.credits ?? 1, style: { width: '70px' }, 'aria-label': 'Credits', on: { change: (e) => edit(i, { credits: Number(e.target.value) }) } })),
        h('td', {}, h('select', { 'aria-label': 'Course level', on: { change: (e) => edit(i, { level: e.target.value }) } }, Object.keys(levels).map((l) => h('option', { value: l, selected: (r.level || 'regular') === l }, l)))),
        h('td', {}, h('input', { type: 'text', value: r.term || '', size: 6, maxlength: 20, placeholder: 'e.g. Fall', 'aria-label': 'Term', on: { change: (e) => edit(i, { term: e.target.value }) } })),
        h('td', {}, btn('Remove', () => save(rows.filter((_, j) => j !== i)), { kind: 'quiet' })))))) : empty('No courses yet. Add one by hand or fill in from your collected courses.');
    return h('div', { class: 'stack' },
      h('div', { class: 'head' }, h('div', {}, h('h1', {}, 'GPA calculator'), h('p', { class: 'muted small' }, 'A calculator for your own what-ifs. It is not your official GPA. Schools use different scales, so check the scale below against your school’s.'))),
      h('div', { class: 'row' }, h('div', { class: 'card' }, h('div', { class: 'small muted' }, 'Unweighted'), h('div', { class: 'big' }, calc.unweighted === null ? '—' : calc.unweighted.toFixed(2))),
        h('div', { class: 'card' }, h('div', { class: 'small muted' }, 'Weighted (levels add ' + Object.entries(levels).filter(([, v]) => v).map(([n, v]) => `${n} +${v}`).join(', ') + ')'), h('div', { class: 'big' }, calc.weighted === null ? '—' : calc.weighted.toFixed(2))),
        h('div', { class: 'card' }, h('div', { class: 'small muted' }, 'Counted'), h('div', { class: 'big' }, `${calc.counted} course${calc.counted === 1 ? '' : 's'}`))),
      h('p', { class: 'notice info small' }, 'Everything here is calculated by you or from estimated grades, so treat it as hypothetical. Level bonuses can be changed in Settings. The scale used: ' + P.STANDARD_SCALE.map((s) => `${s.letter} ${s.points}`).join(', ') + '.'),
      table, calc.skipped.length ? h('p', { class: 'small muted' }, 'Not counted: ' + calc.skipped.map((s) => `${s.name || 'course'} (${s.why})`).join(', ')) : null,
      byTerm.terms.length > 1 ? h('ul', { class: 'list card' }, byTerm.terms.map((t) => h('li', {}, h('div', { class: 'grow' }, t.term), `${t.unweighted === null ? '—' : t.unweighted.toFixed(2)} unweighted · ${t.weighted === null ? '—' : t.weighted.toFixed(2)} weighted`))) : null,
      h('div', { class: 'row' }, btn('Add course', () => save([...rows, { id: U.uid('g'), name: 'Course', letter: '', credits: 1, level: 'regular', term: '', include: true }])), btn('Fill from collected courses', fill, { title: 'Uses the calculated grade, which may differ from the official one' }),
        rows.length ? btn('Clear all', () => save([]), { kind: 'danger' }) : null));
  }

  root.NexusViewsGrades = { grades, gpa };
})(globalThis);
