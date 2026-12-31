// The whole service on this computer, in the same runtime Cloudflare uses (workerd), with an empty database. For the tests and for `node dev.mjs`.
import { build } from 'esbuild'; import { Miniflare } from 'miniflare'; import { readFileSync, readdirSync } from 'node:fs'; import { fileURLToPath } from 'node:url';
const here = (p) => fileURLToPath(new URL(p, import.meta.url));
export async function bundle(entry) { const r = await build({ entryPoints: [here(entry)], bundle: true, format: 'esm', write: false, target: 'es2024', external: ['cloudflare:*', 'node:*'], conditions: ['workerd', 'worker', 'browser'], logLevel: 'silent', loader: { '.html': 'text' } }); return r.outputFiles[0].text; }
export const statements = () => readdirSync(here('migrations')).sort().flatMap((f) => { const out = []; let now = ''; for (const line of readFileSync(here('migrations/' + f), 'utf8').split('\n')) { if (!line.trim() || line.startsWith('--')) continue; now += line + '\n'; if (/;\s*(--.*)?$/.test(line) && !(/CREATE TRIGGER/.test(now) && !/END;/.test(now))) { out.push(now.trim()); now = ''; } } return out; });
/** Every part of the service is off in a new database. Here they are switched on, but for `closed`. */
export async function start({ closed = false, api = {}, admin = null, port = 0, persist, limits = false } = {}) {
  const texts = (o) => Object.fromEntries(Object.entries(o).filter(([, v]) => typeof v === 'string').map(([k, value]) => [k, { type: 'text', value }])), DB = { type: 'd1', id: 'nexus-local' };
  const worker = async (name, file, env, more = {}, dev = {}) => ({ config: { name, compatibilityDate: '2026-12-01', manifest: { mainModule: 'main.js', modules: { 'main.js': { type: 'esm', contents: await bundle(file) } } }, env: { DB, ...env }, ...more }, dev });
  const each = (n, limit) => ({ type: 'rate-limit', namespace: n, simple: { limit, period: 60 } });
  const workers = [await worker('api', 'src/api.js', { ACCOUNTS: { type: 'durable-object', worker: 'api', exportName: 'Account' }, QUICK: each('1', limits ? 60 : 1e6), FILES: each('2', 1e6), SOURCE: each('4', limits ? 1200 : 1e6), ...texts({ STAGE: 'local', SITE_ORIGINS: 'http://site.test', ...api }) }, { exports: { Account: { type: 'durable-object', storage: 'sqlite' } } })];
  if (admin) workers.push(await worker('admin', 'src/admin.js', { QUICK: each('3', limits ? 60 : 1e6), ...texts({ STAGE: 'local', ...admin }), API: { type: 'worker', worker: 'api' }, ASSETS: { type: 'assets' } }, { assets: { directory: here('admin/public'), runWorkerFirst: ['/api/*'], hasUserWorker: true } }, { unsafeDirectSockets: [{ host: '127.0.0.1', port: admin.port || 0 }] }));
  const mf = new Miniflare({ host: '127.0.0.1', port, workers, ...(persist ? { resourcePersistencePath: persist } : {}) }), url = String(await mf.ready).replace(/\/$/, '');
  const db = await mf.getD1Database('DB', 'api'); if (!(await db.prepare("SELECT 1 FROM sqlite_master WHERE name = 'flags'").first())) { await db.batch(statements().map((s) => db.prepare(s))); if (!closed) await db.prepare('UPDATE flags SET value = 1').run(); }
  const side = admin ? String(await mf.unsafeGetDirectURL('admin')).replace(/\/$/, '') : '';
  return { mf, db, url, fetch: (p, o) => mf.dispatchFetch('http://api.test' + p, o), side, admin: (p, o) => fetch(side + p, o), stop: () => mf.dispose() };
}
