// The service with an empty database on port 8787 and the dashboard on 8788, for NexusExtension/tests/e2e/service.py and feedback.py. Reads a word a line: `approve` lets everything through that waits for review.
import { start } from '../local.mjs'; import { createInterface } from 'node:readline'; import { decide, waiting } from '../src/moderation.js';
const CLOSED = process.argv.includes('--launch') ? 'accounts sync community publishing newcomers' : '';      // as the first public release has it
const s = await start({ port: 8787, api: { SITE_ORIGINS: 'chrome-extension://dnbacdgjknkfkiokddeebkfkaeeblbdd http://localhost:8091', CLOSED }, admin: { port: 8788, ADMIN_BOOTSTRAP: 'only-for-this-test-of-it', ADMIN_ORIGIN: 'http://localhost:8788', RP_ID: 'localhost', CLOSED } }); console.log('ready');
for await (const line of createInterface({ input: process.stdin })) {
  if (line === 'approve') { const env = { DB: s.shared }; for (const x of await waiting(env)) await decide(env, x.id, x.rev, { decision: 'approve', name: x.wants || undefined }); console.log('approved'); }
  else if (line.startsWith('switch ')) { const [, name, on] = line.split(' '); await s.db.prepare('UPDATE flags SET value = ? WHERE name = ?').bind(on === 'on' ? 1 : 0, name).run(); console.log('done'); }
  else if (line.startsWith('older ')) { await s.db.prepare('UPDATE feedback SET made = made - ?').bind(Number(line.slice(6)) * 864e5).run(); console.log('done'); }
  else if (line === 'feedback') console.log(JSON.stringify((await s.db.prepare('SELECT id, kind, product, version, area, error, text, about, platform, contact, lead, status FROM feedback ORDER BY made, rowid').all()).results)); else if (line === 'stored') { const r = await s.db.prepare("SELECT group_concat(name) n FROM sqlite_master").first(); console.log(JSON.stringify(r)); } else break;
}
await s.stop(); process.exit(0);
