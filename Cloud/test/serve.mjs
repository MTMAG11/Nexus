// The service with an empty database on port 8787, for NexusExtension/tests/e2e/service.py. Reads a word a line: `approve` lets everything through that waits for review.
import { start } from '../local.mjs'; import { createInterface } from 'node:readline';
const s = await start({ port: 8787, api: { SITE_ORIGINS: 'chrome-extension://dnbacdgjknkfkiokddeebkfkaeeblbdd' } }); console.log('ready');
for await (const line of createInterface({ input: process.stdin })) {
  if (line === 'approve') { await s.db.batch([s.db.prepare("UPDATE revisions SET status = 'approved' WHERE status = 'waiting'"), s.db.prepare('UPDATE items SET live = latest')]); console.log('approved'); }
  else if (line === 'feedback') console.log(JSON.stringify((await s.db.prepare('SELECT kind, product, text, about, platform, contact FROM feedback').all()).results)); else if (line === 'stored') { const r = await s.db.prepare("SELECT group_concat(name) n FROM sqlite_master").first(); console.log(JSON.stringify(r)); } else break;
}
await s.stop(); process.exit(0);
