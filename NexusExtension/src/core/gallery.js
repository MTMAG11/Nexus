// Where the themes of the gallery come from. A source answers page by page, so a gallery of hundreds is never loaded at once, and it hands over
// data only: every theme passes NexusThemes.validate, which keeps the known fields and nothing else, so a theme can never carry code or an address.
// The community source is the place for the future online gallery (docs/theme-packs.md). It is closed: nothing here asks the network for anything.
(function (root) {
  'use strict';
  const PAGE = 24;
  /** The words a shared theme can carry. A short list, so that it is the same in every Nexus and there is nothing to read through before it is shown. */
  const TAGS = ['calm', 'cozy', 'bright', 'minimal', 'colorful', 'nature', 'ocean', 'space', 'city', 'retro', 'soft', 'seasonal', 'focus'];
  /** What somebody gave to Nexus, in words. Never a number or a level. */
  const BADGES = { maker: 'Theme maker', helper: 'Helped a school', picked: 'Picked by Nexus', early: 'Here from the start', team: 'Nexus' };
  /** What an entry of any source has to be: { theme, id, rev, by, license, tags }. Returns the checked entry, or null. */
  function check(entry) {
    if (!entry || typeof entry !== 'object') return null;
    const r = root.NexusThemes.validate({ ...entry.theme, id: undefined }); if (!r.ok) return null;
    const words = (s, n) => String(typeof s === 'string' ? s : '').replace(/[<>\u0000-\u001f]/g, '').trim().slice(0, n);
    const origin = root.NexusThemes.about({ ...r.theme.about, by: entry.by || (r.theme.about || {}).by, license: entry.license || (r.theme.about || {}).license }); if (origin) r.theme.about = origin;
    return { id: words(entry.id, 40), rev: Number.isInteger(entry.rev) && entry.rev > 0 ? entry.rev : 1, theme: r.theme, by: words(entry.by, 40) || (origin || {}).by || '', license: (origin || {}).license || '', tags: words(entry.tags, 160).toLowerCase().split(/\s+/).filter((t, i, l) => TAGS.includes(t) && l.indexOf(t) === i).slice(0, 4).join(' '),
      picked: entry.picked === true, maker: /^[a-f0-9]{12}$/.test(entry.maker) ? entry.maker : '', badges: (Array.isArray(entry.badges) ? entry.badges : []).filter((b) => Object.hasOwn(BADGES, b)).slice(0, 5), from: entry.from && typeof entry.from === 'object' ? { name: words(entry.from.name, 60), by: words(entry.from.by, 40) } : null };
  }
  /** The published theme one was made from, as the service wants it: its number and the revision that was taken, whose terms count. Themes taken before revisions were noted have only the number. */
  const origin = (theme) => { const m = /^nexus:([a-f0-9]{12}(?:\.[1-9]\d{0,5})?)$/.exec(((theme || {}).about || {}).source || ''); return m ? m[1] : ''; };
  /** A source over a list that is already here. `find({ query, base, cursor })` answers { items, next }. */
  function listed(list) {
    const items = list.map(check).filter(Boolean);
    return { open: false, items, find({ query = '', base = '', cursor = 0 } = {}) {
      const w = String(query).toLowerCase().split(/\s+/).filter(Boolean), all = items.filter((x) => (!base || x.theme.base === base) && w.every((y) => `${x.theme.name} ${x.by} ${x.tags}`.toLowerCase().includes(y)));
      return { items: all.slice(cursor, cursor + PAGE), next: cursor + PAGE < all.length ? cursor + PAGE : null };
    } };
  }
  root.NexusGallery = { PAGE, TAGS, BADGES, check, origin, listed, community: listed([]) };
})(globalThis);
