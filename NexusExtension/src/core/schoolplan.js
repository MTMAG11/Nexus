// A school's own days, bells and dates, to be passed on to others: the format `nexus-school-days`. It has room for what a school publishes and for nothing about a student: no class
// names, rooms, teachers or notes. The service (Cloud/) reads the same file, so what one accepts the other does.
(function (root) {
  'use strict';
  const KINDS = ['classPeriod', 'lunch', 'breakTime', 'advisory', 'free', 'passing', 'other'], LIMIT = 60_000;
  const words = (s, n) => (typeof s === 'string' ? s : '').replace(/[<>\u0000-\u001f\u007f\u200e\u200f\u202a-\u202e\u2066-\u2069]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, n);
  const date = (s) => { const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(s || '')); if (!m) return ''; const d = new Date(Date.UTC(+m[1], +m[2] - 1, +m[3])); return Number.isFinite(+d) && d.toISOString().slice(0, 10) === m[0] ? m[0] : ''; };
  const days = (a, b) => (Date.parse(b) - Date.parse(a)) / 86400000, minute = (n) => Number.isInteger(n) && n >= 0 && n <= 1440;
  /** { ok, plan, errors }. The plan holds the known fields only, whatever came with them. */
  function check(input) {
    const errors = [], need = (ok, text) => { if (!ok) errors.push(text); return ok; }, v = input && typeof input === 'object' && !Array.isArray(input) ? input : {}, s = v.school && typeof v.school === 'object' ? v.school : {};
    if (v.format !== 'nexus-school-days') return { ok: false, errors: ['This is not a school schedule from Nexus.'] };
    if (v.version !== 1) return { ok: false, errors: ['This schedule was made with a newer Nexus. Update Nexus to use it.'] };
    if (JSON.stringify(v).length > LIMIT) return { ok: false, errors: ['This schedule is too large.'] };
    const school = { name: words(s.name, 80), part: words(s.part, 40), city: words(s.city, 60), region: words(s.region, 40), country: words(s.country, 40), source: words(s.source, 200) };
    need(school.name.length >= 3, 'Which school is it?'); need(school.city && school.region, 'Add the city and the state, so that others find the right school.');
    if (school.source && !/^https:\/\/[^\s"']+$/.test(school.source)) { errors.push('The page with the bell schedule must begin with https://.'); school.source = ''; }
    const start = date(v.start), end = date(v.end); need(start && end && end > start && days(start, end) <= 400, 'The school year needs a first and a last day.');
    const pattern = v.pattern === 'weekly' ? 'weekly' : 'rotation', weekdays = [...new Set(Array.isArray(v.weekdays) ? v.weekdays : [2, 3, 4, 5, 6])].filter((d) => Number.isInteger(d) && d >= 1 && d <= 7).sort(); need(weekdays.length, 'Choose the days with school.');
    const list = (Array.isArray(v.days) ? v.days : []).slice(0, 20).map((d) => { const [name, blocks] = Array.isArray(d) ? d : []; return [words(name, 30), (Array.isArray(blocks) ? blocks : []).slice(0, 24).map((b) => (Array.isArray(b) ? [words(b[0], 30), KINDS.includes(b[1]) ? b[1] : 'other', b[2], b[3]] : [])).filter((b) => b.length).sort((a, b) => a[2] - b[2])]; });
    need(list.length, 'The schedule has no days yet.');
    for (const [name, blocks] of list) {
      need(name, 'Every day needs a name.'); need(blocks.length || list.length > 1, 'The schedule has no times yet.');
      if (!blocks.every((b) => b[0] && minute(b[2]) && minute(b[3]) && b[3] > b[2])) errors.push(`${name || 'A day'} has a time that ends before it begins.`); else for (let i = 1; i < blocks.length; i++) if (blocks[i][2] < blocks[i - 1][3]) { errors.push(`${name}: ${blocks[i - 1][0]} and ${blocks[i][0]} are at the same time.`); break; }
    }
    if (pattern === 'weekly') need(list.length === weekdays.length, 'A weekly schedule needs one day for each school day of the week.');
    const periods = [...new Set(list.flatMap(([, l]) => l.filter((b) => b[1] === 'classPeriod').map((b) => b[0])))], anchors = [...new Set((Array.isArray(v.anchors) ? v.anchors : []).map(date))].filter((d) => d && d >= start && d <= end).sort().slice(0, 12);
    const closed = (Array.isArray(v.closed) ? v.closed : []).slice(0, 60).map((c) => (Array.isArray(c) ? [words(c[0], 40) || 'No school', date(c[1]), date(c[2] || c[1])] : [])).filter((c) => c[1] && c[2] && c[2] >= c[1] && c[2] >= start && c[1] <= end).sort((a, b) => (a[1] < b[1] ? -1 : 1));
    return { ok: !errors.length, errors: [...new Set(errors)], plan: { format: 'nexus-school-days', version: 1, school, start, end, pattern, weekdays, periods, days: list, anchors: anchors.length ? anchors : [start], closed } };
  }
  const title = (p) => p.school.name + (p.school.part ? ', ' + p.school.part : ''), year = (p) => (p.start.slice(0, 4) === p.end.slice(0, 4) ? p.start.slice(0, 4) : p.start.slice(0, 4) + '-' + p.end.slice(2, 4));
  root.NexusSchoolPlan = { KINDS, check, title, year, words };
})(globalThis);
