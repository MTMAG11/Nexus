// What a student keeps of the feedback they sent: sealed, complete, and enough to take every report back. The extension's own worker against the service on this computer, with invented words.
import { test, before, after } from 'node:test'; import assert from 'node:assert/strict'; import { start } from '../local.mjs'; import { ip, read } from './help.mjs'; import { browser } from './browser.mjs';
const SCOPE = 'demo.schoology.com|4242', LIST = 'nx:feedback', eq = assert.deepEqual, SITE = 'https://nexus-for-school.pages.dev'; let s; const all = [];
before(async () => { s = await start({ api: { SITE_ORIGINS: SITE, FEEDBACK_A_DAY: '100000' } }); }); after(() => { for (const b of all) b.stop(); return s.stop(); });
const hex = (n) => n.toString(16).padStart(32, '0'), rec = (n) => String(n).padStart(43, 'r'), go = async (o = {}) => { const b = await browser({ base: 'http://localhost:1', fetch: (u, x) => (o.away ? Promise.reject(new TypeError('away')) : s.fetch(String(u).replace('http://localhost:1', ''), { ...x, headers: { ...x.headers, ...ip() }, redirect: 'manual', signal: undefined })), ...o }); all.push(b);
  await b.run('(takeStand = async (m, x) => { stood.set(x, { turn, scope: typeof m.as === "string" ? m.as : null }); })'); return b; };      // the school vouches for the account: that has tests of its own
const ask = (b, action, more = {}) => b.tell('nxFeedback', { action, as: SCOPE, ...more }), say = (b, n, text = 'Invented words number ' + n) => ask(b, 'send', { item: { id: hex(n), receipt: rec(n), kind: 'bug', text } }), there = (n) => s.db.prepare('SELECT 1 FROM feedback WHERE id = ?').bind(hex(n)).first().then(Boolean);

test('what is kept about feedback cannot be read where it lies', async () => {
  const b = await go(); eq((await say(b, 1, 'A private sentence.')).ok, true); await s.db.prepare("UPDATE feedback SET reply = 'A private answer.' WHERE id = ?").bind(hex(1)).run(); eq((await ask(b, 'check')).items[0].reply, 'A private answer.');
  const raw = Buffer.concat([...b.vault.raw.values()].filter((v) => v.sealed).map((v) => Buffer.from(v.sealed))).toString('latin1'); for (const w of ['private', rec(1), hex(1), 'demo.schoology']) assert.ok(!raw.includes(w), w); eq([...b.vault.raw.entries()].filter(([k, v]) => k !== ' key' && !v.sealed), []); eq(b.vault.raw.get(' key').extractable, false); eq(b.vault.get(LIST)[0].receipt, rec(1)); assert.ok(!JSON.stringify(b.kept).includes(rec(1)));
  assert.ok(!JSON.stringify(await ask(b, 'list')).includes(rec(1)), 'a page never gets a receipt');
});
test('receipts of earlier versions are taken over whole, from both places they lay in', async () => {
  const old = (n) => ({ scope: SCOPE, id: hex(n), receipt: rec(n), kind: 'bug', text: 'Old ' + n, at: Date.now() - n * 1000, status: 'new', reply: '' }), b = await go({ set: { [LIST]: [old(101), old(102)] } }); b.vault.raw.set(LIST, [old(102), old(103)]);
  eq((await ask(b, 'list')).items.map((x) => x.id).sort(), [101, 102, 103].map(hex)); eq([LIST in b.kept, !!b.vault.raw.get(LIST).sealed], [false, true]); eq(b.vault.get(LIST).map((x) => x.receipt).sort(), [101, 102, 103].map(rec)); await ask(b, 'list'); eq(b.vault.get(LIST).length, 3, 'a second look adds nothing');
});
test('many at once: none is lost, whatever else is going on', async () => {
  const b = await go(), ids = Array.from({ length: 12 }, (_, i) => 200 + i); await say(b, 199); await Promise.all([...ids.map((n) => say(b, n)), ask(b, 'check'), ask(b, 'replies'), ask(b, 'takeBack', { id: hex(199) })]);
  eq(b.vault.get(LIST).map((x) => x.id).sort(), ids.map(hex)); eq(await there(199), false);
});
test('however long the list is, every report can still be taken back', async () => {
  const b = await go(), l = Array.from({ length: 260 }, (_, i) => ({ scope: i % 2 ? SCOPE : 'demo.schoology.com|5151', id: hex(1000 + i), receipt: rec(1000 + i), kind: 'bug', text: 'x', at: Date.now() - i * 1000, status: 'new', reply: '' })); await say(b, 300); b.vault.set(LIST, [...l.slice(0, 259), ...b.vault.get(LIST), l[259]]);
  await say(b, 301); eq(b.vault.get(LIST).length, 262); eq((await ask(b, 'list')).items.length, 132); eq((await ask(b, 'takeBack', { id: hex(300) })).ok, true); eq([await there(300), b.vault.get(LIST).length], [false, 261]);
});
test('a service that is away keeps the receipt; what cannot be opened is not written over', async () => {
  const o = {}, b = await go(o); await say(b, 400); const c = await go({ fetch: () => Promise.reject(new TypeError('away')) }); c.vault.raw.set(LIST, [{ scope: SCOPE, id: hex(400), receipt: rec(400), at: Date.now(), status: 'new', reply: '' }]); eq((await ask(c, 'takeBack', { id: hex(400) })).ok, false); eq(c.vault.get(LIST).length, 1);
  const box = b.vault.raw.get(LIST), bad = { sealed: box.sealed.map((x, i) => (i === 20 ? x ^ 1 : x)) }; b.vault.raw.set(LIST, bad); const r = await say(b, 401); eq([r.ok, r.kept, r.code], [true, false, `${hex(401)}.${rec(401)}`], 'sent, and its code is handed over instead'); eq(b.vault.raw.get(LIST), bad);
  const k = b.vault.raw.get(' key'); b.vault.raw.delete(' key'); b.vault.raw.set(LIST, box); await say(b, 402); eq([b.vault.raw.has(' key'), b.vault.raw.get(LIST)], [false, box], 'no second key is made'); b.vault.raw.set(' key', k); eq((await ask(b, 'list')).items.length, 1);
});
test('whose account it is cannot be told: the code alone answers and deletes, also from the website', async () => {
  const b = await go(), r = await b.tell('nxFeedback', { action: 'send', item: { id: hex(500), receipt: rec(500), kind: 'bug', text: 'Nobody knows who this is.' } }); eq([r.ok, r.kept, r.code], [true, false, `${hex(500)}.${rec(500)}`]); eq(b.vault.has(LIST), false);
  const n = await go({ scope: '' }), q = await n.tell('nxFeedback', { action: 'send', item: { id: hex(510), receipt: rec(510), kind: 'bug', text: 'Sent before anybody signed in.' } }); eq([q.ok, q.code], [true, `${hex(510)}.${rec(510)}`], 'no account open: its list is out of sight later, so the code goes along'); eq('code' in await say(b, 511), false);
  const [id, receipt] = r.code.split('.'), as = (method, code, origin = SITE) => s.fetch('/v1/feedback/' + id, { method, headers: { authorization: 'Receipt ' + code, origin } }), pre = await s.fetch('/v1/feedback/' + id, { method: 'OPTIONS', headers: { origin: SITE, 'access-control-request-method': 'DELETE' } });
  eq([pre.status, pre.headers.get('access-control-allow-origin'), /DELETE/.test(pre.headers.get('access-control-allow-methods')), /authorization/.test(pre.headers.get('access-control-allow-headers'))], [204, SITE, true, true]); eq((await as('GET', receipt, 'https://evil.example')).headers.get('access-control-allow-origin'), null);
  await s.db.prepare("UPDATE feedback SET reply = 'Found it.' WHERE id = ?").bind(id).run(); eq((await read(await as('GET', receipt))).reply, 'Found it.'); for (const m of ['GET', 'DELETE']) eq((await as(m, rec(501))).status, 404); eq(await there(500), true); eq((await as('DELETE', receipt)).status, 200); eq([await there(500), (await as('GET', receipt)).status], [false, 404]);
});
