// Which Schoology account the cached data belongs to, so two people sharing a browser never see each other's data.
(function (root) {
  'use strict';
  /** "host|userId". The user id comes from the profile link in the page header when there is one. Best effort. */
  function scopeKey(origin, userId) {
    let host = 'unknown';
    try { host = new URL(origin).host.toLowerCase(); } catch (_) { /* keep unknown */ }
    return host + '|' + (/^\d{1,12}$/.test(String(userId || '')) ? String(userId) : 'unknown-user');
  }
  function detectUser(doc) {
    const links = doc.querySelectorAll('#header a[href*="/user/"], nav a[href*="/user/"], .user-menu a[href*="/user/"], a[href^="/user/"][class*="profile"]');
    for (const a of links) {
      const m = /\/user\/(\d{1,12})(?:\/|$|\?)/.exec(a.getAttribute('href') || '');
      if (m) return m[1];
    }
    return null;
  }
  root.NexusScope = { scopeKey, detectUser };
})(globalThis);
(function (root) {
  /** Is `next` a different signed-in person or school than `prev`? Unknown users never count as a switch. */
  root.NexusScope.changed = (prev, next) => {
    if (!prev || !next || prev === next) return false;
    const [ph, pu] = prev.split('|'), [nh, nu] = next.split('|');
    if (ph !== nh) return true;
    return pu !== 'unknown-user' && nu !== 'unknown-user' && pu !== nu;
  };
})(globalThis);
