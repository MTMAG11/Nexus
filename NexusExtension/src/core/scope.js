// Which Schoology account and school the data belongs to, so two people sharing a browser never see each other's data.
(function (root) {
  'use strict';

  /** "host|userId". */
  function scopeKey(origin, userId) {
    let host = 'unknown';
    try { host = new URL(origin).host.toLowerCase(); } catch (_) { /* keep unknown */ }
    return host + '|' + (/^\d{1,12}$/.test(String(userId || '')) ? String(userId) : 'unknown-user');
  }

  /**
   * The signed-in user's id, read only from the page's own header and account menu. A link to a teacher or classmate in
   * the page body does not count, and when those places name more than one id the answer is "unknown".
   */
  function detectUser(doc) {
    const found = new Set();
    const links = doc.querySelectorAll('#header a[href*="/user/"], header a[href*="/user/"], nav a[href*="/user/"], .user-menu a[href*="/user/"], a[href^="/user/"][class*="profile"]');
    for (const a of links) {
      if (a.closest('#main, #main-inner, #center-wrapper, [role="main"], main, article')) continue;
      const m = /\/user\/(\d{1,12})(?:\/|$|\?)/.exec(a.getAttribute('href') || '');
      if (m) found.add(m[1]);
    }
    return found.size === 1 ? [...found][0] : null;
  }

  /**
   *  - verified:  the page shows an account id. Only this gives a place to read or write personal data.
   *  - uncertain: no id can be read (signed out, still loading, another layout). Nothing personal is shown or written.
   * Versions before 1.3.0 also filed data under the school's address alone; see isVerified and the legacy recovery.
   */
  function resolve(idHosts, host, userId) {
    const h = String(host || '').toLowerCase();
    if (h && /^\d{1,12}$/.test(String(userId || ''))) return { state: 'verified', scope: `${h}|${userId}`, host: h };
    return { state: 'uncertain', scope: null, host: h };
  }

  const isVerified = (scope) => /^[^|]+\|\d{1,12}$/.test(String(scope || ''));

  /** Anything collected under `prev` must not be shown as `next`'s. That includes data filed before an id was known. */
  const changed = (prev, next) => !!prev && !!next && prev !== next;

  root.NexusScope = { scopeKey, detectUser, resolve, changed, isVerified };
})(globalThis);
