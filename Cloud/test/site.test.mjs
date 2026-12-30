// The website before it opens: nobody without the password sees a file, and no search engine keeps one.
import test from 'node:test'; import assert from 'node:assert/strict'; import site from '../src/site.js';
const env = (more = {}) => ({ STAGE: 'dev', DEV_KEY: 'k'.repeat(32), ASSETS: { fetch: async () => new Response('page', { headers: { 'content-type': 'text/html' } }) }, ...more }), get = (e, auth) => site.fetch(new Request('https://site.test/', { headers: auth ? { authorization: auth } : {} }), e);
test('while it is being built the site asks for a password', async () => {
  for (const a of [undefined, 'Basic !!', 'Basic ' + btoa('nexus:wrong'), 'Bearer ' + 'k'.repeat(32)]) { const r = await get(env(), a); assert.equal(r.status, 401); assert.doesNotMatch(await r.text(), /page/); }
  const r = await get(env(), 'Basic ' + btoa('nexus:' + 'k'.repeat(32))); assert.equal(r.status, 200); assert.equal(r.headers.get('x-robots-tag'), 'noindex'); assert.equal((await get(env({ DEV_KEY: '' }), 'Basic ' + btoa('x:'))).status, 401);
});
test('once open it is simply there', async () => { const r = await get(env({ STAGE: 'production' })); assert.equal(await r.text(), 'page'); assert.equal(r.headers.get('x-robots-tag'), null); });
