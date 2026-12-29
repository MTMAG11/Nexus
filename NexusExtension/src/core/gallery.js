// Where the themes of the gallery come from. A source answers page by page, so a gallery of hundreds is never loaded at once, and it hands over
// data only: every theme passes NexusThemes.validate, which keeps the known fields and nothing else, so a theme can never carry code or an address.
// The community source is the place for the future online gallery (docs/theme-packs.md). It is closed: nothing here asks the network for anything.
(function (root) {
  'use strict';
  const PAGE = 24;
  /** What an entry of any source has to be: { theme, by, tags }. Returns the checked entry, or null. */
  function check(entry) {
    if (!entry || typeof entry !== 'object') return null;
    const r = root.NexusThemes.validate({ ...entry.theme, id: undefined }); if (!r.ok) return null;
    const words = (s, n) => String(typeof s === 'string' ? s : '').replace(/[<>\u0000-\u001f]/g, '').trim().slice(0, n);
    return { theme: r.theme, by: words(entry.by, 40), tags: words(entry.tags, 160) };
  }
  /** A source over a list that is already here. `find({ query, base, cursor })` answers { items, next }. */
  function listed(list) {
    const items = list.map(check).filter(Boolean);
    return { open: false, items, find({ query = '', base = '', cursor = 0 } = {}) {
      const w = String(query).toLowerCase().split(/\s+/).filter(Boolean), all = items.filter((x) => (!base || x.theme.base === base) && w.every((y) => `${x.theme.name} ${x.by} ${x.tags}`.toLowerCase().includes(y)));
      return { items: all.slice(cursor, cursor + PAGE), next: cursor + PAGE < all.length ? cursor + PAGE : null };
    } };
  }
  root.NexusGallery = { PAGE, check, listed, community: listed([]) };
})(globalThis);
