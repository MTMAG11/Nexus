// Notes, bookmarks, GPA setup and what was deleted, between two browsers that only hand each other their values.
import test from 'node:test'; import assert from 'node:assert/strict'; import { browser } from './browser.mjs';
const scope = 'demo.schoology.com|4242', host = 'demo.schoology.com', wait = (ms) => new Promise((r) => setTimeout(r, ms));
const two = async () => { const a = await browser(), b = await browser(); for (const x of [a, b]) await x.run('nx.mutateData(__a, (d) => { d.shared.account = true; }, { quiet: true })', scope); return [a, b]; };
const give = async (from, to) => { const w = await from.run('nx.getData(__a).then((d) => NexusSync.outgoing(d.shared))', scope); await to.run('nx.mutateData(__a.scope, (d) => { NexusSync.absorb(d, __a.host, __a.w, { agree: false }); }, { quiet: true })', { scope, host, w: JSON.parse(JSON.stringify(w)) }); };
const meet = async (a, b) => { for (let i = 0; i < 2; i++) { await give(a, b); await give(b, a); } };
const close = (...x) => x.forEach((b) => b.stop?.());

test('notes, bookmarks and GPA setup are the same in both, and an entered grade stays where it was typed', async () => {
  const [a, b] = await two();
  await a.op('setNote', { key: 'a:5551', text: 'Ask about the lab' }); await a.op('addBookmark', { title: 'Guide', url: `https://${host}/page/9` }); await a.op('addBookmark', { title: 'Unit 2', url: `https://${host}/course/1001/materials?f=77`, courseId: '1001' });
  await a.op('setGpaCourses', { courses: [{ id: 'g1', courseId: '1001', name: 'Course', letter: 'B', percent: 84, credits: 0.5, level: 'ap', period: '', include: true }] }); await meet(a, b); let d = await b.data();
  assert.equal(d.notes['a:5551'].text, 'Ask about the lab'); assert.deepEqual(d.bookmarks.map((x) => x.title).sort(), ['Guide', 'Unit 2']); assert.deepEqual(d.gpaCourses.map((r) => [r.courseId, r.level, r.credits, r.letter, r.percent]), [['1001', 'ap', 0.5, '', null]]);
  await b.op('setBookmarkLabel', { id: d.bookmarks.find((x) => x.title === 'Guide').id, label: 'later' }); await b.op('removeBookmark', { id: d.bookmarks.find((x) => x.title === 'Unit 2').id }); await b.op('setNote', { key: 'a:5551', text: '' }); await meet(a, b); d = await a.data();
  assert.deepEqual(d.bookmarks.map((x) => [x.title, x.label]), [['Guide', 'later']]); assert.deepEqual(d.notes, {}); assert.equal(d.gpaCourses[0].letter, 'B'); close(a, b);
});
test('a note written in two places at once keeps both texts, the same in both, and in turn makes no copies', async () => {
  const [a, b] = await two(); await a.op('setNote', { key: 'a:5551', text: 'Start' }); await meet(a, b); await a.op('setNote', { key: 'a:5551', text: 'Start, on the bus' }); await wait(5); await b.op('setNote', { key: 'a:5551', text: 'Start, at home' }); await meet(a, b);
  const want = 'Start, at home\n\n(other version)\nStart, on the bus'; for (const x of [a, b]) assert.equal((await x.data()).notes['a:5551'].text, want);
  for (let i = 0; i < 3; i++) for (const [x, y] of [[a, b], [b, a]]) { await wait(2); await x.op('setNote', { key: 'a:5551', text: 'turn ' + i + (x === a ? 'a' : 'b') }); await meet(x, y); } assert.equal((await a.data()).notes['a:5551'].text, 'turn 2b'); close(a, b);
});
test('a task deleted in one browser can be put back in the other', async () => {
  const [a, b] = await two(); await a.op('setTask', { id: 't1', patch: { title: 'Poster', date: '2027-01-09' } }); await meet(a, b); await wait(2); await a.op('setTask', { id: 't1', gone: true }); await meet(a, b); let d = await b.data(); const id = Object.keys(d.gone)[0];
  assert.deepEqual(d.tasks, {}); assert.equal(d.gone[id].title, 'Poster'); await wait(2); await b.op('takeBack', { id }); await meet(a, b); for (const x of [a, b]) { d = await x.data(); assert.deepEqual(Object.values(d.tasks).map((t) => [t.title, t.date]), [['Poster', '2027-01-09']]); assert.deepEqual(d.gone, {}); } close(a, b);
});
test('without sharing a deleted task is still there to put back, and nothing is stamped', async () => {
  const a = await browser(); await a.op('setTask', { id: 't1', patch: { title: 'Poster' } }); await a.op('setTask', { id: 't1', gone: true }); await a.op('takeBack', { id: 't1' }); const d = await a.data(); assert.equal(d.tasks.t1.title, 'Poster'); assert.deepEqual(d.shared.values, {}); close(a);
});
