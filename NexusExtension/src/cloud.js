// The worker's side of the Nexus service: the optional account and the rounds with the student's other devices, feedback, and what others
// published. Part of the background worker; nothing here runs, and nothing is asked of the service, before the student uses one of them.
const CLOUD = 'nx:cloud', ACCOUNT = NexusAccount.KEY, area = chrome.storage.local;
/** Never in storage a page's script could be given (core/vault.js). */
const heldAccount = async () => (await NexusVault.get(ACCOUNT, area)) || null, keepAccount = (a) => (a ? NexusVault.set(ACCOUNT, a) : NexusVault.remove(ACCOUNT));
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
function leaveQuietly(a) { if (a) NexusAccount.drop(a, a.device).catch(() => {}); }

async function stopSync() {
  await keepAccount(null); await area.remove(CLOUD); await cloudAlarm(false);
  for (const key of Object.keys(await area.get(null))) if (key.startsWith('nx:data:')) await nx.mutateData(key.slice(8), (d) => { delete d.shared.account; if (!d.shared.linked) d.shared = NexusSync.empty(); }, { quiet: true }).catch(() => {});
}
/** The grades this browser gives the others, only while the student shares them. The time on them moves only when they do. */
async function gradesFor(a, scope, data, was) {
  if (!a.grades) return was && was.shared !== false ? { shared: false, at: Math.max(Date.now(), was.at + 1) } : was || null;
  const held = heldOfficials((await area.get('nx:deskFacts'))['nx:deskFacts']), snapshot = NexusGradeShare.build(data, Date.now(), held && held.scope === scope ? held.map : {}), digest = NexusGradeShare.digest(snapshot);
  if (was && was.shared && was.digest === digest) return was; const at = Math.max(Date.now(), was ? was.at + 1 : 0); return { shared: true, at, digest, snapshot: { ...snapshot, at } };
}
/** Looks after this browser's own key, one at a time and in the same queue as the rounds: changed once a week, and settled if a change of the account's keys was cut off. */
async function tended() {
  let a = await heldAccount(); if (!a) return a;
  if (a.next) { const was = a.master; a = await NexusAccount.settle(a); await keepAccount(a); if (a.master !== was) for (const s of a.scopes || []) await NexusAccount.vault(a, accountOf(s)).catch(() => {}); }
  if (NexusAccount.old(a)) { try { a = await NexusAccount.turn(a); await keepAccount(a); } catch (e) { if (e.status && e.status !== 429 && e.status < 500) throw e; } }
  return a;
}
async function oneRound() {
  await ready; let a = await heldAccount(); if (!a) { await cloudAlarm(false); return { ok: false, off: true }; } await cloudAlarm(true);
  const scope = await currentScope(), all = (await area.get(CLOUD))[CLOUD] || {}, note = (v) => area.set({ [CLOUD]: { ...all, ...v } });
  if (!scope || !(a.scopes || []).includes(scope)) return { ok: false, why: scope ? 'other' : 'account' };
  const gen = await generation(), still = async () => gen === (await generation()) && scope === (await currentScope()) && (await heldAccount())?.device === a.device, host = accountOf(scope).host, replica = await nx.replica(), cal = calOf(scope), memory = (all.memory || {})[scope] || {}, first = !memory.said, how = { agree: false };
  try {
    a = await tended(); if (!a) return { ok: false, off: true };
    // Kept until the first round is through: one that broke off must not leave this browser's look apart for good.
    const was = all.share || (await nx.getSettings()).share;
    if (first) {
      if (!all.share) { all.share = was; await note({}); }
      // Until it is known what the other devices look like, this browser keeps its own look.
      await nx.setSettings((s) => ({ ...s, share: { ...s.share, theme: false, art: false } }), { quiet: true }); await nx.mutateData(scope, (d) => { d.shared.account = true; }, { quiet: true });
    }
    const { id, key } = await NexusSealed.space(NexusSealed.unb64(a.master), scope); let grades = memory.grades || null;
    const covers = async () => { const d = await nx.getData(scope), out = new Set(); for (const c of Object.values(d.courses)) for (const v of [c.cover, c.coverArt]) { const m = /^asset:([a-f0-9]{24})$/.exec(v || ''); if (m) out.add(m[1]); } for (const [k, e] of Object.entries(d.shared.values)) { const m = k.startsWith('crs:') && /^asset:([a-f0-9]{24})$/.exec(e.v); if (m) out.add(m[1]); } return [...out].slice(0, 40); };
    const r = await NexusDevices.round({ at: NexusDevices.place(a.base, a.token, id), scope, key, replica, name: a.name || deviceName().name, memory, still,
      async take(wires) {
        const of = (...k) => wires.filter((w) => k.some((x) => w.key.startsWith(x)));
        const mine = of('sgy:', 'crs:', 'tk:'); if (mine.length) await nx.mutateData(scope, (d) => { NexusSync.absorb(d, host, mine, how); }, { quiet: true });
        const days = of('ev:', 'tt:'); if (days.length) await cal.absorb(days, host, how); const look = of('app:', 'pre:'); if (look.length) await nx.absorbLook(look, how);
      },
      async values() {
        if (first) {
          for (const what of ['theme', 'art']) if (was[what] !== false) { const s = await nx.getSettings(), d = await nx.getData(scope), plain = what === 'theme' ? s.themeId === 'system' : !Object.values(d.courses).some((c) => c.cover); await nx.setShare(scope, what, true, plain ? 'take' : 'ask'); }
          await nx.mutateData(scope, (d) => { const v = d.shared.values; NexusSync.merge(v, [...NexusSync.enrolment(d, host, replica), ...NexusLookSync.enrolment(d, null, host, replica, Date.now())].filter((w) => !v[w.key + '|' + w.field])); NexusTaskSync.enrol(v, d.tasks, replica); }, { quiet: true });
          await nx.enrolLook(host, Date.now()); if (!(await cal.read()).shared.on) await cal.enrol(replica);
        }
        const d = await nx.getData(scope); grades = await gradesFor(a, scope, d, grades); return [...NexusSync.outgoing(d.shared), ...NexusSync.outgoing((await cal.read()).shared), ...NexusSync.outgoing(await nx.getLook())];
      },
      async extra() { const f = (await area.get('nx:deskFacts'))['nx:deskFacts'], out = {}; if (f && f.scope === scope && f.timeZone) out.zone = { id: f.timeZone }; if (grades) out.grades = { shared: grades.shared, at: grades.at, ...(grades.snapshot ? { snapshot: grades.snapshot } : {}) }; return out; },
      wanted: covers, have: async (x) => (await nx.getAssets(scope, [x]))[x], keep: (x, text) => nx.putAsset(scope, x, text) });
    if (r.stopped || !(await still())) return { ok: false, why: 'account' };
    const slim = grades && { shared: grades.shared, at: grades.at, digest: grades.digest, ...(grades.snapshot ? { snapshot: grades.snapshot } : {}) };
    await note({ state: r.report.newer ? 'newer' : r.report.full ? 'full' : 'ok', why: '', at: Date.now(), tries: 0, share: undefined, devices: r.report.devices.map((d) => ({ name: d.name, at: d.at })), memory: { ...all.memory, [scope]: { ...r.memory, grades: slim } } });
    return { ok: true, ...r.report };
  } catch (e) {
    if (e.code === 'signed-out') { await stopSync(); await area.set({ [CLOUD]: { state: 'removed', at: Date.now() } }); return { ok: false, removed: true, error: 'This browser was taken off the account on another device. What is here stays.' }; }
    const tries = (all.tries || 0) + 1; await note({ state: e.status ? 'attention' : 'offline', why: e.message, tries }); if (tries < 6) cloudSoon(Math.min(20, 2 ** tries) * 60000 / 2); return { ok: false, error: e.message };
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
        case 'status': { const s = (await area.get(CLOUD))[CLOUD] || {}, { memory, ...state } = s; return { ok: true, open: !!base, signedIn: !!a, scope: !!scope, here: !!a && (a.scopes || []).includes(scope), grades: !!a?.grades, state }; }
        case 'make': { if (a) return { ok: false, error: 'This browser is in an account already.' }; if (!base) return { ok: false, error: 'Accounts are not open yet.' }; const m = await NexusAccount.make(base, deviceName()); await keep(m.account); return { ok: true, code: m.code }; }
        case 'recover': case 'join': { if (a) return { ok: false, error: 'This browser is in an account already.' }; if (!base) return { ok: false, error: 'Accounts are not open yet.' }; await keep((action === 'join' ? await NexusAccount.join(text, deviceName(), base) : await NexusAccount.recover(base, text, deviceName())).account); return { ok: true }; }
      }
      if (!a) return { ok: false, error: 'This browser is not in an account.' };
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
ready.then(async () => { if (await heldAccount()) { await cloudAlarm(true); cloudSoon(8000); } }).catch(() => {});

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
  async nxCommunity({ action, what, query, base: kind, cursor, item, id, rev }) {
    const base = await NexusService.base(area); if (!base) return { ok: true, open: false, items: [], next: null }; const of = what === 'schedules' ? 'schedules' : 'themes';
    try {
      if (action === 'find') { const q = new URLSearchParams(); if (query) q.set('query', words(query, 60)); if (kind === 'light' || kind === 'dark') q.set('base', kind); if (cursor) q.set('cursor', words(cursor, 200)); const r = await NexusService.call(base, `/v1/${of}?${q}`); return { ok: true, open: true, items: Array.isArray(r.items) ? r.items.slice(0, 60) : [], next: r.next || null }; }
      if (action === 'report') { await NexusService.call(base, '/v1/reports', { method: 'POST', body: { id, rev, reason: item.reason, text: words(item.text, 500) } }); return { ok: true }; }
      const a = await heldAccount(); if (!a) return { ok: false, code: 'account', error: 'Publishing needs a Nexus account, so that you can change or withdraw it later. Make one under Settings, Devices.' };
      if (action === 'publish') { const r = await NexusAccount.call(a, `/v1/${of}${id ? '/' + words(id, 12) : ''}`, { method: id ? 'PUT' : 'POST', body: item }); return { ok: true, id: r.id, rev: r.rev }; }
      if (action === 'mine') { const r = await NexusAccount.call(a, '/v1/account/published'); return { ok: true, items: r.items || [] }; }
      if (action === 'withdraw') { await NexusAccount.call(a, `/v1/${of}/${words(id, 12)}`, { method: 'DELETE' }); return { ok: true }; }
    } catch (e) { return { ok: false, error: e.message, code: e.code }; }
    return { ok: false, error: 'Unknown request.' };
  },
});
