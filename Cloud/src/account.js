// One account: a Durable Object with its own small database. It keeps which devices may come in (hashes only), sealed files it cannot open, and nothing about the person.
// An object nobody made an account in writes nothing, so guessing names leaves no trace.
import { DurableObject } from 'cloudflare:workers';
import { forget } from './community.js';
import { DAY, Refuse, alike, b64, clock, unb64, count, id, json, empty, limit, secret, shaHex, today, words } from './lib.js';

export const MAX = { file: 12_000_000, whole: 60_000_000, files: 64, spaces: 8, devices: 12, vault: 64_000, part: 1_000_000, link: 600_000, dayBytes: 400_000_000, dayWrites: 5000 };
/** How long things hold: a device's secret before it has to be changed, the one before it after that, a recovery code that was just entered, a device nobody uses, an account nobody uses. */
export const HOLDS = { secret: 30 * DAY, before: 120_000, proved: 600_000, device: 180 * DAY, account: 400 * DAY };
const NOT_IN = () => new Refuse(401, 'signed-out', 'This device is no longer signed in to your Nexus account.'), NO_CODE = () => new Refuse(404, 'no-account', 'No account belongs to this recovery code.');
export const KINDS = ['extension', 'mac', 'windows', 'iphone', 'ipad', 'android'];
const device = (d) => ({ name: words(d && d.name, 40) || 'Device', kind: KINDS.includes(d && d.kind) ? d.kind : 'extension' });
const sealed = (t, max, what) => { let b; try { b = unb64(t); } catch { b = null; } if (!b || b.length < 28 || b.length > max) throw new Refuse(400, 'invalid', `${what} could not be read.`); return b; };

/** What the database outside knows of an account: where its recovery code finds it, and what it published. */
export const leave = (env, account) => forget(env, account, env.DB.prepare('DELETE FROM recoveries WHERE account = ?').bind(account));

export class Account extends DurableObject {
  constructor(ctx, env) { super(ctx, env); this.sql = ctx.storage.sql; this.there = this.sql.exec("SELECT 1 FROM sqlite_master WHERE name = 'device'").toArray().length > 0;
    if (this.there && clock(env) - Date.now() > 0) ctx.blockConcurrencyWhile(() => ctx.storage.setAlarm(Date.now()));      // the tests, some days ahead (see clock)
  }
  // Refusals cross to the Worker as plain values: an error loses its fields on the way.
  async call(name, args) { try { return { ok: await this['do_' + name](...args) }; } catch (e) { if (e instanceof Refuse) return { refused: [e.status, e.code, e.message] }; throw e; } }
  one(q, ...a) { return this.sql.exec(q, ...a).toArray()[0] || null; }
  meta(k, v) { if (v === undefined) { const r = this.one('SELECT v FROM meta WHERE k = ?', k); return r ? r.v : null; } this.sql.exec('INSERT INTO meta (k, v) VALUES (?1, ?2) ON CONFLICT (k) DO UPDATE SET v = ?2', k, v); }

  now() { return clock(this.env); }
  gone(dev, code, why) { this.sql.exec('DELETE FROM device WHERE id = ?', dev); for (const w of this.ctx.getWebSockets(dev)) w.close(code, why); }

  async do_create(self, find, proof, wrap, who) {
    if (this.there) throw new Refuse(409, 'exists', 'This account exists already.');
    const w = sealed(wrap, 400, 'The account'), p = await shaHex(proof), d = await this.fresh(who); if (this.there) throw new Refuse(409, 'exists', 'This account exists already.');
    this.ctx.storage.transactionSync(() => {
      this.sql.exec(`CREATE TABLE meta (k TEXT PRIMARY KEY, v) WITHOUT ROWID;
        CREATE TABLE device (id TEXT PRIMARY KEY, hash TEXT NOT NULL, name TEXT NOT NULL, kind TEXT NOT NULL, made TEXT NOT NULL, seen TEXT NOT NULL, turned INTEGER NOT NULL, next TEXT, old TEXT, oldEnds INTEGER NOT NULL DEFAULT 0, proved INTEGER NOT NULL DEFAULT 0);
        CREATE TABLE link (id TEXT PRIMARY KEY, hash TEXT NOT NULL, wrap BLOB NOT NULL, ends INTEGER NOT NULL);
        CREATE TABLE file (space TEXT NOT NULL, name TEXT NOT NULL, size INTEGER NOT NULL, tag INTEGER NOT NULL, at INTEGER NOT NULL, body INTEGER NOT NULL, PRIMARY KEY (space, name));
        CREATE TABLE part (body INTEGER NOT NULL, n INTEGER NOT NULL, data BLOB NOT NULL, PRIMARY KEY (body, n));`);
      this.meta('self', self); this.meta('find', find); this.meta('proof', p); this.meta('wrap', w.buffer); this.meta('tag', 1); this.meta('epoch', 1); this.meta('last', today(this.now())); this.meta('vaultv', 0); this.there = true;
    });
    await this.ctx.storage.setAlarm(this.now() + 30 * DAY); return this.admit(d, true);
  }
  /** Everything that takes time happens here, before anything is looked at: from the first look to the last write nothing else gets a turn. */
  async fresh(who) { const s = secret(); return { ...device(who), id: id(6), secret: s, hash: await shaHex(s) }; }
  admit(d, proved) {
    if (this.one('SELECT count(*) n FROM device').n >= MAX.devices) throw new Refuse(409, 'full', `An account holds ${MAX.devices} devices. Remove one first.`);
    const now = this.now(), t = today(now); this.sql.exec('INSERT INTO device (id, hash, name, kind, made, seen, turned, proved) VALUES (?, ?, ?, ?, ?, ?, ?, ?)', d.id, d.hash, d.name, d.kind, t, t, now, proved ? now + HOLDS.proved : 0); return { device: d.id, secret: d.secret };
  }
  /** Which device this is. A secret is changed by the device itself (`do_turn`); the new one counts from its first use, so an answer that got lost locks nobody out.
   *  The one before it, used again later, means that two hold the same device's secret: then neither stays in. */
  async enter(dev, sec, turning = false) {
    const h = await shaHex(String(sec)), d = this.there && this.one('SELECT * FROM device WHERE id = ?', dev); if (!d) throw NOT_IN(); const now = this.now();
    if (now - Date.parse(d.seen) > HOLDS.device) { this.gone(dev, 4001, 'not used'); throw NOT_IN(); }
    if (d.next && alike(h, d.next)) { this.sql.exec('UPDATE device SET hash = next, next = NULL, old = ?, oldEnds = ?, turned = ? WHERE id = ?', d.hash, now + HOLDS.before, now, dev); d.turned = now; }
    else if (d.old && alike(h, d.old)) { if (now > d.oldEnds) { this.gone(dev, 4001, 'used twice'); this.tell({ devices: 1 }); throw NOT_IN(); } }
    else if (!alike(h, d.hash)) throw NOT_IN();
    if (!turning && now - d.turned > HOLDS.secret) throw new Refuse(401, 'stale', 'This device has to renew its key first.');
    const t = today(now); if (d.seen !== t) { const first = !this.one('SELECT 1 FROM device WHERE seen = ?', t); this.sql.exec('UPDATE device SET seen = ? WHERE id = ?', t, dev); this.meta('last', t); this.ctx.waitUntil(Promise.all([count(this.env, 'devices ' + d.kind), first ? count(this.env, 'accounts in use') : null])); }
    return d;
  }
  /** What could shut the student out or let somebody in for good needs the recovery code, not only a device that is signed in. */
  sure(d) { if (d.proved < this.now()) throw new Refuse(403, 'prove', 'Enter your recovery code to do this.'); }
  async do_prove(dev, sec, proof) { const p = await shaHex(proof); await this.enter(dev, sec); if (!alike(p, this.meta('proof'))) throw new Refuse(403, 'wrong-code', 'That is not the recovery code of this account.'); this.sql.exec('UPDATE device SET proved = ? WHERE id = ?', this.now() + HOLDS.proved, dev); return true; }
  async do_turn(dev, sec) { const s = secret(), h = await shaHex(s); await this.enter(dev, sec, true); this.sql.exec('UPDATE device SET next = ? WHERE id = ?', h, dev); return { secret: s }; }
  async do_recover(proof, who) {
    const p = await shaHex(proof), d = await this.fresh(who); if (!this.there || !alike(p, this.meta('proof'))) throw NO_CODE();
    // Whoever holds the code gets in, also when every place is taken by devices that are gone.
    if (this.one('SELECT count(*) n FROM device').n >= MAX.devices) this.gone(this.one('SELECT id FROM device ORDER BY seen, made LIMIT 1').id, 4001, 'removed');
    const r = this.admit(d, true); this.meta('last', today(this.now())); this.tell({ devices: 1 }, r.device); return { ...r, wrap: b64(this.meta('wrap')) };
  }
  async do_whoami(dev, sec) { await this.enter(dev, sec); return true; }
  async do_show(dev, sec) {
    await this.enter(dev, sec);
    return { devices: this.sql.exec('SELECT id, name, kind, made, seen FROM device ORDER BY made, id').toArray().map((d) => ({ ...d, me: d.id === dev })),
      spaces: this.sql.exec('SELECT space id, count(*) files, sum(size) bytes, max(at) changed FROM file GROUP BY space').toArray(), bytes: this.used(), limit: MAX.whole, vault: this.meta('vaultv'), epoch: this.meta('epoch') };
  }
  used() { return this.one('SELECT coalesce(sum(size), 0) n FROM file').n; }
  async do_rename(dev, sec, other, name) { await this.enter(dev, sec); const n = words(name, 40); if (!n) throw new Refuse(400, 'invalid', 'The device needs a name.'); if (!this.sql.exec('UPDATE device SET name = ? WHERE id = ? RETURNING id', n, other).toArray().length) throw new Refuse(404, 'not-there', 'That device is not in this account.'); return true; }
  /** A device may take itself out. Taking out another needs the recovery code. */
  async do_drop(dev, sec, other) {
    const d = await this.enter(dev, sec); if (other !== dev) this.sure(d); if (!this.one('SELECT 1 FROM device WHERE id = ?', other)) throw new Refuse(404, 'not-there', 'That device is not in this account.');
    this.sql.exec('DELETE FROM link'); this.gone(other, 4001, 'removed'); this.tell({ devices: 1 }, dev); return true;
  }
  /** New keys: the account's key is another from now on, every other device is out, and what was sealed with the old one is deleted. The devices keep what they have and bring it back when they join again. */
  async do_rotate(dev, sec, proof, wrap) {
    const w = sealed(wrap, 400, 'The account'), p = await shaHex(proof); await this.enter(dev, sec); if (!alike(p, this.meta('proof'))) throw new Refuse(403, 'wrong-code', 'That is not the recovery code of this account.');
    const epoch = this.meta('epoch') + 1, others = this.sql.exec('SELECT id FROM device WHERE id != ?', dev).toArray();
    this.ctx.storage.transactionSync(() => { this.meta('wrap', w.buffer); this.meta('epoch', epoch); for (const t of ['link', 'part', 'file']) this.sql.exec('DELETE FROM ' + t); this.sql.exec("DELETE FROM meta WHERE k = 'vault'"); this.meta('vaultv', this.meta('vaultv') + 1); this.meta('tag', this.meta('tag') + 1); });
    for (const o of others) this.gone(o.id, 4001, 'removed'); return { epoch };
  }
  async do_vault(dev, sec, put, version) {
    await this.enter(dev, sec); if (put === undefined) return { version: this.meta('vaultv'), vault: this.meta('vault') ? b64(this.meta('vault')) : null };
    const v = sealed(put, MAX.vault, 'The account’s keys'), now = this.meta('vaultv'); if (version !== now) throw new Refuse(412, 'changed', 'Another device changed this first.');
    this.ctx.storage.transactionSync(() => { this.meta('vault', v.buffer); this.meta('vaultv', now + 1); }); this.tell({ vault: now + 1 }, dev); return { version: now + 1 };
  }
  /** Answers with the code's place that this one takes over from, so that exactly that one is removed, also when two are changed at once. */
  async do_recovery(dev, sec, find, proof, wrap) { const w = sealed(wrap, 400, 'The recovery code'), p = await shaHex(proof); this.sure(await this.enter(dev, sec)); const was = this.meta('find'); this.ctx.storage.transactionSync(() => { this.meta('find', find); this.meta('proof', p); this.meta('wrap', w.buffer); }); return { was: was === find ? null : was }; }
  /** A code for one more device: works once, for ten minutes. What it unlocks is sealed with a key that only the code carries. */
  async do_link(dev, sec, wrap) {
    const w = sealed(wrap, 400, 'The code'), i = id(6), s = secret(), h = await shaHex(s), ends = this.now() + MAX.link; this.sure(await this.enter(dev, sec));
    this.sql.exec('DELETE FROM link'); this.sql.exec('INSERT INTO link VALUES (?, ?, ?, ?)', i, h, w.buffer, ends); return { link: i, secret: s, ends };
  }
  async do_take(link, sec, who) {
    const gone = () => new Refuse(410, 'used', 'That code was used already or has expired. Show a new one on your other device.');
    const h = await shaHex(sec), f = await this.fresh(who), l = this.there && this.one('SELECT * FROM link WHERE id = ?', link); if (!l || l.ends < this.now() || !alike(h, l.hash)) throw gone();
    const d = this.admit(f, false); this.sql.exec('DELETE FROM link WHERE id = ?', link); this.tell({ devices: 1 }, d.device); return { ...d, wrap: b64(l.wrap) };
  }
  async do_maySure(dev, sec) { this.sure(await this.enter(dev, sec)); return true; }
  async do_erase(dev, sec) { this.sure(await this.enter(dev, sec)); return this.wipe(); }
  async wipe() { for (const w of this.ctx.getWebSockets()) w.close(4002, 'deleted'); this.there = false; await this.ctx.storage.deleteAlarm(); await this.ctx.storage.deleteAll(); return true; }
  /** Once a month: devices nobody used for half a year are out, and an account nobody used for more than a year goes, with what stands about it elsewhere. */
  async alarm() {
    if (!this.there) return; const now = this.now(); for (const d of this.sql.exec('SELECT id, seen FROM device').toArray()) if (now - Date.parse(d.seen) > HOLDS.device) this.gone(d.id, 4001, 'not used'); this.sql.exec('DELETE FROM link WHERE ends < ?', now);
    if (now - Date.parse(this.meta('last')) > HOLDS.account) { await leave(this.env, this.meta('self')); return this.wipe(); } await this.ctx.storage.setAlarm(now + 30 * DAY);
  }
  async do_emptySpace(dev, sec, space) { await this.enter(dev, sec); this.ctx.storage.transactionSync(() => { this.sql.exec('DELETE FROM part WHERE body IN (SELECT body FROM file WHERE space = ?)', space); this.sql.exec('DELETE FROM file WHERE space = ?', space); }); this.tell({ space }, dev); return true; }

  // ---- sealed files, over a small part of WebDAV, because the apps that exist speak it
  async fetch(request) {
    try {
      const dev = request.headers.get('x-dev'), sec = request.headers.get('x-sec'); await this.enter(dev, sec);
      if (request.headers.get('upgrade') === 'websocket') return this.listen(dev);
      return await this.dav(request, dev);
    } catch (e) { if (e instanceof Refuse) return json({ error: { code: e.code, message: e.message } }, e.status); throw e; }
  }
  async dav(request, dev) {
    const [, space, raw] = /^\/([a-f0-9]{16,32})\/?([^/]*)$/.exec(new URL(request.url).pathname) || []; if (!space) throw new Refuse(404, 'not-there', 'There is nothing here.');
    const name = this.name(raw), file = (n) => this.one('SELECT * FROM file WHERE space = ? AND name = ?', space, n), missing = () => new Refuse(404, 'not-there', 'The file is not there.');
    const m = request.method;
    if (m === 'MKCOL') return empty(405);
    if (m === 'OPTIONS') return empty(200, { dav: '1', allow: 'GET, HEAD, PUT, DELETE, MOVE, PROPFIND' });
    if (m === 'PROPFIND') {
      const list = this.sql.exec('SELECT name, size, tag, at FROM file WHERE space = ? ORDER BY name', space).toArray().filter((f) => !name || f.name === name); if (name && !list.length) throw missing();
      const mark = '"' + (this.one('SELECT coalesce(max(tag), 0) t FROM file WHERE space = ?', space).t) + '-' + list.length + '"'; if (request.headers.get('if-none-match') === mark) return empty(304, { etag: mark });
      const item = (n, f) => `<D:response><D:href>/dav/${space}/${encodeURIComponent(n)}</D:href><D:propstat><D:prop>${f ? `<D:getcontentlength>${f.size}</D:getcontentlength><D:getetag>"${f.tag}"</D:getetag><D:getlastmodified>${new Date(f.at).toUTCString()}</D:getlastmodified><D:resourcetype/>` : '<D:resourcetype><D:collection/></D:resourcetype>'}</D:prop><D:status>HTTP/1.1 200 OK</D:status></D:propstat></D:response>`;
      return new Response(`<?xml version="1.0" encoding="utf-8"?><D:multistatus xmlns:D="DAV:">${name ? '' : item('')}${list.map((f) => item(f.name, f)).join('')}</D:multistatus>`, { status: 207, headers: { 'content-type': 'application/xml; charset=utf-8', 'cache-control': 'no-store', etag: mark } });
    }
    if (!name) throw new Refuse(405, 'invalid', 'That is not the name of a file.');
    if (m === 'GET' || m === 'HEAD') {
      const f = file(name); if (!f) throw missing(); const tag = `"${f.tag}"`; if (request.headers.get('if-none-match') === tag) return empty(304, { etag: tag });
      const head = { 'content-type': 'application/octet-stream', 'content-length': String(f.size), etag: tag, 'cache-control': 'no-store', 'content-disposition': 'attachment', 'x-content-type-options': 'nosniff' }; if (m === 'HEAD') return new Response(null, { headers: head });
      // Read whole before the answer starts: a file replaced while it is being sent must not come out half old, half new.
      const parts = this.sql.exec('SELECT data FROM part WHERE body = ? ORDER BY n', f.body).toArray(), out = new Uint8Array(f.size); let at = 0; for (const p of parts) { out.set(new Uint8Array(p.data), at); at += p.data.byteLength; } return new Response(out, { headers: head });
    }
    if (m === 'PUT') return this.put(request, dev, space, name, file(name));
    if (m === 'DELETE') { const f = file(name); if (!f) throw missing(); this.ctx.storage.transactionSync(() => { this.forget(f); this.meta('tag', this.meta('tag') + 1); }); if (!name.startsWith('.')) this.tell({ space, name }, dev); return empty(); }
    if (m === 'MOVE') {
      const f = file(name), to = this.name((/\/([^/]+)$/.exec(request.headers.get('destination') || '') || [])[1] || ''); if (!f) throw missing(); if (!to) throw new Refuse(400, 'invalid', 'That is not the name of a file.');
      const old = file(to); if (old && old.name !== name) { if (/^f$/i.test(request.headers.get('overwrite') || '')) return empty(412); }
      this.ctx.storage.transactionSync(() => { if (old && old.name !== name) this.forget(old); const t = this.meta('tag') + 1; this.meta('tag', t); this.sql.exec('UPDATE file SET name = ?, tag = ?, at = ? WHERE space = ? AND name = ?', to, t, Date.now(), space, name); });
      this.tell({ space, name: to }, dev); return empty(old ? 204 : 201);
    }
    return empty(405);
  }
  name(raw) { let n; try { n = decodeURIComponent(raw || ''); } catch { n = '/'; } if (n && !/^\.{0,1}[A-Za-z0-9][A-Za-z0-9._-]{0,120}$/.test(n)) throw new Refuse(400, 'invalid', 'That is not the name of a file.'); return n; }
  forget(f) { this.sql.exec('DELETE FROM part WHERE body = ?', f.body); this.sql.exec('DELETE FROM file WHERE space = ? AND name = ?', f.space, f.name); }
  async put(request, dev, space, name, old) {
    const said = Number(request.headers.get('content-length')) || 0, tooLarge = () => new Refuse(413, 'too-large', 'The file is too large.'), full = () => new Refuse(507, 'full', 'Your Nexus account is full.'); if (said > MAX.file) throw tooLarge();
    const want = request.headers.get('if-match'); if (want && (!old || want !== `"${old.tag}"`)) return empty(412); if (request.headers.get('if-none-match') === '*' && old) return empty(412);
    if (!old) { if (this.one('SELECT count(*) n FROM file WHERE space = ?', space).n >= MAX.files) throw full(); if (!this.one('SELECT 1 FROM file WHERE space = ?', space) && this.one('SELECT count(DISTINCT space) n FROM file').n >= MAX.spaces) throw full(); }
    const parts = []; let buf = new Uint8Array(MAX.part), at = 0, n = 0;
    if (request.body) for await (const c of request.body) { n += c.byteLength; if (n > MAX.file) throw tooLarge(); let from = 0; while (from < c.byteLength) { const k = Math.min(MAX.part - at, c.byteLength - from); buf.set(c.subarray(from, from + k), at); at += k; from += k; if (at === MAX.part) { parts.push(buf); buf = new Uint8Array(MAX.part); at = 0; } } }
    if (said && said !== n) throw new Refuse(400, 'cut-off', 'The file did not arrive whole.'); if (at) parts.push(buf.slice(0, at));
    if (parts.length) await limit(this.env, 'sync-mb', 'all', Number(this.env.SYNC_MB_A_DAY) || 20_000, 'Nexus moved a lot of data today. Your changes are kept and sent tomorrow.', Date.now(), Math.ceil(n / 1e6));
    // While it came in, this device may have been taken out.
    if (!this.there || !this.one('SELECT 1 FROM device WHERE id = ?', dev)) throw NOT_IN(); this.spend(n);
    const now = this.one('SELECT * FROM file WHERE space = ? AND name = ?', space, name); if ((now ? now.tag : 0) !== (old ? old.tag : 0) && (want || request.headers.get('if-none-match') === '*')) return empty(412);      // while it came in, another was put there
    if (this.used() - (now ? now.size : 0) + n > MAX.whole) throw full();
    const tag = this.ctx.storage.transactionSync(() => { const t = this.meta('tag') + 1; this.meta('tag', t); if (now) this.forget(now); this.sql.exec('INSERT INTO file VALUES (?, ?, ?, ?, ?, ?)', space, name, n, t, Date.now(), t); parts.forEach((p, i) => this.sql.exec('INSERT INTO part VALUES (?, ?, ?)', t, i, p.byteLength === p.buffer.byteLength ? p.buffer : p.slice().buffer)); return t; });
    if (!name.startsWith('.')) this.tell({ space, name }, dev); return empty(now ? 204 : 201, { etag: `"${tag}"` });
  }

  /** What one account may write in a day. */
  spend(n) { const day = today(this.now()), k = this.meta('day') === day ? [this.meta('dayBytes'), this.meta('dayWrites')] : [0, 0]; if (k[0] + n > MAX.dayBytes || k[1] >= MAX.dayWrites) throw new Refuse(429, 'too-many', 'That is a lot for one day. Your changes are kept and sent tomorrow.'); this.meta('day', day); this.meta('dayBytes', k[0] + n); this.meta('dayWrites', k[1] + 1); }

  // ---- telling the other devices that something is there. Asleep between messages, so an open window costs nothing.
  listen(dev) {
    const mine = this.ctx.getWebSockets(dev); while (mine.length >= 4) mine.shift().close(4000, 'another window');
    const [client, server] = Object.values(new WebSocketPair()); this.ctx.acceptWebSocket(server, [dev]); this.ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair('ping', 'pong')); return new Response(null, { status: 101, webSocket: client, headers: { 'sec-websocket-protocol': 'nexus' } });
  }
  tell(what, except) { const t = JSON.stringify(what); for (const w of this.ctx.getWebSockets()) { if (this.ctx.getTags(w).includes(except)) continue; try { w.send(t); } catch { /* it left */ } } }
  webSocketMessage(w, m) { if (typeof m !== 'string' || m.length > 64) w.close(1008, 'too long'); }
  webSocketClose(w, code) { try { w.close(code === 1005 || code === 1006 ? 1000 : code, ''); } catch { /* closed */ } }
}
