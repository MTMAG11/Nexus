// The website's files. While it is being built they stand behind a password, since even an address nobody was told is an address anybody can open.
import { same } from './lib.js';
export default { async fetch(request, env) {
  if (env.STAGE !== 'production') {
    const h = request.headers.get('authorization') || ''; let given = ''; if (h.startsWith('Basic ')) { try { given = atob(h.slice(6)).split(':').slice(1).join(':'); } catch { /* not one */ } }
    if (!env.DEV_KEY || !(await same(given, env.DEV_KEY))) return new Response('Not open yet.', { status: 401, headers: { 'www-authenticate': 'Basic realm="Nexus"', 'cache-control': 'no-store', 'x-robots-tag': 'noindex' } });
  }
  const r = await env.ASSETS.fetch(request); if (env.STAGE === 'production') return r; const h = new Headers(r.headers); h.set('x-robots-tag', 'noindex'); return new Response(r.body, { status: r.status, headers: h });
} };
