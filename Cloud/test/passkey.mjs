// A passkey made of nothing but a key pair, for the tests: what a real one signs, with the same bytes.
import { createHash, createSign, generateKeyPairSync } from 'node:crypto'; import { b64, rnd } from './help.mjs';
const sha = (b) => createHash('sha256').update(b).digest(), u = (t, n) => (n < 24 ? Buffer.from([t << 5 | n]) : n < 256 ? Buffer.from([t << 5 | 24, n]) : Buffer.from([t << 5 | 25, n >> 8, n & 255]));
const cbor = (v) => (typeof v === 'number' ? (v < 0 ? u(1, -1 - v) : u(0, v)) : typeof v === 'string' ? Buffer.concat([u(3, Buffer.byteLength(v)), Buffer.from(v)]) : v instanceof Map ? Buffer.concat([u(5, v.size), ...[...v].flatMap(([k, x]) => [cbor(k), cbor(x)])]) : Buffer.concat([u(2, v.length), v]));
export function passkey(origin, rp) {
  const { privateKey, publicKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' }), id = Buffer.from(rnd(32)), j = publicKey.export({ format: 'jwk' }); let n = 0;
  const client = (type, challenge, at = origin) => Buffer.from(JSON.stringify({ type, challenge, origin: at, crossOrigin: false })), head = (flags) => { const c = Buffer.alloc(4); c.writeUInt32BE(++n); return Buffer.concat([sha(rp), Buffer.from([flags]), c]); };
  return { id: b64(id),
    make(o) { const pub = cbor(new Map([[1, 2], [3, -7], [-1, 1], [-2, Buffer.from(j.x, 'base64url')], [-3, Buffer.from(j.y, 'base64url')]])), data = Buffer.concat([head(0x45), Buffer.alloc(16), Buffer.from([0, 32]), id, pub]); return { id: b64(id), rawId: b64(id), type: 'public-key', clientExtensionResults: {}, response: { clientDataJSON: b64(client('webauthn.create', o.challenge)), attestationObject: b64(cbor(new Map([['fmt', 'none'], ['attStmt', new Map()], ['authData', data]]))), transports: ['internal'] } }; },
    use(o, at, flags = 0x05) { const data = head(flags), c = client('webauthn.get', o.challenge, at), s = createSign('SHA256').update(Buffer.concat([data, sha(c)])).sign(privateKey); return { id: b64(id), rawId: b64(id), type: 'public-key', clientExtensionResults: {}, response: { clientDataJSON: b64(c), authenticatorData: b64(data), signature: b64(s) } }; } };
}
