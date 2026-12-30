// The owner's side of an update, on the owner's Mac and nowhere else (docs/updates.md). The key never leaves ~/.nexus-signing: neither GitHub nor Cloudflare has it.
//   node Cloud/release.mjs key                      makes the key, once, and prints its public half (Updates.swift and the service's RELEASE_KEY)
//   node Cloud/release.mjs sign <file> --product desk|windows|android --channel beta|stable --version 1.6.0 --build 80 --url https://… [--needs 14.0] [--notes notes.txt]
//                                                   writes <file>.release.json: what the dashboard's Releases page takes
//   node Cloud/release.mjs check <file> <file>.release.json
import { createHash, createPrivateKey, createPublicKey, generateKeyPairSync, sign, verify } from 'node:crypto'; import { createReadStream, existsSync, mkdirSync, readFileSync, statSync, writeFileSync } from 'node:fs'; import { homedir } from 'node:os'; import { join } from 'node:path';
const place = process.env.NEXUS_SIGNING || join(homedir(), '.nexus-signing'), at = join(place, 'releases.pem'), [what, file, second] = process.argv.slice(2), stop = (t) => { console.error(t); process.exit(1); };
const option = (n) => { const i = process.argv.indexOf('--' + n); return i > 0 ? process.argv[i + 1] : undefined; }, key = () => (existsSync(at) ? createPrivateKey(readFileSync(at)) : stop('There is no key yet: node Cloud/release.mjs key'));
const half = (k) => createPublicKey(k).export({ format: 'jwk' }).x.replace(/-/g, '+').replace(/_/g, '/') + '=', hash = async (f) => { const h = createHash('sha256'); for await (const d of createReadStream(f)) h.update(d); return h.digest('hex'); };
if (what === 'key') {
  if (existsSync(at)) stop(`There is a key already. Its public half: ${half(key())}`);
  mkdirSync(place, { recursive: true, mode: 0o700 }); writeFileSync(at, generateKeyPairSync('ed25519').privateKey.export({ type: 'pkcs8', format: 'pem' }), { mode: 0o600, flag: 'wx' });
  console.log(`Made ${at}. Keep a copy somewhere safe: without it no installed Nexus can be updated again.\nPublic half: ${half(key())}`);
} else if (what === 'sign') {
  if (!file || !existsSync(file)) stop('Which file?'); const [product, channel, version, build, url, needs, notes] = ['product', 'channel', 'version', 'build', 'url', 'needs', 'notes'].map(option);
  if (!['desk', 'windows', 'android'].includes(product) || !['beta', 'stable'].includes(channel) || !/^\d+(\.\d+){1,3}$/.test(version || '') || !(+build > 0) || !/^https:\/\//.test(url || '')) stop('It needs --product, --channel, --version, --build and an https --url.');
  const m = { format: 'nexus-release', product, channel, version, build: +build, url, sha256: await hash(file), size: statSync(file).size, ...(needs ? { needs } : {}), ...(notes ? { notes: readFileSync(notes, 'utf8').split('\n').map((l) => l.trim()).filter(Boolean).slice(0, 20) } : {}) };
  const manifest = JSON.stringify(m), k = key(); writeFileSync(file + '.release.json', JSON.stringify({ manifest, signature: sign(null, Buffer.from(manifest), k).toString('base64') }, null, 1) + '\n'); console.log(`${file}.release.json: ${product} ${version} (${build}), ${channel}, ${m.size} bytes, ${m.sha256}`);
} else if (what === 'check') {
  const r = JSON.parse(readFileSync(second, 'utf8')), m = JSON.parse(r.manifest); if (!verify(null, Buffer.from(r.manifest), createPublicKey(key()), Buffer.from(r.signature, 'base64'))) stop('The signature is not this key’s.');
  if (statSync(file).size !== m.size || (await hash(file)) !== m.sha256) stop('The file is not the one that was signed.'); console.log('The signature and the file are right.');
} else stop('key, sign or check: see the first lines of this file.');
