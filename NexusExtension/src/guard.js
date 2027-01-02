// Where Nexus ends and the page begins. A Schoology page is not trusted: whatever runs in it may have been put there by somebody else. So
//  - what is private is shown in frames of the extension's own (src/app/frame.html), which the page can neither read nor press;
//  - the script that runs on the page cannot open this extension's storage. It asks here, and gets what it needs to draw for the account it shows;
//  - which account a page belongs to is not taken from the page alone: the school's server is asked, by the extension itself.
// Part of the background worker. docs/security.md in the repository says the rest.
const pageStore = chrome.storage.session || chrome.storage.local;
const OWN = chrome.runtime.getURL('');
const lockStorage = () => Promise.all(['local', 'session'].map((a) => chrome.storage[a]?.setAccessLevel?.({ accessLevel: 'TRUSTED_CONTEXTS' })?.catch?.(() => {})));
lockStorage();

/** Who is asking: `own` (a page of the extension's in a tab or window of its own), `frame` (one of ours inside a Schoology page), `page` (the script on it), or nobody. */
function whoAsks(sender) {
  const url = sender?.url || '';
  if (!sender?.tab) return !url || url.startsWith(OWN) ? 'own' : '';
  if (url.startsWith(OWN)) return !sender.frameId ? 'own' : 'frame';
  return NexusUtil.isSchoologyUrl(url || sender.tab.url || '') ? 'page' : '';
}
/** The address of the Schoology page a message comes from, for a frame that of the page around it. */
const schoolUrl = (sender) => (whoAsks(sender) === 'frame' ? sender.tab?.url || '' : sender?.url || sender?.tab?.url || '');

// ---------- what each may ask for
const FRAME_MESSAGES = new Set(['nxGrades', 'nxAdoptLegacy', 'nxClearCollected', 'nxOp', 'nxCal', 'nxCover', 'nxPicture', 'nxCoverArt', 'nxSnapshot', 'nxFacts', 'nxBackgroundArt', 'nxSweepImages', 'nxSettings', 'nxShare', 'openPage', 'nxRefresh', 'nxCancel', 'nxIndex', 'nxFeedback', 'nxCommunity', 'nxFrameHello', 'nxStand', 'nxKnock']);
const PAGE_MESSAGES = new Set(['nxParts', 'scanned', 'signedOut', 'nxEnsure', 'nxRead', 'nxFrameOpen', 'nxOp', 'nxSettings', 'openPage']);
/** Of these, what Nexus's frames in a Schoology tab may ask for. The rest (publishing) belongs to Nexus's own pages. */
const FRAME_ACTIONS = { nxFeedback: ['list', 'send', 'draft', 'keep', 'check', 'notices', 'takeBack', 'replies', 'read'], nxCommunity: ['shelf', 'find', 'report', 'used'] };
/** The small things on the page itself: ticks, stars, bookmarks. Notes, tasks, grades and the rest are changed in a frame. */
const PAGE_OPS = new Set(['toggleComplete', 'star', 'addBookmark', 'removeBookmark', 'addRecent']);
const PAGE_SETTINGS = new Set(['mode', 'grades', 'clashSeen']);
function mayAsk(message, sender) {
  const who = whoAsks(sender), type = message.type;
  if (who === 'own') return true;
  if (who === 'frame') return FRAME_MESSAGES.has(type) && (!FRAME_ACTIONS[type] || FRAME_ACTIONS[type].includes(message.action));
  if (who !== 'page' || !PAGE_MESSAGES.has(type)) return false;
  if (type === 'nxOp') return PAGE_OPS.has(message.name);
  if (type === 'nxSettings') return !message.reset && NexusUtil.isObject(message.patch) && Object.keys(message.patch).every((k) => PAGE_SETTINGS.has(k));
  return true;
}

// ---------- whose page is it
// Only the school's server says who is signed in, and what it said is believed for a few minutes. There is no other ground: not that an account was
// open here before, and not a page's own word, also at a school that does not answer or whose pages name nobody. Then nothing is shown, read or saved.
const SAID = 'nx:said', DIRECT = 'nx:direct', FRESH = 5 * 60000;
chrome.storage.local.remove('nx:confirmed')?.catch?.(() => {});      // the list of accounts named earlier: nothing goes by it any more
const asking = new Map(), failed = new Map(), stood = new WeakMap();
let turn = 0;      // rises whenever what was said may be over; an answer that was on its way then counts for nothing
const hostOf = (origin) => { try { return new URL(origin).host.toLowerCase(); } catch (_) { return ''; } };
const isId = (v) => /^\d{1,12}$/.test(String(v || ''));
/** What the school said a moment ago, or null. */
async function said(host, grace = 0) { const v = ((await pageStore.get(SAID))[SAID] || {})[host], age = v ? Date.now() - v.at : -1; return age >= 0 && age < FRESH + grace ? v.id : null; }
/** The student has left the school's pages in a tab, perhaps by signing out there: its last word is not enough any more. */
async function forget(host) { const all = (await pageStore.get(SAID))[SAID] || {}; if (all[host]) { delete all[host]; await pageStore.set({ [SAID]: all }); } }
async function unvouch() { turn++; await pageStore.remove(SAID); }
/** Asks the school's own server who is signed in, and reads the answer where no page can touch it: { id }, { none } when nobody is, or null when it cannot be told. */
function askSchool(origin, { keep = false } = {}) {
  if (asking.has(origin)) return asking.get(origin); let answered = true;      // only a school that was asked and said nothing usable is left alone for a moment
  const run = (async () => {
    const host = hostOf(origin); let r = null, mine = turn; if (!host || !(await mayRead())) return null;
    try { await offscreen(); r = await chrome.runtime.sendMessage({ target: 'offscreen', type: 'whoami', origin }); } catch (_) { /* no answer */ }
    finally { if (!gradesInFlight && !isRunning((await state()).sync)) await closeOffscreen(); }
    if (mine !== turn) return null; if (!r) { answered = false; return null; }
    const direct = (await chrome.storage.local.get(DIRECT))[DIRECT] || {}, held = await nx.getScope(), here = !!held && held.split('|')[0] === host;
    if (r.ok && isId(r.userId)) {
      if (here && held !== `${host}|${r.userId}`) { await lockAccount(); mine = turn; }      // somebody else is signed in
      if (r.direct && !direct[host]) await chrome.storage.local.set({ [DIRECT]: { ...Object.fromEntries(Object.entries(direct).slice(-19)), [host]: true } });
      if (mine !== turn) return null;
      const all = (await pageStore.get(SAID))[SAID] || {}, first = !(await said(host));
      await pageStore.set({ [SAID]: { ...Object.fromEntries(Object.entries(all).filter(([h]) => h !== host).slice(-9)), [host]: { id: String(r.userId), at: Date.now() } } });
      if (first) { telling.add('nx:idHosts'); clearTimeout(tellTimer); tellTimer = setTimeout(tellPages, 0); }
      return { id: String(r.userId) };
    }
    // "Nobody" is believed from a tab of the school's, or where this browser's own requests are known to carry the sign-in. Elsewhere it may only mean that they do not.
    if (r.why === 'login' && (r.tab || direct[host])) { if (here && !keep) await lockAccount(); return { none: true }; }
    answered = false; return null;
  })().catch(() => null).then((r) => { if (r) failed.delete(origin); else if (!answered) failed.set(origin, Date.now()); return r; }).finally(() => asking.delete(origin));
  asking.set(origin, run); return run;
}
/** 'yes': the school names this account. 'no': it names another, or nobody. 'unsure': it cannot be told. */
async function prove(origin, userId, options) {
  if (!origin || !isId(userId)) return 'unsure';
  if ((await said(hostOf(origin), options?.fresh ? 60000 - FRESH : 0)) === String(userId)) return 'yes';      // `fresh`: said within the last minute
  const joined = asking.has(origin); let r = await askSchool(origin, options);
  if (joined && r && r.id !== String(userId)) r = await askSchool(origin, options);      // that question may be from before the student changed
  if (r?.none && !options?.keep && (await nx.getScope())?.split('|')[0] === hostOf(origin)) await lockAccount();      // found out by a question of the background's, which closes nothing itself
  return !r ? 'unsure' : r.id === String(userId) ? 'yes' : 'no';
}
/** Before a run that reads for the open account: whether it is still the one that is signed in. */
async function proveOpen(options) { const scope = await currentScope(), origin = (await state()).origin || (scope ? `https://${scope.split('|')[0]}` : ''); return scope && hostOf(origin) === scope.split('|')[0] ? prove(origin, scope.split('|')[1], options) : 'unsure'; }

/** The school, account and address a message from a page or frame speaks for. A frame's are those it was opened for, whatever it says now. */
async function claimOf(sender, userId) {
  const who = whoAsks(sender); if (who !== 'page' && who !== 'frame') return null;
  const f = who === 'frame' ? await admitted(sender) : null, origin = schoolOrigin(schoolUrl(sender)), id = who === 'frame' ? f?.userId : userId;
  if (!origin || !isId(id) || (f && f.host !== hostOf(origin))) return null;
  return { origin, host: hostOf(origin), id: String(id), scope: `${hostOf(origin)}|${id}` };
}
/**
 * The account a page or frame may read and write: the one it speaks for, while the school's word for it holds. That it was let in before counts for nothing:
 * once the word is over the school is asked, and until it has answered nothing is read, shown or saved. What was being written waits in its page (src/ui/stand.js).
 */
async function standing(sender, userId, options) {
  const c = await claimOf(sender, userId); if (!c) return null;
  if (!options && Date.now() - (failed.get(c.origin) || 0) < 3000 && (await said(c.host)) !== c.id) return null;      // asked a moment ago, and there was no answer
  return (await prove(c.origin, c.id, options)) === 'yes' && (await said(c.host)) === c.id ? c.scope : null;
}
/** How long the school's word for this account still holds, in milliseconds. */
async function wordFor(scope) { const [host, id] = String(scope).split('|'), v = ((await pageStore.get(SAID))[SAID] || {})[host]; return v && v.id === id && (await said(host)) === id ? Math.max(0, FRESH - (Date.now() - v.at)) : 0; }
/** For an open page of Nexus's own: { scope, left } while its account is the one that is signed in, `gone` when it is not, and neither when that cannot be told. */
async function standFor(scope) {
  if (scope !== (await currentScope())) return { ok: true, scope: '', left: 0, gone: true };
  const [host, id] = scope.split('|'), origin = (await state()).origin, who = await prove(hostOf(origin) === host ? origin : 'https://' + host, id, { fresh: true }), same = scope === (await currentScope()), left = who === 'no' || !same ? 0 : await wordFor(scope);
  return { ok: true, scope: left ? scope : '', left, gone: who === 'no' || !same };
}
/** Found out before a message waits its turn, so that a slow school holds up nobody's note. */
async function takeStand(message, sender) {
  const who = whoAsks(sender);
  if (['startSync', 'nxRefresh', 'nxIndex'].includes(message.type) && (await proveOpen()) !== 'yes' && who === 'frame') { const origin = schoolOrigin(schoolUrl(sender)); if (origin) await askSchool(origin); }
  // One of Nexus's own pages says whose things it has on the screen. They have to be the ones that are open, and the school has to stand by it.
  if (who === 'own') { if (typeof message.as === 'string') { const r = await standFor(message.as); stood.set(sender, { scope: r.scope || null, turn }); } return; }
  if (!FREE.has(message.type)) { const scope = await standing(sender, message.userId); stood.set(sender, { scope, turn }); }
}
/** What a page or frame may ask without an account: nothing of these reads or changes what is a student's. */
const FREE = new Set(['nxSettings', 'openPage', 'signedOut', 'nxFeedback', 'nxCommunity', 'nxBackgroundArt', 'nxRefresh']);
/** Whether a message speaks for an account at all, so that without the school's word it is refused. */
const claims = (message, sender) => (whoAsks(sender) === 'frame' ? !FREE.has(message.type) : whoAsks(sender) === 'own' && typeof message.as === 'string');
const standOf = (sender) => { const s = stood.get(sender); return s && s.turn === turn ? s.scope : null; };
// The school is asked while its page is still loading, so that the answer is there when Nexus draws.
chrome.tabs?.onUpdated?.addListener((id, info, tab) => {
  if (info.status !== 'loading') return; const origin = schoolOrigin(tab?.url || info.url || ''); watchTab(id, origin).catch(() => {}); if (!origin) return;
  if (/^\/(login|logout|sso)\b/.test(new URL(tab?.url || info.url).pathname)) { turn++; forget(hostOf(origin)).catch(() => {}); return; }      // somebody is signing in or out: what was said before is over
  (async () => { const scope = await currentScope(); if (scope && scope.split('|')[0] === hostOf(origin) && (await said(hostOf(origin))) === null) await askSchool(origin); })().catch(() => {});
});

/** Which tabs show the school. One that goes elsewhere may have signed out on the way (many schools end that on another site), so the school is asked again. */
const TABS = 'nx:tabs'; let tabsTurn = Promise.resolve();
const watchTab = (id, origin, closed) => (tabsTurn = tabsTurn.catch(() => {}).then(async () => {
  const all = (await pageStore.get(TABS))[TABS] || {}, was = all[id]; if ((was || '') === (origin || '')) return;
  delete all[id]; await pageStore.set({ [TABS]: { ...Object.fromEntries(Object.entries(all).slice(-59)), ...(origin ? { [id]: origin } : {}) } });
  if (was && !closed && hostOf(was) !== hostOf(origin || '')) { await forget(hostOf(was)); if ((await currentScope())?.split('|')[0] === hostOf(was)) askSchool(was); }
}));
chrome.tabs?.onRemoved?.addListener((id) => { watchTab(id, '', true).catch(() => {}); });

// ---------- frames
const FRAMES = 'nx:frames', KINDS = new Set(['workspace', 'palette', 'note', 'welcome']), tickets = new Map();
const frameId = (sender) => sender.documentId || `${sender.tab.id}:${sender.frameId}`;
/** The frame a message comes from, as it was let in: its tab, school and account. */
async function admitted(sender) { return ((await pageStore.get(FRAMES))[FRAMES] || {})[frameId(sender)] || null; }
Object.assign(globalThis, { guardHandlers: {
  /** The page's script asks for a frame. The address it gets works once, in that tab, for a minute. */
  async nxFrameOpen({ kind, userId }, sender) {
    if (!KINDS.has(kind)) return { ok: false };
    const now = Date.now(); for (const [k, t] of tickets) if (now - t.at > 60000) tickets.delete(k);
    if (tickets.size > 60) return { ok: false };
    const id = Array.from(crypto.getRandomValues(new Uint8Array(18)), (b) => b.toString(16).padStart(2, '0')).join('');
    let host = ''; try { host = new URL(sender.url || sender.tab.url).host.toLowerCase(); } catch (_) { return { ok: false }; }
    // Not named by the school in time: the frame opens for nobody, says so, and is opened again once the answer is there.
    const agreed = await mayRead(), scope = agreed ? await inTime(standing(sender, userId)) : null;
    if (scope && scope !== (await currentScope())) await locked(() => trackScope(schoolOrigin(schoolUrl(sender)), scope.split('|')[1])).catch(() => {});
    tickets.set(id, { at: Date.now(), tab: sender.tab.id, kind, host, userId: scope ? scope.split('|')[1] : null });
    return { ok: true, id, known: !!scope, agreed };
  },
  async nxFrameHello({ id }, sender) {
    const t = tickets.get(String(id)); tickets.delete(String(id));
    if (!t || t.tab !== sender.tab.id || Date.now() - t.at > 60000) return { ok: false };
    const all = (await pageStore.get(FRAMES))[FRAMES] || {};
    await pageStore.set({ [FRAMES]: Object.fromEntries([...Object.entries(all).slice(-59), [frameId(sender), { tab: t.tab, kind: t.kind, host: t.host, userId: t.userId }]]) });
    const scope = t.userId ? `${t.host}|${t.userId}` : '';
    return { ok: true, tab: t.tab, kind: t.kind, host: t.host, userId: t.userId, scope, left: scope ? await wordFor(scope) : 0 };
  },
  /** An open frame asks whether it may stay open. */
  async nxStand(_message, sender) { const f = await admitted(sender); return f && f.userId ? standFor(`${f.host}|${f.userId}`) : { ok: true, scope: '', left: 0, gone: true }; },
  /** And one of the extension's own pages. `none`: no account was ever here, so there is nothing to hold back. Not under the lock: a slow school holds up nobody's note. */
  async nxWho() { const held = await nx.getScope(); return NexusScope.isVerified(held) ? standFor(held) : { ok: true, scope: '', none: true }; },
  /** What the page's script may know, and only about the account its page shows: names, dates and marks. No note, history, key or picture of another's. */
  async nxRead({ keys, userId }, sender) {
    const list = (Array.isArray(keys) ? keys : []).filter((k) => typeof k === 'string').slice(0, 80), open = await currentScope(), host = hostOf(schoolUrl(sender)), PRIVATE = (k) => k !== NexusStore.KEYS.settings && k !== 'nx:locked' && k !== 'nx:idHosts',
      mine = !!open && list.some(PRIVATE) && (await inTime(standing(sender, userId))) === open;
    const K = NexusStore.KEYS, out = {}, want = (k) => list.includes(k), PLAIN = ['nx:gradesState', 'nx:locked', K.settings], OPEN = ['items', 'courses', 'lastSync', 'lastScan', 'origin', 'needsLogin', 'sync'];
    const got = await chrome.storage.local.get([...PLAIN, K.scope, 'nx:idHosts', ...(mine ? OPEN : [])].filter(want));
    for (const k of [...PLAIN, ...OPEN]) if (got[k] !== undefined) out[k] = got[k];
    if (!mine) delete out['nx:gradesState'];
    if (out.sync) out.sync = { running: !!out.sync.running, progress: out.sync.progress };
    if (got[K.scope]) out[K.scope] = mine ? open : 'another|account';
    if (got['nx:idHosts'] && host && got['nx:idHosts'][host]) out['nx:idHosts'] = { [host]: true };
    const word = list.some(PRIVATE) ? { known: mine, left: mine ? await wordFor(open) : 0 } : {};
    if (!mine) return { ok: true, values: out, ...word };
    if (want(K.data(open))) out[K.data(open)] = forPage(await nx.getData(open));
    // Schoology's own grade report says which work is graded or missing: on a course's pages, an assignment's and its own. No other page has a use for it.
    if (want(K.grades(open)) && /^\/(course\/|assignment\/|grades\/grades)/.test(pathOf(sender))) { const r = (await chrome.storage.local.get(K.grades(open)))[K.grades(open)]; if (r) out[K.grades(open)] = { ...r, earlier: [] }; }
    const pictures = list.filter((k) => k.startsWith(K.assetPrefix(open))); if (pictures.length) Object.assign(out, await chrome.storage.local.get(pictures));
    return { ok: true, values: out, ...word };
  },
} });
/** A page waits so long for the school and no longer. The answer is told to it when it comes. */
const inTime = (work) => Promise.race([work, new Promise((done) => { setTimeout(() => done(null), 7000); })]);
const pathOf = (sender) => { try { return new URL(sender.url || sender.tab.url).pathname; } catch (_) { return ''; } };
/** An account's record without what only the student should see: that there is a note, not what it says; no history, tasks, scenarios or grades. */
function forPage(d) {
  const e = NexusStore.emptyData();
  return { ...e, courses: d.courses, art: d.art, completed: d.completed, starred: d.starred, bookmarks: d.bookmarks, recent: d.recent, reportLinks: d.reportLinks, gpaConfig: d.gpaConfig, gpaCourses: d.gpaCourses,
    notes: Object.fromEntries(Object.entries(d.notes).filter(([, n]) => n.text).map(([k, n]) => [k, { text: '\u2022', at: n.at }])) };
}

// The page's script is told that something it draws has changed, never what.
const TOLD = (k) => ['nx:settings', 'nx:locked', 'nx:scope', 'nx:idHosts', 'courses', 'items', 'sync', 'lastSync'].includes(k) || k.startsWith('nx:data:');
let tellTimer = null; const telling = new Set();
async function tellPages() {
  tellTimer = null; const keys = [...telling].map((k) => (k.startsWith('nx:data:') ? 'nx:data:' : k)); telling.clear();
  for (const tab of await chrome.tabs.query({ url: 'https://*.schoology.com/*' }).catch(() => [])) chrome.tabs.sendMessage(tab.id, { type: 'nxChanged', keys: [...new Set(keys)] }).catch(() => {});
}
chrome.storage.onChanged?.addListener((changes, area) => {
  if (area !== 'local') return; const keys = Object.keys(changes).filter(TOLD); if (!keys.length) return;
  for (const k of keys) telling.add(k);
  const now = keys.includes('nx:settings') || NexusUtil.accountMoved(changes); if (tellTimer && !now) return;
  clearTimeout(tellTimer); tellTimer = setTimeout(tellPages, now ? 0 : 250);
});
