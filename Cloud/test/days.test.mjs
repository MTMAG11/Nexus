// Google Calendar in the extension, against the stand-in for Google: a sign-in of its own, what was chosen, only what is new, no connection, and nobody else's. node --test
import test from 'node:test'; import assert from 'node:assert/strict'; import { google } from './google.mjs'; import { browser } from './browser.mjs';
const H = 3600000, at = (h) => ({ dateTime: new Date(Date.now() + h * H).toISOString() }), day = (n) => new Date(Date.now() + n * 24 * H).toISOString().slice(0, 10), SCOPE = 'demo.schoology.com|4242', NAME = 'nx:days:' + SCOPE;
const start = async () => {
  const g = google({ base: 'http://localhost:8899' }); let on = true; const go = async (u, o) => { if (!on) throw new TypeError('offline'); return g.fetch(u, o); };
  g.calendar('team', { summary: 'Team', selected: true, backgroundColor: '#0b8043' }); g.calendar('quiet', { summary: 'Other' });
  g.event('', { id: 'e1', summary: 'Dentist', start: at(2), end: at(3), htmlLink: 'https://calendar.google.com/x' }); g.event('team', { id: 'e2', summary: 'Practice', start: at(4), end: at(5) }); g.event('team', { id: 'e1b', iCalUID: 'e1@google.com', summary: 'Dentist again', start: at(2), end: at(3) }); g.event('', { id: 'e4', summary: 'Camp', start: { date: day(1) }, end: { date: day(3) } }); g.event('', { id: 'e5', summary: 'No', start: at(1), end: at(2), attendees: [{ self: true, responseStatus: 'declined' }] });
  const b = await browser({ google: g.base, base: '', fetch: go }), days = async (action, m) => b.tell('nxDays', { action, ...m }), ev = () => b.run('NexusGoogleDays.events(__a, NexusAssignments.schoolClock({}, "Asia/Tokyo"))', b.kept[NAME]), titles = () => [...ev()].map((e) => e.title).sort();
  return { g, b, days, ev, titles, off: () => { on = false; }, on: () => { on = true; } };
};
test('what Google shows, once, read only, and only what changed after that', async () => {
  const { g, b, days, ev, titles } = await start(), r = await days('google'); assert.ok(r.ok, r.error); assert.equal(r.email, 'student@example.org'); assert.deepEqual(r.calendars.map((c) => [c.title, c.on]), [['student@example.org', true], ['Other', false], ['Team', true]]);
  assert.deepEqual(titles(), ['Camp', 'Dentist', 'Practice']); const camp = [...ev()].find((e) => e.title === 'Camp'); assert.deepEqual([camp.start, camp.end, camp.allDay], [day(1), day(2), true]); const d = [...ev()].find((e) => e.title === 'Dentist'); assert.equal(d.start, new Date(Date.parse(at(2).dateTime) + 9 * H).toISOString().slice(0, 16)); assert.equal(d.link, 'https://calendar.google.com/x');
  g.event('team', { id: 'e2', status: 'cancelled' }); g.event('', { id: 'e6', summary: 'New', start: at(6), end: at(7) }); await b.run('daysTried=0'); g.calls.length = 0; assert.ok((await days('look')).ok); assert.deepEqual(titles(), ['Camp', 'Dentist', 'New']); assert.ok(g.calls.every((c) => c.startsWith('GET ') && c.includes('/calendar/')), g.calls.join());
  g.forget(); await b.run('daysTried=0'); await days('look'); assert.deepEqual(titles(), ['Camp', 'Dentist', 'New']);
});
test('chosen calendars, no connection, and stopping', async () => {
  const { g, b, days, titles, off, on } = await start(); await days('google'); g.event('quiet', { id: 'q', summary: 'Quiet', start: at(3), end: at(4) });
  await days('show', { id: 'quiet', on: true }); await days('show', { id: 'team', on: false }); assert.deepEqual(titles(), ['Camp', 'Dentist', 'Quiet']);
  off(); await b.run('daysTried=0'); let r = await days('look'); assert.equal(r.trouble, 'busy'); assert.deepEqual(titles(), ['Camp', 'Dentist', 'Quiet']); on(); await b.run('daysTried=0'); r = await days('look'); assert.equal(r.trouble, '');
  r = await days('google'); assert.deepEqual(r.calendars.filter((c) => c.on).map((c) => c.title), ['student@example.org', 'Other']);      // the same account again keeps the choice
  await days('leave'); assert.equal(b.kept[NAME], undefined); assert.equal(b.vault.has(NAME), false); assert.ok(!g.calls.some((c) => c.includes('/revoke')));
});
test('one calendar that Google has trouble with does not hold up the others', async () => {
  const { g, b, days, titles } = await start(); await days('google'); g.calendar('team', { broken: true }); g.event('', { id: 'e7', summary: 'New', start: at(6), end: at(7) }); await b.run('daysTried=0'); let r = await days('look'); assert.equal(r.trouble, 'busy'); assert.deepEqual(titles(), ['Camp', 'Dentist', 'New', 'Practice']);
  g.calendar('team', { broken: false }); g.event('team', { id: 'e2', status: 'cancelled' }); await b.run('daysTried=0'); r = await days('look'); assert.equal(r.trouble, ''); assert.deepEqual(titles(), ['Camp', 'Dentist', 'New']);
});
test('a permission of its own, and never for a page of the school', async () => {
  const { g, b, days } = await start(); g.less = 'https://www.googleapis.com/auth/calendar.events.readonly'; let r = await days('google'); assert.equal(r.ok, false); assert.match(r.error, /both boxes/); assert.equal(b.kept[NAME], undefined); g.less = '';
  await days('google'); assert.ok(!JSON.stringify(await b.run('NexusBackup.build(__a, { scope: "demo.schoology.com|4242", product: "t", manifest: "1", now: Date.now() })', b.kept)).includes('Dentist'));
});
