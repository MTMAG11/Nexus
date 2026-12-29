// On a phone the extension and Nexus belong to the same person. When Nexus has the account that is signed in here, the two are connected without asking,
// through the same exchange as with Nexus Desk on a Mac. Whoever disconnects it in the settings stays disconnected.
// Loaded after background.js, only in the Safari build.
(() => {
  'use strict';
  const OFF = 'nx:phoneOff'; let busy = false, port = null;
  const refused = async () => (await chrome.storage.local.get(OFF))[OFF] || [];
  // One phone may hold several accounts, so every request says whose it is.
  const plain = nativeCall;
  nativeCall = async (m) => { const scope = m.account || (m.payload && m.payload.account) ? null : await currentScope(); return plain(scope ? { ...m, account: accountOf(scope) } : m); };
  const choose = async (on) => { const scope = await currentScope(); if (!scope) return; const others = (await refused()).filter((s) => s !== scope); await chrome.storage.local.set({ [OFF]: on ? others : [...others, scope] }); };

  // --- Inside Nexus itself (hello.reads) the app reads Schoology, for both: nothing is asked of the school twice, and there is one answer to "may my
  // grades be read" and one record of them. In Safari none of this applies: there the extension reads for itself, as in any browser.
  const READ = 'nx:appRead', SCANS = ['full', 'quick', 'discover', 'current', 'force', undefined];
  let hello = null, asked = null;
  /** What Nexus says of itself. Kept for a minute: every page that opens asks. */
  const host = (fresh) => { if (fresh || !asked || Date.now() - asked.at > 60000) asked = { at: Date.now(), answer: nativeCall({ type: 'ping' }).then((h) => (hello = h), () => null) }; return asked.answer; };
  const had = async (scope) => { const h = (await chrome.storage.local.get(READ))[READ]; return h && h.scope === scope ? h : { scope, since: 0, lines: 0, erased: 0 }; };
  /** Asks the app to read, and shows it as going on. What it finds comes with `take`. */
  const appReads = async (force) => {
    const r = await nativeCall({ type: 'read', force }); if (!r.ok) return { ok: false, error: r.error || 'Nexus did not answer.' };
    const now = Date.now(), { sync } = await state();
    if (r.reading && !isRunning(sync)) await chrome.storage.local.set({ sync: { running: true, app: true, mode: 'quick', startedAt: now, heartbeat: now, progress: { phase: 'courses' }, scope: await currentScope(), gen: await generation() } });
    soon(1000); return { ok: true, already: !r.reading };
  };
  const scan = startSync;
  startSync = async (o = {}, force = false) => {
    const h = await host(); if (!h || !h.reads) return scan(o);
    if (h.hub !== await currentScope()) return { ok: false, error: 'Another account is open in Nexus.' };
    if (o.mode === 'index') { const { 'nx:index': i } = await state(); if (i) await chrome.storage.local.set({ 'nx:index': { ...i, status: 'done' } }); return { ok: true }; }      // the app walks through every folder itself
    return SCANS.includes(o.mode) && !o.ids && !o.only ? appReads(force) : scan(o);
  };
  const byHand = handlers.startSync; handlers.startSync = async (m, ...rest) => { const h = await host(); return h && h.reads ? startSync(m, true) : byHand.call(handlers, m, ...rest); };
  const refresh = handlers.nxRefresh; handlers.nxRefresh = async (...a) => { const h = await host(); return h && h.reads ? startSync({ mode: 'quick' }, true) : refresh.call(handlers, ...a); };
  const report = refreshGrades;
  refreshGrades = async (o = {}) => { const h = await host(); if (!h || !h.reads) return report(o); if (o.force && h.hubGrades) await appReads(true); return { ok: true, fresh: true }; };
  /** Files what the app has read since, by the same steps as a reading of its own. Holds the lock. */
  const take = async () => {
    const scope = await currentScope(); if (!scope || !hello || !hello.reads || hello.hub !== scope) return;
    let h = await had(scope);
    if ((hello.erased || 0) > h.erased) {                       // "erase my recorded grades" was said to both
      await nx.mutateData(scope, (d) => { NexusOps.apply(d, 'clearGradeHistory', {}); NexusOps.apply(d, 'clearHistory', {}); }); await chrome.storage.local.remove(NexusStore.KEYS.grades(scope));
      const { items } = await state(); for (const i of Object.values(items)) delete i.grade; await chrome.storage.local.set({ items });
      h = { ...h, erased: hello.erased, lines: 0 }; await chrome.storage.local.set({ [READ]: h });
    }
    const r = await nativeCall({ type: 'reading', since: h.since, lines: h.lines }); if (!r.ok || (await currentScope()) !== scope) return;
    const gen = await generation(), key = NexusStore.KEYS.grades(scope), { sync } = await state();
    if (r.run) {
      if (isRunning(sync) && !sync.app) return soon(5000);      // the student is having single pages read again: after that
      await chrome.storage.local.set({ sync: { ...(sync && sync.app ? sync : {}), running: true, app: true, mode: r.run.mode, startedAt: r.at, heartbeat: Date.now(), scope, gen } });
      await finishSync(r.run);
      const { lastSync } = await state(); if (lastSync) await chrome.storage.local.set({ lastSync: { ...lastSync, at: r.at, ...(lastSync.fullAt ? { fullAt: r.at } : {}) } });
      h.since = r.at;
    }
    if (r.report) await commitGrades({ ok: true, userId: scope.split('|')[1], ...r.report }, { scope, gen, key, at: r.reportAt });
    if (r.history) {
      // Readings the app recorded that are not here. Only ever added; one that both have is one.
      const name = (e) => JSON.stringify([e.c, e.p, e.at]);
      await withRoom(() => nx.mutateData(scope, (d) => { const here = new Set(d.gradeHistory.map(name)), more = r.history.filter((e) => !here.has(name(e))).map((e) => ({ ...e, src: 'schoology' })); if (more.length && d.gradeHistory.length + more.length <= 20000) d.gradeHistory = [...d.gradeHistory, ...more].sort((a, b) => a.at - b.at); }));
      h.lines = r.lines;
    }
    await chrome.storage.local.set({ [READ]: h });
    const s = (await state()).sync;
    if (s && s.app && s.running) { if (r.reading) { await chrome.storage.local.set({ sync: { ...s, heartbeat: Date.now() } }); soon(4000); } else await chrome.storage.local.set({ sync: { running: false }, needsLogin: r.problem === 'login' }); }
  };
  /** The app's answer about grades is the answer. What the student had chosen to see comes back with a yes. */
  const agree = async (s) => {
    const on = hello.hubGrades === true, f = s.features;
    if (s.deskShare.grades === on && f.gradeHistory === on && (on || !f.grades) && (!on || f.grades || (await chrome.storage.local.get('nx:appGrades'))['nx:appGrades'] === true)) return;
    await settings.call(handlers, { patch: { features: { gradeHistory: on, grades: on }, deskShare: { grades: on } } }); await chrome.storage.local.set({ 'nx:appGrades': on });
  };
  /** One eye for the whole app: grades covered in Nexus are covered here, and the other way round. */
  const cover = async (s) => {
    if (typeof hello.hidesGrades === 'boolean' && s.grades.hidden !== hello.hidesGrades) await settings.call(handlers, { patch: { grades: { hidden: hello.hidesGrades } } });
  };
  /** What this extension keeps is part of the app's backup, and comes back with it. */
  const keep = async () => {
    const scope = await currentScope(); if (!scope || hello.hub !== scope) return;
    if (hello.wants === 'backup') { const b = await handlers.nxBackup({}); if (b.ok) await nativeCall({ type: 'backup', text: b.text }); }
    if (hello.wants !== 'restore') return;
    const w = await nativeCall({ type: 'restoring' }); if (!w.ok) return;
    const r = await handlers.nxRestore({ text: w.text, prefer: w.prefer }); await nativeCall({ type: 'restored', id: w.id, ok: r.ok, error: r.error }); soon(500);
  };

  const settings = handlers.nxSettings;
  handlers.nxSettings = async function (m, ...rest) {
    const p = m && m.patch, said = p && [p.features && p.features.gradeHistory, p.features && p.features.grades === true ? true : undefined, p.deskShare && p.deskShare.grades].find((x) => typeof x === 'boolean');
    if (said !== undefined) { const h = await host(); if (h && h.reads) { await nativeCall({ type: 'consent', grades: said }); asked = null; soon(500); } }
    const eye = p && p.grades && p.grades.hidden;
    if (typeof eye === 'boolean') { const h = await host(); if (h && h.reads) { await nativeCall({ type: 'cover', on: eye }); asked = null; } }
    if (m && m.reset) soon(500);
    const d = m && m.patch && m.patch.features && m.patch.features.desk; if (typeof d === 'boolean') await choose(d); return settings.call(handlers, m, ...rest);
  };
  const sync = handlers.nxDeskSync;
  handlers.nxDeskSync = async function (m, ...rest) {
    if (m.action === 'off' || m.action === 'link') await choose(m.action === 'link');
    return sync.call(handlers, m, ...rest);
  };
  // Inside Nexus itself the app says when something changed there. Safari has no such line: there it is asked for with every page and every two minutes.
  const listen = () => {
    if (port || typeof chrome.runtime.connectNative !== 'function') return;
    try { port = chrome.runtime.connectNative(HOST); port.onMessage.addListener(() => { asked = null; shareSoon(0); soon(); }); port.onDisconnect.addListener(() => { void chrome.runtime.lastError; port = null; }); } catch (_) { port = null; }
  };
  const meet = async () => {
    if (busy) return soon(1000); busy = true;
    try {
      await ready;
      // Nexus on this phone was told whose Schoology to read and has explained it: that is the agreement here too. Safari hears only that it was (`agreed`), since it cannot name anybody yet. A page that is open then says who it is.
      if (!(await mayRead())) { await host(true); if (!hello || !hello.ok || !(hello.hub || hello.agreed)) return; await nx.setSettings((x) => NexusSettings.merge(x, { agreement: { v: NexusUtil.TERMS, at: Date.now() } })); }
      const scope = await currentScope(); if (!scope) return;
      await host(true); if (!hello || !hello.ok || hello.hub !== scope || (await refused()).includes(scope)) return;
      const s = await nx.getSettings();
      if (!s.features.desk) await nx.setSettings((x) => NexusSettings.merge(x, { features: { desk: true }, ...(x.onboarded ? {} : { onboarded: true, seenVersion: chrome.runtime.getManifest().version_name || '' }) }));      // Nexus has welcomed them already
      // Inside Nexus itself the student has answered about grades already; what they say there holds here.
      if (hello.reads) { await locked(() => agree(s)); await cover(s); await locked(take); await locked(keep); }
      listen();
      if ((await nx.getData(scope)).shared.linked) return shareSoon(0);
      const r = await sync.call(handlers, { action: 'link' }); if (!r || !r.ok) return;
      await sync.call(handlers, { action: 'calendarOn' });
    } catch (_) { /* tried again with the next page */ } finally { busy = false; }
  };
  // A page has said who is signed in, or somebody else is.
  // Being asked again never puts it off: whoever asks often would otherwise wait for ever.
  let due = 0, when = 0; const soon = (ms = 300) => { const t = Date.now() + ms; if (due && when <= t) return; clearTimeout(due); when = t; due = setTimeout(() => { due = 0; meet(); }, ms); };
  chrome.storage.onChanged.addListener((c, area) => { if (area === 'local' && ['nx:gen', 'nx:locked', 'nx:scope'].some((k) => k in c)) soon(); });
  chrome.alarms?.onAlarm.addListener((a) => { if (a.name === 'nexus-desk') soon(); });
  // Nexus may come to the phone long after the extension: a page that opens is a moment to look, not more than every ten minutes.
  // Until it may read, every page that opens is such a moment.
  let looked = 0, may = false; mayRead().then((v) => { may = v; }); chrome.storage.onChanged.addListener((c, area) => { if (area === 'local' && c['nx:settings']) mayRead().then((v) => { may = v; }); });
  chrome.runtime.onMessage.addListener(() => { if (Date.now() - looked > (may ? 600000 : 3000)) { looked = Date.now(); soon(); } return false; });
  // Here a reading runs in this very page, and Safari ends the page when it likes. One that is still marked as running when the page begins ended with the
  // last one; left alone it says "Finding your courses" for a minute and a half and keeps every other from starting. A page's message can arrive before this
  // line, though, and have started a new one: `recover` asks the reader. A reading of the app's goes on without us.
  locked(async () => { const { sync: s } = await state(); if (s && s.running && !s.app) await recover(); }).catch(() => {});
  meet();
})();
