// A backup behind a password: the same file, sealed. The key comes out of the password by PBKDF2 (slow on purpose, so that guessing costs), and what is
// sealed is checked when it is opened, so a changed file opens as nothing at all. The password is used here and kept nowhere.
(function (root) {
  'use strict';
  const FORMAT = 'nexus-extension-backup-locked', ROUNDS = 600000, LEAST = 8, MOST = 41_000_000, SAID = 'That is not the password of this backup, or the file was changed.';
  const b64 = (b) => { let s = ''; for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode(...b.subarray(i, i + 0x8000)); return btoa(s); };
  const unb64 = (t) => Uint8Array.from(atob(t), (c) => c.charCodeAt(0));
  async function key(password, salt, rounds) {
    const base = await root.crypto.subtle.importKey('raw', new TextEncoder().encode(String(password).normalize('NFC')), 'PBKDF2', false, ['deriveKey']);
    return root.crypto.subtle.deriveKey({ name: 'PBKDF2', hash: 'SHA-256', salt, iterations: rounds }, base, { name: 'AES-GCM', length: 256 }, false, ['encrypt', 'decrypt']);
  }
  const about = (rounds, salt) => new TextEncoder().encode([FORMAT, 1, rounds, salt].join('|'));
  async function lock(text, password) {
    if (String(password).length < LEAST) throw new Error(`Use at least ${LEAST} characters.`);
    const salt = root.crypto.getRandomValues(new Uint8Array(16)), iv = root.crypto.getRandomValues(new Uint8Array(12)), s = b64(salt);
    const sealed = await root.crypto.subtle.encrypt({ name: 'AES-GCM', iv, additionalData: about(ROUNDS, s) }, await key(password, salt, ROUNDS), new TextEncoder().encode(text));
    return JSON.stringify({ format: FORMAT, formatVersion: 1, rounds: ROUNDS, salt: s, iv: b64(iv), sealed: b64(new Uint8Array(sealed)) });
  }
  /** The parts of a locked file, or null when it is not one. The number of rounds has bounds: a made-up file must not keep the computer busy. */
  function read(text) {
    if (typeof text !== 'string' || text.length > MOST || !text.slice(0, 200).includes(FORMAT)) return null;
    let f; try { f = JSON.parse(text); } catch (_) { return null; }
    return f && f.format === FORMAT && f.formatVersion === 1 && Number.isInteger(f.rounds) && f.rounds >= 100000 && f.rounds <= 5000000 && [f.salt, f.iv, f.sealed].every((x) => typeof x === 'string' && /^[A-Za-z0-9+/]+={0,2}$/.test(x)) ? f : null;
  }
  async function unlock(file, password) {
    try { return new TextDecoder().decode(await root.crypto.subtle.decrypt({ name: 'AES-GCM', iv: unb64(file.iv), additionalData: about(file.rounds, file.salt) }, await key(password, unb64(file.salt), file.rounds), unb64(file.sealed))); }
    catch (_) { throw new Error(SAID); }
  }
  root.NexusLocked = { FORMAT, LEAST, MOST, lock, read, unlock };
})(globalThis);
