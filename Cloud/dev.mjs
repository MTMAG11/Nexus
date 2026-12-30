// The service and the dashboard to try out, on this computer only: node dev.mjs. What is entered stays in Cloud/.data until that folder is deleted.
import { start } from './local.mjs'; import { fileURLToPath } from 'node:url';
const s = await start({ port: 8787, persist: fileURLToPath(new URL('.data', import.meta.url)), api: { SITE_ORIGINS: 'chrome-extension://dnbacdgjknkfkiokddeebkfkaeeblbdd http://localhost:8090 http://127.0.0.1:8090' }, admin: { port: 8788, ADMIN_BOOTSTRAP: 'only-on-this-computer', ADMIN_ORIGIN: 'http://localhost:8788', RP_ID: 'localhost' } });
console.log(`service    http://localhost:8787/v1/status\ndashboard  http://localhost:8788   (setup word on this computer: only-on-this-computer)`);
for (const x of ['SIGINT', 'SIGTERM']) process.on(x, async () => { await s.stop(); process.exit(0); });
