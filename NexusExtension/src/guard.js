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
const FRAME_MESSAGES = new Set(['nxGrades', 'nxAdoptLegacy', 'nxClearCollected', 'nxOp', 'nxCal', 'nxCover', 'nxPicture', 'nxCoverArt', 'nxSnapshot', 'nxFacts', 'nxBackgroundArt', 'nxSweepImages', 'nxSettings', 'nxShare', 'openPage', 'nxRefresh', 'nxCancel', 'nxIndex', 'nxFeedback', 'nxCommunity', 'nxFrameHello']);
const PAGE_MESSAGES = new Set(['nxParts', 'scanned', 'signedOut', 'nxEnsure', 'nxRead', 'nxFrameOpen', 'nxOp', 'nxSettings', 'openPage']);
/** Of these, what a Schoology tab may ask for. The rest (what was sent, publishing) belongs to Nexus's own pages. */
const FRAME_ACTIONS = { nxFeedback: ['list', 'send', 'notices'], nxCommunity: ['find', 'report'] };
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
const VOUCH = 'nx:vouched', SILENT = 'nx:silent', KNOWN = 'nx:confirmed', DAY_HALF = 12 * 3600000;
const vouching = new Map();
/** Asks the school's own server who is signed in, and reads the answer where no page can touch it. */
async function askSchool(origin) {
  await offscreen();
  try { return (await chrome.runtime.sendMessage({ target: 'offscreen', type: 'whoami', origin })) || { ok: false, why: 'failed' }; }
  catch (_) { return { ok: false, why: 'failed' }; }
  finally { if (!gradesInFlight && !isRunning((await state()).sync)) await closeOffscreen(); }
}
const vouched = async (scope) => { const v = (await pageStore.get(VOUCH))[VOUCH]; return !!v && v.scope === scope && Date.now() - v.at < DAY_HALF && Date.now() >= v.at; };
const unvouch = () => pageStore.remove(VOUCH);
/** Accounts the school's server has named on this browser. A page that shows one of them may still save what is its own, also while another is open. */
async function known(scope) { const k = (await chrome.storage.local.get(KNOWN))[KNOWN] || {}; return Object.hasOwn(k, scope); }
/**
 * Called before a page's word about its account is used. The answer: 'yes' (the server says the same), 'no' (it names somebody else, or nobody),
 * 'silent' (its own page names no one), 'unsure' (it could not be asked).
 */
function vouch(sender, userId) {
  const origin = schoolOrigin(schoolUrl(sender)), claim = origin && NexusScope.resolve({}, new URL(origin).host, userId);
  if (!claim || !claim.scope) return Promise.resolve('unsure');
  if (vouching.has(claim.scope)) return vouching.get(claim.scope);
  const run = (async () => {
    await ready;
    if (!(await mayRead())) return 'unsure';
    if (await vouched(claim.scope)) return 'yes';
    const r = await askSchool(origin);
    if (r.ok && r.userId === String(userId)) {
      const k = (await chrome.storage.local.get(KNOWN))[KNOWN] || {}, now = Date.now();
      await chrome.storage.local.set({ [KNOWN]: Object.fromEntries([...Object.entries(k).filter(([s]) => s !== claim.scope).slice(-19), [claim.scope, now]]) });
      await pageStore.set({ [VOUCH]: { scope: claim.scope, at: now } });
      return 'yes';
    }
    if ((r.ok && r.userId) || r.why === 'login') {
      // Somebody else is signed in, or nobody: what was confirmed earlier is not true any more.
      const now = r.userId ? `${claim.host}|${r.userId}` : '', held = await nx.getScope();
      if (held && held.split('|')[0] === claim.host && held !== now) await lockAccount();
      return 'no';
    }
    if (r.ok) { await pageStore.set({ [SILENT]: claim.host }); return 'silent'; }
    return 'unsure';
  })().finally(() => vouching.delete(claim.scope));
  vouching.set(claim.scope, run);
  return run;
}
/** Whether a page's account may become, or stay, the one that is open here. */
async function believed(claim, previous, isLocked) {
  if (await vouched(claim)) return true;
  const named = Object.keys((await chrome.storage.local.get(KNOWN))[KNOWN] || {}), host = claim.split('|')[0];
  if ((await pageStore.get(SILENT))[SILENT] === host && !named.some((k) => k.split('|')[0] === host)) return true;      // a school whose own pages never say: there is nobody better to ask
  if (isLocked) return false;                                   // after a sign-out only the server's word opens it again
  return previous === claim;                                    // the one that was confirmed before; asked for again when the server can be reached
}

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
    tickets.set(id, { at: now, tab: sender.tab.id, kind, host, userId: /^\d{1,12}$/.test(String(userId || '')) ? String(userId) : null });
    return { ok: true, id };
  },
  async nxFrameHello({ id }, sender) {
    const t = tickets.get(String(id)); tickets.delete(String(id));
    if (!t || t.tab !== sender.tab.id || Date.now() - t.at > 60000) return { ok: false };
    const all = (await pageStore.get(FRAMES))[FRAMES] || {};
    await pageStore.set({ [FRAMES]: Object.fromEntries([...Object.entries(all).slice(-59), [frameId(sender), { tab: t.tab, kind: t.kind, host: t.host, userId: t.userId }]]) });
    return { ok: true, tab: t.tab, kind: t.kind, host: t.host, userId: t.userId };
  },
  /** What the page's script may know, and only about the account its page shows: names, dates and marks. No note, history, key or picture of another's. */
  async nxRead({ keys, userId }, sender) {
    const list = (Array.isArray(keys) ? keys : []).filter((k) => typeof k === 'string').slice(0, 80), who = await scopeFor(userId, sender), open = await currentScope(), mine = !!who.scope && who.scope === open;
    const K = NexusStore.KEYS, out = {}, want = (k) => list.includes(k), PLAIN = ['nx:gradesState', 'nx:locked', K.settings], OPEN = ['items', 'courses', 'lastSync', 'lastScan', 'origin', 'needsLogin', 'sync'];
    const got = await chrome.storage.local.get([...PLAIN, K.scope, 'nx:idHosts', ...(mine ? OPEN : [])].filter(want));
    for (const k of [...PLAIN, ...OPEN]) if (got[k] !== undefined) out[k] = got[k];
    if (!mine) delete out['nx:gradesState'];
    if (out.sync) out.sync = { running: !!out.sync.running, progress: out.sync.progress };
    if (got[K.scope]) out[K.scope] = mine ? open : 'another|account';
    if (got['nx:idHosts'] && who.host && got['nx:idHosts'][who.host]) out['nx:idHosts'] = { [who.host]: true };
    if (!mine) return { ok: true, values: out };
    if (want(K.data(open))) out[K.data(open)] = forPage(await nx.getData(open));
    // Schoology's own grade report says which work is graded or missing: on a course's pages, an assignment's and its own. No other page has a use for it.
    if (want(K.grades(open)) && /^\/(course\/|assignment\/|grades\/grades)/.test(pathOf(sender))) { const r = (await chrome.storage.local.get(K.grades(open)))[K.grades(open)]; if (r) out[K.grades(open)] = { ...r, earlier: [] }; }
    const pictures = list.filter((k) => k.startsWith(K.assetPrefix(open))); if (pictures.length) Object.assign(out, await chrome.storage.local.get(pictures));
    return { ok: true, values: out };
  },
} });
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
