import { webcrypto as c } from 'node:crypto';
export const b64 = (b) => Buffer.from(b).toString('base64url'), rnd = (n) => c.getRandomValues(new Uint8Array(n)), hex = (b) => Buffer.from(b).toString('hex');
export const J = (v, h = {}, method = 'POST') => ({ method, headers: { 'content-type': 'application/json', ...h }, body: JSON.stringify(v) });
export const read = async (r) => { const v = await r.json().catch(() => ({})); return { ...v, is: v.status, status: r.status }; };
let n = 0; export const ip = () => ({ 'cf-connecting-ip': `10.1.${n >> 8}.${n++ & 255}` });
export async function account(s, name = 'Mac') { const find = hex(rnd(16)), proof = b64(rnd(32)), wrap = b64(rnd(60)); const a = await read(await s.fetch('/v1/accounts', J({ find, proof, wrap, device: { name, kind: 'mac' } }, ip()))); const [, id, dev, sec] = (a.token || '').split('.'); return { ...a, find, proof, wrap, auth: { authorization: 'Bearer ' + a.token }, basic: { authorization: 'Basic ' + Buffer.from(`${id}:${dev}.${sec}`).toString('base64') } }; }
/** What a tab holds after the passkey: the browser's cookie and the tab's own secret. */
export const held = async (r) => ({ cookie: r.headers.get('set-cookie').split(';')[0], 'x-nexus-tab': (await r.json()).tab });
/** Somebody who sends things in: a pass made up on their own device. */
export async function creator(s, name = '', h = ip()) { const key = hex(rnd(12)), auth = { authorization: `Creator ${key}.${b64(rnd(32))}` }; return { ...(await read(await s.fetch('/v1/creators', J({ name }, { ...auth, ...h })))), key, auth }; }
