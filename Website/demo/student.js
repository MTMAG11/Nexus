// An invented student at an invented school. Every name, title and score here is made up.
function demoStudent() {
  'use strict';
  const S = 'school.schoology.com|1', DAY = 864e5, p = (x) => String(x).padStart(2, '0'), at = (n) => new Date(Date.now() + n * DAY), iso = (n) => { const d = at(n); return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}`; };
  const C = [['101', 'AP Biology', '#2f7d5b', 'Room 214'], ['102', 'English 10', '#be123c', 'Room 108'], ['103', 'Algebra II', '#4338ca', 'Room 301'], ['104', 'World History', '#b45309', 'Room 220'], ['105', 'Studio Art', '#7c3aed', 'Art room'], ['106', 'Spanish III', '#0e7490', 'Room 131']];
  const name = Object.fromEntries(C.map(([id, n]) => [id, n])), items = {}; let k = 1000;
  // title, course, day from today, time, 1 handed in, kind
  for (const [title, c, d, time, handed, kind] of [
    ['Reading log 5', '102', -9, '23:59', 1], ['Osmosis lab report', '101', -8, '23:59', 1], ['Problem set 6', '103', -7, '08:15', 1], ['Value study', '105', -6, '15:00', 1], ['Trade routes map', '104', -5, '23:59', 1], ['Vocabulario 7', '106', -4, '09:15', 1],
    ['Exit ticket: enzymes', '101', -3, '23:59', 1], ['Poem annotations', '102', -2, '23:59', 1], ['Primary source notes', '104', -1, '23:59', 0],
    ['Cell structure lab', '101', 0, '23:59', 0], ['Problem set 7', '103', 0, '15:30', 1], ['Chapter 12 reading', '104', 0, '23:59', 0], ['Vocabulary quiz', '106', 1, '09:15', 0, 'assessment'], ['Essay draft', '102', 2, '23:59', 0], ['Problem set 8', '103', 3, '08:15', 0], ['Gallery critique', '105', 3, '15:00', 0, 'discussion'],
    ['Photosynthesis quiz', '101', 6, '10:10', 0, 'assessment'], ['Revolutions essay', '104', 8, '23:59', 0], ['Oral presentation', '106', 9, '09:15', 0], ['Unit 4 test', '103', 10, '08:15', 0, 'assessment'], ['Self-portrait', '105', 13, '15:00', 0], ['Book talk', '102', 14, '23:59', 0]]) {
    const id = String(++k); items[id] = { schoologyId: id, title, courseId: c, courseName: name[c], due: `${iso(school(d))}T${time}`, kind: kind || 'assignment', url: `https://school.schoology.com/assignment/${id}`, seenAt: Date.now() - 2 * DAY, checkedAt: Date.now() - 6e5, ...(handed ? { submission: 'submitted', submissionAt: at(Math.min(d, 0) - .2).getTime() } : {}) };
  }
  // Nothing is due on a weekend: those days move to the Monday after, past ones to the Friday before.
  function school(d) { const w = at(d).getDay(); return w === 6 ? d + (d < 0 ? -1 : 2) : w === 0 ? d + (d < 0 ? -2 : 1) : d; }
  const g = (percent, letter) => ({ percent, percentShown: percent === null ? '' : percent + '%', letter: letter || '' });
  const it = (title, score, max) => ({ id: title, title, score, max, letter: '', percentShown: '', exception: '', missing: false, pending: false, rubric: false });
  const term = (n, grade, ...cats) => [{ id: 'p' + n, name: 'Semester 1', grade, items: [], categories: cats.map(([cname, weight, percent, letter, ...l], i) => ({ id: 'c' + n + i, name: cname, weight, grade: g(percent, letter), items: l.map((x) => it(...x)) })) }];
  const report = [
    ['101', g(93.4, 'A'), term(1, g(93.4, 'A'), ['Tests', 60, 91, 'A-', ['Cell structure test', 46, 50], ['Enzymes test', 45, 50]], ['Labs', 40, 97, 'A', ['Microscope lab', 20, 20], ['Osmosis lab report', 18.8, 20]])],
    ['102', g(88.2, 'B+'), term(2, g(88.2, 'B+'), ['Essays', 50, 86, 'B', ['Personal narrative', 43, 50]], ['Reading', 50, 90.4, 'A-', ['Reading log 4', 9, 10], ['Reading log 5', 9.1, 10]])],
    ['103', g(84.5, 'B'), term(3, g(84.5, 'B'), ['Tests', 70, 81, 'B-', ['Unit 2 test', 78, 100], ['Unit 3 test', 84, 100]], ['Problem sets', 30, 92.7, 'A-', ['Problem set 5', 18, 20], ['Problem set 6', 19.1, 20]])],
    ['104', g(91, 'A-'), term(4, g(91, 'A-'), ['All work', 100, 91, 'A-', ['Silk Road map', 27, 30], ['Trade routes map', 28, 30]])],
    ['105', g(96, 'A'), term(5, g(96, 'A'), ['Studio', 100, 96, 'A', ['Value study', 24, 25], ['Still life', 48, 50]])],
    ['106', g(89.7, 'B+'), term(6, g(89.7, 'B+'), ['Quizzes', 100, 89.7, 'B+', ['Vocabulario 6', 17.5, 20], ['Vocabulario 7', 18.4, 20]])]];
  const seen = (c, l, pct, d) => ({ c, p: '', l, pct, at: Date.now() - d * DAY, src: 'schoology' }), gradeHistory = [];
  for (const [c, ...l] of [['101', ['B+', 88.5, 41], ['A-', 90.2, 30], ['A-', 91.8, 16], ['A', 93.4, 4]], ['102', ['B', 85, 38], ['B+', 87.4, 21], ['B+', 88.2, 6]], ['103', ['B+', 87.9, 40], ['B-', 82.1, 24], ['B', 84.5, 7]], ['104', ['A-', 90, 36], ['A-', 91, 5]], ['105', ['A', 96, 33]], ['106', ['B', 86, 35], ['B+', 89.7, 4]]]) for (const x of l) gradeHistory.push(seen(c, ...x));
  const data = { ...NexusStore.emptyData(), gradeHistory, courses: Object.fromEntries(C.map(([id, , color], i) => [id, { color, order: i }])), gpaConfig: { scaleConfirmed: true }, starred: { [String(1014)]: Date.now() },
    gradeChanges: [['106', 'Vocabulario 7', 'graded', '', '18.4 / 20', 2], ['104', 'Trade routes map', 'graded', '', '28 / 30', 1]].map(([c, n, t, from, to, d]) => ({ c, n, t, from, to, p: '', at: Date.now() - d * DAY })),
    tasks: { t1: { title: 'Print the permission slip', date: iso(1), time: '08:00', courseId: '', at: 1, doneAt: 0 }, t2: { title: 'Ask about the lamp for the lab', date: iso(0), time: '', courseId: '101', at: 2, doneAt: 0 }, t3: { title: 'Return library books', date: iso(0), time: '', courseId: '', at: 3, doneAt: Date.now() - 36e5 } } };
  const T = NexusTimetable, t = T.starter({ kind: 'fixedDaily', name: 'This year', start: iso(-90), end: iso(120), periods: 6, firstStart: 495, periodMinutes: 55 }), id = () => T.uuid();
  t.classes = C.map(([, n, colorHex, room]) => ({ id: id(), name: n, colorHex, room, teacher: '', notes: '' })); t.periods.forEach((x, i) => { x.classID = t.classes[i].id; });
  for (const y of t.templates) { y.blocks.forEach((b, i) => { b.startMinute = 495 + i * 60 + (i > 3 ? 35 : 0); b.endMinute = b.startMinute + 55; }); y.blocks.splice(4, 0, { id: id(), label: 'Lunch', kind: 'lunch', startMinute: 735, endMinute: 765 }); }
  t.exceptions = [{ id: id(), start: iso(20), end: iso(20), name: 'Teacher workday', kind: 'closed', rotation: 'pause', createdAt: 1 }]; t.createdAt = t.modifiedAt = 1;
  const ev = (title, start, end, category, more = {}) => { const i = NexusEvents.uuid(); return [i, { id: i, title, allDay: !start.includes('T'), start, end, category, notes: '', location: '', recurrence: null, skipped: [], createdAt: 1, modifiedAt: 1, deletedAt: null, ...more }]; };
  const events = Object.fromEntries([ev('Swim practice', iso(-14) + 'T16:00', iso(-14) + 'T17:30', 'activity', { recurrence: { frequency: 'weekly', interval: 1, weekdays: [at(0).getDay() + 1, at(2).getDay() + 1], weekStart: 1 }, location: 'Community pool' }), ev('Robotics meeting', iso(1) + 'T15:45', iso(1) + 'T17:00', 'activity'), ev('Dentist', iso(6) + 'T16:00', iso(6) + 'T16:45', 'appointment'), ev('Shift at the bookshop', iso(4) + 'T12:00', iso(4) + 'T16:00', 'work')]);
  // ?theme=… is one of Nexus's own; ?wear=… a theme from the community page, checked as an imported file is.
  const asked = new URLSearchParams(location.search), worn = (() => { try { const r = NexusThemes.importTheme(new TextDecoder().decode(Uint8Array.from(atob(asked.get('wear').replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0)))); return r.ok ? r.theme : null; } catch { return null; } })();
  const settings = NexusSettings.sanitize({ onboarded: true, mode: 'redesigned', customThemes: worn ? [worn] : [], themeId: worn ? worn.id : asked.get('theme') || 'hanami', design: NexusSettings.DESIGN, features: { gradeHistory: true }, grades: { display: 'original' } });
  return { courses: C.map(([i, n]) => ({ id: i, name: n, listed: true })), origin: 'https://school.schoology.com', items, 'nx:scope': S, 'nx:idHosts': { 'school.schoology.com': true }, lastSync: { at: Date.now() - 6e5, status: 'done', mode: 'quick' }, 'nx:settings': settings, ['nx:data:' + S]: NexusStore.sanitizeData(data),
    ['nx:grades:' + S]: { fetchedAt: Date.now() - 3e5, courses: report.map(([i, grade, periods]) => ({ id: i, title: name[i], grade, periods })) }, ['nx:cal:' + S]: { v: 1, events, timetables: { [t.id]: t }, prefs: { view: 'week' }, shared: { on: false, values: {} } } };
}
