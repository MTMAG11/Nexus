// Which Schoology account and school the data belongs to, so two people sharing a browser never see each other's data.
(function (root) {
  'use strict';

  /** "host|userId". */
  function scopeKey(origin, userId) {
    let host = 'unknown';
    try { host = new URL(origin).host.toLowerCase(); } catch (_) { /* keep unknown */ }
    return host + '|' + (/^\d{1,12}$/.test(String(userId || '')) ? String(userId) : 'unknown-user');
  }

  /** The signed-in user's id from the profile link in the page header, or null when the page does not show one. */
  function detectUser(doc) {
    const links = doc.querySelectorAll('#header a[href*="/user/"], nav a[href*="/user/"], .user-menu a[href*="/user/"], a[href^="/user/"][class*="profile"]');
    for (const a of links) {
      const m = /\/user\/(\d{1,12})(?:\/|$|\?)/.exec(a.getAttribute('href') || '');
      if (m) return m[1];
    }
    return null;
  }

  /**
   * Decides which account a page is. `idHosts` lists the schools where an account id has been read at least once.
   *  - verified:  the page shows an account id.
   *  - host-only: no id is shown and none has ever been readable at this school, so the school is the only identity there is.
   *  - uncertain: an id used to be readable here but is not now (signed out, another page layout). Nothing account-specific
   *               may be shown or written until an id is read again.
   */
  function resolve(idHosts, host, userId) {
    const h = String(host || '').toLowerCase();
    if (!h) return { state: 'uncertain', scope: null, host: h };
    if (/^\d{1,12}$/.test(String(userId || ''))) return { state: 'verified', scope: `${h}|${userId}`, host: h };
    if (idHosts && idHosts[h]) return { state: 'uncertain', scope: null, host: h };
    return { state: 'host-only', scope: `${h}|unknown-user`, host: h };
  }

  /** Is `next` a different signed-in person or school than `prev`? Unknown users never count as a switch within a school. */
  function changed(prev, next) {
    if (!prev || !next || prev === next) return false;
    const [ph, pu] = prev.split('|'), [nh, nu] = next.split('|');
    if (ph !== nh) return true;
    return pu !== 'unknown-user' && nu !== 'unknown-user' && pu !== nu;
  }

  root.NexusScope = { scopeKey, detectUser, resolve, changed };
})(globalThis);
