// How far along the student is with what is due in a stretch of time. Pure functions: which days a period covers, and what counts as finished in it.
// Two things count, and they are never mixed up in words: Schoology says so (handed in, graded), or the student marked it here. Work Schoology calls Missing
// does not count, whatever was marked; work that was excused is left out; past work nobody knows the state of is counted as open and said to be unknown.
(function (root) {
  'use strict';
  const DAY = 864e5, SPANS = ['week', 'two', 'month'];
  const at = (key) => { const [y, m, d] = key.split('-').map(Number); return Date.UTC(y, m - 1, d); }, key = (t) => new Date(t).toISOString().slice(0, 10);

  /** The days of a period: whole weeks, beginning with this one, or a calendar month. `offset` goes to the periods before and after it. */
  function period(today, span, offset = 0, monday = false) {
    if (span === 'month') { const [y, m] = today.split('-').map(Number); return { from: key(Date.UTC(y, m - 1 + offset, 1)), to: key(Date.UTC(y, m + offset, 0)) }; }
    const weeks = span === 'two' ? 2 : 1, t = at(today), start = t - ((new Date(t).getUTCDay() - (monday ? 1 : 0) + 7) % 7) * DAY + offset * weeks * 7 * DAY;
    return { from: key(start), to: key(start + (weeks * 7 - 1) * DAY) };
  }
  const counts = (r) => !r.courseHidden && r.official !== 'exempt' && !!r.due;
  const done = (r) => r.state === 'finished' || r.state === 'done';

  /** What is due from one day to another (both included), altogether and for each course in the order given. */
  function measure(rows, { from, to }, courses = []) {
    const out = { from, to, total: 0, done: 0, handed: 0, marked: 0, late: 0, unknown: 0, courses: [] }, by = new Map(), place = new Map(courses.map((c, i) => [String(c.id), i]));
    for (const r of rows) {
      if (!counts(r) || r.due.date < from || r.due.date > to) continue;
      const id = String(r.courseId || ''), c = by.get(id) || { id, name: r.courseName || 'Other', color: r.courseColor, total: 0, done: 0 }; by.set(id, c);
      out.total++; c.total++;
      if (done(r)) { out.done++; c.done++; if (r.state === 'finished') out.handed++; else out.marked++; }
      else if (r.state === 'missing' || r.state === 'overdue' || r.state === 'review') out.late++;
      else if (r.state === 'unverified') out.unknown++;
    }
    out.courses = [...by.values()].sort((a, b) => (place.get(a.id) ?? 999) - (place.get(b.id) ?? 999) || a.name.localeCompare(b.name));
    out.open = out.total - out.done; out.all = out.total > 0 && !out.open;
    return out;
  }
  /** The first thing due after a day, for a period with nothing in it. */
  const nextAfter = (rows, day) => rows.filter((r) => counts(r) && !done(r) && r.due.date > day).sort((a, b) => (a.due.date < b.due.date ? -1 : 1))[0] || null;
  /** Work whose hand-in Nexus saw happen (an empty drop box, then a full one) since `since`. What was handed in before Nexus first saw it is not news. */
  const news = (items, since) => Object.values(items || {}).filter((i) => i.handedAt > since && (i.submission === 'submitted' || i.submission === 'late'));

  /** The student's own tasks, in the shape of an assignment's row, for the to-do list and the ring. `now` is the school's clock as YYYY-MM-DDTHH:MM. */
  function tasks(stored, courses, now) {
    const by = new Map(courses.map((c) => [String(c.id), c]));
    return Object.entries(stored || {}).map(([id, t]) => {
      const c = by.get(t.courseId), due = t.date ? { date: t.date, time: t.time || '23:59' } : null, late = !!due && `${due.date}T${due.time}` < now, done = !!t.doneAt;
      return { id, key: 'm:' + id, task: true, title: t.title, courseId: c ? String(c.id) : '', courseName: c ? c.name : 'My tasks', courseColor: c ? c.color : 'var(--nx-accent)', courseHidden: !!(c && c.hidden), due, url: '', submission: '', official: 'unknown',
        state: done ? 'done' : late ? 'overdue' : due ? 'upcoming' : 'nodue', pastDue: late && !done, completedLocal: done, doneAt: t.doneAt, starred: false, priority: false, discrepancy: false, grade: '' };
    });
  }
  root.NexusProgress = { tasks, SPANS, period, measure, nextAfter, news, counts, done };
})(globalThis);
