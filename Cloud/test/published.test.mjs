// The version students already have, with the service as it is now, set up like the public one: nothing we put on the server may break an extension that is already installed.
import { test, before, after } from 'node:test'; import assert from 'node:assert/strict'; import { execFileSync } from 'node:child_process'; import { mkdtempSync, mkdirSync, rmSync, writeFileSync } from 'node:fs'; import { tmpdir } from 'node:os'; import { dirname, join } from 'node:path';
import { start, statements } from '../local.mjs'; import { browser } from './browser.mjs'; import { readFileSync } from 'node:fs'; import { b64, hex, rnd } from './help.mjs';
const PUBLIC = '5d77976', OLD = '0004', repo = new URL('../..', import.meta.url).pathname, git = (...a) => execFileSync('git', ['-C', repo, ...a], { maxBuffer: 5e8 }), eq = assert.deepEqual;
const config = JSON.parse(readFileSync(new URL('../api/wrangler.jsonc', import.meta.url), 'utf8').replace(/^\s*\/\/.*$/gm, '')).env.production; let dir, s, b;
before(async () => {
  dir = mkdtempSync(join(tmpdir(), 'nexus-public-')); for (const f of git('ls-tree', '-r', '--name-only', PUBLIC, 'NexusExtension/src/').toString().trim().split('\n').filter((f) => f.endsWith('.js'))) { const to = join(dir, f.slice('NexusExtension/src/'.length)); mkdirSync(dirname(to), { recursive: true }); writeFileSync(to, git('show', `${PUBLIC}:${f}`)); }
  s = await start({ alone: true, closed: true, old: OLD, api: { CLOSED: config.vars.CLOSED, FEEDBACK_A_DAY: config.vars.FEEDBACK_A_DAY, PICTURES: config.vars.PICTURES } }); await s.db.prepare("UPDATE flags SET value = 1 WHERE name = 'feedback'").run();
  b = await browser({ src: dir + '/', base: s.url, set: { 'nx:scope': null } });
}); after(async () => { b && b.stop(); s && await s.stop(); dir && rmSync(dir, { recursive: true, force: true }); });
const send = (text, more = {}) => b.tell('nxFeedback', { action: 'send', item: { id: hex(rnd(16)), receipt: b64(rnd(32)), kind: 'bug', area: 'home', text, ...more } });
const all = async (q) => (await s.db.prepare(q).all()).results;
const round = async (text) => {
  const r = await send(text, { contact: 'me@example.com' }); assert.ok(r.ok, JSON.stringify(r)); eq((await b.tell('nxFeedback', { action: 'check' })).items.find((x) => x.id === r.id).status, 'new');
  await s.db.prepare("UPDATE feedback SET status = 'done', reply = 'It is fixed.' WHERE id = ?").bind(r.id).run(); const c = (await b.tell('nxFeedback', { action: 'check' })).items.find((x) => x.id === r.id); eq([c.status, c.reply], ['done', 'It is fixed.']); return r.id;
};
let kept;
test('the public version sends, hears the answer and sees the notices, before the tables are changed', async () => { kept = await round('Something from before the update.'); const r = await b.tell('nxFeedback', { action: 'notices' }); eq(r, { ok: true, items: [] }); });
test('new tables take nothing of what was there', async () => {
  const names = (await all("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE '\\_%' ESCAPE '\\' AND name NOT LIKE 'sqlite%'")).map((x) => x.name), was = {}; for (const n of names) was[n] = await all(`SELECT * FROM "${n}"`); assert.ok(was.feedback.length === 1 && was.flags.length);
  const more = statements('migrations', null, OLD); assert.ok(more.length, 'nothing newer than the public tables'); await s.db.batch(more.map((x) => s.db.prepare(x)));
  for (const n of names) { const now = await all(`SELECT * FROM "${n}"`), ids = new Set(now.map((x) => JSON.stringify(Object.fromEntries(Object.keys(was[n][0] || {}).map((k) => [k, x[k]]))))); for (const x of was[n]) assert.ok(ids.has(JSON.stringify(x)), `${n}: a row is not as it was`); }
});
test('and after', async () => { await round('Something from after the update.'); const r = await b.tell('nxFeedback', { action: 'takeBack', id: kept }); eq(r, { ok: true }); eq((await all(`SELECT 1 FROM feedback WHERE id = '${kept}'`)).length, 0); });
test('what is not open does not exist there, and breaks nothing beside it', async () => {
  for (const p of ['/v1/themes', '/v1/schedules', '/v1/accounts', '/v1/creators', '/dav/x']) eq((await s.fetch(p)).status, 404, p);
  await s.db.prepare('UPDATE flags SET value = 1').run(); for (const p of ['/v1/themes', '/v1/schedules', '/v1/accounts']) eq((await s.fetch(p)).status, 404, p + ' with every switch on'); await round('While everything else is switched on.');
  const w = await s.mf.getWorker('api'); await w.scheduled({ cron: '17 9 * * *' }); await new Promise((d) => setTimeout(d, 200)); eq(await all("SELECT place, text FROM faults"), []);
});
test('feedback switched off: the public version says so and loses nothing', async () => { await s.db.prepare("UPDATE flags SET value = 0 WHERE name = 'feedback'").run(); const r = await send('While it is closed.'); eq(r.ok, false); assert.ok(r.error.length > 10); });
