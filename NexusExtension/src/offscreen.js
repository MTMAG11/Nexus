// Runs a sync in a hidden page, so it carries on when the popup closes. It uses your existing
// Schoology sign-in; no cookie, password or token is ever read or kept.
(() => {
  'use strict';
  let cancelled = false;
  let abortAll = new AbortController();     // cancelling stops requests that are already in flight, not only future ones
  let stopGrades = new AbortController();   // the grade report has its own: a reading that begins must not cut it off
  let running = '';                         // the run that is being read, '' when none
  let stopped = '';                         // the run that was told to stop, also while it still waits for the one before
  let ended = Promise.resolve();            // settles when the run before has let go

  /** Reads a reply without ever holding more than the limit. */
  async function limitedText(response, maxBytes) {
    const reader = response.body.getReader();
    const chunks = [];
    let size = 0;
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      size += value.length;
      if (size > maxBytes) { reader.cancel(); throw Object.assign(new Error('too large'), { tooLarge: true }); }
      chunks.push(value);
    }
    return new Blob(chunks).text();
  }

  /**
   * Redirects within Schoology are followed and the page that answers is checked against the address asked for. A
   * redirect to any other site is refused by this extension's content security policy (connect-src) before a request
   * is made there, and shows up here as a failed request.
   */
  async function direct(url, { timeout, maxBytes, stop = abortAll }) {
    const response = await fetch(url, { credentials: 'include', redirect: 'follow', signal: AbortSignal.any([AbortSignal.timeout(timeout), stop.signal]) });
    return { status: response.status, url: response.url, retryAfter: Number(response.headers.get('retry-after')) || 0,
      text: await limitedText(response, maxBytes) };
  }

  const signedOut = (reply) => /\/(login|sso)\b/.test(new URL(reply.url).pathname) || reply.status === 401 || reply.status === 403;

  async function start(options, run) {
    const tell = (message) => chrome.runtime.sendMessage({ target: 'worker', run, ...message }).catch(() => {});
    let viaTab = false;
    async function fetchPage(url, limits) {
      try { return await fetchPage1(url, limits); }
      catch (error) {
        // A request that took too long, or was cancelled, is a clean "no answer", never an exception that ends the run.
        if (error && error.name === 'TimeoutError') return { status: 0, url, text: '', timedOut: true };
        if (error && error.name === 'AbortError') return { status: 0, url, text: '', aborted: true };
        throw error;
      }
    }
    async function fetchPage1(url, limits) {
      if (!viaTab) {
        const reply = await direct(url, limits);
        // Some browser settings keep the sign-in from extension requests; an open Schoology tab still has it.
        if (!(url.endsWith('/courses') && signedOut(reply))) return reply;
        const other = await chrome.runtime.sendMessage({ target: 'worker', type: 'tabFetch', url });
        if (other?.ok && !signedOut(other)) { viaTab = true; return other; }
        return reply;
      }
      const reply = await chrome.runtime.sendMessage({ target: 'worker', type: 'tabFetch', url });
      return reply?.ok ? reply : { status: 0, url, text: '' };
    }
    try {
      const result = await NexusScanner.run({
        ...options,
        fetchPage,
        // Every page says whose it is. Somebody else signed in while this was reading: what comes now is not this account's.
        parseHTML: (text) => { const doc = new DOMParser().parseFromString(text, 'text/html'), id = options.expect && NexusScope.detectUser(doc); if (id && id !== options.expect) { cancelled = true; throw new Error('account'); } return doc; },
        isCancelled: () => cancelled || running !== run,
        onProgress: (progress) => tell({ type: 'progress', progress }),
        onItems: (items) => tell({ type: 'partial', items }),
        onCourses: (courses) => tell({ type: 'courses', courses }),
      });
      await tell({ type: 'finished', result });
    } catch (error) {
      await tell({ type: 'finished', result: { status: 'failed', complete: false, mode: options.mode, stats: {}, items: [], courses: [], listed: [],
        skipped: [{ path: '', reason: String(error?.message || error).slice(0, 200) }] } });
    } finally {
      if (running === run) running = '';
    }
  }

  /** One request: the school's own answer to who is signed in. Read here, where no page's script can put anything into it. */
  async function whoami(origin) {
    let quiet = false, out = null;
    // Its home page says so. Where that names nobody, two others of its pages are looked at, and then it is not known.
    for (const path of ['/home', '/courses', NexusReport.PATH]) { out = await whoOn(origin, path); if (!out.ok || out.userId) break; quiet = true; }
    return quiet && !out.ok ? { ...out, why: 'silent' } : out;
  }
  async function whoOn(origin, path) {
    const url = origin + path, limits = { timeout: 6000, maxBytes: 3_000_000, stop: stopGrades }; if (!NexusScanner.allowed(url, origin)) return { ok: false, why: 'blocked' };
    const atDoor = (r) => /\/(login|sso)\b/.test(new URL(r.url).pathname), good = (r) => r.status === 200 && new URL(r.url).origin === origin && !atDoor(r), form = (doc) => !!doc.querySelector('input[type="password"]'); let reply, tab = false;
    try { reply = await direct(url, limits); } catch (_) {
      // A district's sign-in is on another site, which this extension may not ask: that the school sends us away is answer enough.
      const sent = await fetch(url, { credentials: 'include', redirect: 'manual', signal: AbortSignal.timeout(4000) }).then((r) => r.type === 'opaqueredirect', () => false);
      reply = { status: 0, url: sent ? origin + '/login' : url, text: '' };
    }
    let doc = good(reply) ? new DOMParser().parseFromString(reply.text, 'text/html') : null;
    if (!doc || form(doc)) {      // some browser settings keep the sign-in from the extension's own requests; a Schoology tab has it
      const other = await chrome.runtime.sendMessage({ target: 'worker', type: 'tabFetch', url }).catch(() => null);
      if (other?.ok) { tab = true; reply = other; doc = good(reply) ? new DOMParser().parseFromString(reply.text, 'text/html') : null; }
    }
    // Being refused (401, 403) is not being signed out: a school that is busy says that too.
    if (!doc) return { ok: false, tab, why: atDoor(reply) ? 'login' : 'network' };
    return form(doc) ? { ok: false, tab, why: 'login' } : { ok: true, tab, direct: !tab, userId: NexusScope.detectUser(doc) };
  }

  /** One request: Schoology's own grade report, parsed here. The raw page is not sent on or kept. */
  async function grades(origin) {
    const url = origin + NexusReport.PATH;
    if (!NexusScanner.allowed(url, origin)) return { ok: false, why: 'blocked' };
    const limits = { timeout: 20000, maxBytes: 3_000_000, stop: stopGrades };
    const signed = (r) => r.status === 200 && new URL(r.url).origin === origin && new URL(r.url).pathname === NexusReport.PATH;
    let reply;
    try { reply = await direct(url, limits); } catch (error) { reply = { status: 0, url, text: '', tooLarge: !!error.tooLarge }; }
    // Only a signed-out answer is worth asking again from a Schoology tab; an error page would just be requested twice.
    const signedOutReply = (r) => r.status === 401 || r.status === 403 || (r.status === 200 && /\/(login|sso)\b/.test(new URL(r.url).pathname));
    if (signedOutReply(reply)) {
      const other = await chrome.runtime.sendMessage({ target: 'worker', type: 'tabFetch', url }).catch(() => null);
      if (other?.ok && signed(other)) reply = other;
    }
    if (reply.tooLarge) return { ok: false, why: 'too-large' };
    if (reply.status === 0) return { ok: false, why: 'network' };
    if (reply.status === 401 || /\/(login|sso)\b/.test(new URL(reply.url).pathname)) return { ok: false, why: 'login' };
    if (reply.status === 403) return { ok: false, why: 'denied' };
    if (!signed(reply)) return { ok: false, why: 'unrecognised' };
    const doc = new DOMParser().parseFromString(reply.text, 'text/html');
    const report = NexusReport.parse(doc);
    return report.ok ? { ok: true, userId: NexusScope.detectUser(doc), courses: report.courses, counts: report.counts, dropped: report.dropped, droppedBy: report.droppedBy } : { ok: false, why: report.why };
  }

  chrome.runtime.onMessage.addListener((message, sender, reply) => {
    if (sender.id !== chrome.runtime.id || message?.target !== 'offscreen') return;
    if (message.type === 'grades') {
      grades(message.origin).then(reply, () => reply({ ok: false, why: 'failed' }));
      return true;
    }
    if (message.type === 'whoami') { whoami(message.origin).then(reply, () => reply({ ok: false, why: 'failed' })); return true; }
    if (message.type === 'who') return reply({ ok: true, reading: running });
    if (message.type === 'run') {
      // The worker decides when a run is over. One it has written off is stopped here, so two never read at once.
      const run = String(message.run || 'run');
      if (running === run) return reply({ ok: true });
      cancelled = true;
      abortAll.abort();
      running = run;
      ended = ended.then(() => {
        if (running !== run) return undefined;
        cancelled = stopped === run;
        abortAll = new AbortController();
        return start(message.options, run);
      }).catch(() => {});
      return reply({ ok: true });
    }
    if (message.type === 'cancel') {
      const was = running;
      stopped = was;
      cancelled = true;
      abortAll.abort();
      stopGrades.abort(); stopGrades = new AbortController();
      // Nothing to stop: saying so lets the worker clear its mark at once.
      return reply({ ok: !!was });
    }
    return undefined;
  });
})();
