// What somebody may try who is not the student: with a stolen device, an old key, a wrong code, two requests at once, or a great many of them.
import { share } from '../src/feedback.js'; import { test, before, after } from 'node:test'; import assert from 'node:assert/strict'; import { mkdtempSync, rmSync, readFileSync } from 'node:fs'; import { tmpdir } from 'node:os'; import { join } from 'node:path'; import { start } from '../local.mjs'; import { J, creator, account, b64, hex, ip, read, rnd } from './help.mjs';
let s; before(async () => { s = await start(); }); after(() => s.stop()); const eq = assert.deepEqual, B = (t) => ({ authorization: 'Bearer ' + t }), basic = (t) => { const [, id, d, k] = t.split('.'); return { authorization: 'Basic ' + Buffer.from(`${id}:${d}.${k}`).toString('base64') }; };
const later = async (dir, days, work) => { const x = await start({ persist: dir, api: { AHEAD: String(days * 864e5) } }); try { return await work(x); } finally { await x.stop(); } };
const second = async (x, a) => { const l = await read(await x.fetch('/v1/account/links', J({ wrap: b64(rnd(60)) }, a.auth))); return read(await x.fetch('/v1/links/take', J({ account: a.account, link: l.link, secret: l.secret, device: { name: 'Phone', kind: 'iphone' } }))); };
const list = async (x, h) => (await read(await x.fetch('/v1/account', { headers: h }))).devices.length;

test('a device that is only signed in cannot take the account over', async () => {
  const a = await account(s), d = await second(s, a), h = B(d.token), code = { find: hex(rnd(16)), proof: b64(rnd(32)), wrap: b64(rnd(60)) }, me = a.token.split('.')[2];
  for (const [what, r] of [['delete', await s.fetch('/v1/account', { method: 'DELETE', headers: { ...h, 'x-nexus-confirm': 'delete' } })], ['new code', await s.fetch('/v1/account/recovery', J(code, h, 'PUT'))], ['let in', await s.fetch('/v1/account/links', J({ wrap: b64(rnd(60)) }, h))], ['take out', await s.fetch('/v1/account/devices/' + me, { method: 'DELETE', headers: h })], ['keys', await s.fetch('/v1/account/keys', J({ proof: b64(rnd(32)), wrap: b64(rnd(60)) }, h))], ['prove', await s.fetch('/v1/account/prove', J({ proof: b64(rnd(32)) }, h))]]) eq(r.status, 403, what);
  eq(await list(s, a.auth), 2); eq((await s.fetch('/v1/recover', J({ find: a.find, proof: a.proof, device: {} }))).status, 200); eq((await s.db.prepare('SELECT count(*) n FROM recoveries WHERE account = ?').bind(a.account).first()).n, 1);
  eq((await s.fetch('/v1/account/prove', J({ proof: a.proof }, h))).status, 200); eq((await s.fetch('/v1/account/devices/' + me, { method: 'DELETE', headers: h })).status, 200); eq((await s.fetch('/v1/account', { headers: a.auth })).status, 401);
  const b = await account(s), c = await second(s, b); eq((await s.fetch('/v1/account/devices/' + c.device, { method: 'DELETE', headers: B(c.token) })).status, 200, 'it may always take itself out');
});
test('what is proved holds for ten minutes, for that device', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'nexus-t-')); try {
    let a; await later(dir, 0, async (x) => { a = await account(x); eq((await x.fetch('/v1/account/links', J({ wrap: b64(rnd(60)) }, a.auth))).status, 201); });
    await later(dir, 11 / 1440, async (x) => { eq((await x.fetch('/v1/account/links', J({ wrap: b64(rnd(60)) }, a.auth))).status, 403); eq((await x.fetch('/v1/account', { headers: a.auth })).status, 200); });
  } finally { rmSync(dir, { recursive: true }); }
});
test('a device changes its key: a lost answer locks nobody out, and an old key used again puts both out', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'nexus-t-')); try {
    let a, n, o; await later(dir, 0, async (x) => {
      a = await account(x); o = await second(x, a); const t = () => x.fetch('/v1/account/token', { method: 'POST', headers: a.auth }).then(read); const lost = await t(); n = await t(); eq((await x.fetch('/v1/account', { headers: a.auth })).status, 200, 'the old one holds until the new one is used');
      eq((await x.fetch('/v1/account', { headers: B(n.token) })).status, 200); eq((await x.fetch('/v1/account', { headers: B(lost.token) })).status, 401); eq((await x.fetch('/dav/' + 'a'.repeat(16) + '/', { method: 'PROPFIND', headers: a.basic })).status, 207, 'a request that was on its way');
    });
    await later(dir, 1, async (x) => { eq((await x.fetch('/v1/account', { headers: a.auth })).status, 401); eq((await x.fetch('/v1/account', { headers: B(n.token) })).status, 401); eq(await list(x, B(o.token)), 1); });
  } finally { rmSync(dir, { recursive: true }); }
});
test('keys grow old: after a month only a new one is given for it, after half a year the device is out, after a year without anybody the account is gone', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'nexus-t-')); try {
    let a, n; const left = (x) => x.db.prepare('SELECT count(*) n FROM recoveries WHERE account = ?').bind(a.account).first().then((r) => r.n); await later(dir, 0, async (x) => { a = await account(x); await x.fetch('/dav/' + hex(rnd(16)) + '/a', { method: 'PUT', headers: a.basic, body: 'x' }); });
    await later(dir, 31, async (x) => { const r = await read(await x.fetch('/v1/account', { headers: a.auth })); eq([r.status, r.error.code], [401, 'stale']); eq((await x.fetch('/dav/' + 'a'.repeat(16) + '/', { method: 'PROPFIND', headers: a.basic })).status, 401); n = await read(await x.fetch('/v1/account/token', { method: 'POST', headers: a.auth })); eq((await x.fetch('/v1/account', { headers: B(n.token) })).status, 200); });
    await later(dir, 220, async (x) => { eq(await left(x), 1); eq((await x.fetch('/v1/account/token', { method: 'POST', headers: B(n.token) })).status, 401); });
    await later(dir, 440, async (x) => { await x.fetch('/v1/account', { headers: B(n.token) }); for (let i = 0; i < 50 && await left(x); i++) await new Promise((d) => setTimeout(d, 100)); eq(await left(x), 0); eq((await x.fetch('/v1/recover', J({ find: a.find, proof: a.proof, device: {} }))).status, 404); });
  } finally { rmSync(dir, { recursive: true }); }
});
test('new keys: the others are out, what was sealed with the old one is gone, the code stays', async () => {
  const a = await account(s), d = await second(s, a), S = '/dav/' + hex(rnd(16)) + '/x.nexus-sync', wrap = b64(rnd(60)); await s.fetch(S, { method: 'PUT', headers: a.basic, body: 'old' }); await s.fetch('/v1/account/vault', J({ vault: b64(rnd(99)), version: 0 }, a.auth, 'PUT'));
  const r = await read(await s.fetch('/v1/account/keys', J({ proof: a.proof, wrap }, a.auth))); eq([r.status, r.epoch], [200, 2]); eq((await s.fetch('/v1/account', { headers: B(d.token) })).status, 401); eq((await s.fetch(S, { headers: a.basic })).status, 404); eq((await read(await s.fetch('/v1/account/vault', { headers: a.auth }))).vault, null); eq((await read(await s.fetch('/v1/recover', J({ find: a.find, proof: a.proof, device: {} })))).wrap, wrap);
});
test('a device that is taken out while it sends leaves nothing behind', async () => {
  const a = await account(s), d = await second(s, a), S = '/dav/' + hex(rnd(16)); let go; const body = new ReadableStream({ async start(c) { c.enqueue(new Uint8Array(1000)); await new Promise((r) => { go = r; }); c.enqueue(new Uint8Array(1000)); c.close(); } });
  const put = s.fetch(S + '/x.nexus-sync', { method: 'PUT', headers: basic(d.token), body, duplex: 'half' }); await new Promise((r) => setTimeout(r, 300)); eq((await s.fetch('/v1/account/devices/' + d.device, { method: 'DELETE', headers: a.auth })).status, 200); go(); eq((await put).status, 401); eq((await s.fetch(S + '/x.nexus-sync', { headers: a.basic })).status, 404);
});
test('two at once: new codes, places and links', async () => {
  const a = await account(s), codes = [0, 1, 2, 3].map(() => ({ find: hex(rnd(16)), proof: b64(rnd(32)), wrap: b64(rnd(60)) })); await Promise.all(codes.map((c) => s.fetch('/v1/account/recovery', J(c, a.auth, 'PUT')))); const in_ = await Promise.all([a, ...codes].map((c) => s.fetch('/v1/recover', J({ find: c.find, proof: c.proof, device: {} })).then((r) => r.status))); eq(in_.filter((x) => x === 200).length, 1, 'exactly one of them opens it'); eq((await s.db.prepare('SELECT count(*) n FROM recoveries WHERE account = ?').bind(a.account).first()).n, 1);
  const b = await account(s); await Promise.all(Array.from({ length: 20 }, () => s.fetch('/v1/recover', J({ find: b.find, proof: b.proof, device: {} })))); const r = await read(await s.fetch('/v1/recover', J({ find: b.find, proof: b.proof, device: {} }))); eq(await list(s, B(r.token)), 12);
  const c = await account(s), l = await read(await s.fetch('/v1/account/links', J({ wrap: b64(rnd(60)) }, c.auth))), t = await Promise.all(Array.from({ length: 8 }, () => s.fetch('/v1/links/take', J({ account: c.account, link: l.link, secret: l.secret, device: {} })).then((x) => x.status))); eq(t.filter((x) => x === 200).length, 1);
});
test('one student never reaches what belongs to another', async () => {
  const a = await account(s), b = await account(s), S = '/dav/' + hex(rnd(16)) + '/x.nexus-sync'; await s.fetch(S, { method: 'PUT', headers: a.basic, body: 'mine' }); const dev = a.token.split('.')[2];
  const theme = { theme: { format: 'nexus-theme', version: 2, name: 'Mine', base: 'dark', colors: {} }, license: 'CC0', own: true }, maker = await creator(s), other = await creator(s), t = await read(await s.fetch('/v1/themes', J(theme, maker.auth))); eq(t.status, 201);
  for (const [m, p, body] of [['GET', S], ['PUT', S, 'x'], ['DELETE', S], ['MOVE', S], ['DELETE', '/v1/account/devices/' + dev], ['PATCH', '/v1/account/devices/' + dev, { name: 'x' }], ['PUT', '/v1/themes/' + t.id, theme], ['DELETE', '/v1/themes/' + t.id], ['POST', '/v1/account/keys', { proof: a.proof, wrap: a.wrap }], ['POST', '/v1/account/prove', { proof: a.proof }], ['PUT', '/v1/account/recovery', { find: a.find, proof: a.proof, wrap: a.wrap }]]) { const dav = p === S, made = p.startsWith('/v1/themes/'), r = await s.fetch(p, { method: m, headers: { ...(dav ? b.basic : made ? other.auth : b.auth), 'content-type': 'application/json', destination: 'https://z' + S + '2' }, ...(body ? { body: dav ? body : JSON.stringify(body) } : {}) }); if (dav && m !== 'GET') continue; /* a place of its own */ assert.ok(r.status >= 403 && r.status < 500, `${m} ${p} ${r.status}`); }
  eq(await (await s.fetch(S, { headers: a.basic })).text(), 'mine'); eq((await read(await s.fetch('/v1/creators/me', { headers: other.auth }))).items, []); eq(await list(s, a.auth), 1);
});
test('a new database offers nothing, and a switch that is missing counts as off', async () => {
  const x = await start({ closed: true }); try { const a = await account(x); eq([a.status, a.error.code], [503, 'closed']); for (const [p, o] of [['/v1/recover', J({ find: hex(rnd(16)), proof: b64(rnd(32)) })], ['/v1/links/take', J({})], ['/v1/feedback', J({ kind: 'bug', product: 'desk', text: 'hello there' })], ['/dav/' + 'a'.repeat(16) + '/', { method: 'PROPFIND', headers: B(`nx1.${'a'.repeat(32)}.${'b'.repeat(12)}.${'c'.repeat(43)}`) }]]) eq((await x.fetch(p, o)).status, 503, p); eq((await read(await x.fetch('/v1/status'))).open, { accounts: false, feedback: false, publishing: false, sync: false, community: false, newcomers: false }); await x.db.prepare('DELETE FROM flags').run(); eq((await account(x)).status, 503); } finally { await x.stop(); }
});
test('one connection has a number a minute, whichever account it names, and one network with IPv6 is one', async () => {
  const x = await start({ limits: true }); try {
    const from = async (at, n) => { const r = []; for (let i = 0; i < n; i += 100) r.push(...await Promise.all(Array.from({ length: 100 }, (_, k) => x.fetch('/dav/' + 'a'.repeat(16) + '/', { method: 'PROPFIND', headers: { ...B(`nx1.${hex(rnd(16))}.${'b'.repeat(12)}.${'c'.repeat(43)}`), 'cf-connecting-ip': at(i + k) } }).then((y) => y.status)))); return r; };
    const left = 60_000 - (Date.now() % 60_000); if (left < 30_000) await new Promise((r) => setTimeout(r, left + 200));      // the count starts anew with every minute
    const r = await from((i) => `2001:db8:1:1::${(i + 1).toString(16)}`, 1400); assert.ok(r.filter((y) => y === 429).length >= 150, String(r.filter((y) => y === 429).length)); eq((await from(() => '2001:db8:1:2::1', 100)).filter((y) => y === 429).length, 0);
  } finally { await x.stop(); }
});
test('there is an upper end to accounts and to what is moved in a day', async () => {
  const x = await start({ api: { ACCOUNTS_MAX: '2', SYNC_MB_A_DAY: '3' } }); try { const a = await account(x); await account(x); eq((await account(x)).status, 503); const S = '/dav/' + hex(rnd(16)), put = (n) => x.fetch(S + '/a', { method: 'PUT', headers: a.basic, body: Buffer.alloc(n) }).then((r) => r.status); eq(await put(1_500_000), 201); eq(await put(1_500_000), 429); eq((await x.fetch(S + '/a', { method: 'HEAD', headers: a.basic })).headers.get('content-length'), '1500000'); } finally { await x.stop(); }
});
test('nothing starts without its secret and its limits once it is not on this computer', async () => { const x = await start({ api: { STAGE: 'production' } }); try { eq((await x.fetch('/v1/health')).status, 500); } finally { await x.stop(); } });
const RULES = JSON.parse(readFileSync(new URL('../../Contracts/scrub-vectors.json', import.meta.url)));
test('no code, key or sign-in gets into feedback, whichever field it is in', async () => {
  for (const v of RULES.cases) { const r = await read(await s.fetch('/v1/feedback', J({ kind: 'bug', product: 'desk', text: 'Hello. ' + v.in, contact: v.in, platform: v.in, about: { page: v.in } }, ip()))); eq(r.status, 201, v.in); const f = await s.db.prepare('SELECT * FROM feedback WHERE id = ?').bind(r.id).first(); eq(f.text, 'Hello. ' + v.out); for (const x of v.secret || []) assert.ok(!JSON.stringify({ ...f, id: '', receipt: '', source: '' }).includes(x), x); }
});
test('a program that says it is another gains nothing', async () => {
  const x = await start({ api: { FEEDBACK_A_DAY: '10' } }); try { const say = (product, h = {}) => x.fetch('/v1/feedback', J({ kind: 'bug', product, text: 'Something is wrong here.' }, { ...ip(), ...h })).then((r) => r.status); const r = []; for (let i = 0; i < 10; i++) r.push(await say(['desk', 'android', 'windows'][i % 3])); eq(r.filter((y) => y === 201).length, Math.min(10, share({ FEEDBACK_A_DAY: '10' }, false))); eq(await say('website'), 201, 'the website still has its share'); eq(await say('desk', { origin: 'http://site.test' }), 400); } finally { await x.stop(); }
});
