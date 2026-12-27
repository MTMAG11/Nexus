// Runs inside Nexus's private script world on the signed-in school page, after the extension's own readers. It only asks the school for pages the
// student can already open, with the session the student signed in with, and returns what was read. Nothing is written to Schoology.
//   arguments: parts (say what is found while reading: a first reading), origin (the school's address), local (true only for the invented school used by tests), mode, wantsGrades,
//   whole (also returns what was read as the extension itself keeps it: docs/mobile-one-app.md), known (what was read before and when, so it is not asked for again), seconds (after which it returns what it has)
const origin = args.origin;
const parseHTML = (t) => new DOMParser().parseFromString(t, 'text/html');
const fetchPage = async (url) => {
  const r = await fetch(args.local ? url.replace(origin, '') : url, { credentials: 'same-origin', signal: AbortSignal.timeout(20000) });
  const body = await r.text(); if (args.shapes && shapes.length < 6 && /\/assignment\/\d+/.test(url) && ![...parseHTML(body).querySelectorAll('.info-container .info-text, .info-container .info-body')].some((e) => e.textContent.trim())) shapes.push(shape(body));
  meet(r.status, url, body);
  return { status: r.status, url: args.local ? r.url.replace(location.origin, origin) : r.url, text: body };
};
// For a developer's own build: how an assignment's page is built, its elements and how much text each holds. Never the text.
const shapes = [];
const shape = (t) => { const out = [], walk = (el, n) => { if (out.length > 500 || n > 24 || /^(SCRIPT|STYLE|svg|HEAD)$/i.test(el.tagName)) return; const size = el.textContent.trim().length; if (!size) return; out.push(' '.repeat(n) + el.tagName.toLowerCase() + (el.id ? '#' + el.id.replace(/\d+/g, '0') : '') + [...el.classList].map((c) => '.' + c).join('') + ' ' + size); for (const c of el.children) walk(c, n + 1); }; walk(parseHTML(t).body, 0); return out.join('\n'); };
// Every folder is asked for anyway: what the courses hold is kept as Schoology arranges it (course.js).
const seen = { materials: {}, reports: {} };
const meet = (status, url, body) => { try {
  const u = new URL(url), id = /^\/course\/(\d+)\/materials$/.exec(u.pathname)?.[1], more = [...u.searchParams.keys()].filter((k) => k !== 'f'); if (status !== 200 || !id || more.length) return;
  const d = parseHTML(body), p = NexusCourse.materials(d, url), f = u.searchParams.get('f'); if (!p.found) return; if (!f) p.sections = NexusCourse.sections(d, url); seen.materials[id + (f ? '-' + f : '')] = p;
} catch { /* the reading itself goes on */ } };
const user = NexusScope.detectUser(document);
if (!user) return JSON.stringify({ user: '' });
if (args.mode === 'who') return JSON.stringify({ user });

const host = new URL(origin).host;
// The first reading says what it finds as it finds it: the courses after one page, the work after the folders, what each page adds after that.
let listed = [];
const payload = (list, complete, courses) => {
  const o = NexusShared.payload(list, 'mobile', complete, [], { host, courses });
  // On a phone every course is shown, also the ones with no work (2026-12-25: a winter break left one course of seven).
  const has = new Set((o.courses || []).map((c) => c.id));
  o.courses = [...(o.courses || []), ...(courses || []).filter((c) => !has.has(c.id)).map((c) => ({ id: c.id, name: c.name, section: c.section || undefined, complete: !!c.complete }))];
  return o;
};
const tell = (list) => { try { webkit.messageHandlers.part.postMessage(JSON.stringify({ user, payload: payload(list.map((i) => NexusShared.mergeItem(null, i, Date.now())), false, listed) })); } catch { /* the whole reading still comes at the end */ } };
const parts = !args.parts ? {} : { onCourses: (c) => { listed = c.map((x) => ({ ...x, complete: false })); tell([]); }, onItems: (l) => { if (l.length) tell(l); } };
const run = await NexusScanner.run({ origin, mode: args.mode, fetchPage, parseHTML, now: () => Date.now(), cache: args.known || {}, ...parts,
  limits: { concurrency: 3, gap: 150, deadline: (args.seconds || 120) * 1000 } });
const out = { shapes: args.shapes ? shapes : undefined, user, status: run.status, complete: !!run.complete, more: ['timeout', 'rate-limited'].includes(run.status), slow: run.status === 'rate-limited' };
// Before anything below adds to it. Without the student's word no score leaves this page.
const whole = args.whole ? JSON.parse(JSON.stringify(run)) : null; let whatItSaid = null;
const wanted = () => args.wantsGrades && !globalThis.nexusNoGrades;      // taken back while this was reading
let missing = null;
// The extension's own keeping holds numbers only: what a teacher wrote stays with this app.
const plain = (r) => { const o = JSON.parse(JSON.stringify(r)); for (const c of o.courses) for (const p of c.periods) for (const i of [...p.items, ...p.categories.flatMap((x) => x.items)]) for (const k of ['comment', 'due', 'handedIn']) delete i[k]; return o; };
if (wanted()) {
  try {
    // Read a moment ago, in an earlier round of the same reading: the school is not asked for it again.
    const page = args.report ? null : await fetchPage(origin + '/grades/grades');
    out.gradesFailed = !!page && page.status !== 200;
    const report = args.report || NexusCourse.report(parseHTML(page.text));
    const has = (g) => !!g && (!!g.letter || typeof g.percent === 'number');
    const whose = page ? NexusScope.detectUser(parseHTML(page.text)) : user;
    if (!report.ok) out.gradesFailed = true;
    if (wanted() && report.ok && (!whose || whose === user)) {
      out.report = report;
      if (whole) whatItSaid = plain({ courses: report.courses, counts: report.counts, dropped: report.dropped, droppedBy: report.droppedBy });
      // The report often numbers a course differently from the course list, so the extension's own matching decides which is which.
      const found = NexusReport.match(report, { courses: run.courses, items: run.items });
      for (const [id, c] of Object.entries(found.matched)) seen.reports[id] = { found: true, course: c };
      out.grades = {};
      for (const [id, c] of Object.entries(found.matched)) {
        const p = [...c.periods].reverse().find((x) => has(x.grade)), g = has(c.grade) ? c.grade : p && p.grade;
        if (has(g) && /^\d{4,20}$/.test(id)) out.grades[id] = { period: has(c.grade) ? '' : p.name, letter: g.letter || '', pct: typeof g.percent === 'number' ? g.percent : null };
      }
      // Scores of single assignments: work that has one is not late, whatever its empty drop box says.
      const evidence = NexusAssignments.evidenceOf({ ...found, fetchedAt: Date.now() });
      for (const i of run.items) {
        const e = evidence.get(NexusReport.materialKey(i.url));
        if (!i.grade && e && !e.missing && e.graded && e.text && ['verified', 'incomplete'].includes(NexusAssignments.trust(e, i.courseId))) i.grade = e.text;
      }
      missing = { ...found, fetchedAt: Date.now() };
    }
  } catch { out.gradesFailed = true; }
}
const items = run.items.map((i) => NexusShared.mergeItem(null, i, Date.now()));
if (missing && !globalThis.nexusNoGrades) NexusAssignments.markReported(items, missing, { always: true, origin, courses: new Map((run.courses || []).map((c) => [String(c.id), c.name])) });      // what the school itself calls Missing
out.payload = payload(items, run.complete, run.courses);
if (!wanted()) seen.reports = {};
out.seen = seen;
if (whole) {
  if (!wanted()) { for (const i of whole.items) delete i.grade; whatItSaid = null; }
  delete whole.frontier; out.whole = { run: whole, report: whatItSaid };
}
return JSON.stringify(out);
