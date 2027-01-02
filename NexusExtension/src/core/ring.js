// The student's devices that meet in a place which only keeps files, such as the hidden folder of their own Google Drive. The place checks nothing, so what
// matters is decided here, by keys that only the devices hold. The same rules as the apps (Shared/Sources/NexusCore/Sync/DeviceRing.swift and
// RingMeeting.swift, which say what each file is); Contracts/ring-vectors.json holds both to them. Why it is so: docs/device-ring.md.
// `t` is the place: { names(), read(name) -> bytes or null, write(name, bytes), remove(name) }. Whatever it cannot answer it throws.
(function (root) {
  'use strict';
  const X = root.NexusSealed, c = root.crypto, sub = c && c.subtle, enc = new TextEncoder(), dec = new TextDecoder(), LASTS = 600000, MOST = 200000, P = { name: 'ECDH', namedCurve: 'P-256' };
  const cat = (...a) => { const out = new Uint8Array(a.reduce((n, x) => n + x.length, 0)); let i = 0; for (const x of a) { out.set(x, i); i += x.length; } return out; };
  const random = (n) => X.hex(X.bytes(n)), isID = (s) => /^[a-f0-9]{32}$/.test(s), isDevice = (s) => /^[a-f0-9]{12}$/.test(s), tidy = (s) => Array.from(String(s ?? '')).filter((x) => x.codePointAt(0) >= 32 && x.codePointAt(0) !== 127).slice(0, 60).join('').trim();
  const text = (o) => enc.encode(JSON.stringify(o)), json = (b) => { try { return JSON.parse(dec.decode(b)); } catch (_) { return null; } }, derive = async (key, what, n = 256) => new Uint8Array(await sub.deriveBits({ name: 'HKDF', hash: 'SHA-256', salt: new Uint8Array(32), info: enc.encode('nexus-account|' + what) }, await sub.importKey('raw', key, 'HKDF', false, ['deriveBits']), n));
  const NEWER = 'Another device has a newer Nexus. Update this one.', BUSY = 'Your devices are being changed right now. Try again in a minute.', WRONG = 'This code does not belong to the devices in this place.';
  class Occupied extends Error { constructor() { super('There are devices here already.'); this.code = 'occupied'; } } class Newer extends Error { constructor() { super(NEWER); this.code = 'newer'; } }

  // ---------- keys: P-256, as the 32 bytes of the private one and the 65 of the public one
  const HEAD = X.unhex('3041020100301306072a8648ce3d020106082a8648ce3d030107042730250201010420');
  const secretKey = (s) => sub.importKey('pkcs8', cat(HEAD, s), P, true, ['deriveBits']);
  const pub = async (s) => { const j = await sub.exportKey('jwk', await secretKey(s)); return X.b64(cat(Uint8Array.of(4), X.unb64(j.x), X.unb64(j.y))); };
  const secret = async () => X.unb64((await sub.exportKey('jwk', (await sub.generateKey(P, true, ['deriveBits'])).privateKey)).d);
  const publicKey = async (t) => { const b = X.unb64(t); if (b.length !== 65 || b[0] !== 4) throw new Error('not a key'); return sub.importKey('raw', b, P, true, []); }, isKey = async (t) => { try { await publicKey(t); return true; } catch (_) { return false; } };
  const meet = async (s, p) => new Uint8Array(await sub.deriveBits({ name: 'ECDH', public: await publicKey(p) }, await secretKey(s), 256));
  const aes = (k) => sub.importKey('raw', k, 'AES-GCM', false, ['encrypt', 'decrypt']), hkdf = async (x, salt, info) => new Uint8Array(await sub.deriveBits({ name: 'HKDF', hash: 'SHA-256', salt, info: enc.encode(info) }, await sub.importKey('raw', x, 'HKDF', false, ['deriveBits']), 256));
  const gcm = async (k, plain, aad, iv = X.bytes(12)) => cat(iv, new Uint8Array(await sub.encrypt({ name: 'AES-GCM', iv, additionalData: aad }, await aes(k), plain))), ungcm = async (k, d, aad) => { try { return new Uint8Array(await sub.decrypt({ name: 'AES-GCM', iv: d.subarray(0, 12), additionalData: aad }, await aes(k), d.subarray(12))); } catch (_) { return null; } };
  const lock = async (x, parts, what) => hkdf(x, await X.sha(enc.encode(parts.join('|'))), 'nexus-ring|' + what);
  async function box(plain, to, from, what, once) { const e = once || await secret(), mine = await pub(e); let x = await meet(e, to); if (from) x = cat(x, await meet(from, to)); return cat(X.unb64(mine), await gcm(await lock(x, [mine, to, from ? await pub(from) : ''], what), plain, enc.encode(what))); }
  async function unbox(d, s, from, what) { try { if (d.length <= 93) return null; const front = X.b64(d.subarray(0, 65)); let x = await meet(s, front); if (from) x = cat(x, await meet(s, from)); return await ungcm(await lock(x, [front, await pub(s), from || ''], what), d.subarray(65), enc.encode(what)); } catch (_) { return null; } }
  /** The private key a recovery code gives, or null for the very rare code that gives none. */
  const recovery = async (code) => { try { const s = await derive(code, 'recovery'); await pub(s); return s; } catch (_) { return null; } };
  async function newRecovery() { for (;;) { const code = X.bytes(32), s = await recovery(code); if (s) return { text: await X.keyText(code), lock: await pub(s) }; } }

  // ---------- the file that says which keys count
  const sealed = (key, o, what) => X.seal(key, 'account', what, text(o)).then(X.b64); const unsealed = async (key, t, what) => { try { const o = await X.open(key, 'account', what, X.unb64(t)); return o.plain ? json(o.plain) : null; } catch (_) { return null; } };
  const m = (r) => X.unb64(r.master), fileName = (id) => 'ring-' + id, tag = async (master, what) => X.hex((await derive(master, what)).subarray(0, 8)), cardHead = async (master) => `m-${await tag(master, 'members')}-`, listName = async (master) => 'l-' + await tag(master, 'schools'), spaceHead = async (master, scope) => `s-${(await X.space(master, scope)).id}-`;
  const file = async (r) => text({ v: 1, id: r.id, made: r.made, epoch: r.epoch, lock: r.lock, wrap: r.wrap, check: await sealed(m(r), { epoch: r.epoch, id: r.id, lock: r.lock, made: r.made }, 'ring') });
  const opens = async (f, master) => { const o = await unsealed(master, f.check, 'ring'); return !!o && o.id === f.id && o.made === f.made && o.epoch === f.epoch && o.lock === f.lock; };
  async function read(id, t) { const d = await t.read(fileName(id)); if (!d || d.length >= MOST) return null; const f = json(d); if (f && f.v > 1) throw new Newer(); return f && f.v === 1 && f.id === id && Number.isInteger(f.epoch) && f.epoch > 0 && f.epoch < 1e6 && [f.lock, f.wrap, f.check].every((x) => typeof x === 'string') && Number.isFinite(f.made) ? f : null; }
  async function find(t) { const all = []; for (const n of (await t.names()).sort()) if (n.startsWith('ring-') && isID(n.slice(5))) { const f = await read(n.slice(5), t); if (f) all.push(f); } return all.sort((a, b) => a.made - b.made || (a.id < b.id ? -1 : 1))[0] || null; }
  /** Whether the keys this device has are the ones that count at this moment. */
  const counts = async (r, t) => { const f = await read(r.id, t); return !!f && f.epoch === r.epoch && await opens(f, m(r)); };
  const isThere = async (t) => !!(await find(t)), put = async (r, t) => t.write(fileName(r.id), await file(r)), wrapFor = async (master, to, id, epoch) => X.b64(await box(master, to, null, `recovery|${id}|${epoch}`));

  // ---------- who is in it
  const day = (now) => new Date(now).toISOString().slice(0, 10), me = async (r) => ({ id: r.device, name: r.name, kind: r.kind, key: await pub(X.unb64(r.secret)) });
  const card = async (p, seen, master, t) => t.write(await cardHead(master) + p.id, enc.encode(await sealed(master, { id: p.id, key: p.key, kind: p.kind, name: p.name, seen }, 'member|' + p.id))), hello = async (r, t, now = Date.now()) => card(await me(r), day(now), m(r), t);
  async function members(r, t, names) {
    const out = [], head = await cardHead(m(r)); for (const n of [...names].sort()) { if (!n.startsWith(head)) continue; const d = n.slice(head.length), raw = isDevice(d) ? await t.read(n) : null, o = raw && raw.length < 8000 ? await unsealed(m(r), dec.decode(raw), 'member|' + d) : null; if (o && o.id === d && await isKey(o.key)) out.push({ id: d, name: tidy(o.name), kind: String(o.kind || '').slice(0, 20), key: o.key, seen: String(o.seen || '').slice(0, 10) }); if (out.length >= 50) break; } return out;
  }
  const peer = ({ id, name, kind, key }) => ({ id, name, kind, key }), ringOf = async (o) => ({ v: 1, name: '', kind: 'extension', peers: [], ...o });
  async function list(r, t) { const all = (await members(r, t, await t.names())).map(({ key, ...x }) => ({ ...x, me: x.id === r.device })); return (all.some((x) => x.me) ? all : [{ id: r.device, name: r.name, kind: r.kind, seen: '', me: true }, ...all]).sort((a, b) => b.me - a.me); }
  async function make(t, { name, kind }, now = Date.now()) {
    if (await isThere(t)) throw new Occupied(); const code = await newRecovery(), master = X.bytes(32), id = random(16), r = await ringOf({ id, device: random(6), epoch: 1, name: tidy(name), kind, made: now, master: X.b64(master), lock: code.lock, wrap: await wrapFor(master, code.lock, id, 1), secret: X.b64(await secret()) });
    await put(r, t); const first = await find(t); if (first && first.id !== id) { await t.remove(fileName(id)); throw new Occupied(); } await hello(r, t, now); r.code = code.text; return { ring: r, code: code.text };
  }
  async function recover(words, t, { name, kind }, now = Date.now()) {
    const code = await X.readKey(words); if (!code) throw new Error('That code has a mistake in it. Check it letter by letter.'); const f = await find(t); if (!f) throw new Error('There are no Nexus devices in this place.');
    const s = await recovery(code), master = s && await unbox(X.unb64(f.wrap), s, null, `recovery|${f.id}|${f.epoch}`); if (!master || master.length !== 32 || await pub(s) !== f.lock || !await opens(f, master)) throw new Error(WRONG);
    const r = await ringOf({ id: f.id, device: random(6), epoch: f.epoch, name: tidy(name), kind, made: f.made, master: X.b64(master), lock: f.lock, wrap: f.wrap, secret: X.b64(await secret()) }); r.peers = (await members(r, t, await t.names())).map(peer); await hello(r, t, now); if (!await counts(r, t)) { await leave(r, t).catch(() => {}); throw new Error(BUSY); } await give(r, r.peers, [...r.peers, await me(r)], BYCODE, s, t).catch(() => {}); return r;
  }
  /** The keys change with it: whoever has the old code, and an old copy of the ring's file, opens nothing that comes after. */
  async function newCode(r, t, keep = async () => {}, now = Date.now()) { if (r.next) throw new Error(BUSY); const n = await removing(r, [], t, keep, now); if (!n.code) throw new Error(BUSY); return { ring: n, code: n.code }; }
  const rename = async (r, name, t) => { const n = { ...r, name: tidy(name) }; await hello(n, t); return n; };

  // ---------- how it stands
  const taking = ({ next, unwanted, did, stuck, code, ...r }, master, f, peers) => ({ ...r, ...(code && f.lock === r.lock ? { code } : {}), master: X.b64(master), epoch: f.epoch, lock: f.lock, wrap: f.wrap, peers: peers.filter((p) => p.id !== r.device) });
  const giftName = (id, e, to, from) => `k-${id}-${e}-${to}-${from}`, giftUse = (id, e, to, from) => `keys|${id}|${e}|${to}|${from}`;
  /** In the place of a device's name: whoever had the recovery code. */
  const BYCODE = '0'.repeat(12);
  /** Keys for some members, and who the members are. Of the same epoch as the ring, it says who came in: a member that was not there to see it would not believe new keys from somebody it never met. */
  async function give(r, who, all, from, key, t) { const gift = text({ master: r.master, epoch: r.epoch, peers: all.map(peer), lock: r.lock }); for (const p of who) await t.write(giftName(r.id, r.epoch, p.id, from), await box(gift, p.key, key, giftUse(r.id, r.epoch, p.id, from))); }
  const vouch = async (r, one, t) => { const others = r.peers.filter((p) => p.id !== one.id), own = await me(r); await give(r, [...others, own], [...others, one, own], r.device, X.unb64(r.secret), t).catch(() => {}); };
  async function follow(r0, f, names, t) {
    const own = await me(r0); let r = r0; for (let e = r0.epoch; e <= f.epoch; e++) for (let again = true; again;) {
      again = false; for (const p of [...r.peers, { id: BYCODE, key: r.lock }, own]) {
        const n = giftName(r.id, e, r.device, p.id); if (!names.includes(n)) continue; const raw = await t.read(n), d = raw && raw.length < MOST ? await unbox(raw, X.unb64(r.secret), p.key, giftUse(r.id, e, r.device, p.id)) : null, g = d && json(d); if (!g || g.epoch !== e || !Array.isArray(g.peers)) continue;
        const master = X.unb64(g.master); if (master.length !== 32) continue;
        if (r.epoch === e && g.master === r.master) { const more = []; for (const x of g.peers) if (x.id !== r.device && !r.peers.some((y) => y.id === x.id) && await isKey(x.key)) more.push(peer(x)); if (more.length) { r = { ...r, peers: [...r.peers, ...more] }; again = true; break; } continue; }
        if (p.id === BYCODE || p.id === own.id) continue; if (await opens(f, master)) return taking(r, master, f, g.peers.map(peer));
        if (e > r.epoch) { r = { ...r, master: g.master, epoch: e, lock: g.lock || r.lock, peers: g.peers.map(peer).filter((x) => x.id !== r.device) }; again = true; break; }
      }
    } return null;
  }
  /** Asked before every round. { standing: fine, removed, emptied, erased or newer, ring, added, names }. `keep` is called with a ring that has to be kept before anything else is asked. */
  async function look(was, t, keep = async () => {}, now = Date.now()) {
    let r = was; const names = await t.names(), same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
    if (names.includes('moved-' + r.id)) { const d = await t.read('moved-' + r.id); let to = null; for (const k of [r.master, r.next && r.next.master]) if (k && d && to === null) { const v = await unsealed(X.unb64(k), dec.decode(d), 'moved'); if (typeof v === 'string') to = v.slice(0, 200); } if (to !== null || !names.includes(fileName(r.id))) return { standing: 'moved', ring: r, to: to || '' }; }      // one that cannot be read counts only when the ring itself is gone
    if (!names.includes(fileName(r.id))) { if (names.includes('gone-' + r.id)) { const d = await t.read('gone-' + r.id); for (const k of [r.master, r.next && r.next.master]) if (k && d && await unsealed(X.unb64(k), dec.decode(d), 'gone') === r.id) return { standing: 'erased', ring: r }; } return { standing: 'emptied', ring: r }; }
    let f; try { f = await read(r.id, t); } catch (e) { if (e.code === 'newer') return { standing: 'newer', ring: r }; throw e; } if (!f) throw new Error('What your devices keep could not be read just now. It is tried again.');
    const offs = [...((was.next || {}).removing || []), ...(was.unwanted || []), ...((was.did || {}).gone || []).map((p) => p.id)];
    if (f.epoch < r.epoch) await put(r, t); else if (f.epoch === r.epoch && await opens(f, m(r))) { if (r.stuck) { const { stuck, ...x } = r; r = x; } if (f.lock !== r.lock || f.wrap !== r.wrap) r = { ...r, lock: f.lock, wrap: f.wrap }; }
    else if (r.next && f.epoch === r.next.epoch && await opens(f, X.unb64(r.next.master))) {
      const n = r.next, places = await schools(r, t).catch(() => []); r = taking(r, X.unb64(n.master), f, r.peers.filter((p) => !n.removing.includes(p.id))); if (n.code) r.code = n.code; r.did = { epoch: n.epoch, gone: was.peers.filter((p) => n.removing.includes(p.id)) }; await keep(r); await sweep(m(was), t, places).catch(() => {});      // it was broken off after the keys counted and before the old files went
    } else {
      const n = await follow(r, f, names, t);
      if (n) { const places = await schools(n, t).catch(() => []); await sweep(m(r), t, places).catch(() => {}); if (r.next) await sweep(X.unb64(r.next.master), t, places).catch(() => {}); const left = offs.filter((id) => n.peers.some((p) => p.id === id)); if (left.length) n.unwanted = left; r = n; await keep(r); }
      // A device taken off here wrote its own change over this one in the same moment: DeviceRing.swift, `look`, says who counts then.
      else if (f.epoch === r.epoch && r.did && r.did.epoch === r.epoch && r.did.gone.length) { if (!await wasKept(r, f, t) && !(r.lock < f.lock)) return { standing: 'removed', ring: r }; await put(r, t); }
      else if (f.epoch === r.epoch && !(r.did && r.did.epoch === r.epoch) && now - (r.stuck || now) < 600000) { if (!r.stuck) await keep({ ...r, stuck: now }); throw new Error(BUSY); }
      else return { standing: 'removed', ring: r };
    }
    const added = [], greet = (cards) => { const off = [...((r.next || {}).removing || []), ...(r.unwanted || [])], peers = r.peers.map((p) => ({ ...p })); for (const x of cards) { if (x.id === r.device || off.includes(x.id)) continue; const p = peers.find((y) => y.id === x.id); if (!p) { peers.push(peer(x)); added.push(peer(x)); } else if (p.key === x.key) p.name = x.name; } r = { ...r, peers }; };
    if (r.next || r.unwanted) { greet(await members(r, t, await t.names())); r = r.next ? await finish(r, t, keep, now) : await removing(r, r.unwanted, t, keep, now); }
    const cards = await members(r, t, r.epoch === was.epoch ? names : await t.names()); greet(cards);
    const mine = cards.find((x) => x.id === r.device); if (!mine || mine.seen !== day(now)) await hello(r, t, now); if (!same(r, was)) await keep(r);
    const gone = r.epoch === was.epoch ? [] : was.peers.filter((p) => !offs.includes(p.id) && !r.peers.some((x) => x.id === p.id)); return { standing: 'fine', ring: r, added, names, gone, recoded: r.lock !== was.lock && !r.code };
  }
  /** Puts everything back after the place was emptied. The sealed files follow with the next round. */
  async function restore(r, t, now = Date.now()) { if (await isThere(t)) throw new Occupied(); await put(r, t); await hello(r, t, now); }

  // ---------- another place, such as the Drive of another Google account (DeviceRing.swift, `move`)
  const isHere = async (r, t) => (await t.names()).includes(fileName(r.id));
  /** Takes everything to `to`. Nothing counts there before the ring's own file is written, and nothing old goes before that. `old` is null when the old place cannot be opened any more. */
  async function move(r0, old, to, called, keep = async () => {}, now = Date.now()) {
    if (await isThere(to)) throw new Occupied(); let r = r0; const taken = [];
    if (old) { const l = await look(r, old, keep, now); if (l.standing === 'newer') throw new Error(NEWER); if (!['fine', 'emptied'].includes(l.standing)) throw new Error('This browser isn’t one of them any more.'); r = l.ring; if (l.standing === 'fine') for (const n of await old.names()) if (isOurs(n) && !/^(ring|j|c|gone|moved)-/.test(n)) { const d = await old.read(n); if (!d) continue; await to.write(n, d); taken.push(n); } }
    for (const n of await to.names()) if (n === 'gone-' + r.id || n === 'moved-' + r.id) await to.remove(n); const there = new Set(await to.names()); if (!taken.every((n) => there.has(n))) throw new Error('Not everything arrived in the other Google account. Nothing was changed. Try again.');
    await hello(r, to, now); await put(r, to); if (old) await left(r, old, called).catch(() => {}); return r;
  }
  /** Says in the old place where they went, and empties it. Done by whoever moves, and again by any that follows, should it have been broken off. */
  async function left(r, old, called) {
    const names = await old.names(), rings = names.filter((n) => n.startsWith('ring-')); if (!names.includes('moved-' + r.id)) { const f = names.includes(fileName(r.id)) ? await read(r.id, old) : null; if (!f || !await opens(f, m(r))) return; await old.write('moved-' + r.id, enc.encode(await sealed(m(r), called, 'moved'))); }
    for (const n of [...rings, ...names.filter((x) => !rings.includes(x))]) if (isOurs(n) && !/^(gone|moved)-/.test(n)) await old.remove(n);
  }

  // ---------- new keys, for when a device was lost
  const SAME = 'Another device changed the keys at the same moment. It is tried again.';
  /** Whether a device taken off here wrote the file, and gave this one its keys as well. */
  async function wasKept(r, f, t) { const names = await t.names(); for (const p of r.did.gone) { const n = giftName(r.id, f.epoch, r.device, p.id), raw = names.includes(n) ? await t.read(n) : null, d = raw && raw.length < MOST ? await unbox(raw, X.unb64(r.secret), p.key, giftUse(r.id, f.epoch, r.device, p.id)) : null, g = d && json(d); if (g && typeof g.master === 'string' && await opens(f, X.unb64(g.master))) return true; } return false; }
  const claimName = (r) => `c-${r.id}-${r.next.epoch}-${r.device}`;
  /** The place cannot say "only if nobody else has": each says what it is about to do, then looks who else has. Of two that see each other the lower name goes first. DeviceRing.swift, `turn`. */
  async function turn(r, t, now) {
    const own = claimName(r), head = own.slice(0, -r.device.length), began = Date.now(), use = (d) => `claim|${r.next.epoch}|${d}`;
    for (let k = 0; k < 8; k++) {
      const at = now + Date.now() - began, others = []; await t.write(own, enc.encode(await sealed(m(r), { at, device: r.device }, use(r.device))));
      for (const x of await t.names()) { if (!x.startsWith(head) || x === own) continue; const d = x.slice(head.length); if (!r.peers.some((p) => p.id === d) || r.next.removing.includes(d)) continue; const raw = await t.read(x), o = raw && raw.length < 4000 ? await unsealed(m(r), dec.decode(raw), use(d)) : null; if (o && o.device === d && Math.abs(o.at - at) < 120000) others.push(d); }
      if (!others.length) return; if (others.some((d) => d < r.device)) await t.remove(own); if (k < 7) await new Promise((d) => setTimeout(d, t.second ?? 1000)); if (!await counts(r, t)) break;
    }
    await Promise.resolve(t.remove(own)).catch(() => {}); throw new Error(SAME);
  }
  /** The recovery code changes too: a device that is taken off may have known it, or made it itself. The new one waits in `code` until it was seen. */
  async function removing(r, ids, t, keep, now = Date.now()) { if (r.next) return finish(r, t, keep, now); const f = await read(r.id, t); if (!f || f.epoch !== r.epoch || !await opens(f, m(r))) throw new Error(BUSY); const code = await newRecovery(), { unwanted, ...n } = { ...r, next: { master: X.b64(X.bytes(32)), epoch: r.epoch + 1, removing: ids, lock: code.lock, code: code.text } }; await keep(n); return finish(n, t, keep, now); }
  /** May be done again from the start at any point: nothing counts before the ring's own file is written, and nothing old goes before that. */
  async function finish(r, t, keep, now) {
    const n = r.next, old = m(r), fresh = X.unb64(n.master), names = await t.names(), stay = (await members(r, t, names)).filter((x) => x.id !== r.device && !n.removing.includes(x.id) && r.peers.some((p) => p.id === x.id && p.key === x.key));
    const l = await schools(r, t); for (const s of l) { await carry(s.account.host + '|' + s.account.userId, old, fresh, names, t); await note(fresh, s, t); }
    const own = await me(r), gift = text({ master: n.master, epoch: n.epoch, peers: [...stay.map(peer), own], lock: n.lock || r.lock }); for (const p of stay) { await card(p, p.seen, fresh, t); await t.write(giftName(r.id, n.epoch, p.id, r.device), await box(gift, p.key, X.unb64(r.secret), giftUse(r.id, n.epoch, p.id, r.device))); } await card(own, day(now), fresh, t);
    await turn(r, t, now); const claim = claimName(r), cards = await cardHead(old), done = () => Promise.resolve(t.remove(claim)).catch(() => {});
    if (!await counts(r, t) || !(await t.names()).every((x) => !x.startsWith(cards) || names.includes(x))) { await done(); throw new Error(SAME); }      // one that was let in since this began has to get the new keys as well
    const { next, unwanted, did, stuck, code, ...rest } = r, lock = n.lock || r.lock, e = { ...rest, ...(n.code ? { code: n.code } : {}), epoch: n.epoch, master: n.master, lock, wrap: await wrapFor(fresh, lock, r.id, n.epoch), peers: stay.map(peer), did: { epoch: n.epoch, gone: r.peers.filter((p) => n.removing.includes(p.id)) } }; try { await put(e, t); } catch (x) { await done(); throw x; } await keep(e); await done();
    await sweep(old, t, l).catch(() => {}); for (const x of names) if (x.startsWith(`k-${r.id}-`) && n.removing.includes(x.split('-')[3])) await Promise.resolve(t.remove(x)).catch(() => {}); return e;
  }
  async function sweep(master, t, places = []) { const ln = await listName(master), heads = [await cardHead(master), ln + '-'], raw = (await t.names()).includes(ln) ? await t.read(ln) : null, l = raw && await unsealed(master, dec.decode(raw), 'schools'); for (const s of [...places, ...((l && l.schools) || [])]) heads.push(await spaceHead(master, s.account.host + '|' + s.account.userId)); for (const n of await t.names()) if (n === ln || heads.some((h) => n.startsWith(h))) await t.remove(n); }
  async function carry(scope, old, fresh, names, t) {
    const from = await spaceHead(old, scope), to = await spaceHead(fresh, scope), a = (await X.space(old, scope)).key, b = (await X.space(fresh, scope)).key;
    for (const n of names) { if (!n.startsWith(from)) continue; const short = n.slice(from.length), pic = short.startsWith('p-'), raw = await t.read(n); if (!raw) throw new Error('A file went while the keys were changed. It is tried again.'); const o = await X.open(a, scope, pic ? short : 'device', raw); if (!o.plain) continue; const now = pic ? await X.pictureName(b, scope, X.hex((await X.sha(o.plain)).subarray(0, 12))) : short; if (pic && names.includes(to + now)) continue; await t.write(to + now, await X.seal(b, scope, pic ? now : 'device', o.plain)); }
  }

  // ---------- what it holds: one sealed space for each Schoology account the student has or had
  const good = (s) => s && s.account && typeof s.account.host === 'string' && /^[a-z0-9.-]{4,100}$/.test(s.account.host) && /^\d{1,20}$/.test(String(s.account.userId));
  const schoolName = async (master, s) => `${await listName(master)}-${(await X.space(master, s.account.host + '|' + s.account.userId)).id}`, note = async (master, s, t) => t.write(await schoolName(master, s), enc.encode(await sealed(master, { account: s.account, name: s.name }, 'school')));
  /** A file for each, so that two devices that add one at the same moment never write over each other. One list for all, as it was until 2027-01-02, is still read. */
  async function schools(r, t) {
    const ln = await listName(m(r)), names = (await t.names()).sort(), d = names.includes(ln) ? await t.read(ln) : null, l = d && await unsealed(m(r), dec.decode(d), 'schools'), all = ((l && Array.isArray(l.schools) && l.schools) || []).filter(good);
    for (const n of names.filter((x) => x.startsWith(ln + '-')).slice(0, 60)) { const raw = await t.read(n), s = raw && raw.length < 8000 ? await unsealed(m(r), dec.decode(raw), 'school') : null; if (good(s) && n === await schoolName(m(r), s) && !all.some((x) => x.account.host === s.account.host && String(x.account.userId) === String(s.account.userId))) all.push(s); }
    return all.slice(0, 40).map((s) => ({ account: { host: s.account.host, userId: String(s.account.userId) }, name: tidy(s.name) }));
  }
  async function adding(r, account, name, t) { const l = await schools(r, t); if (!l.some((s) => s.account.host === account.host && s.account.userId === account.userId)) await note(m(r), { account: { host: account.host, userId: account.userId }, name: tidy(name) }, t); }
  const space = async (r, scope) => ({ head: await spaceHead(m(r), scope), key: (await X.space(m(r), scope)).key });
  const leave = async (r, t) => t.remove(await cardHead(m(r)) + r.device), isOurs = (n) => /^(ring|m|k|s|l|j|c|gone|moved)-/.test(n);
  async function erase(r, t) { await t.write('gone-' + r.id, enc.encode(await sealed(m(r), r.id, 'gone'))); for (const n of await t.names()) if (isOurs(n) && !n.startsWith('gone-')) await t.remove(n); }
  const clear = async (t) => { for (const n of await t.names()) if (isOurs(n)) await t.remove(n); };

  // ---------- letting a device in: both screens show the same six digits (RingMeeting.swift says why that is enough)
  const jn = (n, what) => `j-${n}-${what}`, sum = async (parts) => X.sha(cat(...parts.flatMap((p) => { const b = enc.encode(p), l = new Uint8Array(4); new DataView(l.buffer).setUint32(0, b.length); return [l, b]; })));
  const promise = async (n, a, o) => X.b64(await sum(['nexus-ring ask', n, a.name, a.kind, o.device, o.still, o.key, o.nonce])), talk = (n, a, f, o) => sum(['nexus-ring 1', n, a.promise, a.name, a.kind, f.ring, f.device, f.name, f.kind, f.key, f.nonce, o.device, o.still, o.key, o.nonce]);
  const digits = async (x) => { let v = 0n; for (const b of (await X.sha(cat(enc.encode('number'), x))).subarray(0, 8)) v = v << 8n | BigInt(b); const s = String(v % 1000000n).padStart(6, '0'); return s.slice(0, 3) + ' ' + s.slice(3); };
  const giveKey = async (s, theirs, x) => hkdf(await meet(s, theirs), x, 'nexus-ring|give'), part = async (t, n, what, names) => { const d = names.includes(jn(n, what)) ? await t.read(jn(n, what)) : null, o = d && d.length < MOST ? json(d) : null; return o && typeof o === 'object' && Object.values(o).every((x) => ['string', 'number'].includes(typeof x)) ? o : null; }, toOf = async (o) => X.b64(await sum([o.device, o.key, o.nonce]));
  const wipe = async (n, t, all) => { for (const w of ['ask', 'offer', 'open', 'give', ...(all ? ['no'] : [])]) await Promise.resolve(t.remove(jn(n, w))).catch(() => {}); };
  /** The device that wants in. In memory only: closing it ends it. `step()` answers { step, digits, with, ring }. */
  async function guest({ name, kind, group }, now = Date.now()) {
    const n = random(16), once = await secret(), still = await secret(), nonce = random(32), device = random(6), a = { v: 1, name: tidy(name), kind, ...(group ? { group } : {}) }, o = { device, still: await pub(still), key: await pub(once), nonce }; a.promise = await promise(n, a, o); let asked = false, opened = false, agreed = false, offer = null, over = null;
    const end = async (t, why, all) => { over = why; if (!all && offer) await t.write(jn(n, 'no'), text({})).catch(() => {}); await wipe(n, t, all); return { step: why }; };
    return { agree() { if (offer) agreed = true; }, stop: (t) => (asked && !over ? end(t, 'refused') : (over = over || 'refused')),
      async step(t, at = Date.now(), seen = null) {
        if (over) return { step: over }; if (at - now >= LASTS || at < now - 60000) return end(t, 'over'); if (!asked) { await t.write(jn(n, 'ask'), text(a)); asked = true; return { step: 'waiting' }; }
        const names = seen || await t.names(); if (names.includes(jn(n, 'no'))) return end(t, 'refused', true);
        if (!offer) { const f = await part(t, n, 'offer', names); if (!f || !isID(f.ring) || !isDevice(f.device) || !await isKey(f.key)) return { step: 'waiting' }; offer = f; }
        if (!opened) { await t.write(jn(n, 'open'), text({ to: await toOf(offer), ...o })); opened = true; } const x = await talk(n, a, offer, o), said = { digits: await digits(x), with: tidy(offer.name) };
        if (!agreed) return { step: 'compare', ...said }; if (!names.includes(jn(n, 'give'))) return { step: 'agreed', ...said };
        const raw = await t.read(jn(n, 'give')), d = raw && raw.length < MOST ? await ungcm(await giveKey(once, offer.key, x), raw, x) : null, g = d && json(d); if (!g || g.id !== offer.ring || X.unb64(g.master).length !== 32) return end(t, 'refused');
        const r = await ringOf({ id: g.id, device, epoch: g.epoch, name: a.name, kind, made: g.made, master: g.master, lock: g.lock, wrap: g.wrap, peers: g.peers.map(peer).filter((p) => p.id !== device), secret: X.b64(still) }); await hello(r, t, at); over = 'over'; await wipe(n, t, true); if (!await counts(r, t)) { await leave(r, t).catch(() => {}); return { step: 'over' }; } return { step: 'agreed', ...said, ring: r };
      } };
  }
  /** What a member keeps while somebody asks. Nobody is given anything before the student said yes here. */
  function host() {
    const asks = new Map(), done = new Set(); let callers = [], cur = null, once = null, offer = null, open = null, agreed = false; const forget = () => { if (cur) { callers = callers.filter((x) => x.id !== cur); asks.delete(cur); } cur = null; offer = open = once = null; agreed = false; }, no = async (n, t) => { await Promise.resolve(t.write(jn(n, 'no'), text({}))).catch(() => {}); done.add(n); };
    return { callers: () => callers, busy: () => !!cur, outdated: () => { const c = callers.find((x) => x.id === cur); return !!c && !agreed && callers.some((x) => x.group !== c.group && x.name === c.name && x.kind === c.kind && x.seen > c.seen); }, agree() { if (open) agreed = true; }, async stop(t) { if (cur) { await no(cur, t); forget(); } }, async refuse(id, t) { await no(id, t); callers = callers.filter((x) => x.id !== id); },
      async look(t, names, now = Date.now()) {
        const asked = names.map((x) => /^j-([a-f0-9]{32})-ask$/.exec(x)).filter(Boolean).map((x) => x[1]); for (const n of asked.slice(0, 12)) { if (asks.has(n) || done.has(n)) continue; const a = await part(t, n, 'ask', names); if (!a || a.v !== 1 || typeof a.name !== 'string' || typeof a.kind !== 'string') continue; asks.set(n, a); callers.push({ id: n, name: tidy(a.name), kind: a.kind.slice(0, 20), seen: now, group: isID(a.group) ? a.group : n }); }
        for (const x of callers) if (now - x.seen >= LASTS) { done.add(x.id); await wipe(x.id, t, true); } callers = callers.filter((x) => x.id === cur || (!done.has(x.id) && asked.includes(x.id) && !names.includes(jn(x.id, 'offer')))); return callers;
      },
      async answer(id, r, t) { if (!asks.has(id) || cur) return; once = await secret(); const o = { ring: r.id, device: r.device, name: r.name, kind: r.kind, key: await pub(once), nonce: random(32) }; await t.write(jn(id, 'offer'), text(o)); cur = id; offer = o; open = null; agreed = false; },
      async step(r, t, now = Date.now(), seen = null) {
        const n = cur, a = asks.get(n); if (!n || !a) return { step: 'over' }; const names = seen || await t.names(), gone = async (step) => { await wipe(n, t, true); done.add(n); forget(); return { step }; }; if (names.includes(jn(n, 'no'))) return gone('refused'); if (!open && !names.includes(jn(n, 'ask')) && !names.includes(jn(n, 'open'))) return gone('over'); const x = callers.find((y) => y.id === n); if (x && now - x.seen >= LASTS) { await no(n, t); forget(); return { step: 'over' }; }
        if (!open) { const p = await part(t, n, 'open', names); if (!p) return { step: 'waiting' }; if (p.to !== await toOf(offer)) { done.add(n); forget(); return { step: 'elsewhere' }; } if (!isDevice(p.device) || !await isKey(p.key) || !await isKey(p.still) || await promise(n, a, p) !== a.promise) { await no(n, t); forget(); return { step: 'refused' }; } open = p; }
        const k = await talk(n, a, offer, open), said = { digits: await digits(k), with: tidy(a.name) }; if (!agreed) return { step: 'compare', ...said };
        await t.write(jn(n, 'give'), await gcm(await giveKey(once, open.key, k), text({ id: r.id, made: r.made, epoch: r.epoch, master: r.master, lock: r.lock, wrap: r.wrap, peers: [...r.peers, await me(r)] }), k)); await vouch(r, { id: open.device, name: tidy(a.name), kind: a.kind.slice(0, 20), key: open.still }, t); done.add(n); forget(); return { step: 'agreed', ...said, given: true };
      } };
  }
  /** The new device as the student meets it: it asks a few times at once, so that several of their devices can answer, each with digits of its own (DriveDevices.join says when its own yes is needed). */
  async function newcomer(me, { empty = false } = {}) {
    const group = random(16), yes = new Set(); let all = []; for (let i = 0; i < 3; i++) all.push(await guest({ ...me, group })); let going = null;
    const once = async (t) => {
      const mine = all, left = [], numbers = []; let end = 'over', said = null; if (!mine.length) return { step: end, numbers }; const seen = await t.names();
      for (const g of mine) {
        let r = await g.step(t, undefined, seen); if (r.step === 'compare' && (empty || yes.has(r.digits))) { g.agree(); r = await g.step(t, undefined, seen); }
        if (r.ring) { all = []; for (const o of mine) if (o !== g) await o.stop(t); return { ...r, numbers: [] }; } if (['refused', 'over', 'elsewhere'].includes(r.step)) { end = r.step; continue; }
        if (r.digits) { numbers.push({ digits: r.digits, with: r.with }); if (r.step === 'agreed' || !said) said = r; } left.push(g);
      }
      if (all !== mine) return { step: 'over', numbers: [] }; all = left; return left.length ? { step: 'waiting', ...said, numbers } : { step: end, numbers };
    };
    return { agree: (d) => yes.add(d), async stop(t) { const l = all; all = []; for (const g of l) await g.stop(t); }, step: (t) => going || (going = once(t).finally(() => { going = null; })) };
  }
  /** A member as the student meets it: one question at a time, with the digits ready, so that one press is all it takes (DriveDevices.tend). */
  function keeper() {
    const h = host(), settled = new Set(); let prompt = null, group = '', admitted = '', begun = 0, refusals = 0, going = null;
    const once = async (ring, t) => {
      const was = refusals, names = await t.names(); await h.look(t, names); if (h.busy() && h.outdated()) { await h.stop(t); prompt = null; } if (was !== refusals) return false;
      if (!h.busy()) { const c = h.callers().find((x) => !settled.has(x.group)); if (!c) { prompt = null; return false; } const r = await ring(true); if (was !== refusals) return false; await h.answer(c.id, r, t); group = c.group; begun = Date.now(); return false; }
      if (prompt && prompt.yes) h.agree(); const s = await h.step(await ring(false), t, undefined, names); if (was !== refusals) return false;
      if (s.step === 'compare') { if (!prompt || prompt.digits !== s.digits) prompt = { id: group, name: s.with, digits: s.digits, yes: false }; return false; } if (s.step === 'waiting') { if (Date.now() - begun > 20000 && h.callers().some((x) => x.group !== group && !settled.has(x.group))) await h.stop(t); return false; } prompt = null; if (s.given) { settled.add(group); admitted = group; return true; } return false;
    };
    return { look: (t, names) => (h.busy() ? null : h.look(t, names)), prompt: () => prompt, busy: () => h.busy(),
      /** `ring(fresh)` gives the ring; true when a device has just been let in. */
      tend: (ring, t) => going || (going = once(ring, t).finally(() => { going = null; })),
      async yes(ring, t) { if (!prompt) return false; const { id } = prompt; prompt.yes = true; for (let i = 0; i < 20 && prompt; i++) await this.tend(ring, t); if (prompt) prompt.yes = false; return admitted === id; },
      async no(t) { if (!prompt) return; const g = prompt.id, more = h.callers().filter((x) => x.group === g).map((x) => x.id); settled.add(g); prompt = null; refusals++; await h.stop(t); for (const id of more) await h.refuse(id, t); } };
  }
  root.NexusRing = { LASTS, NEWER, isThere, make, recover, newCode, rename, list, look, restore, isHere, move, left, removing, schools, adding, space, leave, erase, clear, guest, host, newcomer, keeper, parts: { box, unbox, pub, recovery, sum, promise, talk, digits, giveKey, derive, tag, file, opens, gcm } };
})(globalThis);
