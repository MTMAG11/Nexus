// Turns the collected Schoology items into what the screens show, and keeps four different things apart:
//   official submission (Schoology says handed in / late), the grade Schoology showed, whether Schoology listed it as
//   overdue, and "done" as the student marked it locally. A local tick is never shown as a submission.
(function (root) {
  'use strict';
  const G = () => root.NexusGrades;

  const PALETTE = ['#4f46e5', '#0e7490', '#15803d', '#b45309', '#be123c', '#7c3aed', '#0369a1', '#a16207', '#9d174d', '#047857'];
  const hashOf = (s) => { let h = 0; for (const ch of String(s)) h = (h * 31 + ch.charCodeAt(0)) >>> 0; return h; };
  const defaultColor = (courseId) => PALETTE[hashOf(courseId) % PALETTE.length];

  /** The school's own wording of the deadline, as a sortable "YYYY-MM-DD[THH:MM]" string, or ''. */
  const dueOf = (i) => i.dueLocal || i.due || '';

  /** Splits a deadline string into a date and (optional) time without any time-zone conversion. */
  function parseDue(text) {
    const m = /^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}))?/.exec(text || '');
    if (!m) return null;
    return { date: `${m[1]}-${m[2]}-${m[3]}`, time: m[4] ? `${m[4]}:${m[5]}` : null, key: `${m[1]}-${m[2]}-${m[3]}T${m[4] || '23'}:${m[5] || '59'}` };
  }
  const pad = (n) => String(n).padStart(2, '0');
  /** The current moment in the same wall-clock form as a deadline. */
  const nowKey = (now) => { const d = new Date(now); return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`; };
  const todayDate = (now) => nowKey(now).slice(0, 10);

  /** Course display data: Schoology's name stays; the nickname, colour and icon are only ever local. */
  function courseView(course, local) {
    const l = local || {};
    return { id: course.id, original: course.name, name: (l.nickname || '').trim() || course.name, nickname: l.nickname || '', color: l.color || defaultColor(course.id),
      icon: l.icon || '', pinned: !!l.pinned, hidden: !!l.hidden, order: Number.isFinite(l.order) ? l.order : null, section: course.section || '', code: course.code || '' };
  }

  function courseList(courses, localCourses) {
    const views = (courses || []).filter((c) => c.listed !== false).map((c) => courseView(c, (localCourses || {})[c.id]));
    return views.sort((a, b) => (b.pinned - a.pinned) || ((a.order ?? 1e9) - (b.order ?? 1e9)) || a.name.localeCompare(b.name));
  }

  /** One row per assignment. `data` is the per-account local data; `courses` the course list. */
  function rows(items, courses, data, now) {
    const d = data || { completed: {} };
    const byId = new Map((courseList(courses, d.courses) || []).map((c) => [c.id, c]));
    const out = [];
    for (const i of Object.values(items || {})) {
      const due = parseDue(dueOf(i));
      const course = byId.get(i.courseId) || (i.courseName ? { id: i.courseId || '', name: i.courseName, original: i.courseName, color: defaultColor(i.courseId || i.courseName), hidden: false } : null);
      const score = G().parseScore(i.grade);
      out.push({
        key: 'a:' + i.schoologyId, id: i.schoologyId, title: i.title || '(untitled)', kind: i.kind || 'assignment',
        courseId: i.courseId || '', courseName: course ? course.name : '', courseColor: course ? course.color : '#64748b', courseHidden: !!(course && course.hidden),
        due, dueText: i.dueText || '', description: i.description || '', url: i.url || '', resources: i.resources || [], folder: i.folder || [],
        category: i.category || '', period: i.period || '',
        submission: i.submission || '',            // official: 'submitted' | 'late' | ''
        grade: i.grade || '', score,               // as Schoology showed it
        officialOverdue: !!(i.overdueAt && (now - i.overdueAt) < 7 * 86400000),
        completedLocal: !!(d.completed || {})[i.schoologyId], seenAt: i.seenAt || 0,
      });
    }
    return out;
  }

  /** Same work listed twice under different ids (a course with linked sections): keeps the first, counts the rest. */
  function dedupe(list) {
    const seen = new Map(); const out = [];
    for (const r of list) {
      const key = [r.courseId || r.courseName, r.title.trim().toLowerCase(), r.due ? r.due.key : ''].join('|');
      if (seen.has(key)) { seen.get(key).duplicates = (seen.get(key).duplicates || 0) + 1; continue; }
      seen.set(key, r); out.push(r);
    }
    return out;
  }

  const isSubmitted = (r) => r.submission === 'submitted' || r.submission === 'late';
  const isGraded = (r) => !!r.grade;

  const VIEWS = {
    upcoming: { label: 'Upcoming', test: (r, now) => !!r.due && r.due.key >= nowKey(now) && !r.completedLocal && !isSubmitted(r) },
    today: { label: 'Due today', test: (r, now) => !!r.due && r.due.date === todayDate(now) },
    overdue: { label: 'Overdue (per Schoology)', test: (r) => r.officialOverdue && !r.completedLocal && !isSubmitted(r) },
    submitted: { label: 'Submitted', test: (r) => isSubmitted(r) },
    completed: { label: 'Marked done by me', test: (r) => r.completedLocal },
    graded: { label: 'Graded', test: (r) => isGraded(r) },
    nodue: { label: 'No due date', test: (r) => !r.due },
    all: { label: 'All', test: () => true },
  };

  const SORTS = {
    due: (a, b) => (a.due ? a.due.key : '9999') < (b.due ? b.due.key : '9999') ? -1 : (a.due ? a.due.key : '9999') > (b.due ? b.due.key : '9999') ? 1 : a.title.localeCompare(b.title),
    course: (a, b) => a.courseName.localeCompare(b.courseName) || SORTS.due(a, b),
    title: (a, b) => a.title.localeCompare(b.title),
    recent: (a, b) => b.seenAt - a.seenAt || a.title.localeCompare(b.title),
  };

  /** filter: { view, courseIds: [], from, to ('YYYY-MM-DD'), text, includeHidden } */
  function select(list, filter, sort, now) {
    const f = filter || {};
    const view = VIEWS[f.view] || VIEWS.all;
    const text = (f.text || '').trim().toLowerCase();
    return list.filter((r) => {
      if (!f.includeHidden && r.courseHidden) return false;
      if (!view.test(r, now)) return false;
      if (f.courseIds && f.courseIds.length && !f.courseIds.includes(r.courseId)) return false;
      if (f.from && (!r.due || r.due.date < f.from)) return false;
      if (f.to && (!r.due || r.due.date > f.to)) return false;
      if (text && !(r.title + ' ' + r.courseName + ' ' + r.description).toLowerCase().includes(text)) return false;
      return true;
    }).sort(SORTS[sort] || SORTS.due);
  }

  /** Groups sorted rows by calendar day for an agenda. */
  function agenda(list) {
    const groups = new Map();
    for (const r of list) { const k = r.due ? r.due.date : 'none'; if (!groups.has(k)) groups.set(k, []); groups.get(k).push(r); }
    return [...groups.entries()].map(([date, items]) => ({ date, items }));
  }

  const counts = (list, now) => Object.fromEntries(Object.entries(VIEWS).map(([k, v]) => [k, list.filter((r) => v.test(r, now)).length]));

  root.NexusAssignments = { PALETTE, defaultColor, dueOf, parseDue, nowKey, courseView, courseList, rows, dedupe, isSubmitted, isGraded, VIEWS, SORTS, select, agenda, counts };
})(globalThis);
