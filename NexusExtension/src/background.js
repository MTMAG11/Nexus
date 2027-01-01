// The only writer of the collected list, and the only code that talks to the Mac app.
importScripts('shared.js', 'core/util.js', 'core/atrest.js', 'core/grades.js', 'core/art-themes.js', 'core/live.js', 'core/worlds.js', 'core/themes.js', 'core/settings.js', 'core/images.js', 'core/art-list.js', 'core/media.js', 'core/gradebook.js', 'core/report.js', 'core/whatif.js', 'core/insights.js', 'core/schedule.js', 'core/sync.js', 'core/timetable.js', 'core/events.js', 'core/calsync.js', 'core/looksync.js', 'core/tasksync.js', 'core/keepsync.js', 'core/sealed.js', 'core/service.js', 'core/scrub.js', 'core/devices.js', 'core/account.js', 'core/ring.js', 'core/drive.js', 'core/googledays.js', 'core/calexport.js', 'core/gradeshare.js', 'core/calstore.js', 'core/store.js', 'core/scope.js', 'core/assignments.js', 'core/ops.js', 'core/backup.js', 'core/vault.js', 'guard.js');
const SHARED_OPS = new Set(['toggleComplete', 'clearCompleted', 'star', 'clearStarred', 'setCourse', 'reorderCourses', 'setTask', 'clearTasks', 'takeBack', 'setNote', 'clearNotes', 'addBookmark', 'removeBookmark', 'setBookmarkLabel', 'clearBookmarks', 'setGpaCourses']);
const HOST = 'com.nexusdesk.bridge';
let queue = Promise.resolve();

/** Serialises storage updates so two tabs can't overwrite each other. */
const locked = (work) => (queue = queue.then(work, work));

const MAPS = ['items', 'sent', 'pending', 'failed', 'unread'];
const KEYS = [...MAPS, 'courses', 'origin', 'lastScan', 'lastSync', 'sync', 'settings', 'needsLogin', 'autoSend', 'nx:index', 'autoAt'];

const state = async () => ({
  items: {}, sent: {}, pending: {}, failed: {}, unread: {}, courses: [], settings: {},
  ...(await chrome.storage.local.get(KEYS)),
});

/**
 * Chrome gives an extension about 10 MB, and what counts is bytes, not records: one long description can
 * outweigh fifty short ones. The collected list may use this much; the rest is left for everything else.
 */
const BUDGET_BYTES = 6_000_000;
/** Kept free of anything that can be collected again: notes, history, settings and saved grades live here. */
const RESERVE_BYTES = 1_500_000;
const QUOTA_BYTES = () => chrome.storage.local.QUOTA_BYTES || 10_485_760;
/** What the collected list may use right now: the whole store is one quota, shared with pictures and your own data. */
async function cacheBudget() {
  try {
    const [total, mine] = await Promise.all([chrome.storage.local.getBytesInUse(null), chrome.storage.local.getBytesInUse(['items'])]);
    return Math.max(500_000, Math.min(BUDGET_BYTES, QUOTA_BYTES() - RESERVE_BYTES - (total - mine)));
  } catch (_) { return BUDGET_BYTES; }
}
/** Gives up collected pages (never anything you made) to make room. Returns how many were dropped. */
async function makeRoom(target) {
  const st = await state();
  const { dropped } = trimToBudget(st.items, st, target ?? Math.floor((await cacheBudget()) / 2));
  if (dropped.length) {
    await chrome.storage.local.set({ items: st.items, sent: st.sent, pending: st.pending, failed: st.failed, unread: st.unread, storageNote: { at: Date.now(), dropped: dropped.length } });
    // The record of what has been indexed no longer matches what is kept, and says so.
    const idx = (await chrome.storage.local.get('nx:index'))['nx:index'];
    if (idx) await chrome.storage.local.set({ 'nx:index': { ...idx, evicted: (idx.evicted || 0) + dropped.length } });
  }
  return dropped.length;
}
const isQuota = (error) => /quota/i.test(String(error?.message || error));
/** A write that hits the quota frees collected pages once and tries again; if it still fails, the caller says so. */
async function withRoom(write) {
  try { return await write(); }
  catch (error) {
    if (!isQuota(error)) throw error;
    if (await makeRoom()) return write();
    throw new Error('That didn’t save because the storage for this extension is full. Remove a course picture and try again.');
  }
}
const sizeOf = (value) => JSON.stringify(value).length;

/**
 * Frees room by forgetting what is easiest to collect again: assignments the app has already confirmed, oldest
 * first, then ones never sent. Anything waiting to be imported, or that failed and awaits a retry, is never
 * dropped for space, because nothing else holds it. Returns the ids dropped and whether it fits now.
 */
function trimToBudget(items, maps, budget = BUDGET_BYTES) {
  const sizes = new Map(Object.entries(items).map(([id, item]) => [id, id.length + sizeOf(item) + 4]));
  let total = [...sizes.values()].reduce((a, b) => a + b, 0);
  const dropped = [];
  if (total <= budget) return { dropped, fits: true, total };
  const { sent, pending, failed } = maps;
  const protectedId = (id) => !!pending[id] || !!failed[id];
  const order = (confirmed) => Object.keys(items).filter((id) => !protectedId(id) && !!sent[id] === confirmed)
    .sort((a, b) => items[a].seenAt - items[b].seenAt);
  for (const id of [...order(true), ...order(false)]) {
    if (total <= budget) break;
    total -= sizes.get(id);
    dropped.push(id);
    for (const map of Object.values(maps)) delete map[id];
    delete items[id];
  }
  return { dropped, fits: total <= budget, total };
}

/** Storage writes that cope with the quota: make room once and retry, and say so if that isn't enough. */
async function save(values) {
  try {
    await chrome.storage.local.set(values);
  } catch (error) {
    if (!/quota/i.test(String(error?.message || error))) throw error;
    // What was about to be written counts: the new work must be kept, and so must what is waiting.
    const now = { ...(await state()), ...values };
    const result = trimToBudget(now.items, now, Math.floor((await cacheBudget()) / 2));
    await chrome.storage.local.set({ ...values, items: now.items, sent: now.sent, unread: now.unread });
    await chrome.storage.local.set({ storageNote: { at: Date.now(), dropped: result.dropped.length } }).catch(() => {});
  }
}

async function remember(found, extra = {}) {
  const { items, sent, pending, failed, unread } = await state();
  const now = Date.now();
  found = found.map((item) => ({ ...item, schoologyId: NexusUtil.idFor(item) }));
  await recordGrades(items, found, now).catch(() => {});
  for (const item of found) {
    items[item.schoologyId] = NexusShared.mergeItem(items[item.schoologyId], item, now);
    // A folder listing alone doesn't mean the assignment's own page could be read.
    if (item.descriptionComplete || item.category || (!item.fromFolder && (item.due || item.description))) delete unread[item.schoologyId];
    if (item.unreadable) unread[item.schoologyId] = now;
  }
  const { dropped, fits } = trimToBudget(items, { sent, pending, failed, unread }, await cacheBudget());
  await save({ items, sent, pending, failed, unread, ...extra,
    storageNote: dropped.length || !fits ? { at: now, dropped: dropped.length, full: !fits } : null });
  if (found.some((i) => NexusUtil.space(i) === 'd')) await migrateIds().catch(() => {});
}

// The Nexus Desk link is an optional module: nothing talks to the Mac app unless it was switched on.
const nx = NexusStore.create(chrome.storage.local, { member: async () => !!(await heldAccount()) });
// One calendar store per key, so every change to one calendar queues behind the others (see core/calstore.js).
const calStores = new Map();
function calAt(key) {
  if (!calStores.has(key)) calStores.set(key, NexusCalStore.create(chrome.storage.local, { replica: () => nx.replica(), key }));
  return calStores.get(key);
}
/** A confirmed account's own calendar. */
const calOf = (scope) => calAt(NexusCalStore.keyFor(scope));
/** The calendar from before events belonged to an account. Never changed by an account; it only offers copies. */
const calLegacy = () => calAt(NexusCalStore.KEY);
/**
 * The calendar the caller may use: a confirmed account's, or the unclaimed one only while no Schoology account has ever
 * been confirmed here (a browser used for the calendar alone). Otherwise null: it is not clear whose it would be.
 */
async function calHere(userId, sender) {
  const who = await writeScope(userId, sender);
  if (who.scope) return { scope: who.scope, store: calOf(who.scope) };
  if (who.state === 'own' && !Object.keys(await idHosts()).length) return { scope: '', store: calLegacy() };
  return null;
}
// First in the queue: every later change waits its turn behind it. Code already in the queue must never queue again and
// wait, so it calls migrateIds directly.
const ready = locked(async () => { await nx.init(); await migrateIds(); }).catch(() => {});

/**
 * Brings records kept by earlier versions to the ids used now. Safe to run any number of times: moved records are no
 * longer found, and nothing is ever written over. The collected records move first; if this is cut short, the next run
 * moves the marks that still wait.
 */
async function migrateIds() {
  const { items, sent, pending, failed, unread } = await state();
  const moves = NexusUtil.identityMoves(items);
  if (moves.stored.length) {
    const maps = { items, sent, pending, failed, unread };
    for (const [from, to] of moves.stored) {
      for (const map of Object.values(maps)) if (from in map && !(to in map)) { map[to] = map[from]; delete map[from]; }
      if (items[to]) items[to] = { ...items[to], schoologyId: to };
    }
    await chrome.storage.local.set(maps);
  }
  const scope = await currentScope();
  if (!scope || !moves.marks.length) return;
  // Written only when something of yours actually moves.
  const probe = await nx.getData(scope), was = JSON.stringify(probe);
  if (JSON.stringify(NexusOps.apply(probe, 'adoptIds', { moves: moves.marks })) !== was) await nx.mutateData(scope, (d) => { NexusOps.apply(d, 'adoptIds', { moves: moves.marks }); }, { quiet: true });
}
const DESK_OFF = { ok: false, disabled: true, unavailable: true, error: 'The Nexus Desk link is switched off. Turn it on in Settings.' };

async function native(message) {
  await ready;
  if (!(await nx.getSettings()).features.desk) return DESK_OFF;
  // Schoology work is only handed over for an account that is confirmed right now.
  if (message.type !== 'ping' && !(await currentScope())) return { ok: false, unavailable: true, error: 'Nexus cannot confirm the signed-in Schoology account. Open Schoology, then try again.' };
  return nativeCall(message);
}

function nativeCall(message) {
  return new Promise((resolve) => {
    // nativeMessaging is an optional permission: until the student allows the link, this API does not exist at all.
    if (typeof chrome.runtime.sendNativeMessage !== 'function') { resolve({ ok: false, unavailable: true, error: 'The Nexus Desk link is not allowed yet. Turn it on in Settings, under Nexus Desk.' }); return; }
    try {
      chrome.runtime.sendNativeMessage(HOST, message, (response) => {
        if (chrome.runtime.lastError) resolve({ ok: false, unavailable: true, error: chrome.runtime.lastError.message });
        else resolve(response || { ok: false, error: 'Nexus Desk sent no reply.' });
      });
    } catch (error) { resolve({ ok: false, unavailable: true, error: String(error && error.message || error) }); }
  });
}

const context = (stored) => ({ courses: stored.courses, host: stored.origin ? new URL(stored.origin).host : undefined });

/** Whose work is being sent. Only over the direct connection, never in an export file. */
const accountOf = (scope) => { const [host, userId] = String(scope).split('|'); return { host, userId }; };
/** The school's time zone as the dashboard works it out, for this account only. */
async function zoneOf(scope) {
  const f = (await chrome.storage.local.get('nx:deskFacts'))['nx:deskFacts'];
  return f && f.scope === scope ? f.timeZone || '' : '';
}
const nativePayload = async (list, parserVersion, complete, warnings, stored) => {
  const scope = await currentScope();
  const out = NexusShared.payload(list, parserVersion, complete, warnings, context(stored));
  const zone = scope ? await zoneOf(scope) : '';
  return scope ? { ...out, account: accountOf(scope), ...(zone ? { schoolTimeZone: zone } : {}) } : out;
};

/**
 * Hands assignments to the app. They are "queued" until the app says what happened.
 * Callers hold the lock.
 */
async function deliver(ids, parserVersion, complete, warnings) {
  const stored = await state();
  const { items, pending, failed } = stored;
  // Something already on its way isn't sent twice.
  const chosen = ids.filter((id) => items[id] && !NexusShared.same(pending[id]?.fingerprint, items[id]));
  if (!chosen.length) return { ok: true, queued: 0 };
  let queued = 0, error = null, unavailable = false;
  for (const list of NexusShared.chunks(chosen.map((id) => items[id]))) {
    for (const item of list) {
      pending[item.schoologyId] = { batch: null, fingerprint: NexusShared.fingerprint(item), at: Date.now() };
      delete failed[item.schoologyId];
    }
    await chrome.storage.local.set({ pending, failed });
    const reply = await native({ type: 'import', payload: await nativePayload(list, parserVersion, complete, warnings, stored) });
    const problem = !reply.ok ? reply.error
      : !reply.batch ? 'This copy of Nexus Desk is too old to confirm imports. Install the current app.' : null;
    for (const item of list) {
      const id = item.schoologyId;
      if (problem) {
        failed[id] = { fingerprint: pending[id].fingerprint, error: problem };
        delete pending[id];
      } else {
        pending[id].batch = reply.batch;
      }
    }
    await chrome.storage.local.set({ pending, failed });
    if (problem) { error = problem; unavailable = !!reply.unavailable; } else queued += list.length;
  }
  return error ? { ok: false, error, unavailable, queued } : { ok: true, queued };
}

/** Asks the app what became of queued imports. Callers hold the lock. */
async function reconcile() {
  const { sent, pending, failed } = await state();
  const ids = Object.keys(pending);
  if (!ids.length) return;
  // Interrupted before the app answered: offer it for sending again.
  for (const id of ids) {
    if (!pending[id].batch && Date.now() - pending[id].at > 60000) {
      failed[id] = { fingerprint: pending[id].fingerprint, error: 'Sending was interrupted. Send it again.' };
      delete pending[id];
    }
  }
  const batches = [...new Set(Object.values(pending).map((p) => p.batch).filter(Boolean))];
  const reply = batches.length ? await native({ type: 'status', batches: batches.slice(0, 200) }) : null;
  if (reply?.ok) {
    for (const [id, entry] of Object.entries(pending)) {
      const receipt = reply.receipts?.[entry.batch];
      if (!receipt || receipt.status === 'queued') continue;
      if (receipt.status === 'imported' && !receipt.rejected?.includes(id)) {
        sent[id] = entry.fingerprint;
        delete failed[id];
      } else {
        failed[id] = {
          fingerprint: entry.fingerprint,
          error: receipt.status === 'unknown' ? 'Nexus Desk has no record of this import. Send it again.'
            : receipt.message || 'Nexus Desk could not import this.',
        };
      }
      delete pending[id];
    }
  }
  await chrome.storage.local.set({ sent, pending, failed });
}

/** What the app would make of everything collected: new, updated, synced or deleted, by id. */
async function preview() {
  const stored = await state();
  const list = Object.values(stored.items);
  const answers = {};
  const conflicted = new Set();
  let conflicts = 0, legacyApp = false;
  for (const part of NexusShared.chunks(list)) {
    const reply = await native({ type: 'preview', payload: await nativePayload(part, '1', true, [], stored) });
    if (!reply.ok) return { ok: false, error: reply.error, unavailable: reply.unavailable };
    part.forEach((item, i) => (answers[item.schoologyId] = reply.statuses[i]));
    // Batches are added up by assignment, so splitting a big list never changes the count. An older app
    // can only give one overall number, which is the best available then.
    if (reply.conflicted) reply.conflicted.forEach((id) => conflicted.add(id));
    else { legacyApp = true; conflicts = Math.max(conflicts, reply.conflicts || 0); }
  }
  return { ok: true, answers, conflicts: legacyApp ? conflicts : conflicted.size };
}

/** Opt-in: keeps what you approved up to date, and with autoImport sends new work too. */
async function autoSend() {
  const { items, sent, failed, pending, settings, autoSend: approved } = await state();
  if (!approved && !settings.autoImport) return;
  if (!(await nx.getSettings()).features.desk) return;
  let changed = Object.keys(settings.autoImport ? items : sent).filter((id) => {
    if (!items[id]) return false;
    // A version the app already refused waits for you rather than being retried on every page.
    return !NexusShared.same(sent[id], items[id]) && !NexusShared.same(failed[id]?.fingerprint, items[id]) && !NexusShared.same(pending[id]?.fingerprint, items[id]);
  });
  if (!changed.length) return;
  if (settings.autoImport) {
    // Don't send what the app already has or you deleted there.
    const known = await preview();
    if (known.ok) changed = changed.filter((id) => !['synced', 'deleted'].includes(known.answers[id]));
    if (!changed.length) return;
  }
  const result = await deliver(changed, 'auto', true, []);
  if (result.unavailable) {
    // The app couldn't be reached at all, so try again next time.
    const later = (await state()).failed;
    for (const id of changed) delete later[id];
    await chrome.storage.local.set({ failed: later });
  } else if (result.queued) {
    await chrome.storage.local.set({ lastAutoSend: { at: Date.now(), count: result.queued } });
  }
}

// ---- Done marks shared with Nexus Desk (docs/sync.md) ----
// Both sides send their whole set of values each round, so a lost, repeated or interrupted round needs no repair.

const SHARE_PAGE = 1500;
const shareStatus = async () => ((await chrome.storage.local.get('nx:deskSync'))['nx:deskSync']) || null;
const sharing = async (scope) => !!scope && (await nx.getSettings()).features.desk && (await nx.getData(scope)).shared.linked;

/**
 * One request after another until everything has gone and come back. Returns { ok, values, linked, unmatched } or the
 * app's refusal.
 */
async function exchange(scope, outgoing, extra, protocol = 1) {
  const replica = await nx.replica();
  const END = '￿';                    // sorts after every key: "send me nothing more"
  const got = [];
  let after, sent = 0, linked = false, unmatched = 0;
  do {
    const take = NexusSync.pageLength(outgoing, sent, 1500000, SHARE_PAGE);
    const reply = await native({ type: 'sync', protocol, account: accountOf(scope), replica, values: outgoing.slice(sent, sent + take), after, ...extra });
    if (!reply.ok) return reply;
    if (!Array.isArray(reply.values)) return { ok: false, error: 'Nexus Desk sent no values. Update the app.' };
    got.push(...reply.values);
    linked = !!reply.linked;
    unmatched = reply.unmatched || 0;
    sent += take;
    after = reply.next || (sent < outgoing.length ? END : undefined);
  } while (after || sent < outgoing.length);
  const host = accountOf(scope).host, now = Date.now();
  const stamped = (w) => NexusSync.isStamp(w && w.at) && w.at[0] <= now + NexusSync.MAX_FUTURE;
  return { ok: true, linked, unmatched, values: got.filter((w) => NexusSync.isValid(w, host, now) || (stamped(w) && (NexusCalSync.isValid(w, host) || NexusLookSync.isValid(w, host) || NexusTaskSync.isValid(w) || NexusKeepSync.isValid(w)))) };
}

let shareTimer = null;
/** The default scenes' pictures for the round in progress, so the picture exchange can send them too. */
let deskDefaultArt = {};
function shareSoon(delay = 1500) {
  cloudSoon();
  clearTimeout(shareTimer);
  shareTimer = setTimeout(() => locked(shareRound).catch(() => {}), delay);
}

/** Keeps a wake-up going exactly while there is a link to keep up to date. */
async function scheduleShare(on) {
  if (!on) return chrome.alarms?.clear('nexus-desk');
  if (!(await chrome.alarms?.get('nexus-desk'))) chrome.alarms?.create('nexus-desk', { periodInMinutes: 2 });
}

/** Callers hold the lock. */
async function shareRound({ again = true } = {}) {
  await ready;
  const scope = await currentScope();
  await withdrawGrades().catch(() => {});
  if (!(await sharing(scope))) { await scheduleShare(false); return { ok: false, off: true }; }
  await scheduleShare(true);
  const gen = await generation();
  const data = await nx.getData(scope);
  const host = accountOf(scope).host;
  // Events and schedules travel too when they are switched on and this copy of Nexus Desk understands them.
  const ping = await native({ type: 'ping' });
  const desk = ping.ok ? Math.min(NexusSync.PROTOCOL, ping.protocols?.sync || 1) : 1;
  const cal = calOf(scope);
  const calState = await cal.read();
  const withCalendar = calState.shared.on && desk >= 2;
  // Course looks, the active theme and presets need a Desk that speaks protocol 3; an older one is never sent them.
  const withLook = desk >= 3;
  const withTasks = desk >= 4, withKept = desk >= 5;
  const lookOf = (shared) => (withKept ? shared : { ...shared, values: Object.fromEntries(Object.entries(shared.values).filter(([k]) => (withLook || !k.startsWith('crs:')) && (withTasks || !k.startsWith('tk:')) && !k.startsWith('me:'))) });
  const lookState = withLook ? await nx.getLook() : null;
  const dataShared = lookOf(data.shared);
  const replica = await nx.replica();
  const defaults = withLook ? await deskDefaults(scope, data, replica) : { values: [], assets: {} };
  deskDefaultArt = defaults.assets;
  const out = NexusSync.outgoing(dataShared).concat(withCalendar ? NexusSync.outgoing(calState.shared) : [], lookState ? NexusSync.outgoing(lookState) : [], defaults.values);
  const reply = await exchange(scope, out, { link: !data.shared.confirmed, ...(withCalendar ? { calendar: true } : {}) }, withKept ? 5 : withTasks ? 4 : withLook ? 3 : withCalendar ? 2 : 1);
  // The account may have changed while the app was answering: nothing is then written anywhere.
  if (gen !== (await generation()) || scope !== (await currentScope())) return { ok: false, why: 'account' };
  const before = (await shareStatus()) || {};
  const kept = before.scope === scope ? before : { scope };
  if (!reply.ok) {
    if (reply.code === 'not-linked') {
      await nx.mutateData(scope, (d) => { d.shared = d.shared.account ? NexusSync.sanitize({ ...d.shared, linked: false, values: Object.fromEntries(Object.entries(d.shared.values).map(([k, e]) => [k, { v: e.v, at: e.at }])) }) : NexusSync.empty(); }, { quiet: true });
      await scheduleShare(false);
    }
    const waiting = NexusSync.pending(dataShared) + (withCalendar ? NexusSync.pending(calState.shared) : 0) + (lookState ? NexusSync.pending(lookState) : 0);
    await chrome.storage.local.set({ 'nx:deskSync': { ...kept, state: reply.unavailable ? 'waiting' : 'attention', why: reply.unavailable ? 'Nexus Desk could not be reached.' : reply.error, waiting } });
    return reply;
  }
  let overridden = [];
  const after = await nx.mutateData(scope, (d) => {
    if (!d.shared.linked) return;
    // Defaults (stamped 0) only ever fill an empty slot in Desk: coming back, they are not this side's choice.
    overridden = NexusSync.absorb(d, host, reply.values.filter((w) => w.key.startsWith('sgy:') || (withTasks && w.key.startsWith('tk:')) || (withKept && w.key.startsWith('me:')) || (withLook && NexusLookSync.kindOf(w.key) === 'course' && w.at[0] > 0)));
    if (withLook) Object.assign(d.art, NexusLookSync.usualFrom(reply.values.filter((w) => NexusMedia.isId('px-' + String(w.value).slice(7))), host, d, replica));
    if (reply.linked) d.shared.confirmed = true;
  }, { quiet: true });
  if (withCalendar) await cal.absorb(reply.values.filter((w) => ['event', 'schedule', 'colour'].includes(NexusCalSync.kindOf(w.key))), host);
  let lookWaiting = 0, presetsWaiting = 0;
  if (withLook) {
    const got = await nx.absorbLook(reply.values.filter((w) => ['look', 'preset'].includes(NexusLookSync.kindOf(w.key))));
    lookWaiting = NexusSync.pending(await nx.getLook());
    presetsWaiting = got.presetsWaiting || 0;
    overridden = overridden.concat(got.overridden);
  }
  const waiting = NexusSync.pending(lookOf(after.shared)) + (withCalendar ? NexusSync.pending((await cal.read()).shared) : 0) + lookWaiting;
  const log = overridden.filter((o) => o.field === 'done').map((o) => ({ id: NexusSync.idOf(o.key, host), done: o.kept === true, at: Date.now() })).filter((o) => o.id);
  await chrome.storage.local.set({ 'nx:deskSync': { scope, state: waiting || !reply.linked ? 'waiting' : 'ok', why: '', waiting, presetsWaiting, at: Date.now(), overridden: [...log, ...(kept.overridden || [])].slice(0, 20) } });
  let assets = { full: false, left: 0 };
  if (withLook && reply.linked) { try { assets = await assetRound(scope); } catch (_) { /* pictures are retried next round */ } }
  if (withLook && reply.linked) { try { await gradesRound(scope, data); } catch (_) { /* tried again next round */ } }
  if (assets.full) await chrome.storage.local.set({ 'nx:deskAssets': { full: true, at: Date.now() } });
  else await chrome.storage.local.remove('nx:deskAssets');
  // The app applies what was queued within a few seconds; one more look confirms it.
  if (again && (waiting || !reply.linked || assets.left)) setTimeout(() => locked(() => shareRound({ again: false })).catch(() => {}), 8000);
  return { ok: true, waiting, linked: reply.linked };
}

/**
 * Grades, only when the student has turned that on: one way, to the app on this computer. Turning it off asks the app to erase
 * what it holds. An unchanged snapshot is not sent again.
 */
const GRADES_SENT = 'nx:deskGradesSent', GRADES_CLEAR = 'nx:deskGradesClear';
/**
 * Withdrawing grades from Desk does not depend on an ordinary exchange. It runs whenever sharing might have ended (setting off, the
 * Desk link switched off or unlinked, settings reset, everything erased) and on a retry alarm while a request is undelivered. What was
 * sent for an account is turned into a durable request first, so closing Chrome or Desk, or a lost reply, never loses it.
 */
async function withdrawGrades() {
  await ready;
  const st = await chrome.storage.local.get([GRADES_SENT, GRADES_CLEAR]);
  const sent = st[GRADES_SENT];
  let queue = st[GRADES_CLEAR] || [];
  if (sent && sent.scope) {
    const s = await nx.getSettings();
    const linked = !!(await nx.getData(sent.scope)).shared.linked;
    if (NexusGradeShare.withdrawn({ consent: s.deskShare.grades, deskOn: s.features.desk, linked, sent })) {
      queue = NexusGradeShare.enqueue(queue, sent.scope, Date.now());
      await chrome.storage.local.set({ [GRADES_CLEAR]: queue });
      await chrome.storage.local.remove(GRADES_SENT);
      await dropOfficials();
    }
  }
  const left = [];
  for (const e of queue) {
    const r = await nativeCall({ type: 'grades', protocol: 3, action: 'clear', account: accountOf(e.scope) });
    if (!(r.ok || r.code === 'other-account')) left.push(e);
  }
  if (left.length) await chrome.storage.local.set({ [GRADES_CLEAR]: left }); else await chrome.storage.local.remove(GRADES_CLEAR);
  if (left.length) { if (!(await chrome.alarms?.get('nexus-grades'))) chrome.alarms?.create('nexus-grades', { periodInMinutes: 5 }); }
  else chrome.alarms?.clear('nexus-grades');
}
const withdrawSoon = () => locked(withdrawGrades).catch(() => {});

async function gradesRound(scope, data) {
  const on = (await nx.getSettings()).deskShare.grades === true;
  const KEY = GRADES_SENT, account = accountOf(scope);
  // A withdrawal still undelivered goes first: a new upload never overtakes it.
  if ((await chrome.storage.local.get(GRADES_CLEAR))[GRADES_CLEAR]) { await withdrawGrades(); if ((await chrome.storage.local.get(GRADES_CLEAR))[GRADES_CLEAR]) return; }
  const sent = (await chrome.storage.local.get(KEY))[KEY];
  const p = NexusGradeShare.plan({ on, sent, held: heldOfficials((await chrome.storage.local.get('nx:deskFacts'))['nx:deskFacts']), scope });
  if (p.dropOfficial) await dropOfficials();
  if (p.action !== 'put') return;
  const snap = NexusGradeShare.build(data, Date.now(), p.official);
  const d = NexusGradeShare.digest(snap);
  if (p.lastDigest === d) return;
  // Written before the request: if the reply is lost the grades may still have arrived, and withdrawing consent must then clear them.
  if (!sent || sent.scope !== scope) await chrome.storage.local.set({ [KEY]: { scope, digest: '', at: 0, maybe: true } });
  const r = await nativeCall({ type: 'grades', protocol: 3, action: 'put', account, grades: snap });
  if (r.ok) await chrome.storage.local.set({ [KEY]: { scope, digest: d, at: snap.at } });
}

const heldOfficials = (f) => (f && f.officials ? { scope: f.scope, map: f.officials } : null);
/** Grades are only kept here while sharing is on. */
async function dropOfficials() {
  const f = (await chrome.storage.local.get('nx:deskFacts'))['nx:deskFacts'];
  if (f && f.officials && Object.keys(f.officials).length) await chrome.storage.local.set({ 'nx:deskFacts': { ...f, officials: {} } });
}

const gifCache = new Map();
/** A packaged scene's animated picture, read from the extension's own files so it stays animated; '' when it cannot be had. */
async function sceneGif(name) {
  if (!/^[a-z0-9-]{1,40}$/.test(name)) return '';
  if (gifCache.has(name)) return gifCache.get(name);
  let url = '';
  try {
    const res = await fetch(chrome.runtime.getURL('src/media/pixel/' + name + '.gif'));
    const bytes = new Uint8Array(await res.arrayBuffer());
    let bin = ''; for (let i = 0; i < bytes.length; i += 0x8000) bin += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
    url = res.ok ? 'data:image/gif;base64,' + btoa(bin) : '';
    if (!NexusImages.checkDataUrl(url).ok) url = '';
  } catch (_) { url = ''; }
  gifCache.set(name, url);
  return url;
}

/**
 * The defaults Desk should show (see `NexusLookSync.defaultValues`) and the pictures they name. The one place both the live
 * exchange and the test snapshot take them from.
 */
async function deskDefaults(scope, data, replica) {
  const f = (await chrome.storage.local.get('nx:deskFacts'))['nx:deskFacts'];
  if (!f || f.scope !== scope || !f.defaults) return { values: [], assets: {} };
  const names = [...new Set(Object.values(f.defaults).map((d) => d.art).concat(Object.values(data.courses || {}).map((c) => (/^lib:px-/.test(c.cover || '') && !c.coverArt ? c.cover.slice(4) : ''))).filter(Boolean))];
  const artIds = {}, assets = {};
  for (const n of names) { const url = await sceneGif(n.slice(3)); if (url) { const id = await NexusImages.assetId(url); artIds[n.slice(3)] = id; assets[id] = url; } }
  const bg = /^[a-f0-9]{24}$/.test(f.bgArt || '') ? f.bgArt : '';
  if (bg) { const have = await nx.getAssets(scope, [bg]); if (have[bg]) assets[bg] = have[bg]; }
  return { values: NexusLookSync.defaultValues(data, accountOf(scope).host, f.defaults, replica, artIds, { id: bg, at: f.bgAt > 0 ? f.bgAt : (bg ? 1 : 0) }), assets, timeZone: f.timeZone || '' };
}

/**
 * Pictures travel by content: a cover named asset:<id> reaches the other product as that same picture, in parts, checked
 * against its name. Only what one side lacks is moved, a few at a time. A side with no room says so; nothing is removed.
 */
async function assetRound(scope) {
  const ASSET = /^asset:([a-f0-9]{24})$/;
  const data = await nx.getData(scope);
  const wanted = [...new Set(Object.values(data.courses).flatMap((c) => [c.cover, c.coverArt]).map((v) => (ASSET.exec(v || '') || [])[1]).filter(Boolean))];
  for (const id of Object.keys(deskDefaultArt)) if (!wanted.includes(id)) wanted.push(id);
  if (!wanted.length) return { full: false, left: 0 };
  const list = await nativeCall({ type: 'asset', protocol: 3, action: 'list', account: accountOf(scope) });
  if (!list.ok || !Array.isArray(list.assets)) return { full: false, left: 0, unavailable: true };
  const theirs = new Set(list.assets.filter((x) => /^[a-f0-9]{24}$/.test(x)));
  const mine = { ...(await nx.getAssets(scope, wanted)), ...deskDefaultArt };
  const toSend = wanted.filter((id) => mine[id] && !theirs.has(id)), toGet = wanted.filter((id) => !mine[id] && theirs.has(id));
  const PART = 400000;
  let full = false, did = 0;
  for (const id of toSend) {
    if (did++ >= 3) break;
    const url = mine[id], parts = Math.max(1, Math.ceil(url.length / PART));
    if (parts > 8) continue;
    for (let i = 0; i < parts; i++) {
      const r = await nativeCall({ type: 'asset', protocol: 3, action: 'put', account: accountOf(scope), asset: { id, part: i, parts, data: url.slice(i * PART, (i + 1) * PART) } });
      if (!r.ok) { if (r.code === 'full') full = true; break; }
    }
  }
  for (const id of toGet) {
    if (did++ >= 3) break;
    let url = '', parts = 1;
    for (let i = 0; i < parts; i++) {
      const r = await nativeCall({ type: 'asset', protocol: 3, action: 'get', account: accountOf(scope), asset: { id, part: i, parts: 1, data: '' } });
      if (!r.ok || !r.part || r.part.id !== id || r.part.part !== i || !(r.part.parts >= 1 && r.part.parts <= 8)) { url = ''; break; }
      parts = r.part.parts; url += String(r.part.data || '');
    }
    if (url && (await nx.putAsset(scope, id, url)) === 'full') full = true;
  }
  return { full, left: Math.max(0, toSend.length + toGet.length - 3) };
}

async function setBadge(tabId, count) {
  await chrome.action.setBadgeBackgroundColor({ color: '#5B5BD6' });
  await chrome.action.setBadgeText({ ...(tabId === undefined ? {} : { tabId }), text: count ? String(count) : '' });
}

// ---- Sync ----

const STALE = 90000;
const HOUR = 3600000;
let lastBeat = 0;
const isRunning = (sync) => !!sync?.running && Date.now() - sync.heartbeat < STALE;

/** The school's address is learned from the Schoology page you use, never built in. */
function schoolOrigin(url) {
  try {
    const u = new URL(url);
    return u.protocol === 'https:' && /^(?!www\.)[a-z0-9-]+\.schoology\.com$/i.test(u.hostname) ? u.origin : null;
  } catch (_) {
    return null;
  }
}

async function useOrigin(origin) {
  const { origin: current } = await state();
  if (!origin || origin === current) return;
  // Another school's ids mean something else, so its list is not mixed in.
  if (current) await chrome.storage.local.remove([...MAPS, 'courses', 'lastSync']);
  await chrome.storage.local.set({ origin });
}

let creating = null;       // the scan and the grade report may ask at the same moment; Chrome allows one document
function offscreen() {
  creating ||= (async () => {
    if (!(await chrome.offscreen.hasDocument())) {
      await chrome.offscreen.createDocument({ url: 'src/offscreen.html', reasons: ['DOM_PARSER'],
        justification: 'Read your own Schoology course pages during a sync.' });
    }
  })().finally(() => { creating = null; });
  return creating;
}

/** Which run the hidden page is reading at this moment, asked of the page itself: '' when none, or when nobody answers. */
async function readerRun() {
  const reply = await Promise.race([chrome.runtime.sendMessage({ target: 'offscreen', type: 'who' }).catch(() => null), new Promise((r) => setTimeout(r, 3000))]);
  return reply?.reading || '';
}
const LONGEST = 35 * 60000;      // longer than a run may take at all
/**
 * Whether the run that is marked as going on really is. A quiet run is not a dead one: a school that asks to slow down can silence it for
 * longer than the heartbeat allows, so the page that reads is asked before anything is written off. True when it goes on.
 */
async function stillReading(sync) {
  if (!sync?.running) return false;
  if (sync.app) return isRunning(sync);      // read by Nexus itself (phone), which has no hidden page
  if (Date.now() - sync.startedAt > LONGEST || !sync.run || (await readerRun()) !== sync.run) return false;
  await chrome.storage.local.set({ sync: { ...sync, heartbeat: Date.now() } });
  return true;
}
/** When this worker or its browser begins: a run left marked as going on is recorded as interrupted, unless it is going on. */
async function recover() { const { sync } = await state(); if (sync?.running && !(await stillReading(sync))) await noteInterrupted(); }

/**
 * A sync whose page stopped answering (Chrome quit, the computer slept, the page crashed) is recorded as
 * interrupted. What it had read was already saved as it went, so running it again picks up from there:
 * assignments read recently are not fetched again.
 */
async function noteInterrupted() {
  const { sync, lastSync } = await state();
  if (!sync?.running) return;
  const progress = sync.progress || {};
  await chrome.storage.local.remove('autoAt');      // an interrupted run must not hold back the next automatic one
  if (sync.mode === 'index') { await chrome.storage.local.set({ sync: { running: false } }); return; }
  await chrome.storage.local.set({ sync: { running: false }, lastSync: {
    ...(lastSync || {}), at: Date.now(), mode: sync.mode, status: 'interrupted', stats: { ...progress, failed: 0 },
    new: 0, changed: 0, unchanged: 0, skipped: [],
  } });
}

async function startSync({ mode = 'full', ids, only }) {
  if (!(await mayRead())) return { ...NOT_AGREED };
  let stored = await state();
  if (isRunning(stored.sync)) return { ok: false, running: true, error: 'A sync is already running.' };
  if (stored.sync?.running) {
    if (await stillReading(stored.sync)) return { ok: false, running: true, error: 'A sync is already running.' };
    await noteInterrupted(); stored = await state();
  }
  if (!stored.origin) return { ok: false, error: 'Open your Schoology home page once, so Nexus knows your school.' };
  if (!['full', 'quick', 'discover', 'index', 'current', 'details', 'force'].includes(mode)) return { ok: false, error: 'Unknown kind of sync.' };
  const now = Date.now();
  // What was here before, so results saved along the way still count as new or changed at the end.
  const before = Object.fromEntries(Object.entries(stored.items).map(([id, item]) => [id, NexusShared.fingerprint(item)]));
  const scope = await currentScope();
  if (!scope) return { ok: false, error: 'Sign in to Schoology first so Nexus knows which account to read.' };
  // Asked a moment ago, before this waited its turn. Without the school's word nothing is read for an account.
  if ((await said(hostOf(stored.origin), 60000)) !== scope.split('|')[1]) return { ok: false, unproven: true, error: 'Nexus couldn’t tell who’s signed in, so it didn’t read anything. Open Schoology and try again.' };
  const idx = mode === 'index' ? stored['nx:index'] : null;
  const run = crypto.randomUUID();      // everything the hidden page sends says which run it is from
  await chrome.storage.local.set({ sync: { running: true, run, mode, startedAt: now, heartbeat: now, progress: { phase: 'courses' }, before, scope, gen: await generation() } });
  chrome.alarms?.create('nexus-watch', { delayInMinutes: 1 });
  try {
    await offscreen();
    const taken = await chrome.runtime.sendMessage({ target: 'offscreen', type: 'run', run, options: {
      origin: stored.origin, expect: scope.split('|')[1], mode, ids, only, cache: stored.items,
      courses: stored.courses.filter((c) => c.listed !== false),
      excluded: stored.courses.filter((c) => c.excluded).map((c) => c.id),
      folders: Object.fromEntries(stored.courses.map((c) => [c.id, c.folders || []])),
      frontier: idx && idx.scope === scope && idx.queue.length ? { queue: idx.queue, seen: idx.seen } : (idx && idx.scope === scope ? { queue: [], seen: idx.seen || [] } : undefined),
    } });
    if (!taken?.ok) throw new Error('The sync didn’t start. Try again.');
  } catch (error) {
    await chrome.storage.local.set({ sync: { running: false } });
    return { ok: false, error: String(error?.message || error) };
  }
  return { ok: true };
}

/** Courses are remembered with your choices; ones no longer listed are kept but not scanned. */
// A quick sync skips quiet folders, so what it visited adds to what is known rather than replacing it.
function mergeCourses(saved, listed, scanned, now, mode) {
  const byId = new Map(saved.map((c) => [c.id, { ...c, listed: listed.length ? false : c.listed }]));
  const first = !saved.length;
  for (const course of listed) {
    const known = byId.get(course.id);
    byId.set(course.id, { ...known, ...course, listed: true, isNew: known ? known.isNew : !first });
  }
  for (const course of scanned) {
    const known = byId.get(course.id);
    if (!known) continue;
    if (mode === 'index') { byId.set(course.id, { ...known, folders: [...new Set([...(known.folders || []), ...course.folders])] }); continue; }
    // Only a run that walked every folder can say a course is complete; a lighter run leaves that as it was.
    if (mode === 'quick' || mode === 'discover') { byId.set(course.id, { ...known, lastSync: now, complete: !!known.complete, warnings: course.warnings, count: course.count || known.count || 0, folders: [...new Set([...(known.folders || []), ...course.folders])] }); continue; }
    const folders = [...new Set([...(course.complete ? [] : known.folders || []), ...course.folders])];
    byId.set(course.id, { ...known, lastSync: now, complete: course.complete, warnings: course.warnings, count: course.count || known.count || 0, folders });
  }
  return [...byId.values()];
}

/** A result belongs to the account that started the run. If the account changed since, it is thrown away, never stored. */
async function sameAccount(sync) {
  if (!sync?.running) return false;
  return !!sync.scope && sync.scope === (await currentScope()) && (sync.gen || 0) === (await generation());
}

const INDEX_RETRY = ['login', 'cancelled', 'rate-limited', 'failed', 'no-courses'];
function scheduleIndex(minutes = 0.5) { chrome.alarms?.create('nexus-index', { delayInMinutes: minutes }); }

/** Remembers how far the background walk of older materials has got (per account), so it survives restarts. */
async function noteIndex(result, scope, settings) {
  const prev = (await state())['nx:index'];
  const mine = prev && prev.scope === scope ? prev : null;
  if (result.mode === 'index') {
    const f = result.frontier || { queue: [], seen: mine ? mine.seen : [] };
    const failed = INDEX_RETRY.includes(result.status);
    // The walk hands back everything it had not finished, so it is kept even when the slice stopped early. Only a run
    // that broke altogether (no usable answer) leaves the previous checkpoint in place.
    // An early failure can come back with nothing in it, which must not erase what was still to do.
    const lost = result.status === 'failed' || result.status === 'no-courses' || (failed && !f.queue.length);
    const more = f.queue.length > 0;
    const idx = { scope, startedAt: (mine && mine.startedAt) || Date.now(), updatedAt: Date.now(), done: ((mine && mine.done) || 0) + (result.stats.folders || 0),
      queue: lost && mine ? mine.queue : f.queue.slice(0, 3000), seen: (lost && mine ? mine.seen : f.seen).slice(-8000),
      gaveUp: ((mine && mine.gaveUp) || 0) + (result.stats.gaveUp || 0), evicted: (mine && mine.evicted) || 0,
      status: failed ? 'paused' : more ? 'running' : 'done', slices: ((mine && mine.slices) || 0) + 1, reason: failed ? result.status : '' };
    await chrome.storage.local.set({ 'nx:index': idx });
    if (idx.status === 'running' && settings.sync.index) scheduleIndex(0.75);
  } else if (!mine && ['done', 'partial'].includes(result.status) && settings.sync.index) {
    // First discovery finished: older materials are read later, in the background, a few folders at a time.
    await chrome.storage.local.set({ 'nx:index': { scope, startedAt: Date.now(), updatedAt: Date.now(), done: 0, queue: [], seen: [], status: 'pending', slices: 0, reason: '' } });
    scheduleIndex(0.5);
  }
}

async function finishSync(result) {
  if ((result.skipped || []).some((x) => x.reason === 'account')) { result = { ...result, status: 'login' }; await unvouch(); }      // somebody else is signed in: asked again with the next page
  const before = await state();
  if (!(await sameAccount(before.sync))) {
    // The account changed (or nothing is running any more): this result is not stored, and nothing carries on for the old account.
    await chrome.storage.local.set({ sync: { running: false } });
    await closeOffscreen();
    return;
  }
  const scope = before.sync.scope;
  const now = Date.now();
  const items = result.items || [];
  const old = before.sync?.before
    || Object.fromEntries(Object.entries(before.items).map(([id, item]) => [id, NexusShared.fingerprint(item)]));
  const added = items.filter((i) => !(i.schoologyId in old)).length;
  await remember(items);
  const after = await state();
  const changed = items.filter((i) => i.schoologyId in old && old[i.schoologyId] !== NexusShared.fingerprint(after.items[i.schoologyId])).length;
  const courses = mergeCourses(before.courses, result.listed || [], result.courses || [], now, result.mode);
  const lastSync = {
    at: now, mode: result.mode, status: result.status, stats: result.stats, coverage: result.coverage, skipped: (result.skipped || []).slice(0, 30),
    new: added, changed, unchanged: items.length - added - changed,
  };
  // One locked folder mustn't make every automatic sync a full one.
  if (result.mode === 'full' && ['done', 'partial'].includes(result.status)) lastSync.fullAt = now;
  else lastSync.fullAt = before.lastSync?.fullAt;
  const write = { courses, sync: { running: false }, needsLogin: result.status === 'login' };
  // A background slice of older materials is not a refresh of what is shown, so "last checked" keeps its meaning.
  if (result.mode !== 'index') write.lastSync = lastSync;
  else write.indexRun = { at: now, status: result.status, stats: result.stats };
  await chrome.storage.local.set(write);
  await noteIndex(result, scope, (await nx.getSettings()));
  await linkGrades(scope);
  await reconcile();
  await autoSend();
  const { items: all, sent } = await state();
  await setBadge(undefined, Object.keys(all).filter((id) => !sent[id]).length);
  await closeOffscreen();
}

/** The hidden page is shared by the scan and the grade report; it goes when neither needs it. */
async function closeOffscreen() { if (!gradesInFlight) await chrome.offscreen.closeDocument().catch(() => {}); }

async function schedule() {
  const { settings } = await state();
  const period = settings.interval > 0 ? Math.max(60, settings.interval) : 0;
  if (!period) return chrome.alarms.clear('nexus-sync');
  // Keep a running timer: starting over on every launch would mean a long interval never came round.
  if ((await chrome.alarms.get('nexus-sync'))?.periodInMinutes !== period) chrome.alarms.create('nexus-sync', { periodInMinutes: period });
}

/** Automatic syncing only happens when you turned it on, and pauses once you're signed out. */
async function onAlarm() {
  const { settings, needsLogin, lastSync, sync } = await state();
  if (!(settings.interval > 0) || needsLogin || isRunning(sync)) return;
  const week = 7 * 86400000;
  await startSync({ mode: !lastSync?.fullAt || Date.now() - lastSync.fullAt > week ? 'full' : 'quick' });
}

/** Whether the student agreed to Nexus reading Schoology. Asked at every place where reading begins or something read comes in. */
const mayRead = async () => NexusUtil.agreed((await chrome.storage.local.get('nx:settings'))['nx:settings']);
const NOT_AGREED = { ok: false, why: 'agreement', error: 'Nexus doesn’t read anything until you agree. Open Nexus to see what it would read.' };

/**
 * Files of the extension that not every page loads: the workspace's screens, the grade report's panel. The manifest says which they are and where they belong;
 * a page elsewhere that needs them gets the same files, in the order of the manifest. Only the page that asks, and only by these names.
 */
const PARTS = { report: ['src/page/whatif.js'], art: ['src/ui/stage.js', 'src/ui/art-popup.js', 'src/ui/art-garden.js', 'src/ui/art-glass.js', 'src/ui/art-chart.js', 'src/ui/art-print.js', 'src/ui/art-valley.js', 'src/ui/art-marble.js'] };
async function putParts(name, sender) {
  const files = Object.hasOwn(PARTS, name) && PARTS[name], tabId = sender.tab?.id;
  if (!files || tabId === undefined || !chrome.scripting) return false;
  await chrome.scripting.executeScript({ target: { tabId, frameIds: [sender.frameId || 0] }, files });
  return true;
}

const OWN_PAGES = new Set(['app/app.html', 'manage.html', 'desk.html']);

const handlers = {
  /** Opens one of the extension's own pages in a tab (content scripts cannot). */
  async openPage({ path }) {
    const [file, hash] = String(path || '').split('#');
    if (!OWN_PAGES.has(file)) return { ok: false, error: 'Unknown page.' };
    await chrome.tabs.create({ url: chrome.runtime.getURL('src/' + file + (hash ? '#' + hash.replace(/[^\w?=%.,-]/g, '') : '')) });
    return { ok: true };
  },
  async scanned({ result: r, userId }, sender) {
    if (!(await mayRead())) return;
    const who = await trackScope(schoolOrigin(schoolUrl(sender)), userId);
    // Cannot tell whose page this is: do not mix it into anyone's collected list.
    if (who.state === 'uncertain') return;
    await useOrigin(schoolOrigin(schoolUrl(sender)));
    const extra = {};
    if (r.pageType !== 'unsupported' && r.pageType !== 'login') {
      extra.lastScan = { at: Date.now(), pageType: r.pageType, course: r.course, found: r.items.length, warnings: r.warnings,
        parserVersion: r.parserVersion, hasMore: !!r.hasMore };
      extra.needsLogin = false;
    }
    await remember(r.items, extra);
    if (who.scope) await linkGrades(who.scope);
    await reconcile();
    await autoSend();
    await setBadge(sender.tab?.id, r.items.length);
  },
  async remember({ items }) {
    await remember(items);
    await autoSend();
  },
  /** Pages that were opened for details and gave nothing back. */
  async unread({ ids }) {
    const { items, unread } = await state();
    for (const id of ids) if (items[id]) unread[id] = Date.now();
    await chrome.storage.local.set({ unread });
  },
  send: ({ ids, parserVersion, complete, warnings }) => deliver(ids, parserVersion, complete, warnings),
  reconcile,
  preview,
  async autoSend({ on }) {
    await chrome.storage.local.set({ autoSend: on });
    await autoSend();
  },
  async settings({ values }) {
    const { settings } = await state();
    const next = { ...settings };
    if ('interval' in values) next.interval = [0, 60, 180, 360, 720, 1440].includes(values.interval) ? values.interval : 0;
    if ('autoImport' in values) next.autoImport = !!values.autoImport;
    await chrome.storage.local.set({ settings: next });
    await schedule();
    await autoSend();
  },
  async course({ id, excluded }) {
    const { courses } = await state();
    await chrome.storage.local.set({ courses: courses.map((c) => (c.id === id ? { ...c, excluded: !!excluded, isNew: false } : c)) });
  },
  startSync: (message) => startSync(message),
  /** The in-page Refresh button: a quick sync and nothing else. */
  /** The in-page Refresh button. Pressed twice, or from two tabs, it is still one run. The first time ever it only discovers. */
  async nxRefresh() {
    const st = await state();
    refreshGrades({ force: true }).catch(() => {});
    if (isRunning(st.sync)) return { ok: true, already: true };
    return startSync({ mode: st.courses.length ? 'quick' : 'discover' });
  },
  /**
   * Sent once by each Schoology page after it knows whose account it shows. Decides, for the whole browser, whether anything
   * should be read now: courses when there are none, recent work when the last check is old, never twice at once.
   */
  async nxEnsure({ userId }, sender) {
    await ready;
    const origin = schoolOrigin(schoolUrl(sender));
    if (!origin) return { ok: false };
    if (!(await mayRead())) return { ok: true, started: false, why: 'agreement' };
    const who = await trackScope(origin, userId);
    if (!who.scope || who.state === 'uncertain') return { ok: true, started: false, why: 'account' };
    await useOrigin(origin);
    shareSoon(500);      // a Schoology page just opened: fetch what changed in Desk
    const settings = await nx.getSettings();
    const st = await state();
    if (!settings.sync.auto || !settings.enabled || settings.safeMode) return { ok: true, started: false, why: 'off' };
    if (settings.features.grades) refreshGrades({ maxAge: 6 * HOUR }).catch(() => {});      // one page; nothing waits for it
    if (isRunning(st.sync)) return { ok: true, started: false, why: 'running' };
    const now = Date.now();
    let mode = null;
    // This page has somebody signed in, so an attempt that met the sign-in page is over with soon.
    const since = st.autoAt ? now - st.autoAt : Infinity, tried = (ms) => since <= (st.needsLogin ? 30000 : ms);
    if (!st.courses.length && !tried(120000)) mode = 'discover';
    else if (st.courses.length && !tried(10 * 60000) && (!st.lastSync || !['done', 'partial', 'timeout'].includes(st.lastSync.status) || now - st.lastSync.at > 6 * HOUR)) mode = 'quick';
    const idx = st['nx:index'];
    if (!mode) { if (idx && ['pending', 'running'].includes(idx.status) && settings.sync.index) scheduleIndex(0.5); return { ok: true, started: false, why: 'fresh' }; }
    await chrome.storage.local.set({ autoAt: now });
    const r = await startSync({ mode });
    return { ok: !!r.ok, started: !!r.ok, mode };
  },
  /** Setting up and running the done-mark link. Extension pages only. */
  /**
   * Chrome gives the native-app permission to extension pages at once but this worker only sees it after it restarts. The Connect
   * button asks, and when the worker cannot talk to the app yet it restarts the extension once, with what was chosen kept.
   */
  async nxNativeReady() { return { ok: true, ready: typeof chrome.runtime.sendNativeMessage === 'function' }; },
  async nxRestart({ grades }) {
    await chrome.storage.local.set({ 'nx:deskConnect': { grades: grades === true, at: Date.now() } });
    setTimeout(() => chrome.runtime.reload(), 400);
    return { ok: true };
  },
  async nxConnectPending({ clear }) {
    const st = (await chrome.storage.local.get('nx:deskConnect'))['nx:deskConnect'];
    if (clear) await chrome.storage.local.remove('nx:deskConnect');
    return { ok: true, pending: st && Date.now() - st.at < 10 * 60 * 1000 ? st : null };
  },
  async nxDeskSync({ action }) {
    await ready;
    const scope = await currentScope();
    const cal = scope ? calOf(scope) : null;
    if (action === 'status') {
      if (!scope) return { ok: true, linked: false, account: false };
      const data = await nx.getData(scope), saved = await shareStatus(), c = await cal.read();
      return { ok: true, account: true, linked: data.shared.linked, waiting: NexusSync.pending(data.shared) + (c.shared.on ? NexusSync.pending(c.shared) : 0),
        calendar: c.shared.on, status: saved && saved.scope === scope ? saved : null };
    }
    if (!(await nx.getSettings()).features.desk) { withdrawSoon(); return DESK_OFF; }      // a pending withdrawal still goes out
    if (!scope) return { ok: false, error: 'Nexus cannot confirm which Schoology account this is. Open Schoology, then try again.' };
    if (action === 'off') {
      await nx.mutateData(scope, (d) => { d.shared = d.shared.account ? NexusSync.sanitize({ ...d.shared, linked: false, values: Object.fromEntries(Object.entries(d.shared.values).map(([k, e]) => [k, { v: e.v, at: e.at }])) }) : NexusSync.empty(); }, { quiet: true });
      await chrome.storage.local.remove(['nx:deskSync', 'nx:deskAssets']);
      await scheduleShare(false);
      withdrawSoon();      // an unlinked account's grades are withdrawn from Desk too
      return { ok: true };
    }
    if (action === 'preview' || action === 'link' || action === 'calendarPreview' || action === 'calendarOn') {
      const ping = await native({ type: 'ping' });
      if (!ping.ok) return ping;
      if (!(ping.protocols?.sync >= 1)) return { ok: false, error: 'This copy of Nexus Desk cannot sync yet. Update the app.' };
      if (action.startsWith('calendar') && !(ping.protocols.sync >= 2)) return { ok: false, error: 'This copy of Nexus Desk cannot share the calendar yet. Update the app.' };
    }
    if (action === 'calendarPreview' || action === 'calendarOn' || action === 'calendarOff') {
      if (!(await nx.getData(scope)).shared.linked) return { ok: false, error: 'Connect to Nexus Desk first.' };
    }
    if (action === 'calendarOff') { if (await heldAccount()) return { ok: false, error: 'Your Nexus account keeps the schedule the same on all your devices, this one included.' }; await cal.disable(); return { ok: true }; }
    if (action === 'calendarPreview') {
      const reply = await exchange(scope, [], { preview: true, calendar: true }, 2);
      if (!reply.ok) return reply;
      const mine = await cal.read(), theirs = NexusCalSync.gather(NexusSync.merge({}, reply.values.filter((w) => NexusCalSync.kindOf(w.key) === 'event' || NexusCalSync.kindOf(w.key) === 'schedule')));
      const live = (v) => v.deleted !== true;
      const count = (kind, map) => Object.entries(map).filter(([k, v]) => NexusCalSync.kindOf(k) === kind && live(v)).length;
      const here = { events: Object.values(mine.events).filter((e) => !e.deletedAt), timetables: Object.values(mine.timetables).filter((t) => !t.deletedAt) };
      const known = (kind, list) => new Set(list.map((x) => (kind === 'event' ? NexusCalSync.eventKey(x.id) : NexusCalSync.scheduleKey(x.id))));
      const ev = known('event', here.events), tt = known('schedule', here.timetables);
      return { ok: true, eventsThere: Object.keys(theirs).filter((k) => NexusCalSync.kindOf(k) === 'event' && live(theirs[k]) && !ev.has(k)).length,
        eventsHere: here.events.filter((e) => !theirs[NexusCalSync.eventKey(e.id)]).length, schedulesThere: Object.keys(theirs).filter((k) => NexusCalSync.kindOf(k) === 'schedule' && live(theirs[k]) && !tt.has(k)).length,
        schedulesHere: here.timetables.filter((t) => !theirs[NexusCalSync.scheduleKey(t.id)]).length, count: count };
    }
    if (action === 'calendarOn') { await cal.enrol(await nx.replica()); return shareRound(); }
    const host = accountOf(scope).host;
    if (action === 'preview') {
      const reply = await exchange(scope, [], { preview: true });
      if (!reply.ok) return reply;
      const data = await nx.getData(scope), replica = await nx.replica();
      const mine = NexusSync.merge({}, NexusSync.enrolment(data, host, replica));
      const theirs = NexusSync.merge({}, reply.values);
      const merged = NexusSync.merge(NexusSync.merge({}, NexusSync.enrolment(data, host, replica)), reply.values);
      const done = Object.keys(merged).filter((k) => k.endsWith('|done') && merged[k].v === true);
      return { ok: true, here: done.filter((k) => !mine[k]).length, there: done.filter((k) => theirs[k]?.v !== true).length,
        untick: Object.keys(mine).filter((k) => k.endsWith('|done') && merged[k].v === false).length, both: done.filter((k) => mine[k] && theirs[k]?.v === true).length, unmatched: reply.unmatched };
    }
    if (action === 'link') {
      const replica = await nx.replica();
      await nx.mutateData(scope, (d) => {
        if (d.shared.linked) return;
        const first = NexusSync.merge(NexusSync.merge({}, NexusSync.enrolment(d, host, replica)), NexusLookSync.enrolment(d, null, host, replica, Date.now())); NexusTaskSync.enrol(first, d.tasks, replica); NexusKeepSync.enrol(first, d, replica);
        d.shared = { ...(d.shared.account ? { account: true } : {}), linked: true, confirmed: false, values: d.shared.account ? d.shared.values : first };
      }, { quiet: true });
      await nx.enrolLook(host, Date.now());
      return shareRound();
    }
    if (action === 'now') return shareRound();
    return { ok: false, error: 'Unknown request.' };
  },
  /**
   * Personal events and school schedules. Every change goes through the calendar store, which stamps it for sharing.
   * Extension pages and Schoology pages both use this, so two of them can never overwrite each other.
   */
  async nxCal({ op, args, userId }, sender) {
    await ready;
    const here = await calHere(userId, sender);
    if (!here) return { ok: false, error: 'Nexus cannot confirm which Schoology account this is, so your calendar is not shown. Open Schoology, then try again.' };
    const cal = here.store;
    const E = NexusEvents, T = NexusTimetable, now = Date.now();
    const a = args || {};
    let result = {};
    const act = async (change) => { result = (await cal.mutate(change, { now })) || {}; shareSoon(); return { ok: true, ...result }; };
    const ev = (c, id) => c.events[String(id || '').toLowerCase()];
    if (op === 'saveEvent') {
      const raw = { ...a.event, id: (a.event && a.event.id) || E.uuid() };
      const clean = E.sanitize(raw);
      if (!clean) return { ok: false, error: 'That event has a date that doesn’t exist.' };
      return act((c) => { const old = c.events[clean.id]; c.events[clean.id] = { ...clean, createdAt: old ? old.createdAt : now, deletedAt: old ? old.deletedAt : null }; return { id: clean.id }; });
    }
    // a.scope: 'this', 'following' or 'all' of a repeating event; a.occurrence: the repeat it was chosen on
    if (op === 'removeEvent') return act((c) => { const e = ev(c, a.id); if (e) c.events[e.id] = E.remove(e, a.occurrence, a.scope || (a.occurrence ? 'this' : 'all'), now); });
    if (op === 'restoreEvent') return act((c) => { const e = ev(c, a.id); if (e) e.deletedAt = null; });
    if (op === 'editRepeat') return act((c) => {                       // a.patch: the changed fields, with the times of that repeat
      const e = ev(c, a.id); if (!e || !['this', 'following', 'all'].includes(a.scope)) return;
      const r = E.change(e, a.occurrence, a.scope, (x) => E.sanitize({ ...x, ...a.patch, id: x.id }) || x, c.events);
      for (const x of r.events) c.events[x.id] = { ...x, createdAt: c.events[x.id] ? c.events[x.id].createdAt : now };
      return { id: r.id };
    });
    if (op === 'setEntities') return act((c) => {                      // exact records back, for undo
      for (const e of a.events || []) { const clean = E.sanitize(e); if (clean) c.events[clean.id] = { ...clean, createdAt: e.createdAt || now }; }
      for (const t of a.timetables || []) { const clean = NexusCalStore.sanitize({ timetables: { [t.id]: t } }).timetables[String(t.id).toLowerCase()]; if (clean) c.timetables[clean.id] = clean; }
    });
    if (op === 'readTimetable') { const c = await cal.read(), t = c.timetables[String(a.id).toLowerCase()]; return t ? { ok: true, timetable: t, links: c.prefs.links } : { ok: false, error: 'That schedule isn’t here anymore.' }; }
    if (op === 'saveTimetable') {
      const clean = NexusCalStore.sanitize({ timetables: { x: { ...a.timetable, id: (a.timetable && a.timetable.id) || T.uuid() } } }).timetables;
      const t = Object.values(clean)[0];
      if (!t) return { ok: false, error: 'That schedule could not be saved. Check its dates.' };
      return act((c) => { const old = c.timetables[t.id]; c.timetables[t.id] = { ...t, deletedAt: old ? old.deletedAt : null, createdAt: (old && old.createdAt) || t.createdAt || now };
        for (const [id, course] of Object.entries(a.links || {})) if (course) c.prefs.links[id.toLowerCase()] = String(course); else delete c.prefs.links[id.toLowerCase()];      // a class and its course are saved together
        return { id: t.id }; });
    }
    if (op === 'removeTimetable') return act((c) => { const t = c.timetables[String(a.id).toLowerCase()]; if (t) t.deletedAt = now; });
    if (op === 'restoreTimetable') return act((c) => { const t = c.timetables[String(a.id).toLowerCase()]; if (t) t.deletedAt = null; });
    if (op === 'claimLegacy' || op === 'dismissLegacy') {
      if (!here.scope) return { ok: false, error: 'Nothing to take: this calendar is not tied to an account.' };
      if (op === 'dismissLegacy') return act((c) => { c.legacy = 'dismissed'; });
      const old = await calLegacy().read();
      return act((c) => NexusCalStore.adopt(c, old));
    }
    if (op === 'prefs') return act((c) => { c.prefs = NexusCalStore.sanitize({ prefs: { ...c.prefs, ...a.patch } }).prefs; });
    return { ok: false, error: 'Unknown request.' };
  },
  /** Start, pause or resume the background walk of older materials. */
  async nxIndex({ action }) {
    await ready;
    const st = await state(); const scope = await currentScope();
    if (!scope) return { ok: false, error: 'Nexus cannot confirm which Schoology account this is.' };
    let idx = st['nx:index'] && st['nx:index'].scope === scope ? st['nx:index'] : { scope, startedAt: Date.now(), updatedAt: Date.now(), done: 0, queue: [], seen: [], status: 'pending', slices: 0, reason: '' };
    if (action === 'pause') {
      await chrome.storage.local.set({ 'nx:index': { ...idx, status: 'paused', reason: 'paused' } });
      if (isRunning(st.sync) && st.sync.mode === 'index') await handlers.cancelSync();
      return { ok: true };
    }
    if (action === 'restart') idx = { ...idx, queue: [], seen: [], done: 0, slices: 0, gaveUp: 0, evicted: 0 };
    await chrome.storage.local.set({ 'nx:index': { ...idx, status: idx.status === 'done' && action !== 'restart' ? 'done' : 'running', reason: '' } });
    if (isRunning(st.sync)) return { ok: true, already: true };
    return startSync({ mode: 'index' });
  },
  nxCancel: () => handlers.cancelSync(),
  async cancelSync() {
    const { sync } = await state();
    const reply = await chrome.runtime.sendMessage({ target: 'offscreen', type: 'cancel' }).catch(() => null);
    // Nothing is running it any more, so just clear the flag.
    if (!reply?.ok && sync?.running) await chrome.storage.local.set({ sync: { running: false } });
  },
  /** A sign-in page: whoever was here is no longer confirmed, so nothing personal is shown until an id is read again. */
  async signedOut() { await lockAccount(); },
  /** Data filed before 1.3.0 under a school's address alone. It is only moved when you say it is yours. */
  async nxAdoptLegacy({ action, userId }, sender) {
    await ready;
    const who = await writeScope(userId, sender);
    if (!who.scope) return { ok: false, error: 'Nexus could not confirm which Schoology account this is, so nothing was moved.' };
    if (!['adopt', 'delete'].includes(action)) return { ok: false, error: 'Unknown request.' };
    await withRoom(() => nx.legacy(who.scope, action));
    return { ok: true };
  },
  /** Everything that can be read from Schoology again. Notes, history, pictures and settings stay. */
  async nxClearCollected() {
    await ready;
    await chrome.storage.local.set({ 'nx:gen': (await generation()) + 1 });
    const all = await chrome.storage.local.get(null);
    await chrome.storage.local.remove(['items', 'courses', 'lastSync', 'lastScan', 'nx:index', 'autoAt', 'nx:gradesState', 'storageNote', ...Object.keys(all).filter((k) => k.startsWith('nx:grades:'))]);
    return { ok: true };
  },
  clear: () => chrome.storage.local.remove([...MAPS, 'lastScan', 'lastSync', 'lastAutoSend', 'courses', 'needsLogin']),
  /** Nexus Extension settings (validated and merged), and the per-account data operations. */
  async nxShare({ what, on, how }) {
    await ready;
    const r = await nx.setShare(await currentScope(), what, on === true, ['take', 'give'].includes(how) ? how : 'ask');
    if (r.ok && !r.differs) { shareSoon(300); await afterSettings(await nx.getSettings()); }
    return r;
  },
  async nxSettings({ patch, reset }) {
    await ready;
    if (reset) { await nx.setSettings(() => NexusSettings.sanitize(undefined), { keepPresets: true }); shareSoon(); withdrawSoon(); return { ok: true }; }
    const next = await nx.setSettings((current) => NexusSettings.merge(current, patch && 'mode' in patch ? { ...patch, modeChangedAt: Date.now() } : patch));
    if (patch && patch.deskShare && patch.deskShare.grades !== undefined) shareSoon(300);
    if (next.features.desk && patch && (patch.themeId !== undefined || patch.overrides || patch.customThemes || patch.themeTweaks)) shareSoon();
    if (patch && (patch.deskShare || patch.features)) withdrawSoon();
    await afterSettings(next);
    return { ok: true, settings: next };
  },
  async nxOp({ name, args, userId }, sender) {
    await ready;
    // The account is the one THIS tab shows, never a globally selected one, so a slow request cannot land in another account.
    const who = await writeScope(userId, sender);
    if (!who.scope) return { ok: false, error: 'Nexus could not confirm which Schoology account this is, so it saved nothing.' };
    await withRoom(() => nx.mutateData(who.scope, (d) => NexusOps.apply(d, name, args)));
    if (SHARED_OPS.has(name)) shareSoon();
    if (name === 'linkReport' || name === 'unlinkReport') await linkGrades(who.scope);
    return { ok: true };
  },
  /** Sets, changes or clears a course's picture (and optionally its display adjustments and colour) for the account this tab shows. */
  async nxCover({ id, change, userId }, sender) {
    await ready;
    if (!/^[\w-]{1,40}$/.test(String(id)) || !NexusUtil.isObject(change)) return { ok: false, error: 'Nothing was saved.' };
    const who = await writeScope(userId, sender);
    if (!who.scope) return { ok: false, error: 'Nexus could not confirm which Schoology account this is, so it saved nothing.' };
    try { await nx.setCover(who.scope, String(id), change); await makeRoom(await cacheBudget()); shareSoon(); return { ok: true }; }
    catch (e) { return { ok: false, error: String(e && e.message || e) }; }
  },
  /** Your own pictures, kept until you delete them, whether or not a course shows them. */
  async nxPicture({ add, name, remove, userId }, sender) {
    await ready;
    const who = await writeScope(userId, sender);
    if (!who.scope) return { ok: false, error: 'Nexus could not confirm which Schoology account this is, so it saved nothing.' };
    try { const id = add ? await nx.addPicture(who.scope, String(add), name) : await nx.removePicture(who.scope, String(remove)); await makeRoom(await cacheBudget()); return { ok: true, id }; }
    catch (e) { return { ok: false, error: String(e && e.message || e) }; }
  },
  /**
   * A copy of a library or web cover that Nexus Desk can show, made by an extension page (only a page can draw a picture). It
   * is checked as any picture is, kept under its content name, and shared like any other; Desk never fetches the original.
   */
  async nxCoverArt({ id, cover, dataUrl, userId }, sender) {
    await ready;
    if (!/^[\w-]{1,40}$/.test(String(id)) || typeof cover !== 'string' || NexusImages.ASSET_RE.test(cover)) return { ok: false };
    const who = await writeScope(userId, sender);
    if (!who.scope) return { ok: false };
    if (/^lib:px-[a-z0-9-]{1,50}$/.test(cover) && !dataUrl) {
      // a packaged animated GIF: read from the extension's own files, so it stays animated
      try {
        const res = await fetch(chrome.runtime.getURL('src/media/pixel/' + cover.slice(7) + '.gif'));
        const bytes = new Uint8Array(await res.arrayBuffer());
        let bin = ''; for (let i = 0; i < bytes.length; i += 0x8000) bin += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
        dataUrl = res.ok ? 'data:image/gif;base64,' + btoa(bin) : '';
      } catch (_) { dataUrl = ''; }
    }
    const ok = NexusImages.checkDataUrl(dataUrl);
    if (!ok.ok) return { ok: false, error: ok.error };
    const art = await NexusImages.assetId(dataUrl);
    const put = await nx.putAsset(who.scope, art, dataUrl);
    if (put === 'refused') return { ok: false };
    if (put === 'full') return { ok: false, full: true };
    await nx.mutateData(who.scope, (d) => { const c = d.courses[String(id)]; if (c && c.cover === cover) { c.coverArt = 'asset:' + art; c.coverArtOf = cover; } });
    shareSoon();
    return { ok: true };
  },
  /**
   * A one-time, read-only copy of what Nexus Desk would receive over the link, as a file, for trying a Desk build that has its own
   * test data (Nexus Desk › Settings › Data › Import Snapshot). Nothing here changes any data, links anything or contacts anything. The
   * file holds school work and course looks (and grades only if asked), so it stays private; it is never uploaded.
   */
  /**
   * What only the dashboard can work out, kept for the next exchange with Desk: the grade shown for each course (only while the
   * student shares grades), the colour and default scene each course has when none was chosen, and the school's time zone. It is
   * stored for one account; a tab left open on another account, or an unverified one, changes nothing.
   */
  async nxFacts({ officials, defaults, timeZone, scope: pageScope }) {
    await ready;
    const scope = await currentScope();
    if (!scope || pageScope !== scope) return { ok: false, why: 'account' };
    const facts = { scope, at: Date.now(), officials: {}, defaults: {}, timeZone: /^[A-Za-z_]+(\/[A-Za-z0-9_+\-]+){1,2}$/.test(timeZone || '') ? timeZone : '' };
    if (NexusUtil.isObject(officials)) for (const [id, o] of Object.entries(officials).slice(0, 80)) {
      if (/^\d{4,20}$/.test(id) && NexusUtil.isObject(o)) facts.officials[id] = { letter: String(o.letter || '').slice(0, 6), percent: typeof o.percent === 'number' ? o.percent : null, period: String(o.period || '').slice(0, 30), at: Number(o.at) || 0, src: o.src === 'schoology' ? 'schoology' : 'entered' };
    }
    if (NexusUtil.isObject(defaults)) for (const [id, d] of Object.entries(defaults).slice(0, 80)) {
      if (/^\d{4,20}$/.test(id) && NexusUtil.isObject(d)) facts.defaults[id] = { color: /^#[0-9a-fA-F]{6}$/.test(d.color || '') ? d.color : '', art: /^px-[a-z0-9-]{1,40}$/.test(d.art || '') ? d.art : '' };
    }
    const kept = (await chrome.storage.local.get('nx:deskFacts'))['nx:deskFacts'];
    if (kept && kept.scope === scope) { if (kept.bgArt) facts.bgArt = kept.bgArt; if (kept.bgAt) facts.bgAt = kept.bgAt; }
    await chrome.storage.local.set({ 'nx:deskFacts': facts });
    shareSoon(300);
    return { ok: true };
  },
  /**
   * A checked copy of the picture behind the pages (a picture you chose, or a library scene) kept for Nexus Desk, which draws the
   * same one. A packaged animated scene is read from the extension's own files so it stays animated. With no background, or none
   * that can be copied, nothing is kept.
   */
  async nxBackgroundArt({ scope: pageScope, kind, media, url }) {
    await ready;
    const scope = await currentScope();
    if (!scope || pageScope !== scope) return { ok: false, why: 'account' };
    let dataUrl = typeof url === 'string' ? url : '';
    if (kind === 'library' && /^px-[a-z0-9-]{1,40}$/.test(media || '') && !dataUrl) dataUrl = await sceneGif(String(media).slice(3));
    let id = '';
    if ((kind === 'picture' || kind === 'library') && dataUrl && NexusImages.checkDataUrl(dataUrl).ok) {
      id = await NexusImages.assetId(dataUrl);
      const put = await nx.putAsset(scope, id, dataUrl);
      if (put === 'refused' || put === 'full') id = '';
    }
    const f = (await chrome.storage.local.get('nx:deskFacts'))['nx:deskFacts'] || { scope, at: Date.now(), officials: {}, defaults: {}, timeZone: '' };
    if (f.scope !== scope) return { ok: false, why: 'account' };
    // Every change (a new picture, none, an earlier one again) gets a later time than the last, so Desk always takes it.
    const changed = id !== (f.bgArt || '') && !(id === '' && !(f.bgAt > 0));
    await chrome.storage.local.set({ 'nx:deskFacts': { ...f, bgArt: id, bgAt: changed ? Math.max(Date.now(), (f.bgAt || 0) + 1) : (f.bgAt || 0) } });
    shareSoon(300);
    return { ok: true };
  },
  async nxSnapshot({ grades, facts, scope: pageScope }) {
    await ready;
    const scope = await currentScope();
    if (scope && pageScope && pageScope !== scope) return { ok: false, error: 'This page was opened for another Schoology account. Reload it, then try again.' };
    if (!scope) return { ok: false, error: 'Nexus cannot confirm which Schoology account this is. Open Schoology, sign in, then try again.' };
    const stored = await state(), data = await nx.getData(scope), settings = await nx.getSettings(), replica = await nx.replica(), acc = accountOf(scope);
    const cal = await calOf(scope).read(), now = Date.now(), m = chrome.runtime.getManifest();
    const values = [...NexusSync.enrolment(data, acc.host, replica), ...NexusLookSync.enrolment(data, settings, acc.host, replica, now), ...NexusCalSync.enrolment(cal, replica)];
    const list = Object.values(stored.items || {}).filter((i) => i.due);
    const zoneNow = await zoneOf(scope);
    const works = NexusShared.chunks(list).map((part) => ({ ...NexusShared.payload(part, m.version, stored.lastSync?.status !== 'partial', [], context(stored)), ...(zoneNow ? { schoolTimeZone: zoneNow } : {}) }));
    const ASSET = /^asset:([a-f0-9]{24})$/;
    const ids = [...new Set(Object.values(data.courses).flatMap((c) => [c.cover, c.coverArt]).map((v) => (ASSET.exec(v || '') || [])[1]).filter(Boolean))];
    const assets = await nx.getAssets(scope, ids);
    // The same defaults the live exchange sends (one function, stamped 0), then a copy of library and web covers drawn by the page
    // that have not been shared yet (live, the page shares them once linked).
    const f = NexusUtil.isObject(facts) ? facts : {}, renders = NexusUtil.isObject(f.renders) ? f.renders : {};
    const defaults = await deskDefaults(scope, data, replica);
    values.push(...defaults.values); Object.assign(assets, defaults.assets);
    const have = new Set(values.map((w) => w.key + '|' + w.field));
    for (const [id, url] of Object.entries(renders).slice(0, 80)) {
      const c = data.courses[id] || {}, key = NexusLookSync.courseKey(acc.host, id);
      if (!key || !c.cover || /^asset:/.test(c.cover) || /^lib:px-/.test(c.cover) || c.coverArt || have.has(key + '|coverArt') || typeof url !== 'string' || !NexusImages.checkDataUrl(url).ok) continue;
      const art = await NexusImages.assetId(url); assets[art] = url; values.push({ key, field: 'coverArt', value: 'asset:' + art, at: [0, 0, replica] });
    }
    const zone = defaults.timeZone || '';
    return { ok: true, snapshot: { format: 'nexus-desk-snapshot', v: 1, at: now, product: m.version_name || m.version, account: acc, works, values, assets, schoolTimeZone: zone,
      grades: grades === true ? NexusGradeShare.build(data, now, f.officials) : null } };
  },
  async nxSweepImages({ userId }, sender) {
    await ready;
    const who = await writeScope(userId, sender);
    if (!who.scope) return { ok: false, error: 'Nexus could not confirm which Schoology account this is.' };
    return { ok: true, removed: await nx.sweep(who.scope) };
  },
  async nxBackground({ dataUrl }) {
    await ready;
    if (dataUrl && !/^data:image\/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$/.test(dataUrl)) return { ok: false, error: 'That image doesn’t work.' };
    if (dataUrl && dataUrl.length > 1_500_000) return { ok: false, error: 'That image is too big. Use one under about 1 MB.' };
    await nx.setBackground(dataUrl || null);
    return { ok: true };
  },
  /** The complete backup of the confirmed account (and, if asked, the other accounts saved here), as text. */
  async nxBackup({ everyAccount }) {
    await ready;
    const scope = await currentScope();
    if (!scope) return { ok: false, error: 'Nexus cannot confirm which Schoology account this is. Open Schoology, sign in, then try again.' };
    const all = await chrome.storage.local.get(null), m = chrome.runtime.getManifest();
    const backup = NexusBackup.build(all, { scope, everyAccount: everyAccount === true && !NexusUtil.STORE, product: m.version_name, manifest: m.version, now: Date.now() });
    const others = Object.keys(all).filter((k) => k.startsWith('nx:data:') && k !== 'nx:data:' + scope).length;
    return { ok: true, text: JSON.stringify(backup), others };
  },
  /** Checks a backup file and says what is in it. Changes nothing. */
  async nxBackupRead({ text }) {
    await ready;
    const got = await NexusBackup.read(text);
    if (!got.ok) return { ok: false, error: got.why };
    return { ok: true, summary: NexusBackup.summary(got.backup, got.notes, await currentScope()) };
  },
  /** Puts a backup back. Each account's records go only under that account; none appears until it is signed in. */
  async nxRestore({ text, prefer, settings }) {
    await ready;
    const got = await NexusBackup.read(text);
    if (!got.ok) return { ok: false, error: got.why };
    await nx.init();
    try { await nx.restore(got.backup, { prefer: prefer === 'file' ? 'file' : 'here', settings: settings !== false, currentScope: await currentScope() }); }
    catch (error) { return { ok: false, error: String(error.message || error) }; }
    await migrateIds().catch(() => {});
    const scope = await currentScope();
    if (scope && (await calOf(scope).read()).shared.on) { await calOf(scope).enrol(await nx.replica()).catch(() => {}); shareSoon(); }   // restored events join the sharing already switched on
    if (scope) await linkGrades(scope).catch(() => {});
    withdrawSoon();
    return { ok: true };
  },
  /** What of the kept cannot be opened (core/atrest.js), for the page that tells the student. `aside`: moved out of the way, unchanged, because they said so. */
  async nxKept({ action }) {
    await ready; let moved = [];
    if (action === 'aside') {
      // Without the name of its owner, what was collected could be shown to the next student who signs in: it goes along, and is read again.
      moved = await NexusAtRest.setAside((names) => (names.includes(NexusStore.KEYS.scope) ? [...MAPS, 'courses', 'lastSync', 'lastScan', 'nx:index', 'nx:gradesState', 'nx:deskSync', 'nx:deskAssets'] : []));
      if (moved.length && await nx.getScope()) await lockAccount();      // whose it is, the school says once more
    }
    const now = await NexusAtRest.look(); if (now.ok) { await nx.init(); await migrateIds(); }      // what could not be done when the worker started
    return { ok: true, fine: now.ok, why: now.why, names: now.names, moved };
  },
  /** Deletes everything this extension keeps (settings, your notes, collected work). Asked for explicitly by the user. */
  async nxEraseAll() {
    await ready;
    const gen = await generation();
    // Grades already sent are withdrawn from Desk even though everything here is erased: the request itself is kept.
    leaveQuietly(await heldAccount());
    const held = await chrome.storage.local.get([GRADES_SENT, GRADES_CLEAR]);
    let queue = held[GRADES_CLEAR] || [];
    if (held[GRADES_SENT] && held[GRADES_SENT].scope) queue = NexusGradeShare.enqueue(queue, held[GRADES_SENT].scope, Date.now());
    await chrome.storage.local.clear();
    await NexusVault.clear(); await pageStore.clear();
    await chrome.storage.local.set({ 'nx:gen': gen + 1, ...(queue.length ? { [GRADES_CLEAR]: queue } : {}) });      // anything still in flight belongs to what was erased
    await nx.init();
    if (queue.length) {
      // The request survives a closed app, a browser restart and a stopped worker: it is stored, a repeating alarm is set before the first
      // attempt (so it exists even if the worker stops mid-way), and delivery is tried now.
      chrome.alarms?.create('nexus-grades', { delayInMinutes: 1, periodInMinutes: 5 });
      locked(withdrawGrades).catch(() => {});      // started now, not waited for: an app that is closed must not hold the erase screen
    }
    return { ok: true, withdrawing: queue.length > 0 };
  },
};

/** The confirmed account, or null: never a school's address alone, and nothing at all after a sign-out. */
async function currentScope() {
  const scope = await nx.getScope();
  if (!NexusScope.isVerified(scope) || (await chrome.storage.local.get('nx:locked'))['nx:locked']) return null;
  return scope;
}
/** Counts account changes. A result started under an older number is never stored. */
async function generation() { return (await chrome.storage.local.get('nx:gen'))['nx:gen'] || 0; }
async function lockAccount() {
  await unvouch();
  // A page left open from before may have tried to read with a sign-in that is over. That attempt must not hold back the one after signing in.
  await chrome.storage.local.remove(['autoAt', 'needsLogin']);
  if ((await chrome.storage.local.get('nx:locked'))['nx:locked']) return;
  await chrome.storage.local.set({ 'nx:locked': true, 'nx:gen': (await generation()) + 1 });
  await dropRun();
}
/** The account is another one, or nobody's. What its run still sends is not heard any more, so the next account need not wait for it to stop. */
async function dropRun() {
  if (!(await state()).sync?.running) return;
  await handlers.cancelSync();
  await chrome.storage.local.set({ sync: { running: false } });
}

// ---- Schoology's grade report: one page, cached per account ----
let gradesInFlight = null;

/** Asked by the Grades screen, a refresh, or a new page when the saved report is old. Tabs share one request. */
function refreshGrades({ force = false, maxAge = 30 * 60000 } = {}) {
  if (gradesInFlight) return gradesInFlight;
  const run = (async () => {
    await ready;
    if (!(await mayRead())) return { ...NOT_AGREED };
    const scope = await currentScope();
    const { origin } = await state();
    if (!scope || !origin || new URL(origin).host.toLowerCase() !== scope.split('|')[0]) return { ok: false, why: 'account' };
    const key = NexusStore.KEYS.grades(scope), now = Date.now();
    const saved = (await chrome.storage.local.get([key, 'nx:gradesState']));
    const last = saved['nx:gradesState'];
    if (!force && saved[key] && now - saved[key].fetchedAt < maxAge) return { ok: true, fresh: true };
    // A failing page is not hammered, and two presses of Refresh are one request.
    if (last && last.scope === scope && now - last.at < (force ? 15000 : 10 * 60000)) return { ok: !!last.ok, fresh: true, why: last.why };
    const gen = await generation(), proof = await proveOpen(); if (proof !== 'yes') return { ok: false, why: proof === 'no' ? 'account' : 'network' };
    await chrome.storage.local.set({ 'nx:gradesState': { scope, at: now, running: true, ok: false, why: '' } });
    let reply;
    try { await offscreen(); reply = await chrome.runtime.sendMessage({ target: 'offscreen', type: 'grades', origin }); }
    catch (_) { reply = null; }
    reply = reply || { ok: false, why: 'failed' };
    // A report that names nobody is only taken when the school, asked again after it, still names the same student.
    if (reply.ok && !reply.userId && (await askSchool(origin))?.id !== scope.split('|')[1]) reply = { ok: false, why: 'account' };
    return locked(() => commitGrades(reply, { scope, gen, key }));
  })().finally(async () => {
    gradesInFlight = null;
    if (!isRunning((await state()).sync)) await closeOffscreen();
  });
  gradesInFlight = run;
  return run;
}

/** `at`: when the report was read, for one that was read before it came here. */
async function commitGrades(reply, { scope, gen, key, at }) {
  // Signed out or switched while it was on its way: the answer is thrown away.
  if ((await currentScope()) !== scope || (await generation()) !== gen) return { ok: false, why: 'account' };
  if (reply.ok && reply.userId && reply.userId !== scope.split('|')[1]) return { ok: false, why: 'account' };
  // Grades were switched off while it was on its way: it is not wanted any more.
  if (!(await nx.getSettings()).features.grades) { await chrome.storage.local.remove('nx:gradesState'); return { ok: false, why: 'off' }; }
  const now = at || Date.now();
  if (!reply.ok) {
    // The last good report stays; only the note about this attempt changes.
    await chrome.storage.local.set({ 'nx:gradesState': { scope, at: now, running: false, ok: false, why: reply.why || 'failed' } });
    return { ok: false, why: reply.why };
  }
  const before = NexusReport.restore((await chrome.storage.local.get(key))[key]);
  try {
    // Courses and grading periods that have rolled off the page are kept (read-only) instead of disappearing with the replacement.
    const earlier = NexusReport.retain(before, reply.courses, now);
    await withRoom(() => chrome.storage.local.set({ [key]: { fetchedAt: now, courses: reply.courses, earlier }, 'nx:gradesState': { scope, at: now, running: false, ok: true, why: '', counts: reply.counts, dropped: reply.dropped, droppedBy: reply.droppedBy || {} } }));
  } catch (error) {
    await chrome.storage.local.set({ 'nx:gradesState': { scope, at: now, running: false, ok: false, why: 'storage' } }).catch(() => {});
    return { ok: false, why: 'storage' };
  }
  await linkGrades(scope);
  await recordChanges(scope, before).catch(() => {});
  return { ok: true };
}

/** What Schoology's report shows differently from the last time it was read. Only while grade history is on. */
async function recordChanges(scope, before) {
  if (!before || !(await nx.getSettings()).features.gradeHistory || (await currentScope()) !== scope) return;
  const report = NexusReport.restore((await chrome.storage.local.get(NexusStore.KEYS.grades(scope)))[NexusStore.KEYS.grades(scope)]);
  if (!report) return;
  const { courses, items } = await state();
  const { matched } = NexusReport.match(report, { courses, items: Object.values(items), links: (await nx.getData(scope)).reportLinks });
  const found = NexusInsights.changes(before, report, matched, report.fetchedAt);
  if (found.length) await withRoom(() => nx.mutateData(scope, (d) => { NexusOps.apply(d, 'recordChanges', { found }); }));
}

/**
 * Works out which course each report course is, from what is saved now, remembers it, and gives history what
 * Schoology's report said, dated when the report was read. Runs again whenever more becomes known.
 */
async function linkGrades(scope) {
  const key = NexusStore.KEYS.grades(scope);
  const report = NexusReport.restore((await chrome.storage.local.get(key))[key]);
  if (!report || (await currentScope()) !== scope) return;
  const { courses, items } = await state();
  const history = (await nx.getSettings()).features.gradeHistory;
  // Worked out from the data as it is at the moment of writing, so a choice made meanwhile is never overwritten.
  const apply = (d) => {
    const result = NexusReport.match(report, { courses, items: Object.values(items), links: d.reportLinks });
    const links = NexusReport.linksAfter(report, result, d.reportLinks, Date.now());
    let list = d.gradeHistory;
    if (history) for (const [courseId, c] of Object.entries(result.matched)) {
      const seen = (grade, period) => {
        if (!NexusReport.hasGrade(grade) || list.some((e) => e.c === courseId && e.p === period && e.at >= report.fetchedAt)) return;
        list = NexusGradebook.observe(list, { courseId, period, letter: grade.letter, percent: grade.percent, at: report.fetchedAt, src: 'schoology' });
      };
      seen(c.grade, '');
      for (const p of c.periods.filter(NexusReport.NAMED)) seen(p.grade, p.name);
    }
    const changed = !!links || list !== d.gradeHistory;
    if (links) d.reportLinks = links;
    d.gradeHistory = list;
    return changed;
  };
  if (apply(await nx.getData(scope))) await withRoom(() => nx.mutateData(scope, (d) => { apply(d); }));
  // What the report calls Missing goes onto the collected work, so that Nexus Desk and the phone say the same as this extension.
  const { items: all, origin } = await state(), now = NexusReport.match(report, { courses, items: Object.values(all), links: (await nx.getData(scope)).reportLinks });
  if (NexusAssignments.markReported(all, { ...now, fetchedAt: report.fetchedAt }, { origin, courses: new Map((courses || []).map((c) => [String(c.id), c.name])) }).length) await save({ items: all });
}

async function idHosts() { return ((await chrome.storage.local.get('nx:idHosts'))['nx:idHosts']) || {}; }

/**
 * The account a message may read or change. The extension's own pages use the account that is open; a page or frame the one it speaks for, if the
 * school has named it (guard.js, takeStand, before the message waited its turn). Returns { state, scope }; without the school's word scope is null.
 */
async function writeScope(userId, sender) {
  if (whoAsks(sender) === 'own') return { state: 'own', scope: stood.has(sender) ? standOf(sender) : await currentScope() };
  const scope = standOf(sender), host = hostOf(schoolUrl(sender));
  return scope ? { state: 'verified', scope, host } : { state: 'uncertain', scope: null, host };
}

/**
 * Records the account a Schoology page shows. When it changes (another student, another school) what was collected
 * for the previous one is dropped, so one person's courses are never shown as another's. Personal notes stay under
 * the account they were written for. When the account cannot be told, nothing is changed and the caller must not
 * store what it saw.
 */
async function trackScope(origin, userId) {
  await ready;
  let host = '';
  try { host = new URL(origin).host; } catch (_) { return { state: 'uncertain', scope: null }; }
  const hosts = await idHosts();
  const who = NexusScope.resolve(hosts, host, userId);
  if (!who.scope) return who;
  if ((await said(who.host, 60000)) !== String(userId)) return { state: 'uncertain', scope: null, host: who.host };
  if (!hosts[who.host]) await chrome.storage.local.set({ 'nx:idHosts': { ...hosts, [who.host]: true } });
  const previous = await nx.getScope();
  await chrome.storage.local.remove('nx:locked');
  if (previous === who.scope) return who;
  await chrome.storage.local.set({ 'nx:gen': (await generation()) + 1 });
  if (NexusScope.changed(previous, who.scope)) {
    // Nothing that belonged to the previous account carries on: its run is stopped and its walk of older materials is forgotten.
    await dropRun();
    await chrome.storage.local.remove([...MAPS, 'lastScan', 'lastSync', 'lastAutoSend', 'courses', 'needsLogin', 'autoSend', 'nx:index', 'indexRun', 'autoAt', 'nx:gradesState', 'storageNote', 'nx:deskSync', 'nx:deskAssets']);
  }
  await nx.setScope(who.scope);
  return who;
}

async function afterSettings(settings) {
  if (!settings.features.notifications) return;
}

/** Remembers each grade Schoology showed, and the changes between looks. Off unless the student turned it on. */
async function recordGrades(known, found, now) {
  await ready;
  const s = await nx.getSettings();
  if (!s.features.gradeHistory) return;
  const scope = await currentScope();
  if (!scope) return;
  const events = [];
  const seen = {};
  for (const item of found) {
    if (!item.grade) continue;
    const id = item.schoologyId;
    seen[id] = item.grade;
  }
  await nx.mutateData(scope, (d) => {
    for (const item of found) {
      if (!item.grade) continue;
      const id = item.schoologyId;
      const before = d.seenGrades[id];
      if (before === item.grade) continue;
      events.push({ id, title: String(item.title || '').slice(0, 150), courseId: item.courseId || '', courseName: String(item.courseName || '').slice(0, 100), from: before || '', to: item.grade, at: now });
    }
    NexusOps.apply(d, 'markSeenGrades', { map: seen });
    NexusOps.apply(d, 'pushHistory', { events });
  });
  if (events.length && s.features.notifications) await notifyGrades(events, s).catch(() => {});
}

/** Optional. Needs the notifications permission, which is requested only when the student turns this on. */
async function notifyGrades(events, s) {
  if (!chrome.notifications || !(await chrome.permissions.contains({ permissions: ['notifications'] }))) return;
  const first = events.slice(0, 1)[0];
  const message = s.notifications.hideValues || s.grades.hidden
    ? `${events.length} grade${events.length === 1 ? '' : 's'} updated. Open Nexus to see ${events.length === 1 ? 'it' : 'them'}.`
    : `${first.title}: ${first.to}${events.length > 1 ? ` and ${events.length - 1} more` : ''}`;
  chrome.notifications.create(`nexus-grades-${Date.now()}`, { type: 'basic', iconUrl: chrome.runtime.getURL('icons/icon128.png'), title: 'Nexus', message });
}

/** Messages from the hidden sync page. */
const fromSync = {
  async progress({ progress }) {
    const { sync } = await state();
    // Written at most about once a second (and at once when the phase changes): the screens redraw on every write.
    const t = Date.now();
    if (sync?.running && (t - lastBeat > 1000 || sync.progress?.phase !== progress.phase) && (await sameAccount(sync))) { lastBeat = t; await chrome.storage.local.set({ sync: { ...sync, heartbeat: t, progress } }); }
  },
  async partial({ items }) { if (await sameAccount((await state()).sync)) await remember(items); },
  /** The course list is saved the moment it is read, so the cards can be drawn long before the run ends. */
  async courses({ courses }) {
    const st = await state();
    if (!(await sameAccount(st.sync)) || !Array.isArray(courses)) return;
    await chrome.storage.local.set({ courses: mergeCourses(st.courses, courses, [], Date.now(), 'discover') });
  },
  finished: ({ result }) => finishSync(result),
};
/** Only the run that is going on may be heard. One that was replaced can still have an answer on its way. */
async function fromThisRun(message) { const { sync } = await state(); return !!sync?.running && !!sync.run && sync.run === message.run; }

/** Reads one page through an open Schoology tab, for when the sync page isn't signed in. */
async function tabFetch(url) {
  const { origin: open } = await state(), origin = new URL(url).origin;
  if ((origin !== open && !asking.has(origin)) || !schoolOrigin(url)) return { ok: false };
  for (const tab of await chrome.tabs.query({ url: `${origin}/*` })) {
    // A tab the browser has put to sleep never answers; the run must not wait for it.
    const reply = await Promise.race([chrome.tabs.sendMessage(tab.id, { type: 'fetch', url }).catch(() => null), new Promise((r) => setTimeout(r, 25000))]);
    if (reply?.ok) return reply;
  }
  return { ok: false };
}

chrome.runtime.onMessage.addListener((message, sender, reply) => {
  if (sender.id !== chrome.runtime.id || message.target === 'offscreen') return;
  if (!mayAsk(message, sender)) return;
  if (typeof cloudGlance === 'function' && !['nxAccount', 'nxRing'].includes(message.type) && message.target !== 'worker') cloudGlance().catch(() => {});
  if (message.target === 'worker') {
    if (message.type === 'tabFetch') { tabFetch(message.url).then(reply); return true; }
    if (!Object.hasOwn(fromSync, message.type)) return;
    locked(async () => { if (await fromThisRun(message)) await fromSync[message.type](message); else if (message.type === 'finished' && !(await state()).sync?.running) await closeOffscreen(); }).then(() => reply({ ok: true }), (error) => reply({ ok: false, error: String(error) }));
  } else if (message.type === 'native') {
    if (message.message?.type !== 'ping') return;
    native(message.message).then(reply);
  } else if (Object.hasOwn(guardHandlers, message.type)) {
    ready.then(() => guardHandlers[message.type](message, sender)).then(reply, () => reply({ ok: false }));
  } else if (message.type === 'nxParts') {
    putParts(message.name, sender).then((ok) => reply({ ok }), () => reply({ ok: false }));
  } else if (message.type === 'nxGrades') {
    // Not under the storage lock: a slow page must not hold up saving a note.
    (async () => {
      await takeStand(message, sender); const who = await writeScope(message.userId, sender);
      if (!who.scope || who.scope !== (await currentScope())) return { ok: false, why: 'account' };
      return refreshGrades({ force: !!message.force });
    })().then(reply, () => reply({ ok: false, why: 'failed' }));
  } else if (message.type === 'nxFeedback') {
    // Nor this: a network that lets nothing through may keep it waiting.
    ready.then(() => takeStand(message, sender)).then(() => (claims(message, sender) && standOf(sender) === null ? { ok: false, code: 'unproven', error: 'Nexus could not confirm which Schoology account this is, so nothing was sent.' } : handlers.nxFeedback(message, sender))).then(reply, () => reply({ ok: false, error: 'Something went wrong in Nexus.' }));
  } else if (Object.hasOwn(handlers, message.type)) {
    // The school is asked first where a page's word about its account matters. It is not waited for under the lock, so a slow school holds up no note.
    ready.then(() => takeStand(message, sender)).then(() => locked(async () => {
      // What works on the open account without naming it needs that account to be the frame's, or the one the page of ours has on its screen.
      if (claims(message, sender) && standOf(sender) === null) return { ok: false, code: 'unproven', error: 'Nexus could not confirm which Schoology account this is, so it did nothing.' };
      return handlers[message.type](message, sender);
    })).then(
      (result) => reply(result || { ok: true }),
      (error) => reply({ ok: false, error: String(error?.message || error) }));
  } else {
    return;
  }
  return true;
});

/** Watches a running sync: one whose page stopped answering is recorded as interrupted instead of showing "reading" forever. */
async function watchdog() {
  const { sync } = await state();
  if (!sync?.running) return;
  if (isRunning(sync) || (await stillReading(sync))) { chrome.alarms?.create('nexus-watch', { delayInMinutes: 1 }); return; }
  await noteInterrupted();
  await closeOffscreen();
}

/** One slice of the background walk, only when nothing else is running and the account is still the one it was for. */
async function indexSlice() {
  const st = await state(); const settings = await nx.getSettings();
  const idx = st['nx:index'];
  if (!settings.sync.index || !idx || !['pending', 'running'].includes(idx.status) || st.needsLogin || !st.origin || !st.courses.length) return;
  if (idx.scope !== (await currentScope())) { await chrome.storage.local.remove('nx:index'); return; }
  if (isRunning(st.sync)) { scheduleIndex(1); return; }
  await startSync({ mode: 'index' });
}

chrome.alarms?.onAlarm.addListener((alarm) => {
  // In the background a sign-in that ran out closes nothing; it only is not read with.
  const asked = (work) => ready.then(() => proveOpen({ keep: true })).then(() => locked(work)).catch(() => {});
  if (alarm.name === 'nexus-sync') asked(onAlarm);
  else if (alarm.name === 'nexus-watch') locked(watchdog);
  else if (alarm.name === 'nexus-index') asked(indexSlice);
  else if (alarm.name === 'nexus-desk') locked(shareRound).catch(() => {});
  else if (alarm.name === 'nexus-grades') withdrawSoon();
  else if (alarm.name === 'nexus-cloud') cloudRound();
  else if (alarm.name === 'nexus-put') putRound();
});
// A reload or update ends any run (its hidden page goes with it), so a run left marked as running is recorded as interrupted at once.
chrome.runtime.onInstalled?.addListener(() => { ready.catch(() => {}); locked(async () => { await recover(); await schedule(); const { 'nx:index': idx } = await state(); if (idx && ['pending', 'running'].includes(idx.status)) scheduleIndex(1); }); });
chrome.runtime.onStartup?.addListener(() => locked(async () => {
  // A sync can't survive the browser closing. Safari also says this when only its background page begins again.
  await recover();
  await schedule();
  const { 'nx:index': idx } = await state();
  if (idx && ['pending', 'running'].includes(idx.status)) scheduleIndex(1);
  withdrawSoon();
}));
importScripts('cloud.js');
