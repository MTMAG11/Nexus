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
  const MAX = { courses: 60, periods: 16, categories: 60, items: 1500 };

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
    return {
      id: String(row.getAttribute('data-id') || ''), category: categoryKey, title: titleOf(row, 'Assignment|Assessment|Discussion|Grade Item'),
      assignmentId: assignment ? assignment[1] : '', score, max: score === null && max === null ? null : max,
      percent: grade.percent, percentShown: grade.percentShown, letter: grade.letter, rubric, exception,
      missing: !!row.querySelector('.missing'), pending: !!row.querySelector('.grade-pending-icon'),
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
    for (const row of rows) {
      const id = String(row.getAttribute('data-id') || ''), parent = String(row.getAttribute('data-parent-id') || '');
      const is = (c) => row.classList.contains(c);
      if (is('course-row')) {
        period = category = null; course = null;
        if (!ID.test(id) || counts.courses >= MAX.courses || byId.has(id)) { dropped++; continue; }
        course = { id, ...surroundings(row), grade: gradeOf(row), periods: [] };
        courses.push(course); byId.set(id, course); counts.courses++;
      } else if (is('period-row')) {
        period = category = null;
        if (!course || parent !== course.id || !ID.test(id) || course.periods.length >= MAX.periods || course.periods.some((p) => p.id === id)) { dropped++; continue; }
        period = { id, name: id === '0' ? '' : titleOf(row, 'Grading Period'), weight: weightOf(row), grade: gradeOf(row), categories: [], items: [] };
        course.periods.push(period); counts.periods++;
      } else if (is('category-row')) {
        category = null;
        if (!period || parent !== period.id || !ID.test(id) || period.categories.length >= MAX.categories) { dropped++; continue; }
        const key = `${course.id}:${period.id}:${id}`;
        category = { id, key, name: titleOf(row, 'Category'), weight: weightOf(row), grade: gradeOf(row), items: [] };
        period.categories.push(category); counts.categories++;
      } else if (is('item-row')) {
        if (!period || !ID.test(id) || counts.items >= MAX.items) { dropped++; continue; }
        const own = category && (parent === category.id || !parent) ? category : null;
        if (own) own.items.push(itemOf(row, own.id));
        else if (parent === period.id) period.items.push(itemOf(row, ''));
        else { dropped++; continue; }
        counts.items++;
      }
    }
    if (!courses.length) return { ok: false, why: 'unrecognised', courses: [], counts, dropped };
    // The "no grading period" placeholder is kept only when it really holds work.
    for (const c of courses) c.periods = c.periods.filter((p) => p.id !== '0' || p.items.length || p.categories.some((x) => x.items.length))
      .map((p) => (p.id === '0' ? { ...p, categories: p.categories.filter((x) => x.items.length) } : p));
    return { ok: true, why: '', courses, counts, dropped };
  }

  /**
   * Which of the courses Nexus knows each report course is. Only by identifier: the row's own id, or a course link
   * around it. Never by name. Returns { matched: { knownId: reportCourse }, unmatched: [reportCourse] }.
   */
  function match(report, knownIds) {
    const known = new Set((knownIds || []).map(String));
    const matched = {}, unmatched = [];
    for (const c of (report && report.courses) || []) {
      const id = known.has(c.id) ? c.id : known.has(c.linkId) ? c.linkId : '';
      if (id && !matched[id]) matched[id] = c; else unmatched.push(c);
    }
    return { matched, unmatched };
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

  /** Stored reports are read back through this, so a damaged record cannot reach the screens. */
  function restore(v) {
    if (!U.isObject(v) || !Array.isArray(v.courses)) return null;
    const okPeriod = (p) => U.isObject(p) && U.isObject(p.grade) && Array.isArray(p.categories) && Array.isArray(p.items) && p.categories.every((c) => U.isObject(c) && U.isObject(c.grade) && Array.isArray(c.items));
    return { fetchedAt: U.num(v.fetchedAt, 0), courses: v.courses.filter((c) => U.isObject(c) && ID.test(String(c.id)) && U.isObject(c.grade) && Array.isArray(c.periods) && c.periods.every(okPeriod)) };
  }

  root.NexusReport = { PATH: '/grades/grades', parse, match, restore, fromCategories, hasGrade, NAMED };
})(globalThis);
