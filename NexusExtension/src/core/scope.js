// Which Schoology account and school the data belongs to, so two people sharing a browser never see each other's data.
(function (root) {
  'use strict';

  /** "host|userId". */
  function scopeKey(origin, userId) {
    let host = 'unknown';
    try { host = new URL(origin).host.toLowerCase(); } catch (_) { /* keep unknown */ }
    return host + '|' + (/^\d{1,12}$/.test(String(userId || '')) ? String(userId) : 'unknown-user');
  }

  const idsIn = (text, pattern) => [...text.matchAll(pattern)].map((m) => m[1]);
  const only = (ids) => (new Set(ids).size === 1 ? ids[0] : null);
  const UID = /"uid"\s*:\s*"?(\d{1,12})(?![\d.])/g;      // the quote before uid keeps "parentUid" and the like out

  /**
   * The signed-in user's id.
   *  1. Schoology's own navigation data, on the page from the start (window.siteNavigationUiProps). The visible header
   *     has no profile link until the name menu is opened.
   *  2. Without it: the page settings (Drupal.settings, the immersive reader) and profile links in the header. A link to
   *     a teacher or classmate in the page body never counts.
   * When a source names more than one id, or the sources disagree, the answer is "unknown".
   */
  function detectUser(doc) {
    const scripts = [...doc.querySelectorAll('script:not([src])')].map((s) => s.textContent || '');
    const nav = scripts.filter((t) => /^\s*window\.siteNavigationUiProps\s*=/.test(t)).flatMap((t) => idsIn(t, UID));
    const settings = [], reading = [];
    for (const t of scripts) {
      if (/jQuery\.extend\(\s*Drupal\.settings\b/.test(t)) settings.push(...idsIn(t, UID));
      const reader = t.indexOf('window.sgyImmersiveReader');
      if (reader >= 0) reading.push(...idsIn(t.slice(reader, reader + 2000), /["']?\buserId["']?\s*[:=]\s*["']?(\d{1,12})(?![\d.])/g));
    }
    if (nav.length) {
      // Another of Schoology's own sources naming only other people is a contradiction, not something to outvote.
      const id = only(nav);
      return id && [settings, reading].every((list) => !list.length || list.includes(id)) ? id : null;
    }
    const found = [...settings, ...reading];
    const links = doc.querySelectorAll('#header a[href*="/user/"], header a[href*="/user/"], nav a[href*="/user/"], .user-menu a[href*="/user/"], a[href^="/user/"][class*="profile"]');
    for (const a of links) {
      if (a.closest('#main, #main-inner, #center-wrapper, [role="main"], main, article')) continue;
      const m = /\/user\/(\d{1,12})(?:\/|$|\?)/.exec(a.getAttribute('href') || '');
      if (m) found.push(m[1]);
    }
    return only(found);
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
