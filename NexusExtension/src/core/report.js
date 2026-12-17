// Reads Schoology's own grade report (/grades/grades). Pure: it is given a parsed document and returns plain data.
//
// What it relies on was observed on one real account (see docs/gradebook-evidence.md): rows are
// tr.report-row with a course-row, period-row, category-row or item-row class, data-id and data-parent-id, in order.
// Grading period ids repeat in every course (and "0" means no period), so nothing is keyed by an id alone: a row
// belongs to the course it follows, and a row whose parent does not agree with that context is left out, not guessed.
// Comments, rubric details and anything about other people are not read.
(function (root) {
  'use strict';
  const U = root.NexusUtil;
  const ID = /^[\w-]{1,40}$/;
  const LETTER = /^[A-Za-z]{1,2}[+-]?$/;
  const MAX = { courses: 60, periods: 16, categories: 60, items: 5000 };

  const clean = (t) => String(t || '').replace(/\s+/g, ' ').trim();
  const textOf = (el) => (el ? clean(el.textContent) : '');
  const percentIn = (t) => { const m = /(-?\d{1,3}(?:\.\d+)?)\s*%/.exec(t || ''); return m ? parseFloat(m[1]) : null; };
  const numberIn = (t) => { const m = /-?\d+(?:\.\d+)?/.exec(t || ''); return m ? parseFloat(m[0]) : null; };

  /** The grade a row shows: { percent, percentShown, letter }. Nothing is converted from one form to the other. */
  function gradeOf(row) {
    const cell = row.querySelector('.grade-column');
    const out = { percent: null, percentShown: '', letter: '' };
    if (!cell) return out;
    for (const el of cell.querySelectorAll('.alpha-grade')) { const t = textOf(el); if (LETTER.test(t)) { out.letter = t.toUpperCase(); break; } }
    for (const sel of ['.numeric-grade', '.rounded-grade', '.course-grade-text', '.awarded-grade']) {
      const el = cell.querySelector(sel);
      if (!el || el.closest('.max-grade')) continue;
      const m = /(-?\d{1,3}(?:\.\d+)?)\s*%/.exec(textOf(el));
      if (m) { out.percent = parseFloat(m[1]); out.percentShown = m[1] + '%'; break; }
    }
    if (!out.letter && out.percent === null) { const t = textOf(cell.querySelector('.awarded-grade')); if (LETTER.test(t)) out.letter = t.toUpperCase(); }
    return out;
  }

  /** The words of the title column without the weight, hidden helper text or the row's type label. */
  function titleOf(row, type) {
    const cell = row.querySelector('.title-column');
    if (!cell) return '';
    const link = cell.querySelector('a[href]');
    let text = link ? textOf(link) : '';
    if (!text) {
      const copy = cell.cloneNode(true);
      for (const el of copy.querySelectorAll('.percentage-contrib, .visually-hidden, .element-invisible, button, script, style')) el.remove();
      const named = copy.querySelector('.title');
      text = textOf(named || copy);
    }
    return text.replace(/\(\s*\d+(?:\.\d+)?\s*%\s*\)\s*$/, '').replace(new RegExp('\\s*(?:' + type + ')\\s*$', 'i'), '').trim().slice(0, 200);
  }
  const weightOf = (row) => { const el = row.querySelector('.percentage-contrib'); return el ? percentIn(textOf(el)) : null; };

  function itemOf(row, categoryKey) {
    const cell = row.querySelector('.grade-column') || row;
    const link = row.querySelector('.title-column a[href]');
    const href = link ? link.getAttribute('href') || '' : '';
    const assignment = /\/assignments?\/(\d{1,20})(?:\/|$|\?)/.exec(href);
    const grade = gradeOf(row);
    const rubric = !!cell.querySelector('.rubric-grade-value, .rubric-fake-grade-disp, .grade-item, .s-grades-rubric-grading-launch-btn');
    const exception = textOf(cell.querySelector('.exception-grade-wrapper')).slice(0, 40);
    let score = null, max = null;
    const maxEl = cell.querySelector('.max-grade');
    if (maxEl) max = numberIn(textOf(maxEl));
    const scoreEl = cell.querySelector('.rounded-grade');
    // "points out of points" is only read from the plain form. Rubric levels and letters are never turned into points.
    if (!rubric && !exception && !grade.letter && scoreEl && max !== null && grade.percent === null) {
      const t = textOf(scoreEl);
      if (/^-?\d+(?:\.\d+)?$/.test(t)) score = parseFloat(t);
    }
    const exempt = !!cell.querySelector('.exception-icon.excused') || /\b(exempt|excused)\b/i.test(exception);
    const pending = !!row.querySelector('.grade-pending-icon');
    // A grade is only a grade when a value is there: a dash, an empty box or the maximum alone is none. Zero is one.
    const label = textOf(cell.querySelector('.alpha-grade'));
    const scale = /[A-Za-z0-9]/.test(label) && !/incomplete|missing/i.test(label);
    const rubricValue = /[A-Za-z0-9]/.test(textOf(cell.querySelector('.rubric-grade-value')));
    const plain = scoreEl && /^-?\d+(?:\.\d+)?\s*%?$/.test(textOf(scoreEl));
    const graded = !exempt && (score !== null || grade.percent !== null || !!grade.letter || scale || rubricValue || !!plain);
    return {
      exempt, graded,
      id: String(row.getAttribute('data-id') || ''), category: categoryKey, title: titleOf(row, 'Assignment|Assessment|Discussion|Grade Item'),
      assignmentId: assignment ? assignment[1] : '', key: materialKey(href), score, max: score === null && max === null ? null : max,
      percent: grade.percent, percentShown: grade.percentShown, letter: grade.letter, rubric, exception,
      missing: !!row.querySelector('.missing'), pending,
    };
  }

  /**
   * The nearest block around one course row that holds no other course row: its heading and course link identify the
   * course when the row's own id is not one Nexus already knows.
   */
  function surroundings(row) {
    let el = row.parentElement;
    let best = { linkId: '', title: '' };
    for (let i = 0; el && i < 8; i++, el = el.parentElement) {
      if (el.querySelectorAll('tr.course-row').length > 1) break;
      const link = [...el.querySelectorAll('a[href*="/course/"]')].find((a) => /\/course\/\d+\/?($|\?)/.test(a.getAttribute('href') || ''));
      if (link && !best.linkId) best.linkId = /\/course\/(\d+)/.exec(link.getAttribute('href'))[1];
      if (!best.title) {
        const heading = [...el.children].find((c) => c !== row && /title|heading/i.test(c.className || '') && !c.matches('table, tbody, tr'))
          || el.querySelector(':scope > h2, :scope > h3, :scope > h4, :scope > a[href*="/course/"]');
        if (heading) best.title = textOf(heading).slice(0, 200);
      }
      if (best.linkId && best.title) break;
    }
    return best;
  }

  /** The course's own heading in Schoology's markup: the control that opens its rows (href="#"), without hidden labels. */
  function headingOf(row) {
    const box = row.closest('.s-grades-course-item');
    const control = box && [...box.querySelectorAll('a[href="#"]')].find((a) => !a.closest('table'));
    if (!control) return '';
    const copy = control.cloneNode(true);
    for (const el of copy.querySelectorAll('.visually-hidden, .element-invisible, .awarded-grade, .grade, button, script, style')) el.remove();
    return textOf(copy).slice(0, 200);
  }

  /**
   * { ok, why, courses: [{ id, linkId, title, grade, periods: [{ id, name, weight, grade, categories: [{ id, key, name,
   * weight, grade, items }] , items }] }], counts, dropped }
   * why: 'login' | 'unrecognised' when not ok. An unrecognised or signed-out page never becomes an empty report.
   */
  function parse(doc) {
    const counts = { courses: 0, periods: 0, categories: 0, items: 0 };
    if (!doc || !doc.querySelector) return { ok: false, why: 'unrecognised', courses: [], counts, dropped: 0 };
    if (doc.querySelector('input[type="password"]')) return { ok: false, why: 'login', courses: [], counts, dropped: 0 };
    const rows = doc.querySelectorAll('tr.report-row');
    if (!rows.length) return { ok: false, why: 'unrecognised', courses: [], counts, dropped: 0 };
    const courses = [];
    const byId = new Map();
    let course = null, period = null, category = null, dropped = 0;
    // Why rows were left out, so a short report is never a silent one: { course, period, category, item, limit }.
    const why = {};
    const skip = (reason) => { dropped++; why[reason] = (why[reason] || 0) + 1; };
    for (const row of rows) {
      const id = String(row.getAttribute('data-id') || ''), parent = String(row.getAttribute('data-parent-id') || '');
      const is = (c) => row.classList.contains(c);
      if (is('course-row')) {
        period = category = null; course = null;
        if (!ID.test(id) || counts.courses >= MAX.courses || byId.has(id)) { skip(counts.courses >= MAX.courses ? 'limit' : 'course'); continue; }
        const around = surroundings(row);
        course = { id, linkId: around.linkId, title: headingOf(row) || around.title, grade: gradeOf(row), periods: [] };
        courses.push(course); byId.set(id, course); counts.courses++;
      } else if (is('period-row')) {
        period = category = null;
        if (!course || parent !== course.id || !ID.test(id) || course.periods.length >= MAX.periods || course.periods.some((p) => p.id === id)) { skip(course && course.periods.length >= MAX.periods ? 'limit' : 'period'); continue; }
        period = { id, name: id === '0' ? '' : titleOf(row, 'Grading Period'), weight: weightOf(row), grade: gradeOf(row), categories: [], items: [] };
        course.periods.push(period); counts.periods++;
      } else if (is('category-row')) {
        category = null;
        if (!period || parent !== period.id || !ID.test(id) || period.categories.length >= MAX.categories) { skip(period && period.categories.length >= MAX.categories ? 'limit' : 'category'); continue; }
        const key = `${course.id}:${period.id}:${id}`;
        category = { id, key, name: titleOf(row, 'Category'), weight: weightOf(row), grade: gradeOf(row), items: [] };
        period.categories.push(category); counts.categories++;
      } else if (is('item-row')) {
        if (!period || !ID.test(id) || counts.items >= MAX.items) { skip(counts.items >= MAX.items ? 'limit' : 'item'); continue; }
        const own = category && (parent === category.id || !parent) ? category : null;
        if (own) own.items.push(itemOf(row, own.id));
        else if (parent === period.id) period.items.push(itemOf(row, ''));
        else { skip('item'); continue; }
        counts.items++;
      }
    }
    if (!courses.length) return { ok: false, why: 'unrecognised', courses: [], counts, dropped, droppedBy: why };
    // The "no grading period" placeholder is kept only when it really holds work.
    for (const c of courses) c.periods = c.periods.filter((p) => p.id !== '0' || p.items.length || p.categories.some((x) => x.items.length))
      .map((p) => (p.id === '0' ? { ...p, categories: p.categories.filter((x) => x.items.length) } : p));
    return { ok: true, why: '', courses, counts, dropped, droppedBy: why };
  }

  // ---------- which course each report course is
  // Schoology's report often uses a different number for a course than the course list does (observed: the same for two
  // of seven courses). Numbers are only ever compared for equality, never for closeness or position.
  const METHODS = ['user', 'title', 'assessments', 'saved'];
  const STRENGTH = { direct: 4, user: 3, title: 2, assessments: 2, saved: 1 };
  /** Names compared whole: spacing, case and colon spacing are ignored, every other character counts. */
  const heading = (t) => clean(String(t || '').normalize('NFKC')).replace(/\s*:\s*/g, ': ').toLowerCase().slice(0, 300);
  const headingsOf = (title) => { const h = heading(title); return h.endsWith(' course') ? [h, h.slice(0, -7).trim()] : [h]; };
  /** A graded thing's identity: assignments and assessments share one numbering here, discussions have their own. */
  function materialKey(href) {
    const work = /\/(?:assignments?|assessments?)\/(\d{1,20})(?:\/|$|\?)/.exec(href || '');
    if (work) return 'a:' + work[1];
    const talk = /\/discussion\/view\/(\d{1,20})(?:\/|$|\?)/.exec(href || '');
    return talk ? 'd:' + talk[1] : '';
  }

  /** Material key -> the known courses that list it. */
  function ownersOf(items, known) {
    const owners = new Map();
    for (const i of items || []) {
      const course = String((i && i.courseId) || '');
      const key = materialKey(i && i.url) || (i && /^\d+$/.test(i.schoologyId || '') ? (i.kind === 'discussion' ? 'd:' : 'a:') + i.schoologyId : '');
      if (!key || !known.has(course)) continue;
      if (!owners.has(key)) owners.set(key, new Set());
      owners.get(key).add(course);
    }
    return owners;
  }

  /** How many different assessments of this report course each known course lists. One that two courses list says nothing. */
  function votesFor(rc, owners) {
    const keys = new Set();
    for (const p of rc.periods || []) for (const i of [...p.items, ...p.categories.flatMap((c) => c.items)]) { const k = i.key || (i.assignmentId ? 'a:' + i.assignmentId : ''); if (k) keys.add(k); }
    const votes = new Map();
    for (const k of keys) { const set = owners.get(k); if (set && set.size === 1) { const [id] = set; votes.set(id, (votes.get(id) || 0) + 1); } }
    return votes;
  }

  /** The one course this report course points to, with the reason, or why none can be named. */
  function claim(rc, ctx) {
    const { courses, byId, owners, links } = ctx;
    const names = headingsOf(rc.title);
    const votes = votesFor(rc, owners);
    const count = (id) => votes.get(id) || 0;
    // Two or more different assessments somewhere else, at least as many as here, is evidence against a course.
    const disputed = (id) => [...votes].some(([other, n]) => other !== id && n >= 2 && n >= count(id));
    // Stronger than a matching number or a remembered choice: clearly more shared work points somewhere else.
    const outweighed = (id) => [...votes].some(([other, n]) => other !== id && n >= 2 && n > count(id));
    const same = courses.filter((c) => c.name && c.section && names.includes(heading(c.name + ': ' + c.section))).map((c) => c.id);
    const meta = same.length === 1 ? same[0] : '';
    const out = (id, method) => ({ id, method, n: count(id), meta, heading: names[0] });
    const no = (why) => ({ id: '', method: '', why, meta, heading: names[0] });

    const direct = byId.has(rc.id) ? rc.id : byId.has(rc.linkId) ? rc.linkId : '';
    const sound = direct && !outweighed(direct);
    if (sound) return out(direct, 'direct');

    const saved = links[rc.id];
    const still = !!saved && byId.has(saved.c) && names.includes(saved.h);
    // Your own choice stands until the course, its heading, or what the course list says about it changes.
    if (still && saved.m === 'user' && (!meta || meta === saved.c || meta === saved.meta)) return outweighed(saved.c) ? no('conflict') : out(saved.c, 'user');
    if (direct) return no('conflict');

    if (meta) return disputed(meta) ? no('conflict') : out(meta, 'title');
    const ranked = [...votes].sort((a, b) => b[1] - a[1]);
    if (ranked.length === 1 && ranked[0][1] >= 2 && (!same.length || same.includes(ranked[0][0]))) return out(ranked[0][0], 'assessments');
    if (ranked.length > 1 && ranked[0][1] >= 2) return no('conflict');
    if (still && saved.m !== 'user' && !disputed(saved.c) && (!same.length || same.includes(saved.c))) return out(saved.c, 'saved');
    return no(same.length > 1 ? 'ambiguous' : 'none');
  }

  /**
   * Which of the courses Nexus knows each report course is.
   * known: { courses: [{ id, name, section }] (Schoology's own names, never yours), items: collected work, links: saved }.
   * Returns { matched: { knownId: reportCourse }, how: { knownId: claim }, unmatched: [reportCourse + why], stats }.
   * Two report courses with equally good claims to one course both stay unlinked.
   */
  function match(report, known) {
    const courses = ((known && known.courses) || []).filter((c) => c && c.id).map((c) => ({ id: String(c.id), name: c.name || '', section: c.section || '' }));
    const byId = new Set(courses.map((c) => c.id));
    const ctx = { courses, byId, owners: ownersOf(known && known.items, byId), links: (known && known.links) || {} };
    const list = (report && report.courses) || [];
    const claims = list.map((rc) => claim(rc, ctx));
    const best = new Map();
    for (const c of claims) {
      if (!c.id) continue;
      const top = best.get(c.id);
      if (!top || STRENGTH[c.method] > top.s) best.set(c.id, { s: STRENGTH[c.method], n: 1 });
      else if (STRENGTH[c.method] === top.s) top.n++;
    }
    const matched = {}, how = {}, unmatched = [];
    const stats = { courses: list.length, direct: 0, user: 0, title: 0, assessments: 0, saved: 0, unresolved: 0, conflicting: 0 };
    list.forEach((rc, i) => {
      const c = claims[i];
      const top = c.id ? best.get(c.id) : null;
      if (top && STRENGTH[c.method] === top.s && top.n === 1) { matched[c.id] = rc; how[c.id] = { ...c, reportId: rc.id }; stats[c.method]++; return; }
      const why = c.id ? 'duplicate' : c.why;
      unmatched.push({ ...rc, why, heading: c.heading, meta: c.meta });
      stats.unresolved++; if (why === 'conflict' || why === 'duplicate') stats.conflicting++;
    });
    return { matched, how, unmatched, stats };
  }

  /**
   * What to remember after a match, or null when nothing changed. A course missing from today's report keeps its link;
   * one that is in the report but could no longer be matched loses it.
   */
  function linksAfter(report, result, saved, at) {
    const before = saved || {};
    const next = { ...before };
    // A link you made is yours to remove; one that is contradicted for now is only not used.
    for (const c of result.unmatched) if (!next[c.id] || next[c.id].m !== 'user') delete next[c.id];
    for (const [courseId, c] of Object.entries(result.how)) {
      if (c.method === 'direct' || c.method === 'saved') continue;
      const old = before[c.reportId];
      if (old && old.c === courseId && old.h === c.heading && old.m === c.method && old.n === c.n) continue;
      next[c.reportId] = old && old.c === courseId && c.method === 'user' ? { ...old, n: c.n } : { c: courseId, m: c.method, h: c.heading, n: c.n, meta: c.meta, from: report.fetchedAt || at, at };
    }
    return JSON.stringify(next) === JSON.stringify(before) ? null : next;
  }

  /**
   * Every graded row Schoology's report lists, flat and in report order, each marked as RECORDED (read from the report as
   * shown, never calculated or reconstructed). The base for later history and insight work: it adds no number of its own.
   * Returns [{ courseId, courseTitle, periodId, periodName, categoryId, categoryName, categoryWeight, itemId, key, title,
   *            score, max, percent, letter, graded, exempt, missing, recorded: true }].
   */
  function rowsOf(report) {
    const out = [];
    for (const c of (report && report.courses) || []) for (const p of c.periods || []) {
      const lists = [{ cat: null, items: p.items || [] }, ...(p.categories || []).map((cat) => ({ cat, items: cat.items || [] }))];
      for (const { cat, items } of lists) for (const i of items) out.push({
        courseId: c.id, courseTitle: c.title, periodId: p.id, periodName: p.name, categoryId: cat ? cat.id : '', categoryName: cat ? cat.name : '', categoryWeight: cat ? cat.weight : null,
        itemId: i.id, key: i.key || (i.assignmentId ? 'a:' + i.assignmentId : ''), title: i.title, score: i.score, max: i.max, percent: i.percent, letter: i.letter,
        graded: !!i.graded, exempt: !!i.exempt, missing: !!i.missing, recorded: true });
    }
    return out;
  }

  const hasGrade = (g) => !!g && (!!g.letter || typeof g.percent === 'number');
  const NAMED = (p) => p.id !== '0';

  /**
   * The category-weighted arithmetic of one period, from category percentages. An ESTIMATE: how a school treats empty
   * categories, rounding or dropped work is not in the report. Categories without a percentage are left out, never zero.
   * overrides: { categoryId: percent }.
   */
  function fromCategories(period, overrides) {
    let sum = 0, weight = 0; const used = [], left = [];
    for (const c of (period && period.categories) || []) {
      const p = overrides && typeof overrides[c.id] === 'number' ? overrides[c.id] : c.grade.percent;
      if (typeof c.weight !== 'number' || !(c.weight > 0)) continue;
      if (typeof p !== 'number') { left.push(c.name); continue; }
      sum += p * c.weight; weight += c.weight; used.push(c.id);
    }
    return { percent: weight ? Math.round((sum / weight) * 1000) / 1000 : null, used, left, weight };
  }

  const okPeriodShape = (p) => U.isObject(p) && U.isObject(p.grade) && Array.isArray(p.categories) && Array.isArray(p.items) && p.categories.every((c) => U.isObject(c) && U.isObject(c.grade) && Array.isArray(c.items));
  const okCourseShape = (c) => U.isObject(c) && ID.test(String(c.id)) && U.isObject(c.grade) && Array.isArray(c.periods) && c.periods.every(okPeriodShape);
  const EARLIER_MAX = 120;

  /**
   * Schoology's report shows what it shows today: a course or grading period that rolls off the page (a new school year, a
   * closed term) would vanish from a plain replacement, taking its recorded rows with it. This keeps them. A course in the
   * previous reading that is not in the new one, and a grading period of a course that is in both but is not on the page
   * any more, are kept whole as `earlier`, stamped with when they were last on the page. Nothing in the live report is
   * altered, so calculations and matching never see kept rows; they are shown as earlier, read-only records.
   * before: the stored report ({ courses, earlier, fetchedAt }) or null. courses: the new reading. at: when it was read.
   */
  function retain(before, courses, at) {
    if (!before) return [];
    const now = new Map((courses || []).map((c) => [c.id, c]));
    const out = [];
    const keep = (c) => { const rest = { ...c }; delete rest.earlierWhy; return rest; };
    for (const c of before.courses || []) {
      const live = now.get(c.id);
      if (!live) { out.push({ ...keep(c), lastSeen: before.fetchedAt || at, why: 'course' }); continue; }
      const here = new Set(live.periods.map((p) => p.id));
      const gone = (c.periods || []).filter((p) => !here.has(p.id) && (p.items.length || p.categories.some((x) => x.items.length)));
      if (gone.length) out.push({ id: c.id, linkId: c.linkId, title: c.title, grade: c.grade, periods: gone, lastSeen: before.fetchedAt || at, why: 'period' });
    }
    // What was already kept stays kept, unless the page shows that course/period again (then the live copy is the record).
    for (const e of before.earlier || []) {
      const live = now.get(e.id);
      const periods = live ? e.periods.filter((p) => !live.periods.some((q) => q.id === p.id)) : e.periods;
      if (periods.length) out.push({ ...e, periods });
    }
    // The same course and period kept twice (kept earlier, then rolled off again) is one record, the newer.
    const seen = new Set(), unique = [];
    for (const e of out.reverse()) {
      const periods = e.periods.filter((p) => { const k = e.id + '/' + p.id + '/' + (e.why === 'course' ? 'c' : 'p'); if (seen.has(k)) return false; seen.add(k); return true; });
      if (periods.length) unique.push({ ...e, periods });
    }
    return unique.reverse().slice(-EARLIER_MAX);
  }

  /** Two lists of kept courses/periods combined, each course-and-period once (the first list wins). */
  function mergeEarlier(first, second) {
    const seen = new Set(), out = [];
    for (const e of [...(first || []), ...(second || [])]) {
      const periods = (e.periods || []).filter((p) => { const k = e.id + '/' + p.id + '/' + e.why; if (seen.has(k)) return false; seen.add(k); return true; });
      if (periods.length) out.push({ ...e, periods });
    }
    return out.slice(-EARLIER_MAX);
  }

  /** Stored reports are read back through this, so a damaged record cannot reach the screens. */
  function restore(v) {
    if (!U.isObject(v) || !Array.isArray(v.courses)) return null;
    const earlier = (Array.isArray(v.earlier) ? v.earlier : []).filter((c) => okCourseShape(c)).slice(-EARLIER_MAX)
      .map((c) => ({ ...c, lastSeen: U.num(c.lastSeen, 0), why: c.why === 'period' ? 'period' : 'course' }));
    return { fetchedAt: U.num(v.fetchedAt, 0), courses: v.courses.filter(okCourseShape), earlier };
  }

  root.NexusReport = { PATH: '/grades/grades', METHODS, parse, match, linksAfter, heading, materialKey, restore, retain, mergeEarlier, fromCategories, hasGrade, NAMED, rowsOf };
})(globalThis);
