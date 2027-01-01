// Betas, from a draft in the dashboard to what the website may see. Everything here is invented; no address leads anywhere.
import { test, before, after } from 'node:test'; import assert from 'node:assert/strict'; import { start } from '../local.mjs'; import { J, ip, read, held } from './help.mjs'; import { passkey } from './passkey.mjs'; import { drive } from '../src/betas.js'; import { BETA_ID, copyOf } from '../src/feedback.js';
const WORD = 'a-word-that-is-long-enough', eq = assert.deepEqual, URL_ = 'https://drive.google.com/file/d/' + 'Ab1_-'.repeat(6) + '/view?usp=sharing', STORE = 'p'.repeat(32); let s, me, key;
const go = (p, m = 'GET', v, h = {}) => s.admin('/api/' + p, { method: m, headers: { ...me, ...(m === 'GET' ? {} : { origin: s.side, 'x-nexus-admin': '1', 'content-type': 'application/json' }), ...h }, body: m === 'GET' ? undefined : JSON.stringify(v || {}) }).then(read), seen = async () => (await read(await s.fetch('/v1/beta', { headers: ip() }))).latest;
const full = { version: '1.5.0', build: '2026-12-31 a2a2262', day: '2027-01-01', url: URL_, notes: '- First thing\n\n• Second thing', issues: 'One problem' };
before(async () => {
  s = await start({ api: { STORE_ID: STORE }, admin: { ADMIN_BOOTSTRAP: WORD, RP_ID: 'admin.test' } }); key = passkey(s.side, 'admin.test'); const h = { origin: s.side, 'x-nexus-admin': '1', 'content-type': 'application/json' }, post = (p, v) => s.admin('/api/' + p, { method: 'POST', headers: h, body: JSON.stringify(v) });
  const o = await (await post('register/options', { word: WORD })).json(); me = await held(await post('register', { word: WORD, name: 'Test', key: key.make(o) }));
}); after(() => s.stop());

test('only a real link to Google Drive is one', () => {
  const k = 'x'.repeat(28); for (const u of [URL_, `https://drive.google.com/drive/folders/${k}`, `https://drive.google.com/drive/u/0/folders/${k}?usp=sharing`, `https://drive.google.com/uc?export=download&id=${k}`, `https://drive.google.com/open?id=${k}`]) eq(drive(u), u); eq(drive(''), '');
  for (const u of ['https://drive.google.com/', 'https://drive.google.com/file/d/…', 'https://drive.google.com/file/d/abc/view', `http://drive.google.com/file/d/${k}`, `https://drive.google.com.evil.example/file/d/${k}`, `https://a@drive.google.com/file/d/${k}`, `https://drive.google.com:444/file/d/${k}`, `https://evil.example/file/d/${k}`, 'javascript:alert(1)', 'later']) assert.throws(() => drive(u), /Google Drive/, u);
});
test('nobody gets to the betas without the passkey, and there is nothing to change from outside', async () => {
  for (const [p, m] of [['betas', 'GET'], ['betas', 'POST'], ['betas/x', 'PATCH'], ['betas/x', 'DELETE']]) eq((await go(p, m, full, { cookie: '', 'x-nexus-tab': '' })).status, 401); eq((await go('betas', 'POST', full, { origin: 'https://evil.example' })).status, 403);
  for (const m of ['POST', 'PUT', 'PATCH', 'DELETE']) assert.ok([404, 405].includes((await s.fetch('/v1/beta', { ...J(full, ip(), m) })).status)); eq((await s.fetch('/v1/betas', { headers: ip() })).status, 404);
});
test('a draft stays in the dashboard, and goes out only when it is whole', async () => {
  eq(await seen(), null); eq((await go('betas', 'POST', { version: 'soon' })).status, 400); const a = await go('betas', 'POST', { version: '1.5.0' }); eq(a.status, 200); eq(await seen(), null);
  for (const v of [{}, { url: URL_ }, { url: URL_, notes: 'x' }]) eq((await go('betas/' + a.id, 'PATCH', { ...v, status: 'live' })).status, 400); for (const v of [{ url: 'https://example.com/n.zip' }, { day: '2027-02-31' }, { build: 'mine' }, { status: 'gone' }, { status: 'draft' }, {}]) eq((await go('betas/' + a.id, 'PATCH', v)).status, 400);
  eq((await go('betas/' + a.id, 'PATCH', full)).status, 200); eq(await seen(), null, 'a whole draft is still a draft'); eq((await go('betas/' + a.id, 'PATCH', { status: 'live' })).status, 200);
  eq(await seen(), { version: '1.5.0', build: '2026-12-31 a2a2262', day: '2027-01-01', url: URL_, notes: ['First thing', 'Second thing'], issues: ['One problem'] }, 'these fields and no others');
  eq((await go('betas/' + a.id, 'PATCH', { issues: '' })).status, 200); eq((await seen()).issues, []); eq((await go('betas/' + a.id, 'PATCH', { url: '' })).status, 400); eq((await seen()).url, URL_); eq((await go('betas/' + a.id, 'PATCH', { status: 'draft' })).status, 400); eq((await go('betas/' + a.id, 'DELETE')).status, 409);
});
test('the newest is shown, and the one before it again when that is withdrawn', async () => {
  const b = await go('betas', 'POST', { ...full, version: '1.6.0', notes: 'Secret until it is out' }); eq((await seen()).version, '1.5.0'); await go('betas/' + b.id, 'PATCH', { status: 'live' }); eq([(await seen()).version, (await go('betas')).shown], ['1.6.0', b.id]);
  eq((await go('betas/' + b.id, 'PATCH', { status: 'withdrawn' })).status, 200); eq((await seen()).version, '1.5.0'); const a = (await go('betas')).items.find((x) => x.version === '1.5.0'); await go('betas/' + a.id, 'PATCH', { status: 'withdrawn' }); eq(await seen(), null); eq((await go('betas')).items.length, 2, 'the list keeps both');
  const c = await go('betas', 'POST', { version: '1.7.0' }); eq((await go('betas/' + c.id, 'DELETE')).status, 200); eq((await go('betas/' + c.id, 'PATCH', { notes: 'x' })).status, 404); const said = (await go('audit?quiet=1')).items.map((x) => x.what); for (const w of ['wrote a beta', 'published a beta', 'changed a beta', 'withdrew a beta', 'deleted a draft beta']) assert.ok(said.includes(w), w);
});
test('what everybody sees needs the passkey once more when it was used a while ago', async () => {
  const d = await go('betas', 'POST', full); await s.db.prepare('UPDATE sessions SET sure = 0').run(); eq((await go('betas/' + d.id, 'PATCH', { notes: 'A draft may change' })).status, 200); eq((await go('betas/' + d.id, 'PATCH', { status: 'live' })).error.code, 'confirm'); eq(await seen(), null);
});
test('feedback says which copy it came from only when the browser said so', async () => {
  const send = async (v, origin) => { const r = await read(await s.fetch('/v1/feedback', J({ kind: 'bug', product: 'extension', version: '1.5.0', text: 'Something number ' + Math.random(), ...v }, { ...ip(), ...(origin ? { origin } : {}) }))); eq(r.status, 201); return r.id; }, id = (x) => 'chrome-extension://' + x;
  const beta = await send({}, id(BETA_ID)), store = await send({}, id(STORE)), other = await send({}, id('a'.repeat(32))), none = await send({ channel: 'beta' }), site = await send({ product: 'website' }); const of = async (x) => (await go('feedback/' + x)).channel;
  eq([await of(beta), await of(store), await of(other), await of(none), await of(site)], ['beta', 'stable', '', '', '']); eq(copyOf('desk', id(BETA_ID), {}), ''); eq(copyOf('extension', id('b'.repeat(32)), { STORE_ID: '' }), ''); const ids = async (q) => (await go('feedback?' + q)).items.map((x) => x.id).sort();
  eq(await ids('channel=beta'), [beta]); eq(await ids('channel=stable'), [store]); eq(await ids('channel=unknown'), [other, none, site].sort()); const v = (await go('versions')).items.find((x) => x.product === 'extension'); eq([v.n, v.beta, v.stable], [4, 1, 1]);
});
