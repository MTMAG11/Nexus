import { test, before, after } from 'node:test'; import assert from 'node:assert/strict'; import { start } from '../local.mjs'; import { J, account, b64, hex, read, rnd } from './help.mjs';
let s; before(async () => { s = await start(); }); after(() => s.stop()); const eq = assert.deepEqual;
test('an account is made, shown and found again by its recovery code', async () => {
  const a = await account(s); eq(a.status, 201); const me = await read(await s.fetch('/v1/account', { headers: a.auth })); eq(me.devices.length, 1); eq(me.devices[0].me, true); eq(me.bytes, 0);
  const r = await read(await s.fetch('/v1/recover', J({ find: a.find, proof: a.proof, device: { name: 'Phone', kind: 'iphone' } }))); eq(r.status, 200); eq(r.account, a.account); eq(r.wrap, a.wrap); assert.notEqual(r.token, a.token);
  eq((await s.fetch('/v1/recover', J({ find: a.find, proof: b64(rnd(32)), device: {} }))).status, 404); eq((await s.fetch('/v1/recover', J({ find: hex(rnd(16)), proof: a.proof, device: {} }))).status, 404);
  eq((await s.fetch('/v1/accounts', J({ find: a.find, proof: b64(rnd(32)), wrap: a.wrap, device: {} }))).status, 409);
  const kept = JSON.stringify((await s.db.prepare('SELECT * FROM recoveries').all()).results); assert.ok(!kept.includes(a.proof));
});
test('nobody comes in with a wrong, missing or foreign token', async () => {
  const a = await account(s), b = await account(s), p = a.token.split('.');
  for (const t of ['', 'nx1.x', `nx1.${p[1]}.${p[2]}.${b64(rnd(32))}`, `nx1.${b.account}.${p[2]}.${p[3]}`, `nx1.${hex(rnd(16))}.${p[2]}.${p[3]}`]) for (const u of ['/v1/account', '/v1/account/vault', '/dav/' + 'a'.repeat(16) + '/']) eq((await s.fetch(u, { headers: { authorization: 'Bearer ' + t } })).status, 401, u + ' ' + t);
  eq((await s.fetch('/v1/account')).status, 401);
});
test('another device joins by a code that works once and not for long', async () => {
  const a = await account(s), wrap = b64(rnd(60)), l = await read(await s.fetch('/v1/account/links', J({ wrap }, a.auth))); eq(l.status, 201);
  const take = () => s.fetch('/v1/links/take', J({ account: l.account, link: l.link, secret: l.secret, device: { name: 'iPad', kind: 'ipad' } }));
  eq((await s.fetch('/v1/links/take', J({ account: l.account, link: l.link, secret: b64(rnd(32)), device: {} }))).status, 410);
  const both = await Promise.all([take(), take()]).then((x) => Promise.all(x.map(read))); eq(both.map((x) => x.status).sort(), [200, 410]); const d = both.find((x) => x.status === 200); eq(d.wrap, wrap);
  eq((await read(await s.fetch('/v1/account', { headers: { authorization: 'Bearer ' + d.token } }))).devices.length, 2);
  await s.fetch('/v1/account/devices/' + d.device, { method: 'DELETE', headers: a.auth }); eq((await s.fetch('/v1/account', { headers: { authorization: 'Bearer ' + d.token } })).status, 401); eq((await s.fetch('/v1/account', { headers: a.auth })).status, 200);
});
test('a new recovery code ends the old one', async () => {
  const a = await account(s), find = hex(rnd(16)), proof = b64(rnd(32)), wrap = b64(rnd(60)); eq((await s.fetch('/v1/account/recovery', J({ find, proof, wrap }, a.auth, 'PUT'))).status, 200);
  eq((await s.fetch('/v1/recover', J({ find: a.find, proof: a.proof, device: {} }))).status, 404); const r = await read(await s.fetch('/v1/recover', J({ find, proof, device: {} }))); eq([r.status, r.wrap], [200, wrap]);
  const b = await account(s); eq((await s.fetch('/v1/account/recovery', J({ find, proof, wrap }, b.auth, 'PUT'))).status, 409); eq((await s.fetch('/v1/recover', J({ find, proof, device: {} }))).status, 200);
});
test('the keys of an account change only from the version that was read', async () => {
  const a = await account(s), v = b64(rnd(500)); eq((await read(await s.fetch('/v1/account/vault', { headers: a.auth }))).vault, null);
  const r = await Promise.all([0, 0].map((version) => s.fetch('/v1/account/vault', J({ vault: v, version }, a.auth, 'PUT')).then(read))); eq(r.map((x) => x.status).sort(), [200, 412]); eq((await read(await s.fetch('/v1/account/vault', { headers: a.auth }))).vault, v);
});
test('sealed files over the folder that the apps know', async () => {
  const a = await account(s), S = '/dav/' + hex(rnd(16)), h = a.basic, big = rnd(65536), data = Buffer.concat(Array(50).fill(big)); eq((await s.fetch(S + '/', { method: 'MKCOL', headers: h })).status, 405);
  eq((await s.fetch(S + '/.x.nexus-sync.part', { method: 'PUT', headers: h, body: data })).status, 201); eq((await s.fetch(S + '/.x.nexus-sync.part', { method: 'MOVE', headers: { ...h, destination: 'https://z' + S + '/x.nexus-sync', overwrite: 'T' } })).status, 201);
  const g = await s.fetch(S + '/x.nexus-sync', { headers: h }); eq(g.status, 200); assert.ok(Buffer.from(await g.arrayBuffer()).equals(data)); eq((await s.fetch(S + '/x.nexus-sync', { headers: { ...h, 'if-none-match': g.headers.get('etag') } })).status, 304);
  const l = await s.fetch(S + '/', { method: 'PROPFIND', headers: { ...h, depth: '1' } }), t = await l.text(); eq(l.status, 207); assert.match(t, /x\.nexus-sync<\/D:href>/); assert.ok(!t.includes('.part')); eq((await s.fetch(S + '/', { method: 'PROPFIND', headers: { ...h, 'if-none-match': l.headers.get('etag') } })).status, 304);
  eq((await s.fetch(S + '/x.nexus-sync', { method: 'PUT', headers: { ...h, 'if-match': '"1"' }, body: 'x' })).status, 412); eq((await s.fetch(S + '/x.nexus-sync', { method: 'PUT', headers: { ...h, 'if-match': g.headers.get('etag') }, body: 'short' })).status, 204); eq(await (await s.fetch(S + '/x.nexus-sync', { headers: h })).text(), 'short');
  const b = await account(s); eq((await s.fetch(S + '/x.nexus-sync', { headers: b.basic })).status, 404); const me = await read(await s.fetch('/v1/account', { headers: a.auth })); eq([me.bytes, me.spaces.length], [5, 1]);
  for (const n of ['..%2fa', '%2e%2e', 'a%00b', '-x', 'a'.repeat(200)]) assert.ok([400, 404].includes((await s.fetch(S + '/' + n, { method: 'PUT', headers: h, body: 'x' })).status), n);
  eq((await s.fetch(S + '/x.nexus-sync', { method: 'DELETE', headers: h })).status, 204); eq((await s.fetch(S + '/x.nexus-sync', { headers: h })).status, 404);
});
test('a file and an account have a largest size', async () => {
  const a = await account(s), S = '/dav/' + hex(rnd(16)), h = a.basic; eq((await s.fetch(S + '/a', { method: 'PUT', headers: h, body: Buffer.alloc(12_000_001) })).status, 413);
  for (let i = 0; i < 5; i++) eq((await s.fetch(`${S}/f${i}`, { method: 'PUT', headers: h, body: Buffer.alloc(12_000_000) })).status, 201); eq((await s.fetch(S + '/f9', { method: 'PUT', headers: h, body: 'x' })).status, 507); eq((await s.fetch(S + '/f1', { method: 'PUT', headers: h, body: 'x' })).status, 204); eq((await s.fetch(S + '/f9', { method: 'PUT', headers: h, body: 'x' })).status, 201);
});
test('other devices are told, the one that wrote is not, and a removed one is cut off', async () => {
  const a = await account(s), S = hex(rnd(16)), r = await read(await s.fetch('/v1/recover', J({ find: a.find, proof: a.proof, device: { name: 'B', kind: 'extension' } })));
  const sock = async (t) => { const w = (await s.fetch('/v1/live', { headers: { upgrade: 'websocket', 'sec-websocket-protocol': 'nexus, ' + t } })).webSocket; const got = []; w.accept(); w.addEventListener('message', (e) => got.push(e.data)); const closed = new Promise((d) => w.addEventListener('close', (e) => d(e.code))); return { w, got, closed }; };
  const x = await sock(a.token), y = await sock(r.token); x.w.send('ping'); await s.fetch(`/dav/${S}/x.nexus-sync`, { method: 'PUT', headers: a.basic, body: '1' }); await new Promise((d) => setTimeout(d, 200)); eq(y.got, [JSON.stringify({ space: S, name: 'x.nexus-sync' })]); eq(x.got, ['pong']);
  await s.fetch('/v1/account/devices/' + r.device, { method: 'DELETE', headers: a.auth }); eq(await y.closed, 4001); x.w.close();
});
test('an account that is deleted leaves nothing', async () => {
  const a = await account(s), S = '/dav/' + hex(rnd(16)); await s.fetch(S + '/a', { method: 'PUT', headers: a.basic, body: 'x' }); eq((await s.fetch('/v1/account', { method: 'DELETE', headers: a.auth })).status, 400); eq((await s.fetch('/v1/account', { method: 'DELETE', headers: { ...a.auth, 'x-nexus-confirm': 'delete' } })).status, 200);
  eq((await s.fetch('/v1/account', { headers: a.auth })).status, 401); eq((await s.fetch('/v1/recover', J({ find: a.find, proof: a.proof, device: {} }))).status, 404); eq((await s.db.prepare('SELECT count(*) n FROM recoveries WHERE account = ?').bind(a.account).first()).n, 0);
});
test('twelve devices at most, and the recovery code gets in all the same', async () => {
  const a = await account(s); for (let i = 0; i < 12; i++) eq((await s.fetch('/v1/recover', J({ find: a.find, proof: a.proof, device: { name: 'D' + i } }))).status, 200); const r = await read(await s.fetch('/v1/recover', J({ find: a.find, proof: a.proof, device: { name: 'Last' } }))); const me = await read(await s.fetch('/v1/account', { headers: { authorization: 'Bearer ' + r.token } })); eq(me.devices.length, 12); assert.ok(me.devices.some((d) => d.name === 'Last'));
});
test('the service can be switched off without an error page', async () => { await s.db.prepare("UPDATE flags SET value = 0 WHERE name = 'accounts'").run(); const r = await account(s); eq([r.status, r.error.code], [503, 'closed']); await s.db.prepare("UPDATE flags SET value = 1 WHERE name = 'accounts'").run(); });
test('two devices that both make the same file: the second is told, and overwrites nothing', async () => {
  const a = await account(s), S = '/dav/' + hex(rnd(16)) + '/x.nexus-sync', put = (b) => s.fetch(S, { method: 'PUT', headers: { ...a.basic, 'if-none-match': '*' }, body: b }), bodies = [0, 1, 2, 3].map((n) => Buffer.alloc(3_000_000, n + 1));
  const r = await Promise.all(bodies.map(put)), won = r.findIndex((x) => x.status === 201); eq(r.map((x) => x.status).sort(), [201, 412, 412, 412]); assert.ok(Buffer.from(await (await s.fetch(S, { headers: a.basic })).arrayBuffer()).equals(bodies[won]));
});
