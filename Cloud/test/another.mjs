// A browser that wants to sync with what is in the stand-in's folder, for a test of an app that is asked ("Is this you?"). It waits until there are devices,
// shows its number and ends once it is in. usage: node Cloud/test/another.mjs [stand-in]   (DriveFlowTests with `-e another 1`)
import { browser } from './browser.mjs';
const b = await browser({ google: process.argv[2] || 'http://127.0.0.1:8899', base: '' }), ring = (action, m) => b.tell('nxRing', { action, ...m }), nap = (n) => new Promise((d) => setTimeout(d, n));
const end = Date.now() + 180_000; while (!(await ring('google')).there && Date.now() < end) await nap(1000);
await ring('join'); let said = '';
while (Date.now() < end) {
  const r = await ring('look'), n = r.numbers && r.numbers[0]; if (r.joined) { console.log('joined'); process.exit(0); }
  if (n && n.digits !== said) { said = n.digits; console.log('shows', said, 'with', n.with); await ring('agree', { text: said }); }
  if (r.step === 'refused' || r.step === 'over') { console.log(r.step); process.exit(1); } await nap(1000);
}
console.log('nobody answered'); process.exit(1);
