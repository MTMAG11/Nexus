// The worker's side of the Nexus service: the optional account and the rounds with the student's other devices, feedback, and what others
// published. Part of the background worker; nothing here runs, and nothing is asked of the service, before the student uses one of them.
const CLOUD = 'nx:cloud', ACCOUNT = NexusAccount.KEY, DRIVE = 'nx:ring', area = chrome.storage.local;
/** What the devices meet through: a Nexus account, or the student's own Google Drive (`drive`, core/ring.js). One of them, or neither. Never in storage a page's script could be given (core/vault.js). */
const heldDrive = async () => (await NexusVault.get(DRIVE)) || null, heldAccount = async () => { const a = (await NexusVault.get(ACCOUNT, area)) || null; if (a) return a; const d = await heldDrive(); return d && d.ring ? d : null; };
/** Google's pass and the keys have writers of their own (`drivePass`, `keepRing`), so that an older copy never goes over them. */
const keepAccount = async (a) => { if (!a) { await NexusVault.remove(ACCOUNT); return NexusVault.remove(DRIVE); } if (!a.drive) return NexusVault.set(ACCOUNT, a); const { token, ends, email, ring, ...rest } = a; return NexusVault.update(DRIVE, (v) => ({ ...v, ...rest })); };
const keepRing = (ring) => NexusVault.update(DRIVE, (v) => ({ ...v, ring }));
const deviceName = () => { const os = (navigator.userAgentData?.platform || '').replace('macOS', 'Mac') || 'this computer', b = navigator.userAgentData?.brands?.find((x) => /Edge|Brave|Opera/.test(x.brand)); return { name: `${b ? b.brand.replace('Microsoft ', '') : 'Chrome'} on ${os}`, kind: 'browser' }; };
let cloudQueue = Promise.resolve(), cloudTimer = null;
/** One round after another, beside the queue the rest of the worker uses: a slow connection holds up nobody's note. */
const cloudRound = () => (cloudQueue = cloudQueue.then(oneRound, oneRound).catch((e) => ({ ok: false, error: e.message })));
function cloudSoon(delay = 4000) { clearTimeout(cloudTimer); cloudTimer = setTimeout(async () => { if (await heldAccount()) cloudRound(); }, delay); }
/** Somebody is looking at Nexus: what another device did should be here in a moment, not at the next quarter of an hour. At most one look a minute, and none without an account. */
let glanced = 0;
async function cloudGlance(now = Date.now()) {
  if (now - glanced < 60000) return false; glanced = now; if (!(await heldAccount())) return false; const at = ((await area.get(CLOUD))[CLOUD] || {}).at || 0; if (now - at < 60000 && now >= at) return false; cloudSoon(300); return true;
}
async function cloudAlarm(on) { if (!on) return chrome.alarms?.clear('nexus-cloud'); if (!(await chrome.alarms?.get('nexus-cloud'))) chrome.alarms?.create('nexus-cloud', { periodInMinutes: 15 }); }
/** Tells the account this browser is gone. Never waited for: what is erased here is erased whether or not it answers. */
function leaveQuietly(a) { if (!a) return; if (!a.drive) { NexusAccount.drop(a, a.device).catch(() => {}); return; } driveAt({ token: a.token }).then((t) => NexusRing.leave(a.ring, t)).catch(() => {}); }

// ---------- the student's own Google Drive
let renewing = null, atDrive = null, moving = null, ringHost = NexusRing.keeper(), ringGuest = null;
/** A pass that is not `old`, asked for quietly when the one here has run out. */
async function drivePass(old, app) {
  const d = await heldDrive(); if (!d) throw new NexusDrive.Trouble('google'); if (d.token && d.token !== old && d.ends > Date.now() + 60000) return d.token;
  renewing = renewing || NexusDrive.signIn(app, { hint: d.email, quiet: true }).then(async (v) => { await NexusVault.update(DRIVE, (x) => (x ? { ...x, ...v } : x)); return v.token; }).finally(() => { renewing = null; }); return renewing;
}
/** The folder. One object for as long as the worker lives, so that what was read is not read again. `token`: this pass and no other, for the last word of a browser that is leaving. */
async function driveAt({ token } = {}) { const app = await NexusDrive.app(area); if (!app) throw new Error('Google Drive isn’t offered here.'); if (token) return NexusDrive.place(app, async (old) => { if (old) throw new NexusDrive.Trouble('google'); return token; }); return atDrive || (atDrive = NexusDrive.place(app, (old) => drivePass(old, app))); }
const ENDED = { removed: 'This browser was removed from your devices on another one. Everything in it stayed.', erased: 'Syncing was deleted for all your devices on another one. Everything in this browser stayed.' };
/** What another device changed that the student should know of wherever it was done. */
const toldOf = (l) => [...(l.gone && l.gone.length ? [`${l.gone.map((x) => x.name || 'A device').join(', ')} was removed on another device.`] : []), ...(l.recoded ? ['Your recovery code was changed on another device. The old one doesn’t work any more.'] : [])];
const heard = (all, { added = [], told = [] }) => { if (added.length) all.joined = [...(all.joined || []), ...added].slice(-10); if (told.length) all.told = [...(all.told || []), ...told].slice(-5); return added.length + told.length > 0; };
/** Looks at the ring before a round, and says what is in the way: { a, at, id, key } or { state, … }. */
async function driveReady(a, scope) {
  const t = await driveAt(), l = await NexusRing.look(a.ring, t, keepRing); if (l.standing !== 'fine') return { standing: l.standing, to: l.to };
  await keepRing(l.ring); await ringHost.look(t, l.names); await NexusRing.adding(l.ring, accountOf(scope), accountOf(scope).host, t); const { head, key } = await NexusRing.space(l.ring, scope); return { at: t.under(head), key, added: l.added.map((x) => ({ id: x.id, name: x.name })), told: toldOf(l) };
}

/** Sees whether a new device asks to be let in, while the student looks at Nexus. `null` when this browser does not share through Drive. Anything in the way is said by the next round instead. */
const ringNow = async (fresh) => { const d = await heldDrive(); if (!d || !d.ring) throw new Error('This browser isn’t syncing.'); if (!fresh) return d.ring; const l = await NexusRing.look(d.ring, await driveAt(), keepRing); if (l.standing !== 'fine') throw new Error('not now'); await keepRing(l.ring); return l.ring; };
async function ringTend() { await ready; const d = await heldDrive(); if (!d || !d.ring) return null; try { if (await ringHost.tend(ringNow, await driveAt())) cloudRound(); } catch (_) { /* the next look */ } const p = ringHost.prompt(); return { busy: ringHost.busy(), prompt: p && !p.yes ? { name: p.name, digits: p.digits } : null }; }

async function stopSync() {
  await keepAccount(null); ringHost = NexusRing.keeper(); ringGuest = null; moving = null; await area.remove(CLOUD); await cloudAlarm(false);
  for (const key of Object.keys(await area.get(null))) if (key.startsWith('nx:data:')) await nx.mutateData(key.slice(8), (d) => { delete d.shared.account; if (!d.shared.linked) d.shared = NexusSync.empty(); }, { quiet: true }).catch(() => {});
}
/** The grades this browser gives the others, only while the student shares them. The time on them moves only when they do. */
async function gradesFor(a, scope, data, was) {
  if (!a.grades) return was && was.shared !== false ? { shared: false, at: Math.max(Date.now(), was.at + 1) } : was || null;
  const since = was && was.shared ? was.since ?? was.at : Math.max(Date.now(), was ? was.at + 1 : 0);
  const held = heldOfficials((await area.get('nx:deskFacts'))['nx:deskFacts']), snapshot = NexusGradeShare.build(data, Date.now(), held && held.scope === scope ? held.map : {}), digest = NexusGradeShare.digest(snapshot);
  if (was && was.shared && was.digest === digest) return { ...was, since }; const at = Math.max(Date.now(), was ? was.at + 1 : 0); return { shared: true, at, since, digest, snapshot: { ...snapshot, at } };
}
/** Looks after this browser's own key, one at a time and in the same queue as the rounds: changed once a week, and settled if a change of the account's keys was cut off. */
async function tended() {
  let a = await heldAccount(); if (!a || a.drive) return a;
  if (a.next) { const was = a.master; a = await NexusAccount.settle(a); await keepAccount(a); if (a.master !== was) for (const s of a.scopes || []) await NexusAccount.vault(a, accountOf(s)).catch(() => {}); }
  if (NexusAccount.old(a)) { try { a = await NexusAccount.turn(a); await keepAccount(a); } catch (e) { if (e.status && e.status !== 429 && e.status < 500) throw e; } }
  return a;
}
async function oneRound() {
  await ready; let a = await heldAccount(); if (!a) { await cloudAlarm(false); return { ok: false, off: true }; } await cloudAlarm(true);
  const scope = await currentScope(), all = (await area.get(CLOUD))[CLOUD] || {}, note = (v) => area.set({ [CLOUD]: { ...all, ...v } });
  if (!scope || !(a.scopes || []).includes(scope)) return { ok: false, why: scope ? 'other' : 'account' };
  const gen = await generation(), still = async () => gen === (await generation()) && scope === (await currentScope()) && (a.drive ? (await heldAccount())?.ring?.id === a.ring.id : (await heldAccount())?.device === a.device), host = accountOf(scope).host, replica = await nx.replica(), cal = calOf(scope), memory = (all.memory || {})[scope] || {}, first = !memory.said, how = { agree: false };
  try {
    a = await tended(); if (!a) return { ok: false, off: true }; const d = a.drive ? await driveReady(a, scope) : null;
    if (d && d.standing) { if (ENDED[d.standing]) { await stopSync(); await area.set({ [CLOUD]: { state: d.standing, at: Date.now() } }); return { ok: false, removed: true, error: ENDED[d.standing] }; } await note({ state: d.standing, why: '', to: d.to || '' }); return { ok: false, why: d.standing }; }
    if (d && heard(all, d)) await note({});      // now, in case the rest of this round breaks off
    // Kept until the first round is through: one that broke off must not leave this browser's look apart for good.
    const was = all.share || (await nx.getSettings()).share;
    if (first) {
      if (!all.share) { all.share = was; await note({}); }
      // Until it is known what the other devices look like, this browser keeps its own look.
      await nx.setSettings((s) => ({ ...s, share: { ...s.share, theme: false, art: false } }), { quiet: true }); await nx.mutateData(scope, (d) => { d.shared.account = true; }, { quiet: true });
    }
    const { id, key } = d || await NexusSealed.space(NexusSealed.unb64(a.master), scope); let grades = memory.grades || null;
    const covers = async () => { const d = await nx.getData(scope), out = new Set(); for (const c of Object.values(d.courses)) for (const v of [c.cover, c.coverArt]) { const m = /^asset:([a-f0-9]{24})$/.exec(v || ''); if (m) out.add(m[1]); } for (const [k, e] of Object.entries(d.shared.values)) { const m = k.startsWith('crs:') && /^asset:([a-f0-9]{24})$/.exec(e.v); if (m) out.add(m[1]); } return [...out].slice(0, 40); };
    const r = await NexusDevices.round({ at: d ? d.at : NexusDevices.place(a.base, a.token, id), scope, key, replica, name: a.name || deviceName().name, memory, still,
      async take(wires, e) {
        if (e && (e.records || e.takenBack || (e.grades && e.grades.shared === false)) && (await nx.getSettings()).features.gradeHistory) {
          const news = { records: e.records, takenBack: { ...e.takenBack, ...(e.grades && e.grades.shared === false ? { [e.replica]: e.grades.at } : {}) }, replica, max: NexusGradebook.HISTORY_MAX };
          if (NexusGradeShare.receive({ ...(await nx.getData(scope)) }, news)) await nx.mutateData(scope, (d) => { NexusGradeShare.receive(d, news); }, { quiet: true });
        }
        const of = (...k) => wires.filter((w) => k.some((x) => w.key.startsWith(x)));
        const mine = of('sgy:', 'crs:', 'tk:', 'me:'); if (mine.length) await nx.mutateData(scope, (d) => { NexusSync.absorb(d, host, mine, how); }, { quiet: true });
        const days = of('ev:', 'tt:'); if (days.length) await cal.absorb(days, host, how); const look = of('app:', 'pre:'); if (look.length) await nx.absorbLook(look, how);
      },
      async values() {
        if (first) {
          for (const what of ['theme', 'art']) if (was[what] !== false) { const s = await nx.getSettings(), d = await nx.getData(scope), plain = what === 'theme' ? s.themeId === 'system' : !Object.values(d.courses).some((c) => c.cover); await nx.setShare(scope, what, true, plain ? 'take' : 'ask'); }
          await nx.mutateData(scope, (d) => { const v = d.shared.values; NexusSync.merge(v, [...NexusSync.enrolment(d, host, replica), ...NexusLookSync.enrolment(d, null, host, replica, Date.now())].filter((w) => !v[w.key + '|' + w.field])); NexusTaskSync.enrol(v, d.tasks, replica); NexusKeepSync.enrol(v, d, replica); }, { quiet: true });
          await nx.enrolLook(host, Date.now()); if (!(await cal.read()).shared.on) await cal.enrol(replica);
        }
        const d = await nx.getData(scope); grades = await gradesFor(a, scope, d, grades); return [...NexusSync.outgoing(d.shared), ...NexusSync.outgoing((await cal.read()).shared), ...NexusSync.outgoing(await nx.getLook())];
      },
      async extra() { const f = (await area.get('nx:deskFacts'))['nx:deskFacts'], out = {}; if (f && f.scope === scope && f.timeZone) out.zone = { id: f.timeZone };
        const d = await nx.getData(scope), kept = NexusGradeShare.records(d, replica, grades && grades.shared ? grades.since ?? grades.at : null); if (Object.keys(kept).length) out.records = kept; if (Object.keys(d.gradeBack || {}).length) out.takenBack = d.gradeBack;
        if (grades) out.grades = { shared: grades.shared, at: grades.at, ...(grades.snapshot ? { snapshot: grades.snapshot } : {}) }; return out; },
      wanted: covers, have: async (x) => (await nx.getAssets(scope, [x]))[x], keep: (x, text) => nx.putAsset(scope, x, text) });
    if (r.stopped || !(await still())) return { ok: false, why: 'account' };
    const slim = grades && { shared: grades.shared, at: grades.at, since: grades.since, digest: grades.digest, ...(grades.snapshot ? { snapshot: grades.snapshot } : {}) };
    await note({ state: r.report.newer ? 'newer' : r.report.full ? 'full' : 'ok', why: '', at: Date.now(), tries: 0, share: undefined, devices: r.report.devices.map((d) => ({ name: d.name, at: d.at })), memory: { ...all.memory, [scope]: { ...r.memory, grades: slim } } });
    return { ok: true, ...r.report };
  } catch (e) {
    if (e.code === 'signed-out') { await stopSync(); await area.set({ [CLOUD]: { state: 'removed', at: Date.now() } }); return { ok: false, removed: true, error: 'This browser was taken off the account on another device. What is here stays.' }; }
    const tries = (all.tries || 0) + 1, wait = !['google', 'school'].includes(e.code); await note({ state: e.status || !wait || e.code === 'full' ? 'attention' : 'offline', code: e.code || '', why: e.message, tries }); if (wait && tries < 6) cloudSoon(Math.min(20, 2 ** tries) * 60000 / 2); return { ok: false, error: e.message };
  }
}

const words = (v, n) => String(v ?? '').trim().slice(0, n);
Object.assign(handlers, {
  /** What of the service this browser can use now. Asks nothing. */
  async nxService({ base }) {
    if (base !== undefined) { const v = NexusService.usable(words(base, 300)); if (base && !v) return { ok: false, error: 'That is not an address that can be used. It starts with https://.' }; if (v) await area.set({ [NexusService.KEY]: v }); else await area.remove(NexusService.KEY); }
    return { ok: true, base: await NexusService.base(area), test: !!(await area.get(NexusService.KEY))[NexusService.KEY] };
  },
  async nxAccount({ action, text, id, on, code }) {
    await ready; const base = await NexusService.base(area), scope = await currentScope(); let a = await heldAccount();
    const keep = async (made) => { a = { ...made, name: deviceName().name, grades: false, scopes: scope ? [scope] : [] }; await keepAccount(a); await area.remove(CLOUD); if (scope) await NexusAccount.vault(a, accountOf(scope)).catch(() => {}); cloudRound(); };
    try {
      switch (action) {
        case 'status': { const s = (await area.get(CLOUD))[CLOUD] || {}, { memory, ...state } = s, d = await heldDrive(); return { ok: true, open: !!base, drive: !!(await NexusDrive.app(area)), kind: a ? (a.drive ? 'drive' : 'cloud') : '', google: d ? d.email || ' ' : '', signedIn: !!a, scope: !!scope, school: scope ? accountOf(scope).host.replace(/\.schoology\.com$/, '') : '', here: !!a && (a.scopes || []).includes(scope), grades: !!a?.grades, state }; }
        case 'make': { if (a) return { ok: false, error: 'This browser is in an account already.' }; if (!base) return { ok: false, error: 'Accounts are not open yet.' }; const m = await NexusAccount.make(base, deviceName()); await keep(m.account); return { ok: true, code: m.code }; }
        case 'recover': case 'join': { if (a) return { ok: false, error: 'This browser is in an account already.' }; if (!base) return { ok: false, error: 'Accounts are not open yet.' }; await keep((action === 'join' ? await NexusAccount.join(text, deviceName(), base) : await NexusAccount.recover(base, text, deviceName())).account); return { ok: true }; }
      }
      if (!a) return { ok: false, error: 'This browser is not in an account.' };
      if (a.drive) switch (action) {
        case 'now': return await cloudRound(); case 'here': if (scope && !a.scopes.includes(scope)) await keepAccount({ ...a, scopes: [...a.scopes, scope] }); return await cloudRound();
        case 'grades': await keepAccount({ ...a, grades: on === true }); return await cloudRound(); default: return { ok: false, error: 'Unknown request.' };
      }
      if (action !== 'now' && (a.next || NexusAccount.old(a))) { const later = cloudQueue.then(tended, tended); cloudQueue = later.catch(() => {}); a = await later; if (!a) return { ok: false, error: 'This browser is not in an account.' }; }
      if (code && action !== 'keys') await NexusAccount.prove(a, words(code, 200));
      switch (action) {
        case 'now': return await cloudRound();
        case 'here': if (scope && !a.scopes.includes(scope)) { a = { ...a, scopes: [...a.scopes, scope] }; await keepAccount(a); await NexusAccount.vault(a, accountOf(scope)); } return await cloudRound();
        case 'grades': await keepAccount({ ...a, grades: on === true }); return await cloudRound();
        case 'show': return { ok: true, ...(await NexusAccount.show(a)) };
        case 'link': return { ok: true, ...(await NexusAccount.link(a)) };
        case 'renew': return { ok: true, ...(await NexusAccount.renew(a)) };
        // The same as signing out every other device, and what they still know opens nothing that comes after.
        case 'keys': {
          if (!code) return { ok: false, code: 'prove', error: 'Enter your recovery code to do this.' };
          const work = cloudQueue.then(async () => { const n = await NexusAccount.rekey(a, words(code, 200), keepAccount); await keepAccount(n); const all = (await area.get(CLOUD))[CLOUD] || {}; await area.set({ [CLOUD]: { ...all, memory: Object.fromEntries(Object.entries(all.memory || {}).map(([k, m]) => [k, { said: 'other keys', grades: m.grades }])) } }); for (const s of n.scopes || []) await NexusAccount.vault(n, accountOf(s)).catch(() => {}); });
          cloudQueue = work.catch(() => {}); await work; return await cloudRound();
        }
        case 'drop': await NexusAccount.drop(a, words(id, 12)); return { ok: true };
        case 'rename': { const name = words(text, 40); await NexusAccount.rename(a, a.device, name); await keepAccount({ ...a, name }); cloudRound(); return { ok: true }; }
        case 'leave': await NexusAccount.drop(a, a.device); await stopSync(); return { ok: true };
        case 'erase': await NexusAccount.erase(a); await stopSync(); return { ok: true };
      }
    } catch (e) { if (e.code === 'signed-out') { await stopSync(); return { ok: false, removed: true, error: 'This browser was taken off the account on another device. What is here stays.' }; } return { ok: false, error: e.message, code: e.code }; }
    return { ok: false, error: 'Unknown request.' };
  },
});
/** One after the other with the rounds: both change what the devices know of each other. */
const ringWork = (work) => { const p = cloudQueue.then(work, work); cloudQueue = p.catch(() => {}); return p; };
Object.assign(handlers, {
  /** A Schoology page asks whether a new device is at the door. It gets its name and nothing else: the question itself is on Nexus's own pages. */
  async nxKnock() { const r = await ringTend().catch(() => null); return r ? { ok: true, busy: r.busy, name: r.prompt ? r.prompt.name : '' } : { ok: true, off: true }; },
  /** The student's devices through their own Google Drive: signing in to Google, the first device, letting others in, and taking them off. Only Nexus's own pages ask (guard.js). */
  async nxRing({ action, text, id, other }) {
    await ready; const who = deviceName(), me = { name: who.name, kind: who.kind }, scope = await currentScope(), out = { ok: true };
    const begin = async (ring) => { ringGuest = null; await NexusVault.update(DRIVE, (v) => ({ ...v, drive: true, ring, name: ring.name, grades: false, scopes: scope ? [scope] : [] })); await area.remove(CLOUD); cloudRound(); };
    try {
      if (action === 'tend') return { ...out, ...(await ringTend() || { off: true }) };
      if (action === 'google') {
        const app = await NexusDrive.app(area); if (!app) return { ok: false, error: 'Google Drive isn’t offered here.' }; if (await NexusVault.get(ACCOUNT, area)) return { ok: false, error: 'Leave your Nexus account on this browser first.' };
        const was = await heldDrive(), at = ((await area.get(CLOUD))[CLOUD] || {}), v = await NexusDrive.signIn(app, { hint: was && was.ring && !other ? (at.state === 'moved' && at.to) || was.email : '' }), email = await NexusDrive.place(app, async () => v.token).email();
        // Another Google account has another folder. Either the other devices are there already, or this browser may take them there; nothing changes before the student says so.
        moving = null;
        if (was && was.ring && was.email && email && was.email !== email) {
          const to = NexusDrive.place(app, async (old) => { if (old) throw new NexusDrive.Trouble('google'); return v.token; });
          if (!await NexusRing.isHere(was.ring, to)) { if (await NexusRing.isThere(to)) return { ok: false, error: `${email} already has other Nexus devices in it. To join them, stop syncing on this browser first and then sign in. Nothing in it gets lost.` }; moving = { v, email, to }; return { ...out, moveTo: email }; }
          await driveAt().then((t) => NexusRing.left(was.ring, t, email)).catch(() => {});      // in case the one that moved was broken off before it could say so
        }
        atDrive = null; await NexusVault.update(DRIVE, (x) => ({ ...x, drive: true, ...v, email: email || (x && x.email) || '' })); if (was && was.ring) { cloudRound(); return out; } return { ...out, there: await NexusRing.isThere(await driveAt()) };
      }
      const d = await heldDrive(); if (!d) return { ok: false, code: 'google', error: 'Sign in to Google first.' }; const t = await driveAt();
      const seen = async (r) => { if (r.ring) await begin(r.ring); return { ...out, step: r.step, numbers: r.numbers, joined: !!r.ring }; };
      if (!d.ring) switch (action) {
        case 'back': ringGuest && await ringGuest.stop(t); ringGuest = null; await NexusVault.remove(DRIVE); atDrive = null; return out;
        case 'there': return { ...out, there: await NexusRing.isThere(t) };
        case 'make': return await ringWork(async () => { if ((await heldDrive()).ring) return out; const m = await NexusRing.make(t, me); await begin(m.ring); return { ...out, code: m.code }; });
        case 'recover': return await ringWork(async () => { await begin(await NexusRing.recover(words(text, 200), t, me)); return out; });
        case 'clear': await NexusRing.clear(t); return out;
        // A question that is still open goes on: coming back to this page never asks the other devices twice.
        case 'join': if (ringGuest) { const r = await seen(await ringGuest.step(t)); if (r.joined || !['refused', 'over', 'elsewhere'].includes(r.step)) return r; }
          // Nothing of the student's here yet: then their yes on the other device is enough (DriveDevices.join).
          ringGuest = await NexusRing.newcomer(me, { empty: !scope && !Object.keys((await area.get('items')).items || {}).length }); return await seen(await ringGuest.step(t));
        case 'look': return ringGuest ? await seen(await ringGuest.step(t)) : { ...out, step: 'over', numbers: [] };
        case 'agree': ringGuest && ringGuest.agree(words(text, 9)); return out; case 'stop': ringGuest && await ringGuest.stop(t); ringGuest = null; return out;
        default: return { ok: false, error: 'This browser isn’t syncing yet.' };
      }
      const ring = async () => (await heldDrive()).ring, sure = async () => { const l = await NexusRing.look(await ring(), t, keepRing); if (l.standing === 'moved') throw new Error(`Your devices sync through ${l.to || 'another Google account'} now. Sign in to it here too.`); if (l.standing !== 'fine') throw new Error(ENDED[l.standing] || (l.standing === 'newer' ? NexusRing.NEWER : 'What your devices keep isn’t in Google Drive right now.')); await keepRing(l.ring); const all = (await area.get(CLOUD))[CLOUD] || {}; if (heard(all, { added: l.added.map((x) => ({ id: x.id, name: x.name })), told: toldOf(l) })) await area.set({ [CLOUD]: all }); return l; };
      switch (action) {
        case 'show': return await ringWork(async () => { const l = await sure(); return { ...out, code: l.ring.code || '', devices: await NexusRing.list(l.ring, t), schools: (await NexusRing.schools(l.ring, t)).length }; });
        case 'members': return { ...out, members: (await t.names()).filter((x) => x.startsWith('m-')).length };
        // A new device asks: its name and the digits it shows too (ringTend). The digits are sent back with the answer, so that it is about the question that was on the screen.
        case 'yes': { const p = ringHost.prompt(); if (!p || p.digits !== text) return { ok: false, error: 'That device isn’t asking anymore.' }; if (!await ringHost.yes(ringNow, t)) return { ok: false, error: 'That didn’t work. Press Try again on the other device.' }; await NexusRing.look(await ring(), t, keepRing).then((l) => keepRing(l.ring)).catch(() => {}); cloudRound(); return { ...out, name: p.name }; }
        case 'no': { const p = ringHost.prompt(); if (p && p.digits === text) await ringHost.no(t); return out; }
        case 'seen': { const all = (await area.get(CLOUD))[CLOUD] || {}; delete all.joined; delete all.told; await area.set({ [CLOUD]: all }); return out; }
        case 'remove': { const n = await ringWork(async () => { const l = await sure(); return NexusRing.removing(l.ring, [words(id, 12)], t, keepRing); }); return { ...(await cloudRound()), code: n.code || '' }; }
        // The student has the recovery code now, so it is kept nowhere any more.
        case 'kept': return await ringWork(async () => { const { code, ...r } = await ring(); if (code) await keepRing(r); return out; });
        case 'stay': moving = null; return out;
        // To the Google account just signed in to. Without the old one, what this browser has goes there and the others bring theirs.
        case 'move': { const all = await ringWork(async () => { const w = moving; if (!w) throw new Error('Sign in to the other Google account first.'); let n, whole = true; try { n = await NexusRing.move(await ring(), t, w.to, w.email, keepRing); } catch (e) { if (e.code === 'occupied') throw new Error(`${w.email} already has other Nexus devices in it.`); if (!['google', 'school'].includes(e.code)) throw e; whole = false; n = await NexusRing.move(await ring(), null, w.to, w.email, keepRing); } await NexusVault.update(DRIVE, (x) => ({ ...x, ...w.v, email: w.email, ring: n })); moving = null; atDrive = null; return whole; }); await cloudRound(); return { ...out, all }; }
        case 'code': return await ringWork(async () => { const n = await NexusRing.newCode((await sure()).ring, t, keepRing); await keepRing(n.ring); return { ...out, code: n.code }; });
        case 'rename': return await ringWork(async () => { const n = await NexusRing.rename((await sure()).ring, words(text, 40), t); await keepRing(n); await keepAccount({ ...(await heldDrive()), name: n.name }); return out; });
        case 'restore': await ringWork(async () => NexusRing.restore(await ring(), t)); return await cloudRound();
        case 'leave': return await ringWork(async () => { await NexusRing.leave(await ring(), t).catch(() => {}); await stopSync(); atDrive = null; return out; });
        case 'erase': return await ringWork(async () => { await NexusRing.erase(await ring(), t); await stopSync(); atDrive = null; return out; });
      }
    } catch (e) { return { ok: false, error: e.message, code: e.code }; }
    return { ok: false, error: 'Unknown request.' };
  },
});
// ---------- the student's Google Calendar, read only (core/googledays.js). Another sign-in than syncing, for the Schoology account that is open.
const DAYS = NexusGoogleDays; let daysTurn = 0, daysGoing = null, daysTried = 0; const daysRenewing = new Map();
function daysPlace(app, name) {
  return NexusDrive.place(app, async (old) => {
    const d = await NexusVault.get(name); if (!d) throw new NexusDrive.Trouble('google'); if (d.token && d.token !== old && d.ends > Date.now() + 60000) return d.token;
    if (!daysRenewing.has(name)) daysRenewing.set(name, NexusDrive.signIn(app, { hint: d.email, quiet: true, scopes: DAYS.SCOPES }).then(async (v) => { const at = await NexusVault.get(name); if (at) await NexusVault.set(name, { ...at, ...v }); return v.token; }).finally(() => daysRenewing.delete(name))); return daysRenewing.get(name);
  });
}
/** Asks Google when it is time again. `force`: now. */
async function daysRound(app, name, force) {
  if (!await NexusVault.get(name)) return; if (daysGoing && !force) return daysGoing; if (!force && Date.now() - daysTried < DAYS.PACE - 5000) return; daysTried = Date.now(); const mine = ++daysTurn;
  daysGoing = (async () => {
    const was = (await area.get(name))[name] || {};
    try { const now = await DAYS.read(daysPlace(app, name), was); if (mine !== daysTurn || !await NexusVault.get(name)) return; const same = JSON.stringify([was.sources, was.chosen, was.trouble, Object.values(was.books || {}).map((b) => b.events)]) === JSON.stringify([now.sources, now.chosen, now.trouble, Object.values(now.books).map((b) => b.events)]); if (!same || JSON.stringify(Object.values(was.books || {}).map((b) => b.token)) !== JSON.stringify(Object.values(now.books).map((b) => b.token))) await area.set({ [name]: now }); }
    catch (e) { if (mine !== daysTurn || !await NexusVault.get(name)) return; const trouble = ['google', 'school'].includes(e.code) ? e.code : 'busy'; if (was.trouble !== trouble) await area.set({ [name]: { ...was, trouble } }); }
  })().finally(() => { if (mine === daysTurn) daysGoing = null; }); return daysGoing;
}
Object.assign(handlers, {
  async nxDays({ action, id, on }) {
    await ready; const app = await NexusDrive.app(area), scope = await currentScope(), name = DAYS.KEY(scope); if (!DAYS.offered(app)) return { ok: true, offered: false };
    if (!scope && Object.keys(await idHosts()).length) return { ok: false, offered: true, error: 'Nexus can’t tell which Schoology account this is right now. Open Schoology and then come back.' };
    try {
      if (action === 'google') {
        const was = await NexusVault.get(name), kept = (await area.get(name))[name], v = await NexusDrive.signIn(app, { hint: (was && was.email) || '', scopes: DAYS.SCOPES, less: 'Nexus needs both boxes checked to show your calendars. It can’t change anything in them. Try again.' });
        const mine = ++daysTurn, place = NexusDrive.place(app, async (old) => { if (old) throw new NexusDrive.Trouble('google'); return v.token; }), fresh = await DAYS.read(place, null); if (mine !== daysTurn) return { ok: false, error: 'Try again.' };
        // The same Google account again keeps what was chosen; another one starts anew.
        const again = kept && kept.email === fresh.email && kept.chosen ? { ...fresh, chosen: kept.chosen.filter((x) => fresh.sources.some((s) => s.id === x)) } : fresh;
        await NexusVault.set(name, { ...v, email: fresh.email }); await area.set({ [name]: again }); if (again !== fresh) await daysRound(app, name, true);
      } else if (action === 'show') { const k = (await area.get(name))[name]; if (k && k.sources.some((s) => s.id === id)) { const chosen = k.chosen.filter((x) => x !== id); if (on) chosen.push(id); daysTurn++; daysGoing = null; await area.set({ [name]: { ...k, chosen, books: Object.fromEntries(Object.entries(k.books).filter(([x]) => chosen.includes(x))) } }); await daysRound(app, name, true); } }
      // Nexus's access is not ended at Google: with it would go the folder that Google Drive sync uses, for every device.
      else if (action === 'leave') { daysTurn++; daysGoing = null; await NexusVault.remove(name); await area.remove(name); }
      else if (action === 'look') await daysRound(app, name, false);
    } catch (e) { return { ok: false, offered: true, error: e.code === 'school' ? DAYS.SAY.school : e.code === 'closed' ? e.message : 'Google Calendar couldn’t be reached. Try again.' }; }
    const k = (await area.get(name))[name], d = await NexusVault.get(name); return { ok: true, offered: true, on: !!d && !!k, email: (d && d.email) || '', trouble: (k && k.trouble) || '', words: k && k.trouble ? DAYS.SAY[k.trouble] : '', calendars: d && k ? k.sources.map((s) => ({ ...s, on: k.chosen.includes(s.id) })) : [] };
  },
});
ready.then(async () => { if (await heldAccount()) { await cloudAlarm(true); cloudSoon(8000); } }).catch(() => {});

// ---------- the other way: schoolwork into a calendar Nexus makes in the student's Google account (core/calexport.js). A third sign-in, which reaches that calendar only.
const PUT = NexusCalExport; let putTurn = 0, putGoing = null, putTimer = null, putEnding = false; const putRenewing = new Map();
function putPlace(app, name) {
  return NexusDrive.place(app, async (old) => {
    const d = await NexusVault.get(name); if (!d) throw new NexusDrive.Trouble('google'); if (d.token && d.token !== old && d.ends > Date.now() + 60000) return d.token;
    if (!putRenewing.has(name)) putRenewing.set(name, NexusDrive.signIn(app, { hint: d.email, quiet: true, scopes: PUT.SCOPES }).then(async (v) => { const at = await NexusVault.get(name); if (at) await NexusVault.set(name, { ...at, ...v }); return v.token; }).finally(() => putRenewing.delete(name))); return putRenewing.get(name);
  });
}
const putZone = async () => (await nx.getSettings()).sync.timeZone || Intl.DateTimeFormat().resolvedOptions().timeZone;
/** What Nexus knows of the open account, as the calendar needs it. */
async function putFacts(scope) {
  const { courses, items } = await state(), data = await nx.getData(scope), zone = (await nx.getSettings()).sync.timeZone, now = Date.now(), gk = NexusStore.KEYS.grades(scope), saved = NexusReport.restore((await area.get(gk))[gk]), report = saved ? { saved: true, fetchedAt: saved.fetchedAt, earlier: saved.earlier, ...NexusReport.match(saved, { courses, items: Object.values(items || {}), links: data.reportLinks }) } : null;
  let clock = NexusAssignments.schoolClock(items || {}, zone); if (!clock.known) clock = NexusAssignments.schoolClock({}, await putZone());
  return { rows: NexusAssignments.rows(items || {}, courses || [], data, now, zone, report), tasks: data.tasks, cal: await calOf(scope).read(), courses: NexusAssignments.courseList(courses || [], data.courses), clock, now };
}
async function putRound() {
  await ready; const scope = await currentScope(), app = await NexusDrive.app(area); if (!scope || !DAYS.offered(app)) return; const name = PUT.KEY(scope), held = (await area.get(name))[name]; if (!held || !held.calendar) { await chrome.alarms?.clear('nexus-put'); return; }
  if (!(await chrome.alarms?.get('nexus-put'))) chrome.alarms?.create('nexus-put', { periodInMinutes: 15 });
  if (putEnding) return; if (putGoing) { putSoon(3000); return putGoing; } const mine = ++putTurn, gen = await generation();
  putGoing = (async () => {
    for (let n = 0; n < 20; n++) {
      if (mine !== putTurn || gen !== (await generation()) || scope !== (await currentScope())) return; const k = (await area.get(name))[name]; if (!k || !k.calendar) return; let r;
      try { r = await PUT.visit(k, putPlace(app, name), await putFacts(scope), scope, () => mine === putTurn); } catch (e) { r = { failed: e, kept: k }; }
      if (!r || mine !== putTurn) return; const now = (await area.get(name))[name]; if (!now || !now.calendar) return; const code = r.failed ? (['google', 'school', 'gone'].includes(r.failed.code) ? r.failed.code : 'busy') : '';
      // What was chosen meanwhile counts, and is done in another visit.
      const other = JSON.stringify(now.settings) !== JSON.stringify(k.settings); await area.set({ [name]: { ...r.kept, settings: now.settings, ...(other ? { sure: true } : {}), trouble: code } }); if (code || !(r.more || other)) return;
    }
  })().finally(() => { if (mine === putTurn) putGoing = null; }); return putGoing;
}
function putSoon(delay = 8000) { clearTimeout(putTimer); putTimer = setTimeout(() => putRound().catch(() => {}), delay); }
chrome.storage.onChanged.addListener((c, where) => { if (where === 'local' && Object.keys(c).some((k) => k === 'items' || k === 'courses' || k.startsWith('nx:data:') || k.startsWith('nx:cal'))) putSoon(); });
Object.assign(handlers, {
  async nxPut({ action, id, on }) {
    await ready; const app = await NexusDrive.app(area), scope = await currentScope(); if (!DAYS.offered(app)) return { ok: true, offered: false }; if (!scope) return { ok: true, offered: true, off: true }; const name = PUT.KEY(scope), had = async () => (await area.get(name))[name] || PUT.fresh(), stop = async () => { putTurn++; await putGoing?.catch(() => {}); putGoing = null; },
      /* While it is taken out nothing may put it back, also not a change that was waiting. */ clear = async (k) => { putEnding = true; try { await PUT.clear(k, putPlace(app, name), scope, Date.now()); } finally { putEnding = false; } };
    try {
      if (action === 'google') {
        const was = await NexusVault.get(name), v = await NexusDrive.signIn(app, { hint: (was && was.email) || '', scopes: PUT.SCOPES, less: 'Google didn’t let Nexus make a calendar. Leave both boxes checked, and try again.' }), at = await PUT.calendar(NexusDrive.place(app, async (old) => { if (old) throw new NexusDrive.Trouble('google'); return v.token; }), await putZone());
        if (scope !== (await currentScope())) return { ok: false, offered: true, error: 'Try again.' }; await stop(); const k = await had();
        // Another Google account than before: what is in the old one goes while there is still a way to it.
        if (was && k.calendar && k.calendar !== at.id) await clear(k).catch(() => {}); await NexusVault.set(name, { ...v, email: at.email }); await area.set({ [name]: { ...(k.calendar && k.calendar !== at.id ? { ...PUT.fresh(), settings: k.settings } : k), calendar: at.id, sure: true, standing: 'fine', trouble: '' } }); await putRound();
      } else if (['kind', 'course', 'allDay'].includes(action)) {
        const k = await had(), s = { ...k.settings }, turn = (l, x, yes) => [...new Set(l.filter((y) => y !== x).concat(yes ? [x] : []))]; if (action === 'kind' && PUT.KINDS[id]) s.kinds = turn(s.kinds, id, on); if (action === 'course') s.without = turn(s.without, String(id), !on).slice(0, 500); if (action === 'allDay') s.allDay = !!on; await area.set({ [name]: { ...k, settings: s, sure: true } }); putSoon(600);
      } else if (action === 'take') { await stop(); const k = await had(); await area.set({ [name]: { ...k, taking: true, sure: true, book: { ...k.book, written: {}, out: [], turn: k.book.turn + 1 } } }); await putRound(); }
      // Access is not ended at Google: with it would go the folder that Google Drive sync uses, for every device.
      else if (action === 'leave') { await stop(); const k = await had(); if (on && k.calendar) { try { await clear(k); } catch (e) { if (e.code !== 'gone') return { ok: false, offered: true, error: 'Nexus couldn’t take everything out. Check your connection and try again.' }; } } await NexusVault.remove(name); await area.set({ [name]: { ...PUT.fresh(), settings: k.settings } }); await chrome.alarms?.clear('nexus-put'); }
    } catch (e) { return { ok: false, offered: true, error: e.code === 'school' ? PUT.SAY.school : e.code === 'closed' ? e.message : 'Google Calendar couldn’t be reached. Try again.' }; }
    const k = await had(), d = await NexusVault.get(name), { courses } = await state(), list = NexusAssignments.courseList(courses || [], (await nx.getData(scope)).courses).filter((c) => !c.hidden);
    return { ok: true, offered: true, on: !!(d && k.calendar), email: (d && d.email) || '', words: PUT.SAY[k.trouble] || PUT.SAY[k.standing] || '', again: k.trouble === 'google', standing: k.standing, out: k.standing === 'fine' ? k.book.out.length : 0, allDay: k.settings.allDay, kinds: Object.entries(PUT.KINDS).map(([x, label]) => ({ id: x, label, on: k.settings.kinds.includes(x) })), courses: list.map((c) => ({ id: String(c.id), title: c.name, on: !k.settings.without.includes(String(c.id)) })) };
  },
});
ready.then(() => putSoon(12000)).catch(() => {});

// ---------- feedback, and what others published. Neither needs an account; only publishing does.
const FEEDBACK = 'nx:feedback';
/** A message that was not sent yet, one for each account, for a month. Nothing of it leaves before Send. It is in no backup: once sent or emptied it is gone. */
const DRAFT = (scope) => 'nx:draft:' + scope, DRAFT_DAYS = 30;
/** The service deletes a report two years after it was sent. Until then its receipt is the only thing that can take it back, so none is dropped before. */
const REPORT_LIFE = 731 * 86400000;
/** Whose feedback a page means: its own account, if the school stands by it. '' where there never was one, null where it cannot be told. */
async function feedbackOf(as, sender) {
  const open = await currentScope(); if (whoAsks(sender) === 'own') return typeof as === 'string' ? standOf(sender) : open ? null : '';
  const f = await admitted(sender); if (!f || !f.userId) return null; const s = await standing(sender, f.userId); return s && s === open ? s : null;
}
/** What everybody is shown is the same for some minutes, so going back and forth in Studio asks once. */
const CREATOR = 'nx:creator', answers = new Map(); let resting = null;
/** What others made, as it was up to five minutes ago. When the service says it needs a rest, it is not asked again before that is over. */
async function seenLately(base, path) { const key = base + path, was = answers.get(key); if (was && Date.now() - was.at < 300000) return was.v; if (resting && Date.now() < resting.until) throw resting.e; let v; try { v = await NexusService.call(base, path); resting = null; } catch (e) { if (e.code === 'resting' || e.status === 429) resting = { e, until: Date.now() + Math.min(Math.max(e.wait || 60, 30), 3600) * 1000 }; throw e; } if (answers.size > 40) answers.delete(answers.keys().next().value); answers.set(key, { at: Date.now(), v }); return v; }
const draftOf = (v) => (v && typeof v === 'object' ? { kind: words(v.kind, 20), area: words(v.area, 20), text: words(v.text, 5000, true), contact: words(v.contact, 120), more: v.more === true, id: /^[a-f0-9]{32}$/.test(v.id) ? v.id : '', receipt: /^[A-Za-z0-9_-]{43}$/.test(v.receipt) ? v.receipt : '', same: words(v.same, 12000) } : null);
Object.assign(handlers, {
  /** Sends what the student wrote, and what they saw listed under it, nothing else. Sent twice (a lost answer), it is still one. */
  async nxFeedback({ action, item, id, as }, sender) {
    const base = await NexusService.feedback(area), all = async () => (await NexusVault.get(FEEDBACK, area)) || [], whose = await feedbackOf(as, sender), known = whose !== null, own = (x) => known && (x.scope || '') === whose;
    // Two students may share a browser: each sees only what was sent while their own account was the one here.
    // Every change starts from the list as it is at that moment, in one step, so that two at once lose nothing.
    const mine = async () => (await all()).filter(own), edit = (change) => NexusVault.update(FEEDBACK, (l) => change((l || []).filter((x) => !(Date.now() - x.at >= REPORT_LIFE))), area), draft = DRAFT(whose);
    // Nobody knows whose page this is: it can be sent, and nothing of it is kept where the next student might find it.
    if (action === 'draft' && !known) return { ok: true, draft: null }; if (action === 'keep' && !known) return { ok: true, kept: false };
    if (action === 'draft') { const v = (await area.get(draft))[draft]; if (v && !(Date.now() - v.at < DRAFT_DAYS * 86400000)) { await area.remove(draft); return { ok: true, draft: null }; } return { ok: true, draft: v ? draftOf(v.d) : null }; }
    if (action === 'keep') { const d = draftOf(item); if (d && (d.text.trim() || d.contact)) await area.set({ [draft]: { at: Date.now(), d } }); else await area.remove(draft); return { ok: true }; }
    if (action === 'list') return { ok: true, open: !!base, items: sender.tab && !(sender.url || '').startsWith(chrome.runtime.getURL('')) ? [] : (await mine()).map(({ receipt, scope, ...x }) => x) };
    // What the people who make Nexus want everybody to know. Asked only when the student asks what became of their feedback.
    if (action === 'notices') { try { const r = base ? await NexusService.call(base, '/v1/status') : {}; return { ok: true, items: (r.notices || []).filter((n) => !n.products.length || n.products.includes('extension')).map((n) => ({ title: words(n.title, 120), text: words(n.text, 600) })) }; } catch (_) { return { ok: true, items: [] }; } }
    if (!base) return { ok: false, error: 'You can’t send feedback from here yet.' };
    /** Asks the service how these stand, and notes it in the list as it is by then: something may have been sent meanwhile. */
    const look = async (some) => {
      const news = new Map(); let trouble = null;
      const open = some.filter((x) => x.status !== 'gone' && !(['done', 'declined'].includes(x.status) && x.reply)).sort((a, b) => (a.asked || 0) - (b.asked || 0));      // ten at a time, those that waited longest first
      for (const x of open.slice(0, 10)) { try { const r = await NexusService.call(base, '/v1/feedback/' + x.id, { headers: { authorization: 'Receipt ' + x.receipt } }); news.set(x.id, { status: words(r.status, 20), reply: words(r.reply, 2000), asked: Date.now() }); } catch (e) { if (e.status !== 404) { trouble = e; break; } news.set(x.id, { status: 'gone', asked: Date.now() }); } }
      if (news.size) await edit((l) => l.map((x) => (own(x) && news.has(x.id) ? { ...x, ...news.get(x.id) } : x))); if (trouble && action === 'check') throw trouble; return mine();
    };
    try {
      if (action === 'send') {
        // Only what the form has a place for, each cleaned once more: whatever else a page might hand over stays here.
        const v = item || {}, clean = (t, n) => NexusScrub.personal(NexusScrub.scrub(words(t, 5000))).slice(0, n), said = { id: v.id, receipt: v.receipt, kind: words(v.kind, 20), area: words(v.area, 20), text: clean(v.text, 5000), contact: words(v.contact, 120), platform: clean(v.platform, 60), error: clean(v.error, 300), about: Object.fromEntries(Object.entries(v.about || {}).slice(0, 10).map(([k, x]) => [k, clean(x, 60)])) };
        const r = await NexusService.call(base, '/v1/feedback', { method: 'POST', body: { ...said, product: 'extension', version: chrome.runtime.getManifest().version }, wait: 30000 });
        const loose = { ok: true, id: r.id, kept: false, code: `${r.id}.${r.receipt}` };      // not kept here, so the student gets the code that can take it back
        if (!known) return loose;
        try { await edit((l) => [{ scope: whose, id: r.id, receipt: r.receipt, kind: said.kind, text: words(said.text, 90), at: Date.now(), status: 'new', reply: '' }, ...l.filter((x) => x.id !== r.id)]); } catch (_) { return loose; }
        // Sent while no account was open, it stands in the list of no account, which nobody sees once one is: so the code goes along.
        await area.remove(draft); return { ok: true, id: r.id, ...(whose ? {} : { code: loose.code }) };
      }
      const one = (await mine()).find((x) => x.id === id);
      if (action === 'check') { const l = await look(await mine()); return { ok: true, items: l.map(({ receipt, scope, ...x }) => x) }; }
      // For Home: whether there is an answer the student has not seen. Only somebody who sent something and waits for an answer asks: every half minute at most while the report is less than three days old, later every quarter of an hour.
      if (action === 'replies') { const l = await look((await mine()).filter((x) => Date.now() - (x.asked || 0) > (Date.now() - x.at < 3 * 86400000 ? 30000 : 900000) && Date.now() - x.at < 180 * 86400000)); return { ok: true, items: l.filter((x) => x.reply && x.read !== x.reply).map(({ id, text, reply }) => ({ id, text, reply })) }; }
      if (action === 'read' && one) { await edit((l) => l.map((x) => (own(x) && x.id === id ? { ...x, read: x.reply } : x))); return { ok: true }; }
      if (action === 'takeBack' && one) { await NexusService.call(base, '/v1/feedback/' + id, { method: 'DELETE', headers: { authorization: 'Receipt ' + one.receipt } }).catch((e) => { if (e.status !== 404) throw e; }); await edit((l) => l.filter((x) => !(own(x) && x.id === id))); return { ok: true }; }
    } catch (e) { return { ok: false, error: e.message, code: e.code }; }
    return { ok: false, error: 'Unknown request.' };
  },
  /** Community: looking asks for nothing. Publishing makes a creator's pass, a number and a secret of this student's own, kept where the receipts of feedback are and in no backup. It has nothing to do with an account. */
  async nxCommunity({ action, what, query, tag, sort, base: kind, cursor, item, id, rev, as }, sender) {
    const base = await NexusService.base(area); if (!base) return { ok: true, open: false, items: [], next: null }; const of = what === 'schedules' ? 'schedules' : 'themes', list = (v, n) => (Array.isArray(v) ? v.slice(0, n) : []);
    try {
      if (action === 'shelf') { const r = await seenLately(base, '/v1/shelf'); return { ok: true, open: true, picked: list(r.picked, 12), new: list(r.new, 24), used: list(r.used, 12) }; }
      if (action === 'find') { const q = new URLSearchParams(); if (query) q.set('query', words(query, 60)); if (kind === 'light' || kind === 'dark') q.set('base', kind); if (/^[a-z]{3,12}$/.test(tag || '')) q.set('tag', tag); if (['new', 'used', 'name'].includes(sort)) q.set('sort', sort); if (cursor) q.set('cursor', words(cursor, 200)); const r = await seenLately(base, `/v1/${of}?${q}`); return { ok: true, open: true, items: list(r.items, 60), next: r.next || null }; }
      if (action === 'used') { await NexusService.call(base, '/v1/uses', { method: 'POST', body: { id: words(id, 12) } }); return { ok: true }; }
      if (action === 'report') { await NexusService.call(base, '/v1/reports', { method: 'POST', body: { id, rev, reason: item.reason, text: words(item.text, 500), contact: words(item.contact, 120) } }); return { ok: true }; }
      const scope = await feedbackOf(as, sender); if (scope === null) return { ok: false, error: 'Nexus isn’t sure who is signed in to Schoology right now. Reload this page and try again.' };
      const held = ((await NexusVault.get(CREATOR)) || []).find((x) => x.scope === scope), by = (p) => ({ authorization: `Creator ${p.id}.${p.secret}` }), code = (p) => `nxc1.${p.id}.${p.secret}`;
      const gone = () => NexusVault.update(CREATOR, (l) => (l || []).filter((x) => x.scope !== scope));
      if (action === 'me') { if (!held) return { ok: true, open: true, me: null }; try { return { ok: true, open: true, me: await NexusService.call(base, '/v1/creators/me', { headers: by(held) }), code: code(held) }; } catch (e) { if (e.status === 401) return { ok: true, open: true, me: null }; throw e; } }
      if (action === 'restore') {
        const m = /^\s*nxc1\.([a-f0-9]{24})\.([A-Za-z0-9_-]{43})\s*$/.exec(String(item || '')); if (!m) return { ok: false, error: 'That isn’t a creator code.' }; const p = { scope, id: m[1], secret: m[2] };
        const me = await NexusService.call(base, '/v1/creators/me', { headers: by(p) }); await NexusVault.update(CREATOR, (l) => [...(l || []).filter((x) => x.scope !== scope), p]); return { ok: true, me, code: code(p) };
      }
      if (action === 'publish') {
        // The pass is kept before it is told to the service: a lost answer then costs nothing, the same pass is simply sent again.
        let p = held; if (!p) { const hex = (n) => [...crypto.getRandomValues(new Uint8Array(n))].map((x) => x.toString(16).padStart(2, '0')).join(''), made = { scope, id: hex(12), secret: NexusSealed.b64(crypto.getRandomValues(new Uint8Array(32))) }; p = (await NexusVault.update(CREATOR, (l) => ((l || []).some((x) => x.scope === scope) ? l : [...(l || []), made]))).find((x) => x.scope === scope); }
        const name = words(item.name, 40), { name: _, ...entry } = item, me = await NexusService.call(base, '/v1/creators', { method: 'POST', headers: by(p), body: { name } });
        if (typeof item.name === 'string' && name !== (me.waiting || me.name)) await NexusService.call(base, '/v1/creators/me', { method: 'PATCH', headers: by(p), body: { name } });
        const r = await NexusService.call(base, `/v1/${of}${id ? '/' + words(id, 12) : ''}`, { method: id ? 'PUT' : 'POST', headers: by(p), body: entry }); return { ok: true, id: r.id, rev: r.rev };
      }
      if (!held) return { ok: false, error: 'You have not published anything from here.' };
      if (action === 'entry') return { ok: true, entry: await NexusService.call(base, '/v1/creators/me/' + words(id, 12), { headers: by(held) }) };
      if (action === 'name') return { ok: true, me: await NexusService.call(base, '/v1/creators/me', { method: 'PATCH', headers: by(held), body: { ...(typeof item.name === 'string' ? { name: words(item.name, 40) } : {}), ...(typeof item.quiet === 'boolean' ? { quiet: item.quiet } : {}) } }) };
      if (action === 'withdraw') { await NexusService.call(base, `/v1/${of}/${words(id, 12)}`, { method: 'DELETE', headers: by(held) }); return { ok: true }; }
      if (action === 'appeal') { await NexusService.call(base, `/v1/${of}/${words(id, 12)}/appeal`, { method: 'POST', headers: by(held), body: { text: words(item, 500, true) } }); return { ok: true }; }
      if (action === 'leave') { await NexusService.call(base, '/v1/creators/me', { method: 'DELETE', headers: { ...by(held), 'x-nexus-confirm': 'delete' } }).catch((e) => { if (e.status !== 401) throw e; }); await gone(); return { ok: true }; }
    } catch (e) { return { ok: false, error: e.message, code: e.code }; }
    return { ok: false, error: 'Unknown request.' };
  },
});
