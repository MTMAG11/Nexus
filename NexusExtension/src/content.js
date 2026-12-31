// Runs on Schoology pages: waits for the page to settle, parses it, and reports what it saw.
// It only reads pages you open, plus assignment pages you ask it to open for details.
(() => {
  'use strict';
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  let lastSignature = '';
  let timer = null;

  /** Nothing is read before the student has agreed to it (the welcome's first page). */
  const may = async () => { const r = await chrome.runtime.sendMessage({ type: 'nxRead', keys: ['nx:settings'] }); return !!(r && r.ok) && globalThis.NexusUtil.agreed(r.values['nx:settings']); };

  async function scan(report = true) {
    if (!(await may())) return { pageType: 'unsupported', items: [], warnings: [] };
    const result = globalThis.NexusParser.parse(document, location.href);
    const signature = JSON.stringify([result.pageType, result.items, result.warnings]);
    if (report && (signature !== lastSignature)) {
      lastSignature = signature;
      await chrome.runtime.sendMessage({ type: 'scanned', result, userId: globalThis.NexusScope ? globalThis.NexusScope.detectUser(document) : null });
    }
    return result;
  }

  /** Resolves when the page has stopped changing for a moment (or after a limit). */
  function settled(quiet = 700, limit = 8000) {
    return new Promise((resolve) => {
      let idle = setTimeout(done, quiet);
      const hard = setTimeout(done, limit);
      const observer = new MutationObserver(() => { clearTimeout(idle); idle = setTimeout(done, quiet); });
      observer.observe(document.body, { childList: true, subtree: true });
      function done() { observer.disconnect(); clearTimeout(idle); clearTimeout(hard); resolve(); }
    });
  }

  /** Presses the list's own "more" link until everything is loaded. */
  async function loadAll() {
    for (let i = 0; i < 25; i++) {
      const more = document.querySelector(globalThis.NexusParser.SELECTORS.listMore);
      if (!more || more.offsetParent === null) return true;
      const before = document.querySelectorAll(globalThis.NexusParser.SELECTORS.listRow).length;
      more.click();
      for (let t = 0; t < 40 && document.querySelectorAll(globalThis.NexusParser.SELECTORS.listRow).length === before; t++) await wait(150);
      if (document.querySelectorAll(globalThis.NexusParser.SELECTORS.listRow).length === before) return false;
    }
    return false;
  }

  /** Reads assignment pages on this site, one at a time and gently, with your session. */
  async function details(urls) {
    const found = [], failed = [];
    for (const url of urls.slice(0, 40)) {
      try {
        const target = new URL(url);
        if (target.origin !== location.origin || !/^\/assignment\/\d+$/.test(target.pathname)) continue;
        const response = await fetch(target.href, { mode: 'same-origin', credentials: 'same-origin', signal: AbortSignal.timeout(20000) });
        if (!response.ok) { failed.push(url); continue; }
        // A redirect (sign-in, "access denied", another assignment) must not be read as this one.
        const landed = new URL(response.url || target.href);
        const id = target.pathname.split('/').pop();
        if (landed.origin !== location.origin || !new RegExp(`^/assignments?/${id}(/info)?/?$`).test(landed.pathname)) {
          failed.push(url);
          continue;
        }
        const doc = new DOMParser().parseFromString(await response.text(), 'text/html');
        const result = globalThis.NexusParser.parse(doc, landed.href);
        // Some pages only fill in once scripts run; those have to be opened by hand.
        if (result.items[0]?.due || result.items[0]?.description) found.push(result.items[0]);
        else failed.push(url);
      } catch (_) {
        failed.push(url);
      }
      await wait(400);
    }
    return { found, failed };
  }

  chrome.runtime.onMessage.addListener((message, sender, reply) => {
    if (sender.id !== chrome.runtime.id || !['fetch', 'scan', 'details'].includes(message.type)) return;
    (async () => {
      if (message.type === 'fetch') {
        // For a sync whose own request wasn't signed in. Only the pages a sync reads.
        if (!globalThis.NexusScanner.allowed(message.url, location.origin)) return reply({ ok: false });
        // same-origin mode: a redirect to another site fails before anything is sent there.
        const response = await fetch(message.url, { mode: 'same-origin', credentials: 'same-origin', signal: AbortSignal.timeout(20000) });
        const text = await response.text();
        return reply({ ok: text.length <= 3_000_000, status: response.status, url: response.url, text });
      }
      if (message.type === 'scan') {
        await settled(400, 4000);
        let complete = true;
        if (message.loadAll) { complete = await loadAll(); await settled(400, 4000); }
        lastSignature = '';
        const result = await scan(true);
        reply({ ok: true, result, complete: complete && !result.hasMore });
      } else if (message.type === 'details') {
        reply({ ok: true, ...(await details(message.urls)) });
      }
    })().catch((error) => reply({ ok: false, error: String(error.message || error) }));
    return true;
  });

  // Collect as you browse, including content that arrives after the page loads.
  new MutationObserver(() => {
    clearTimeout(timer);
    timer = setTimeout(() => scan().catch(() => {}), 1200);
  }).observe(document.body, { childList: true, subtree: true });
  settled().then(() => scan()).catch(() => {});
  // A sign-in page means whoever was here has been signed out.
  if (window.top === window && /^\/(login|logout)\b/.test(location.pathname)) chrome.runtime.sendMessage({ type: 'signedOut' }).catch(() => {});
  // So does pressing the school's own Sign out, wherever that leads. Said at once: on the way there may be no page of the school's any more.
  if (window.top === window) addEventListener('click', (e) => { const a = e.isTrusted && e.composedPath().find((x) => x.tagName === 'A' && x.href); if (a && a.origin === location.origin && /^\/logout\b/.test(a.pathname)) chrome.runtime.sendMessage({ type: 'signedOut' }).catch(() => {}); }, true);
  // Once per page load, tell the background this page is open. It alone decides whether anything needs reading (one run for the
  // whole browser, never one per tab), and never on pages where a student is taking a test or submitting work.
  if (window.top === window && !/\/(take|submit|dropbox|login|sso|logout)\b|\/assessment\/|\/quiz\//.test(location.pathname)) {
    let told = false;
    const ensure = async () => { if (told || !(await may())) return; told = true; await chrome.runtime.sendMessage({ type: 'nxEnsure', userId: globalThis.NexusScope ? globalThis.NexusScope.detectUser(document) : null }); };
    setTimeout(() => ensure().catch(() => {}), 1500);
    // Agreed while this page is open: reading begins now, not with the next page.
    chrome.runtime.onMessage.addListener((m, sender) => { if (sender.id === chrome.runtime.id && m.type === 'nxChanged' && m.keys.includes('nx:settings') && !told) ensure().then(() => scan()).catch(() => {}); });
  }
})();
