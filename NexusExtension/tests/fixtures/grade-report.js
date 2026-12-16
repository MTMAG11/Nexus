// Invented data in the SHAPE of Schoology's /grades/grades page (class names, data-id / data-parent-id, column
// cells), as observed on one account. No real names, identifiers or grades. Cases marked "assumed" were not observed.
(function (root) {
  const cell = (cls, html) => `<td class="${cls}">${html}</td>`;
  const row = (kind, id, parent, title, grade, extra = '') => `<tr class="report-row ${kind}-row ${extra}" data-id="${id}" data-parent-id="${parent}">${cell('title-column', title)}${cell('grade-column', grade)}${cell('comment-column', 'private comment text')}</tr>`;
  const title = (name, type, weight) => `<div class="td-content-wrapper"><span class="title">${name}</span> <span class="visually-hidden">${type}</span>${weight === undefined ? '' : ` <span class="percentage-contrib">(${weight}%)</span>`}</div>`;
  const numeric = (p) => `<span class="awarded-grade"><span class="numeric-grade primary-grade"><span class="rounded-grade">${p}%</span></span></span>`;
  const letter = (l) => `<span class="awarded-grade"><span class="alpha-grade primary-grade">${l}</span></span>`;
  const both = (p, l) => `<span class="awarded-grade"><span class="alpha-grade primary-grade">${l}</span> <span class="numeric-grade">(${p}%)</span></span>`;
  const none = '<span class="no-grade">&mdash;</span>';
  const points = (s, m) => `<span class="awarded-grade"><span class="rounded-grade">${s}</span></span><span class="max-grade"> / ${m}</span>`;
  const link = (id, name) => `<a href="/assignment/${id}">${name}</a> <span class="visually-hidden">Assignment</span>`;

  function course(c) {
    const out = [row('course', c.id, '', 'Course Grade', c.grade, 'has-children')];
    for (const p of c.periods) {
      out.push(row('period', p.id, c.id, title(p.name, 'Grading Period', p.weight), p.grade, p.hidden ? 'hidden' : ''));
      for (const k of p.categories) {
        const cid = `${p.id}-${k.id}`;
        out.push(row('category', cid, p.id, title(k.name, 'Category', k.weight), k.grade));
        for (const i of k.items) out.push(row('item', i.id, cid, i.link === false ? `<span class="title">${i.name}</span>` : link(i.id, i.name), i.grade, 'hidden'));
      }
    }
    return `<div class="gradebook-course"><div class="gradebook-course-title"><a href="/course/${c.linkId || c.id}">${c.title}</a></div><div class="gradebook-course-grades"><table><tbody>${out.join('')}</tbody></table></div></div>`;
  }

  const empty = { id: '0', name: '(no grading period)', weight: 0, grade: none, categories: [] };
  const item = (id, name, grade) => ({ id, name, grade });
  const courses = [
    { id: '7100', title: 'World History: Section 1', grade: numeric('95.39'), periods: [
      { id: '900', name: 'S1 26-27', weight: 100, grade: numeric('95.39'), categories: [
        { id: '1', name: 'Homework', weight: 20, grade: numeric('100'), items: [item('8001', 'Map work', points(10, 10))] },
        { id: '2', name: 'Tests', weight: 50, grade: numeric('100'), items: [item('8002', 'Unit test', points(50, 50))] },
        { id: '3', name: 'Quizzes', weight: 30, grade: numeric('84.62'), items: [item('8003', 'Quiz 1', points(33, 39)), item('8004', 'Quiz 2', none)] },
        { id: '4', name: 'Final Exam', weight: 0, grade: none, items: [] } ] },
      { ...empty } ] },
    { id: '7200', title: 'English 10: Section 4', grade: letter('B+'), periods: [
      { id: '900', name: 'S1 26-27', weight: 100, grade: letter('B+'), categories: [
        { id: '5', name: 'Daily Work', weight: 10, grade: letter('A'), items: [item('8101', 'Journal', letter('A'))] },
        { id: '6', name: 'Minor', weight: 30, grade: letter('B'), items: [item('8102', 'Essay draft', `<span class="exception-grade-wrapper">Exempt</span>`)] },
        { id: '7', name: 'Major', weight: 60, grade: none, items: [item('8103', 'Essay', '<span class="grade-pending-icon"></span>'), item('8104', 'Outline', '<span class="missing">Missing</span><span class="max-grade"> / 20</span>')] } ] },
      { ...empty, categories: [{ id: '5', name: 'Daily Work', weight: 10, grade: none, items: [item('8105', 'Summer reading', points(5, 5))] }] } ] },
    { id: '7300', title: 'Chemistry', grade: both('90', 'A-'), periods: [{ id: '900', name: 'S1 26-27', weight: 100, grade: both('90', 'A-'), categories: [] }] },
  ];

  const page = (list = courses, userId = '') => `<div id="header">${userId ? `<a href="/user/${userId}/info">Account</a>` : ''}</div><div id="main"><div class="gradebook-container">${list.map(course).join('')}</div></div>`;
  root.GradeReportFixture = { courses, page, parts: { row, numeric, letter, both, none, points } };
})(globalThis);
