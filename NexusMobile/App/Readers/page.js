// Asks the signed-in school for one page the student wants to look at now, and returns what it says. Reads only.   args: origin, local, kind, url
const origin = args.origin, ask = args.local ? args.url.replace(origin, '') : args.url;
const r = await fetch(ask, { credentials: 'same-origin', signal: AbortSignal.timeout(20000) });
const body = await r.text(), landed = args.local ? r.url.replace(location.origin, origin) : r.url;
const isJSON = /json/.test(r.headers.get('content-type') || '') || /^\s*\{/.test(body);
let html = body; if (isJSON) { try { const j = JSON.parse(body); html = typeof j.output === 'string' ? j.output : typeof j.content === 'string' ? j.content : ''; } catch { html = ''; } }
const doc = new DOMParser().parseFromString(html, 'text/html');
if (/\/login|\/register/.test(new URL(landed).pathname) || doc.querySelector('input[type=password]') || new URL(landed).host !== new URL(origin).host) return JSON.stringify({ problem: 'login' });
if (r.status === 403) return JSON.stringify({ problem: 'closed' });
if (r.status !== 200) return JSON.stringify({ problem: 'status', status: r.status });
const C = NexusCourse;
switch (args.kind) {
  case 'materials': return JSON.stringify({ ...C.materials(doc, landed), sections: C.sections(doc, landed) });
  case 'grades': { const g = C.report(doc); return JSON.stringify(g.ok ? { found: true, course: g.courses[0], left: g.dropped } : { found: false }); }
  case 'feed': return JSON.stringify(C.feed(doc, landed));
  case 'members': return JSON.stringify(C.members(doc, landed));
  case 'assignment': return JSON.stringify(C.assignment(doc, landed, args.preview));
  case 'target': return JSON.stringify(C.target(doc, landed));
}
return JSON.stringify({ problem: 'kind' });
