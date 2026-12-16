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
  const dueOf = (i) => i.dueLocal || (i.due && !/Z$/.test(i.due) ? i.due : '') || '';

  /** Splits a deadline string into a date and (optional) time without any time-zone conversion. */
  function parseDue(text) {
    const m = /^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}))?/.exec(text || '');
    if (!m) return null;
    return { date: `${m[1]}-${m[2]}-${m[3]}`, time: m[4] ? `${m[4]}:${m[5]}` : null, key: `${m[1]}-${m[2]}-${m[3]}T${m[4] || '23'}:${m[5] || '59'}` };
  }
  const pad = (n) => String(n).padStart(2, '0');
  const wallMs = (p) => { const [y, mo, d] = p.date.split('-').map(Number); const [h, mi] = (p.time || '23:59').split(':').map(Number); return Date.UTC(y, mo - 1, d, h, mi, p.time ? 0 : 59, p.time ? 0 : 999); };
  const wallKey = (ms) => { const t = new Date(ms); return `${t.getUTCFullYear()}-${pad(t.getUTCMonth() + 1)}-${pad(t.getUTCDate())}T${pad(t.getUTCHours())}:${pad(t.getUTCMinutes())}`; };
  const browserOffset = (now) => -new Date(now).getTimezoneOffset() * 60000;

  /**
   * The school's clock relative to UTC, in ms, from items that carry both an exact instant and the school's printed
   * time. null when no item has both (then the browser's clock is used and results are marked approximate).
   */
  function schoolOffset(items) {
    const diffs = [];
    for (const i of Object.values(items || {})) {
      if (i.dueExact && /Z$/.test(i.due || '') && i.dueLocal) {
        const p = parseDue(i.dueLocal); const t = Date.parse(i.due);
        if (p && p.time && Number.isFinite(t)) diffs.push(wallMs(p) - t);
      }
    }
    if (!diffs.length) return null;
    diffs.sort((a, b) => a - b);
    return diffs[Math.floor(diffs.length / 2)];
  }

  /** The offset of a named (IANA) time zone at one instant, in ms; null for a name the browser does not know. */
  const formats = new Map();
  function zoneOffset(zone, instant) {
    try {
      let f = formats.get(zone);
      if (!f) { f = new Intl.DateTimeFormat('en-US', { timeZone: zone, hourCycle: 'h23', year: 'numeric', month: 'numeric', day: 'numeric', hour: 'numeric', minute: 'numeric', second: 'numeric' }); formats.set(zone, f); }
      const p = {}; for (const x of f.formatToParts(new Date(instant))) p[x.type] = Number(x.value);
      return Date.UTC(p.year, p.month - 1, p.day, p.hour % 24, p.minute, p.second) - Math.floor(instant / 1000) * 1000;
    } catch (_) { return null; }
  }

  /**
   * The school's clock. An offset changes twice a year with daylight saving time, so one number is not enough:
   *  1. a school time zone you chose;
   *  2. otherwise this computer's zone, when every exact deadline Schoology showed agrees with it;
   *  3. otherwise the offset of the exact deadline nearest in time;
   *  4. otherwise this computer's clock, and results are marked approximate (known: false).
   */
  function schoolClock(items, zone) {
    if (zone && zoneOffset(zone, 0) !== null) return { known: true, at: (instant) => zoneOffset(zone, instant) };
    const samples = [];
    for (const i of Object.values(items || {})) {
      if (i.dueExact && /Z$/.test(i.due || '') && i.dueLocal) {
        const p = parseDue(i.dueLocal); const t = Date.parse(i.due);
        if (p && p.time && Number.isFinite(t)) samples.push({ t, off: wallMs(p) - t });
      }
    }
    if (!samples.length) return { known: false, at: (instant) => browserOffset(instant) };
    if (samples.every((s) => s.off === browserOffset(s.t))) return { known: true, at: (instant) => browserOffset(instant) };
    samples.sort((a, b) => a.t - b.t);
    return { known: true, at: (instant) => samples.reduce((best, s) => (Math.abs(s.t - instant) < Math.abs(best.t - instant) ? s : best)).off };
  }

  /**
   * The deadline of one assignment: the printed due (school wall clock), the absolute instant it falls at, and whether
   * the instant is exact. A date with no time ends at the end of that day, never at midnight that morning.
   */
  function deadlineOf(i, clock) {
    const exact = !!(i.dueExact && /Z$/.test(i.due || ''));
    let p = parseDue(dueOf(i));
    let instant = null;
    if (exact) {
      instant = Date.parse(i.due);
      if (!p && Number.isFinite(instant)) p = parseDue(wallKey(instant + clock.at(instant)));
    } else if (p) {
      const wall = wallMs(p);
      instant = wall - clock.at(wall - clock.at(wall));      // the offset in force at that moment, not today's
    } else if (/Z$/.test(i.due || '')) {
      instant = Date.parse(i.due);
      if (Number.isFinite(instant)) p = parseDue(wallKey(instant + clock.at(instant)));
    }
    if (!Number.isFinite(instant)) return { due: null, instant: null, exact: false, timeKnown: false, approx: false };
    return { due: p, instant, exact, timeKnown: !!(p && p.time) || exact, approx: !exact && !clock.known };
  }

  /** The current moment on the school's wall clock as "YYYY-MM-DDTHH:MM". */
  const nowKey = (now, offset) => wallKey(now + (offset ?? browserOffset(now)));
  const todayDate = (now, offset) => nowKey(now, offset).slice(0, 10);

  /** Course display data: Schoology's name stays; the nickname, colour and icon are only ever local. */
  function courseView(course, local) {
    const l = local || {};
    return { id: course.id, original: course.name, name: (l.nickname || '').trim() || course.name, nickname: l.nickname || '', color: l.color || defaultColor(course.id),
      icon: l.icon || '', cover: l.cover || '', coverStyle: root.NexusImages ? root.NexusImages.sanitizeStyle(l.coverStyle) : undefined, coverHeight: Number.isFinite(l.coverHeight) ? l.coverHeight : null, pinned: !!l.pinned, hidden: !!l.hidden, order: Number.isFinite(l.order) ? l.order : null, section: course.section || '', code: course.code || '' };
  }

  function courseList(courses, localCourses) {
    const views = (courses || []).filter((c) => c.listed !== false).map((c) => courseView(c, (localCourses || {})[c.id]));
    return views.sort((a, b) => (b.pinned - a.pinned) || ((a.order ?? 1e9) - (b.order ?? 1e9)) || a.name.localeCompare(b.name));
  }

  /**
   * One row per assignment, keyed by Schoology's own id. Two assignments are never merged because they look alike.
   * Each row says plainly what is known: the deadline (as a fact about the clock), what Schoology reported
   * (submitted, overdue, grade) and what the student marked locally. These are kept separate on purpose.
   */
  function rows(items, courses, data, now, zone) {
    const d = data || { completed: {} };
    const clock = schoolClock(items, zone);
    const byId = new Map((courseList(courses, d.courses) || []).map((c) => [c.id, c]));
    const out = [];
    for (const i of Object.values(items || {})) {
      const dl = deadlineOf(i, clock);
      const course = byId.get(i.courseId) || (i.courseName ? { id: i.courseId || '', name: i.courseName, original: i.courseName, color: defaultColor(i.courseId || i.courseName), hidden: false } : null);
      const score = G().parseScore(i.grade);
      const submission = i.submission || '';
      const officialOverdue = !!(i.overdueAt && (now - i.overdueAt) < 7 * 86400000);
      const deadline = dl.instant === null ? 'none' : dl.instant < now ? 'past' : 'future';
      const completedLocal = !!(d.completed || {})[i.schoologyId];
      const handled = !!submission || completedLocal;
      out.push({
        key: 'a:' + i.schoologyId, id: i.schoologyId, title: i.title || '(untitled)', kind: i.kind || 'assignment',
        courseId: i.courseId || '', courseName: course ? course.name : '', courseColor: course ? course.color : '#64748b', courseHidden: !!(course && course.hidden),
        due: dl.due, instant: dl.instant, timeKnown: dl.timeKnown, approxClock: dl.approx, dueText: i.dueText || '', description: i.description || '', url: i.url || '', resources: i.resources || [], folder: i.folder || [],
        category: i.category || '', period: i.period || '',
        submission,                                  // Schoology: 'submitted' | 'late' | ''
        grade: i.grade || '', score,                 // as Schoology showed it
        officialOverdue,                             // Schoology's own flag, kept separate from the clock
        deadline,                                    // 'future' | 'past' | 'none': from the clock only
        pastDue: deadline === 'past' && !handled && !i.grade,
        discrepancy: officialOverdue && deadline === 'future' && !submission,   // Schoology says overdue but the deadline has not passed
        completedLocal, seenAt: i.seenAt || 0,
      });
    }
    return out;
  }

  /** Ids of other assignments that look the same (course, title, deadline). They are listed, never merged. */
  function lookAlikes(list) {
    const groups = new Map();
    for (const r of list) {
      const key = [r.courseId || r.courseName, r.title.trim().toLowerCase(), r.due ? r.due.key : ''].join('|');
      if (!groups.has(key)) groups.set(key, []);
      groups.get(key).push(r.id);
    }
    const out = {};
    for (const ids of groups.values()) if (ids.length > 1) for (const id of ids) out[id] = ids.filter((x) => x !== id);
    return out;
  }
  /** Kept for callers that expect it: rows are already one per Schoology id, so nothing is merged or dropped. */
  const dedupe = (list) => list;

  const isSubmitted = (r) => r.submission === 'submitted' || r.submission === 'late';
  const isGraded = (r) => !!r.grade;

  const VIEWS = {
    upcoming: { label: 'Upcoming', test: (r) => r.deadline === 'future' && !r.completedLocal && !isSubmitted(r) },
    today: { label: 'Due today', test: (r, now, off) => !!r.due && r.due.date === todayDate(now, off) },
    overdue: { label: 'Past due', test: (r) => r.pastDue },
    flagged: { label: 'Marked overdue by Schoology', test: (r) => r.officialOverdue && !r.completedLocal && !isSubmitted(r) },
    submitted: { label: 'Submitted', test: (r) => isSubmitted(r) },
    completed: { label: 'Marked done by me', test: (r) => r.completedLocal },
    graded: { label: 'Graded', test: (r) => isGraded(r) },
    nodue: { label: 'No due date', test: (r) => r.deadline === 'none' },
    all: { label: 'All', test: () => true },
  };

  /** Why this row is where it is, in one sentence. */
  function why(r) {
    if (r.submission === 'late') return 'Schoology shows it as submitted late.';
    if (r.submission === 'submitted') return 'Schoology shows it as submitted.';
    if (r.completedLocal) return 'You marked it done on this device. Schoology may not show it as submitted.';
    if (r.grade) return 'Schoology shows a grade for it.';
    if (r.deadline === 'none') return 'No due date was found.';
    if (r.deadline === 'past') return r.officialOverdue ? 'The due date has passed, and Schoology lists it as overdue.' : 'The due date has passed and nothing shows it as submitted.';
    if (r.discrepancy) return 'Schoology lists this as overdue, but its due date has not passed yet.';
    return r.timeKnown ? 'Due in the future.' : 'Due on a future day (no time was given).';
  }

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
      if (!view.test(r, now, f.offset)) return false;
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

  const counts = (list, now, offset) => Object.fromEntries(Object.entries(VIEWS).map(([k, v]) => [k, list.filter((r) => v.test(r, now, offset)).length]));

  root.NexusAssignments = { PALETTE, defaultColor, dueOf, parseDue, nowKey, todayDate, schoolOffset, schoolClock, zoneOffset, deadlineOf, why, lookAlikes, courseView, courseList, rows, dedupe, isSubmitted, isGraded, VIEWS, SORTS, select, agenda, counts };
})(globalThis);
