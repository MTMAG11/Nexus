// On a phone the extension and Nexus belong to the same person, and Nexus says which account it has open. When that is the one signed in here, the two are
// connected without asking, through the same exchange as with Nexus Desk on a Mac. Whoever disconnects it in the settings stays disconnected.
// Loaded after background.js, only in the Safari build.
(() => {
  'use strict';
  const DONE = 'nx:phoneLinked'; let busy = false, port = null;
  const listen = () => {
    if (port || typeof chrome.runtime.connectNative !== 'function') return;
    try { port = chrome.runtime.connectNative(HOST); port.onMessage.addListener(() => shareSoon(0)); port.onDisconnect.addListener(() => { port = null; }); } catch (_) { port = null; }      // Safari has no such line: there the round every two minutes does it
  };
  const meet = async () => {
    if (busy) return; busy = true;
    try {
      await ready;
      const scope = await currentScope(); if (!scope) return;
      const hello = await nativeCall({ type: 'ping' }); if (!hello.ok || hello.hub !== scope) return;
      listen();
      if ((await nx.getData(scope)).shared.linked) return shareSoon(0);
      const done = (await chrome.storage.local.get(DONE))[DONE] || []; if (done.includes(scope)) return;
      await nx.setSettings((s) => NexusSettings.merge(s, { features: { desk: true }, onboarded: true, seenVersion: chrome.runtime.getManifest().version_name || chrome.runtime.getManifest().version }));      // Nexus has welcomed them already
      const r = await handlers.nxDeskSync({ action: 'link' }); if (!r || !r.ok) return;
      await handlers.nxDeskSync({ action: 'calendarOn' });
      await chrome.storage.local.set({ [DONE]: [...done, scope] });
    } catch (_) { /* tried again with the next page */ } finally { busy = false; }
  };
  // A page has said who is signed in, or somebody else is.
  chrome.storage.onChanged.addListener((c, area) => { if (area === 'local' && Object.keys(c).some((k) => k === 'nx:gen' || k === 'nx:locked' || k === 'nx:scope')) setTimeout(meet, 300); });
  meet();
})();
