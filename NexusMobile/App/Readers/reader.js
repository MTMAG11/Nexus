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
const items = run.items.map((i) => NexusShared.mergeItem(null, i, Date.now()));
const payload = NexusShared.payload(items, 'mobile', run.complete, (run.warnings || []).slice(0, 5), { host, courses: run.courses });

const out = { user, status: run.status, complete: !!run.complete, more: run.status === 'timeout', payload };
if (args.wantsGrades) {
  try {
    const page = await fetchPage(origin + '/grades/grades');
    const report = NexusReport.parse(parseHTML(page.text));
    const has = (g) => !!g && (!!g.letter || typeof g.percent === 'number');
    const whose = NexusScope.detectUser(parseHTML(page.text));
    if (report.ok && (!whose || whose === user)) {
      out.grades = {};
      for (const c of report.courses) {
        const p = [...c.periods].reverse().find((x) => has(x.grade)), g = has(c.grade) ? c.grade : p && p.grade, id = c.linkId || c.id;
        if (has(g) && /^\d{4,20}$/.test(id)) out.grades[id] = { period: has(c.grade) ? '' : p.name, letter: g.letter || '', pct: typeof g.percent === 'number' ? g.percent : null };
      }
    }
  } catch { out.gradesFailed = true; }
}
return JSON.stringify(out);
