// Schoolwork from the extension into Google Calendar, against the stand-in for Google: only a calendar of its own, no doubles, the student's hand counts, two browsers. node --test
import test from 'node:test'; import assert from 'node:assert/strict'; import { readFileSync } from 'node:fs'; import { google } from './google.mjs'; import { browser } from './browser.mjs';
const H = 3600000, SCOPE = 'demo.schoology.com|4242', NAME = 'nx:put:' + SCOPE, iso = (h) => new Date(Date.now() + h * H).toISOString(), day = (n) => iso(n * 24).slice(0, 10);
const work = (id, h, o = {}) => ({ schoologyId: id, title: 'Work ' + id, courseId: '7', courseName: 'Biology', kind: 'assignment', url: 'https://demo.schoology.com/assignment/' + id, due: iso(h), dueExact: true, ...o });
const start = async (g, more = {}) => {
  const b = await browser({ google: g.base, base: '', fetch: (u, o) => g.fetch(u, o), set: { courses: [{ id: '7', name: 'Biology' }, { id: '8', name: 'Art' }], items: { 1: work('1', 48), 2: work('2', 72, { kind: 'assessment' }), 3: work('3', 96, { courseId: '8', courseName: 'Art' }) }, 'nx:settings': { agreement: { terms: 99, at: 1 }, sync: { timeZone: 'Asia/Tokyo' } }, ...more } });
  return { b, put: (action, m) => b.tell('nxPut', { action, ...m }), round: () => b.run('putRound()') };
};
const shelf = (g) => [...g.shelf().values()].find((c) => c.mine), there = (g) => (shelf(g) ? g.events(shelf(g).id) : []).map((e) => e.summary).sort();
test('the rules are those of the apps', async () => {
  const d = JSON.parse(readFileSync(new URL('../../Contracts/calendar-export-vectors.json', import.meta.url))), { b } = await start(google());
  for (const c of d.cases) {
    const p = await b.run('NexusCalExport.plan(__a.want, __a.found.map(([id, key, writer, turn, print, past]) => ({ id, past, mark: { space: "s", key, writer, turn, print } })), { writer: "m", turn: 1, space: "s", written: {}, out: [], ...__a.book }, 1000000, __a.sure)', c), got = JSON.parse(JSON.stringify(p));
    for (const k of ['standing', 'add', 'change', 'remove']) if (k in c.then) assert.deepEqual(got[k], c.then[k], c.name); if (c.then.out) assert.deepEqual(got.book.out, c.then.out, c.name); if (c.then.written) assert.deepEqual(Object.keys(got.book.written).sort(), c.then.written, c.name); if (c.then.heldAt) assert.equal(got.book.heldAt, c.then.heldAt, c.name);
  }
});
test('in, moved, done, taken out by hand, and out again; the other calendar is never touched', async () => {
  const g = google({ base: 'http://localhost:8899' }); g.event('', { id: 'own', summary: 'Dentist', start: { dateTime: iso(2) }, end: { dateTime: iso(3) } }); const { b, put, round } = await start(g); await b.op('setTask', { id: 'tatlas', patch: { title: 'Atlas', date: day(3) } });
  let r = await put('google'); assert.ok(r.ok, r.error); assert.equal(r.on, true); assert.equal(r.words, ''); assert.deepEqual(there(g), ['Atlas', 'Work 1', 'Work 2', 'Work 3']); const one = g.events(shelf(g).id).find((e) => e.summary === 'Work 1'); assert.equal(one.start.dateTime, iso(48).slice(0, 10) === one.start.dateTime.slice(0, 10) ? one.start.dateTime : ''); assert.match(one.id, /^nekus[0-9a-f]{32}$/); assert.equal(one.transparency, 'transparent'); assert.deepEqual(g.events(shelf(g).id).find((e) => e.summary === 'Atlas').start, { date: day(3) });
  const before = g.calls.length; await round(); assert.ok(g.calls.slice(before).every((c) => c.startsWith('GET')), 'nothing new, nothing written');
  b.kept.items[1].due = iso(60); g.event(shelf(g).id, { ...g.events(shelf(g).id).find((e) => e.summary === 'Work 3'), status: 'cancelled' }); await b.op('toggleComplete', { id: '2', on: true }); await round(); const now = there(g); assert.equal(now.length, 3, now.join()); assert.ok(now.includes('Atlas') && now.includes('Work 1')); assert.equal(Date.parse(g.events(shelf(g).id).find((e) => e.summary === 'Work 1').start.dateTime), Date.parse(b.kept.items[1].due));
  r = await put('state'); assert.equal(r.out, 1); await put('take'); assert.equal(there(g).length, 4); await put('kind', { id: 'tests', on: false }); await put('course', { id: '8', on: false }); await round(); assert.deepEqual(there(g), ['Atlas', 'Work 1']);
  await put('allDay', { on: true }); await round(); assert.ok(g.events(shelf(g).id).every((e) => e.start.date)); assert.deepEqual(g.events('').map((e) => e.summary), ['Dentist']);
  // What Nexus put there is not shown in Nexus a second time.
  const d = await b.tell('nxDays', { action: 'google' }); assert.ok(d.ok, d.error); await b.tell('nxDays', { action: 'show', id: shelf(g).id, on: true }); assert.deepEqual([...b.run('NexusGoogleDays.events(__a, NexusAssignments.schoolClock({}, "Asia/Tokyo"))', b.kept['nx:days:' + SCOPE])].map((e) => e.title), ['Dentist']);
  r = await put('leave', { on: true }); assert.equal(r.on, false); assert.deepEqual(there(g), []); assert.equal(b.vault.has(NAME), false); assert.ok(!g.calls.some((c) => c.includes('/revoke'))); assert.deepEqual(g.events('').map((e) => e.summary), ['Dentist']);
  assert.ok(!JSON.stringify(await b.run('NexusBackup.build(__a, { scope: "demo.schoology.com|4242", product: "t", manifest: "1", now: Date.now() })', b.kept)).includes('nekus'));
});
test('two browsers, one calendar; a box left unchecked; signed out; a school that says no', async () => {
  const g = google({ base: 'http://localhost:8899' }), a = await start(g), c = await start(g, { items: {} }); await a.put('google'); let r = await c.put('google'); assert.equal(r.standing, 'other'); assert.equal([...g.shelf().values()].filter((x) => x.mine).length, 1); assert.equal(there(g).length, 3, 'a browser that knows nothing empties nothing');
  c.b.kept.items = a.b.kept.items; r = await c.put('take'); assert.equal(r.standing, 'fine'); assert.equal(there(g).length, 3); await a.round(); assert.equal((await a.put('state')).standing, 'other');
  g.out = true; g.expire(); await c.round(); r = await c.put('state'); assert.equal(r.again, true); assert.equal(there(g).length, 3); g.out = false; r = await c.put('google'); assert.equal(r.words, '');
  g.less = 'https://www.googleapis.com/auth/calendar.calendarlist.readonly'; const d = await start(g); r = await d.put('google'); assert.equal(r.ok, false); assert.match(r.error, /both boxes/); g.less = ''; g.school = true; r = await d.put('google'); assert.match(r.error, /school/); assert.equal(d.b.kept[NAME], undefined);
});
test('a change that arrives while everything is taken out puts nothing back, and another Google account leaves the old one empty', async () => {
  const g = google({ base: 'http://localhost:8899' }), { b, put, round } = await start(g); await put('google'); assert.equal(there(g).length, 3); let also = null;
  g.fail = (m) => { if (m === 'DELETE' && !also) { b.kept.items[1].title = 'Moved'; also = round(); } return null; }; await put('leave', { on: true }); await also; g.fail = null; await round(); assert.ok(also); assert.deepEqual(there(g), []);
  await put('google'); assert.equal(there(g).length, 3); g.picks = 'other@example.org'; const r = await put('google'); g.picks = ''; assert.equal(r.email, 'other@example.org'); assert.deepEqual(there(g), []); const c = [...g.shelf('other@example.org').values()].find((x) => x.mine); assert.equal(g.events(c.id, 'other@example.org').length, 3);
});
