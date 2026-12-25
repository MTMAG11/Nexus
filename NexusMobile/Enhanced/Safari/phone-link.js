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
  const settings = handlers.nxSettings;
  handlers.nxSettings = async function (m, ...rest) { const d = m && m.patch && m.patch.features && m.patch.features.desk; if (typeof d === 'boolean') await choose(d); return settings.call(handlers, m, ...rest); };
  const sync = handlers.nxDeskSync;
  handlers.nxDeskSync = async function (m, ...rest) {
    if (m.action === 'off' || m.action === 'link') await choose(m.action === 'link');
    return sync.call(handlers, m, ...rest);
  };
  // Inside Nexus itself the app says when something changed there. Safari has no such line: there it is asked for with every page and every two minutes.
  const listen = () => {
    if (port || typeof chrome.runtime.connectNative !== 'function') return;
    try { port = chrome.runtime.connectNative(HOST); port.onMessage.addListener(() => { shareSoon(0); soon(); }); port.onDisconnect.addListener(() => { void chrome.runtime.lastError; port = null; }); } catch (_) { port = null; }
  };
  const meet = async () => {
    if (busy) return; busy = true;
    try {
      await ready;
      const scope = await currentScope(); if (!scope) return;
      const hello = await nativeCall({ type: 'ping' }); if (!hello.ok || hello.hub !== scope || (await refused()).includes(scope)) return;
      const s = await nx.getSettings();
      if (!s.features.desk) await nx.setSettings((x) => NexusSettings.merge(x, { features: { desk: true }, ...(x.onboarded ? {} : { onboarded: true, seenVersion: chrome.runtime.getManifest().version_name || '' }) }));      // Nexus has welcomed them already
      // Inside Nexus itself the student has answered about grades already; what they say there holds here.
      if (typeof hello.hubGrades === 'boolean' && s.deskShare.grades !== hello.hubGrades) await settings.call(handlers, { patch: { deskShare: { grades: hello.hubGrades } } });
      listen();
      if ((await nx.getData(scope)).shared.linked) return shareSoon(0);
      const r = await sync.call(handlers, { action: 'link' }); if (!r || !r.ok) return;
      await sync.call(handlers, { action: 'calendarOn' });
    } catch (_) { /* tried again with the next page */ } finally { busy = false; }
  };
  // A page has said who is signed in, or somebody else is.
  let due = 0; const soon = () => { clearTimeout(due); due = setTimeout(meet, 300); };
  chrome.storage.onChanged.addListener((c, area) => { if (area === 'local' && ['nx:gen', 'nx:locked', 'nx:scope'].some((k) => k in c)) soon(); });
  chrome.alarms?.onAlarm.addListener((a) => { if (a.name === 'nexus-desk') soon(); });
  // Nexus may come to the phone long after the extension: a page that opens is a moment to look, not more than every ten minutes.
  let looked = 0; chrome.runtime.onMessage.addListener(() => { if (Date.now() - looked > 600000) { looked = Date.now(); soon(); } return false; });
  meet();
})();
