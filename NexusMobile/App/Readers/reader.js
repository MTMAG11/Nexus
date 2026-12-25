// Runs inside Nexus's private script world on the signed-in school page, after the extension's own readers. It only asks the school for pages the
// student can already open, with the session the student signed in with, and returns what was read. Nothing is written to Schoology.
//   arguments: origin (the school's address), local (true only for the invented school used by tests), mode, wantsGrades,
//   known (what was read before and when, so it is not asked for again), seconds (after which it returns what it has)
const origin = args.origin;
const parseHTML = (t) => new DOMParser().parseFromString(t, 'text/html');
const fetchPage = async (url) => {
  const r = await fetch(args.local ? url.replace(origin, '') : url, { credentials: 'same-origin', signal: AbortSignal.timeout(20000) });
  return { status: r.status, url: args.local ? r.url.replace(location.origin, origin) : r.url, text: await r.text() };
};
const user = NexusScope.detectUser(document);
if (!user) return JSON.stringify({ user: '' });
if (args.mode === 'who') return JSON.stringify({ user });

const host = new URL(origin).host;
const run = await NexusScanner.run({ origin, mode: args.mode, fetchPage, parseHTML, now: () => Date.now(), cache: args.known || {}, limits: { concurrency: 3, gap: 150, deadline: (args.seconds || 120) * 1000 } });
const out = { user, status: run.status, complete: !!run.complete, more: run.status === 'timeout' };
const wanted = () => args.wantsGrades && !globalThis.nexusNoGrades;      // taken back while this was reading
let missing = null;
if (wanted()) {
  try {
    const page = await fetchPage(origin + '/grades/grades');
    out.gradesFailed = page.status !== 200;
    const report = NexusReport.parse(parseHTML(page.text));
    const has = (g) => !!g && (!!g.letter || typeof g.percent === 'number');
    const whose = NexusScope.detectUser(parseHTML(page.text));
    if (!report.ok) out.gradesFailed = true;
    if (wanted() && report.ok && (!whose || whose === user)) {
      // The report often numbers a course differently from the course list, so the extension's own matching decides which is which.
      const found = NexusReport.match(report, { courses: run.courses, items: run.items });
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
out.payload = NexusShared.payload(items, 'mobile', run.complete, (run.warnings || []).slice(0, 5), { host, courses: run.courses });
return JSON.stringify(out);
