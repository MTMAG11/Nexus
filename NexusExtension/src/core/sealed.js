// What leaves this browser for your other devices is sealed first, with the browser's own cryptography. The files are the ones the apps
// write (Shared/Sources/NexusCore/Sync/DeviceExchange.swift): NXD1, eight bytes that say whose, then AES-256-GCM. The account behind them:
// one key for everything (the master), which only your devices hold. The recovery code opens a sealed copy of it; the service keeps that copy
// and cannot open it. Contracts/account-vectors.json is read by both sides. See docs/accounts.md.
(function (root) {
  'use strict';
  const c = root.crypto, sub = c && c.subtle, enc = new TextEncoder(), MAGIC = [78, 88, 68, 49], LETTERS = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  const bytes = (n) => c.getRandomValues(new Uint8Array(n)), hex = (b) => Array.from(b, (x) => x.toString(16).padStart(2, '0')).join('');
  const unhex = (t) => Uint8Array.from(t.match(/../g) || [], (x) => parseInt(x, 16)), join = (...a) => { const out = new Uint8Array(a.reduce((n, x) => n + x.length, 0)); let i = 0; for (const x of a) { out.set(x, i); i += x.length; } return out; };
  const b64 = (b) => { let s = ''; for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode(...b.subarray(i, i + 0x8000)); return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, ''); };
  const unb64 = (t) => Uint8Array.from(atob(String(t).replace(/-/g, '+').replace(/_/g, '/')), (x) => x.charCodeAt(0));
  const sha = async (b) => new Uint8Array(await sub.digest('SHA-256', b)), utf = (t) => enc.encode(t);
  /** 32 bytes as text that can be read out and typed. The last byte says whether it was typed right. */
  async function keyText(key) {
    let out = '', v = 0, n = 0; for (const b of join(key, (await sha(key)).subarray(0, 1))) { v = v << 8 | b; n += 8; while (n >= 5) { n -= 5; out += LETTERS[v >> n & 31]; v &= (1 << n) - 1; } }
    if (n) out += LETTERS[v << (5 - n) & 31]; return out.match(/.{1,4}/g).join('-');
  }
  async function readKey(text) {
    let v = 0, n = 0; const out = []; for (const ch of String(text).toUpperCase()) { if (/\s|-/.test(ch)) continue; const i = LETTERS.indexOf(ch); if (i < 0) return null; v = v << 5 | i; n += 5; if (n >= 8) { n -= 8; out.push(v >> n); v &= (1 << n) - 1; } }
    if (out.length !== 33) return null; const key = Uint8Array.from(out.slice(0, 32)); return (await sha(key))[0] === out[32] ? key : null;
  }
  const aes = (key) => sub.importKey('raw', key, 'AES-GCM', false, ['encrypt', 'decrypt']);
  const mark = async (key, scope, purpose) => (await sha(join(key, utf(`|${scope}|${purpose}`)))).subarray(0, 8);
  async function seal(key, scope, purpose, plain) {
    const iv = bytes(12), box = new Uint8Array(await sub.encrypt({ name: 'AES-GCM', iv, additionalData: utf(`${scope}|${purpose}`) }, await aes(key), plain));
    return join(Uint8Array.from(MAGIC), await mark(key, scope, purpose), iv, box);
  }
  /** { plain }, or { why: 'foreign' } (another key or account), or { why: 'damaged' } (ours, but not whole). */
  async function open(key, scope, purpose, file) {
    if (file.length <= 40) return { why: 'damaged' }; const m = await mark(key, scope, purpose);
    if (MAGIC.some((x, i) => file[i] !== x) || m.some((x, i) => file[4 + i] !== x)) return { why: 'foreign' };
    try { return { plain: new Uint8Array(await sub.decrypt({ name: 'AES-GCM', iv: file.subarray(12, 24), additionalData: utf(`${scope}|${purpose}`) }, await aes(key), file.subarray(24))) }; } catch (_) { return { why: 'damaged' }; }
  }
  const derive = async (key, what) => new Uint8Array(await sub.deriveBits({ name: 'HKDF', hash: 'SHA-256', salt: new Uint8Array(32), info: utf('nexus-account|' + what) }, await sub.importKey('raw', key, 'HKDF', false, ['deriveBits']), 256));
  const hmac = async (key, t) => new Uint8Array(await sub.sign('HMAC', await sub.importKey('raw', key, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']), utf(t)));
  /** What the recovery code gives: where the account is found, what shows it is yours, and the key around the master. */
  const recovery = async (code) => ({ find: hex((await derive(code, 'find')).subarray(0, 16)), proof: b64(await derive(code, 'proof')), wrap: await derive(code, 'wrap') });
  /** One Schoology account's place and key. The service sees the first and learns no school from it. */
  const space = async (master, scope) => ({ id: hex((await derive(master, 'space|' + scope)).subarray(0, 16)), key: await derive(master, 'sync|' + scope) });
  const pictureName = async (key, scope, id) => 'p-' + hex((await hmac(key, `${scope}|picture|${id}`)).subarray(0, 16)) + '.nexus-sync';
  const wrap = async (key, master, what) => b64(await seal(key, 'account', what, master)), unwrap = async (key, t, what) => { try { const o = await open(key, 'account', what, unb64(t)); return o.plain && (what === 'vault' || o.plain.length === 32) ? o.plain : null; } catch (_) { return null; } };
  /** A code for one new device: where the service is, which account, what may be taken there once, and the key that never goes there. */
  const linkText = (l) => ['NEXUS-LINK', '1', l.account, l.link, l.secret, b64(l.key), b64(utf(l.base))].join(':');
  function readLink(text) {
    const m = /NEXUS-LINK:1:([a-f0-9]{32}):([a-f0-9]{12}):([\w-]{43}):([\w-]{43}):([\w-]{8,400})/.exec(String(text).replace(/\s+/g, '')); if (!m) return null;
    try { const base = new TextDecoder().decode(unb64(m[5])), u = new URL(base); return u.protocol === 'https:' || /^(localhost|127\.0\.0\.1)$/.test(u.hostname) ? { account: m[1], link: m[2], secret: m[3], key: unb64(m[4]), base } : null; } catch (_) { return null; }
  }
  root.NexusSealed = { bytes, hex, unhex, b64, unb64, sha, keyText, readKey, seal, open, recovery, space, pictureName, wrap, unwrap, linkText, readLink };
})(globalThis);
