// Turns the collected Schoology items into what the screens show, and keeps these apart: the deadline (a fact about the
// clock), what Schoology says officially (handed in, awaiting a grade, graded, missing, exempt, or nothing known),
// whether Schoology listed it as overdue, and "done" as the student marked it here. A passed deadline is never taken
// to mean unfinished work. The rules are in docs/assignment-status.md.
(function (root) {
  'use strict';
  const G = () => root.NexusGrades;

  // Muted, solid colours that carry white text. A colour you picked for a course is kept instead.
  const PALETTE = ['#3f5176', '#2f6468', '#4b6a47', '#846034', '#8a4b52', '#5e4d7e', '#38607d', '#6b6038', '#77466a', '#3c6857'];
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
  /**
   * Where the school's clock and this device's clock disagree. Days, deadlines, the schedule and "overdue" follow the school's
   * clock (a deadline is the school's, wherever you are); your own events are written as you see them. This says so when the
   * two differ: { date, time } on the school's clock and { date, time } on this device, or null when they agree or the school
   * clock is not known.
   */
  function clockNote(now, offset) {
    if (offset === null || offset === undefined || offset === browserOffset(now)) return null;
    const pick = (k) => ({ date: k.slice(0, 10), time: k.slice(11, 16) });
    return { school: pick(nowKey(now, offset)), device: pick(nowKey(now, browserOffset(now))), hours: (offset - browserOffset(now)) / 3600000 };
  }

  /** Course display data: Schoology's name stays; the nickname, colour and icon are only ever local. */
  function courseView(course, local) {
    const l = local || {};
    return { id: course.id, original: course.name, name: (l.nickname || '').trim() || course.name, nickname: l.nickname || '', color: l.color || defaultColor(course.id),
      icon: l.icon || '', cover: l.cover || '', coverStyle: root.NexusImages ? root.NexusImages.sanitizeStyle(l.coverStyle) : undefined, coverHeight: Number.isFinite(l.coverHeight) ? l.coverHeight : null, pinned: !!l.pinned, hidden: !!l.hidden, order: Number.isFinite(l.order) ? l.order : null, section: course.section || '', code: course.code || '' };
  }

  /** By name as people sort. Plain names are compared as they are: the browser's own comparison costs a slow computer 15 ms the first time, on every page. */
  const PLAIN = /^[a-z0-9 ]*$/;
  function byName(a, b) {
    const x = a.toLowerCase(), y = b.toLowerCase();
    return x !== y && PLAIN.test(x) && PLAIN.test(y) ? (x < y ? -1 : 1) : a.localeCompare(b);
  }

  function courseList(courses, localCourses) {
    const views = (courses || []).filter((c) => c.listed !== false).map((c) => courseView(c, (localCourses || {})[c.id]));
    return views.sort((a, b) => (b.pinned - a.pinned) || ((a.order ?? 1e9) - (b.order ?? 1e9)) || byName(a.name, b.name));
  }

  // ---------- what Schoology's grade report says about single pieces of work
  const keyOfUrl = (url, kind, id) => {
    const talk = /\/discussion\/view\/(\d+)/.exec(url || '');
    if (talk) return 'd:' + talk[1];
    return (kind === 'discussion' ? 'd:' : 'a:') + String(id).replace(/^[ad]/, '');      // an id set apart after a collision
  };

  /**
   * report: { matched: { courseId: reportCourse }, unmatched: [], fetchedAt } -> Map by material key. The same work
   * listed in several grading periods is one entry. Only the number in its own link identifies it, never its title.
   */
  function evidenceOf(report) {
    const out = new Map();
    if (!report) return out;
    const add = (courseId, rc) => {
      for (const p of rc.periods || []) for (const i of [...p.items, ...p.categories.flatMap((c) => c.items)]) {
        const key = i.key || (i.assignmentId ? 'a:' + i.assignmentId : '');
        if (!key) continue;
        const e = out.get(key) || { key, courseId, claims: new Set(), title: i.title, missing: false, pending: false, exempt: false, graded: false, text: '', zero: false, at: report.fetchedAt || 0 };
        // Every report course that lists this work; '' is a report course not yet linked to one here.
        e.claims.add(courseId || '?' + rc.id);
        e.courseId = e.claims.size === 1 ? courseId : '';
        const graded = i.graded !== undefined ? i.graded : i.score !== null || i.percent !== null || !!i.letter;
        const exempt = i.exempt !== undefined ? i.exempt : /exempt|excused/i.test(i.exception || '');
        e.missing = e.missing || !!i.missing; e.pending = e.pending || !!i.pending; e.exempt = e.exempt || exempt;
        if (graded) {
          e.graded = true;
          e.zero = i.score === 0 || i.percent === 0;
          e.text = e.text || (i.score !== null && i.max !== null ? `${i.score} / ${i.max}` : i.letter || i.percentShown || '');
        }
        out.set(key, e);
      }
    };
    for (const [courseId, rc] of Object.entries(report.matched || {})) add(courseId, rc);
    for (const rc of report.unmatched || []) add('', rc);
    return out;
  }

  /**
   * How far a report entry can be trusted for one collected assignment. Its own number identifies the work, so:
   *  'verified'    one report course lists it, and it is the course the assignment was collected in;
   *  'incomplete'  one report course lists it, but which course one of the two belongs to is not known;
   *  'ambiguous'   more than one report course lists it, so it says nothing about this assignment;
   *  'conflict'    the report lists it under a different course from the one it was collected in.
   * Only the first two are ever used. '' when the report does not mention it.
   */
  function trust(e, courseId) {
    if (!e) return '';
    if (e.claims.size > 1) return 'ambiguous';
    if (e.courseId && courseId) return e.courseId === courseId ? 'verified' : 'conflict';
    return 'incomplete';
  }

  /**
   * What is officially known. Missing is only ever Schoology's own word for it (its grade report); an empty drop box
   * means "nothing handed in". A later sighting of a submission outranks an older "missing".
   */
  function officialOfItem(i, e) {
    const handed = i.submission === 'submitted' || i.submission === 'late';
    const grade = (e && e.graded) || !!i.grade;
    const newer = handed && (i.submissionAt || i.checkedAt || 0) > ((e && e.at) || 0);
    let status = 'unknown', conflict = '';
    if (e && e.missing && !newer) {
      status = 'missing';
      if (handed) conflict = 'Schoology’s grade report says Missing, and a submission was also seen.';
      else if (e.graded && !e.zero) conflict = 'Schoology’s grade report shows a grade and also says Missing.';
    } else if (e && e.exempt) status = 'exempt';
    else if (e && e.pending) status = 'pending';
    else if (grade) status = 'graded';
    else if (handed) status = i.submission;
    else if (i.submission === 'missing') status = 'not-submitted';
    return { status, conflict };
  }

  const FINISHED = ['exempt', 'pending', 'graded', 'submitted', 'late'];

  /**
   * Where a row belongs: 'missing' | 'overdue' (confirmed), 'upcoming', 'unverified' (deadline passed, nothing says
   * either way), 'review' (your tick and Schoology disagree), 'finished', 'done' (your tick), 'nodue'.
   */
  function stateOf({ official, deadline, completedLocal, officialOverdue, instant, i }) {
    if (official === 'missing') return completedLocal ? 'review' : 'missing';
    if (FINISHED.includes(official)) return 'finished';
    if (completedLocal) return 'done';
    if (deadline === 'future') return 'upcoming';
    if (officialOverdue) return 'overdue';
    if (deadline === 'none') return 'nodue';
    // An empty drop box proves unfinished work only when it was looked at after the deadline.
    return official === 'not-submitted' && (i.submissionAt || i.checkedAt || 0) >= instant ? 'overdue' : 'unverified';
  }

  /**
   * One row per assignment, keyed by Schoology's own id. Two assignments are never merged because they look alike.
   * `report` is the grade report already matched to courses, when there is one.
   */
  function rows(items, courses, data, now, zone, report) {
    const d = data || { completed: {} };
    const clock = schoolClock(items, zone);
    const byId = new Map((courseList(courses, d.courses) || []).map((c) => [c.id, c]));
    const evidence = evidenceOf(report);
    const used = new Set();
    const make = (i, e) => {
      const dl = deadlineOf(i, clock);
      const course = byId.get(i.courseId) || (i.courseName ? { id: i.courseId || '', name: i.courseName, original: i.courseName, color: defaultColor(i.courseId || i.courseName), hidden: false } : null);
      const score = G().parseScore(i.grade);
      const submission = i.submission === 'submitted' || i.submission === 'late' ? i.submission : '';
      const deadline = dl.instant === null ? 'none' : dl.instant < now ? 'past' : 'future';
      // Listed under Schoology's Overdue, and not about a deadline since moved later. It stays so until something says otherwise.
      const officialOverdue = !!i.overdueAt;
      const completedLocal = !!(d.completed || {})[i.schoologyId];
      const starred = !!(d.starred || {})[i.schoologyId];
      const { status, conflict } = officialOfItem(i, e);
      const state = stateOf({ official: status, deadline, completedLocal, officialOverdue, instant: dl.instant, i });
      return {
        key: 'a:' + i.schoologyId, id: i.schoologyId, title: i.title || '(untitled)', kind: i.kind || 'assignment',
        courseId: i.courseId || '', courseName: course ? course.name : '', courseColor: course ? course.color : '#64748b', courseHidden: !!(course && course.hidden),
        due: dl.due, instant: dl.instant, timeKnown: dl.timeKnown, approxClock: dl.approx, dueText: i.dueText || '', description: i.description || '', url: i.url || '', resources: i.resources || [], folder: i.folder || [],
        category: i.category || '', period: i.period || '',
        submission,                                  // Schoology: 'submitted' | 'late' | ''
        submissionUnseen: !!i.submissionUnseen,
        grade: i.grade || (e && e.graded && !(e.missing && e.zero) ? e.text : ''), score,
        official: status, conflict, state,
        officialOverdue,
        deadline,                                    // 'future' | 'past' | 'none': from the clock only
        pastDue: state === 'overdue' || state === 'missing',     // confirmed only
        discrepancy: officialOverdue && deadline === 'future' && !FINISHED.includes(status),
        completedLocal, starred, priority: starred && !completedLocal && state !== 'finished' && state !== 'done', seenAt: i.seenAt || 0,     // priority: starred and still to do
      };
    };
    const out = [];
    for (const i of Object.values(items || {})) {
      const key = keyOfUrl(i.url, i.kind, i.schoologyId);
      const e = evidence.get(key), standing = trust(e, i.courseId);
      // Listed in the report, however uncertainly: it must not be listed a second time below.
      if (e) used.add(key);
      const row = make(i, standing === 'verified' || standing === 'incomplete' ? e : null);
      row.evidence = standing;
      out.push(row);
    }
    // Work Schoology marks Missing that was never collected from the course pages is still listed.
    for (const [key, e] of evidence) {
      if (used.has(key) || !e.missing || !e.courseId || !byId.has(e.courseId)) continue;
      const id = key.slice(2);
      if ((items || {})[id]) continue;
      out.push(make({ schoologyId: id, title: e.title, courseId: e.courseId, kind: key[0] === 'd' ? 'discussion' : 'assignment' }, e));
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

  const isSubmitted = (r) => r.submission === 'submitted' || r.submission === 'late' || r.official === 'pending';
  const isGraded = (r) => !!r.grade || r.official === 'graded';
  const isFinished = (r) => r.state === 'finished' || r.state === 'done';

  const VIEWS = {
    upcoming: { label: 'Upcoming', test: (r) => r.state === 'upcoming' },
    starred: { label: 'Prioritized', test: (r) => r.priority },
    today: { label: 'Due today', test: (r, now, off) => !!r.due && r.due.date === todayDate(now, off) },
    overdue: { label: 'Missing or overdue', test: (r) => r.pastDue },
    review: { label: 'Check status', test: (r) => r.state === 'unverified' || r.state === 'review' || !!r.conflict || r.discrepancy },
    flagged: { label: 'On Schoology’s overdue list', test: (r) => r.officialOverdue && !r.completedLocal && !isSubmitted(r) },
    submitted: { label: 'Submitted', test: (r) => isSubmitted(r) },
    graded: { label: 'Graded', test: (r) => isGraded(r) },
    exempt: { label: 'Exempt', test: (r) => r.official === 'exempt' },
    completed: { label: 'Marked done by me', test: (r) => r.completedLocal },
    nodue: { label: 'No due date', test: (r) => r.deadline === 'none' },
    all: { label: 'All', test: () => true },
  };

  /** The few words shown beside a row: [text, kind]. Every screen uses these. `covered`: the student has hidden grades. */
  function labels(r, covered) {
    const out = [];
    if (r.official === 'missing') out.push(['Missing', 'bad']);
    else if (r.state === 'overdue') out.push(['Overdue', 'bad']);
    else if (r.official === 'exempt') out.push(['Exempt', '']);
    else if (r.official === 'pending') out.push(['Submitted, awaiting grade', 'ok']);
    else if (r.official === 'late') out.push(['Submitted late', 'ok']);
    else if (r.official === 'submitted') out.push(['Submitted', 'ok']);
    else if (r.state === 'unverified') out.push(['Status not known', '']);
    if (r.grade && r.official !== 'exempt') out.push([covered ? 'Graded' : 'Grade: ' + r.grade, '']);
    if (r.completedLocal) out.push(['Done by me', '']);
    if (r.discrepancy) out.push(['Also on Schoology’s overdue list', 'warn']);
    return out;
  }

  /** Why this row is where it is, in one sentence. */
  function why(r) {
    if (r.conflict) return r.conflict;
    if (r.evidence === 'ambiguous') return 'Your grade report lists this work under more than one course, so Nexus does not use that entry.';
    if (r.evidence === 'conflict') return 'Your grade report lists this work under a different course, so Nexus does not use that entry.';
    if (r.submissionUnseen && r.submission) return 'Schoology showed it as handed in earlier. The page no longer shows a drop box, so Nexus kept what it saw.';
    if (r.state === 'review') return 'You marked it done here, but Schoology’s grade report says Missing.';
    if (r.official === 'missing') return 'Schoology’s grade report marks it Missing.';
    if (r.official === 'exempt') return 'Schoology marks you exempt from it.';
    if (r.official === 'pending') return 'Schoology shows a submission that has not been graded yet.';
    if (r.official === 'late') return 'Schoology shows it as submitted late.';
    if (r.official === 'submitted') return 'Schoology shows it as submitted.';
    if (r.official === 'graded') return 'Schoology shows a grade for it.';
    if (r.completedLocal) return 'You marked it done on this device. Schoology may not show it as submitted.';
    if (r.discrepancy) return 'Schoology lists this as overdue, but the due date Nexus read is later. Check it in Schoology.';
    if (r.deadline === 'none') return 'No due date was found.';
    if (r.state === 'overdue') return r.officialOverdue ? 'The due date has passed, and Schoology lists it as overdue.' : 'The due date has passed and its drop box was still empty.';
    if (r.state === 'unverified') return 'The due date has passed. Nexus has not seen whether it was handed in.';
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

  /**
   * What the grade report says about being Missing, and whether it is settled there (graded, excused or waiting for a grade), put on the collected
   * items so that Nexus Desk and the phone learn it too. Never the score: that is the student's to share. False is only
   * written over an earlier true: work the report never called so has nothing to say. A reader that remembers nothing between readings
   * (the phone's) sets `always`, so that false is said whenever the report lists the work. With `origin` and `courses` (id to name), work that only
   * the report knows, and calls Missing, is added: the same rows `rows` lists. Returns the ids that changed.
   */
  function markReported(items, report, { always = false, origin = '', courses = null } = {}) {
    const evidence = evidenceOf(report), changed = [], have = new Set();
    for (const i of Object.values(items || {})) { have.add(keyOfUrl(i.url, i.kind, i.schoologyId)); have.add(String(i.schoologyId)); }
    if (origin && courses) for (const [key, e] of evidence) {
      const id = key.slice(2);
      if (!e.missing || !e.courseId || !courses.has(e.courseId) || have.has(key) || have.has(id) || !/^\d{4,20}$/.test(id)) continue;
      const talk = key[0] === 'd', item = { schoologyId: id, title: e.title || 'Untitled', courseId: e.courseId, courseName: courses.get(e.courseId) || '', kind: talk ? 'discussion' : 'assignment',
        url: origin + (talk ? `/course/${e.courseId}/materials/discussion/view/${id}` : '/assignment/' + id), reportedMissing: true };
      if (Array.isArray(items)) items.push(item); else items[id] = item;
      changed.push(id);
    }
    for (const i of Object.values(items || {})) {
      const e = evidence.get(keyOfUrl(i.url, i.kind, i.schoologyId));
      const usable = e && ['verified', 'incomplete'].includes(trust(e, i.courseId));
      if (!usable) continue;
      const { status } = officialOfItem(i, e), says = { reportedMissing: status === 'missing', reportedSettled: ['graded', 'exempt', 'pending'].includes(status) };
      const news = Object.keys(says).filter((k) => (always ? says[k] !== i[k] : says[k] !== !!i[k]));
      if (!news.length) continue;
      for (const k of news) i[k] = says[k];
      changed.push(i.schoologyId);
    }
    return changed;
  }

  root.NexusAssignments = { markReported, byName, PALETTE, defaultColor, dueOf, parseDue, nowKey, todayDate, clockNote, schoolOffset, schoolClock, zoneOffset, deadlineOf, why, lookAlikes, courseView, courseList, rows, evidenceOf, trust, labels, dedupe, isSubmitted, isGraded, isFinished, VIEWS, SORTS, select, agenda, counts };
})(globalThis);
