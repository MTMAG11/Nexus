// The native apps' shared core with the real service on this computer: accounts, feedback, themes and schools as Swift asks for them, then the extension and
// NexusCore through one account: a browser makes something, the Swift side takes it and answers, the browser has the answer.
// node Cloud/test/apps.mjs   (needs Swift and the built tests of Shared/; part of NexusDesk/scripts/test.sh, not of npm test)
import assert from 'node:assert/strict'; import { mkdtempSync, writeFileSync, rmSync } from 'node:fs'; import { tmpdir } from 'node:os'; import { join } from 'node:path'; import { fileURLToPath } from 'node:url'; import { spawn } from 'node:child_process'; import { start } from '../local.mjs'; import { browser } from './browser.mjs';
const swift = (names, env) => new Promise((done) => {
  const p = spawn('swift', ['test', '--skip-build', '--filter', `/(${names.join('|')})(\\(\\))?$`], { cwd: fileURLToPath(new URL('../../Shared', import.meta.url)), env: { ...process.env, ...env } }); let t = ''; for (const o of [p.stdout, p.stderr]) o.on('data', (d) => (t += d));
  p.on('close', (c) => { const ok = c === 0 && names.every((n) => new RegExp(`${n}\\]' passed`).test(t)); if (!ok) console.log(t.slice(-4000)); else console.log(names.length + ' passed: ' + names.join(', ')); done(ok); });
});
const s = await start({ port: 8797 }), base = 'http://localhost:8797', dir = mkdtempSync(join(tmpdir(), 'nexus-cross-')), f = join(dir, 'link');
try {
  assert.ok(await swift(['testThroughTheService', 'testWhatALostDeviceCannotDo', 'testTheWholeWay', 'testAnAccountOnTwoDevices', 'testFeedbackAndWhatOthersMade', 'testPublishingWithoutAnAccount'], { NEXUS_SERVICE: base }));
  const b = await browser({ base, set: { 'nx:settings': { agreement: { terms: 99, at: 1 }, themeId: 'red-fuji' } } }); assert.ok((await b.tell('nxAccount', { action: 'make' })).ok); await b.op('setTask', { id: 'tlongago', patch: { title: 'From the browser', date: '2027-01-12' } }); await b.op('toggleComplete', { id: '55555', done: true }); assert.ok((await b.tell('nxAccount', { action: 'now' })).ok); writeFileSync(f, (await b.tell('nxAccount', { action: 'link' })).text);
  assert.ok(await swift(['testWithABrowserOnTheOtherSide'], { NEXUS_CROSS: f }));
  const r = await b.tell('nxAccount', { action: 'now' }); assert.ok(r.ok, r.error); assert.deepEqual(r.devices.map((d) => d.name), ['Mac']); const t = Object.values((await b.data()).tasks); assert.deepEqual(t.map((x) => [x.title, x.date, !!x.doneAt]).sort(), [['From the Mac', '2027-02-03', false], ['From the browser', '2027-01-12', true]]); console.log('The browser and the Mac agree.');
} finally { await s.stop(); rmSync(dir, { recursive: true }); } process.exit(0);
