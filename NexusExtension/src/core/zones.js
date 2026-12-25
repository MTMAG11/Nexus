// The places a school's clock can follow, and finding one by city, state, country, abbreviation or offset. The Swift copy is
// Shared/Sources/NexusCore/Logic/ZoneBook.swift; Contracts/time-zone-vectors.json is run by both. The list has names only: what a
// clock shows, and when it changes for summer, is always asked of the browser for the moment in question.
(function (root) {
  'use strict';
  const DAY = 86400000;
  const offsetAt = (id, now) => root.NexusAssignments.zoneOffset(id, now);
  const fold = (s) => String(s).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[−–]/g, '-').replace(/[’']/g, '').replace(/[_/,().]/g, ' ').split(' ').filter(Boolean).join(' ');
  const text = (ms) => { const m = Math.abs(ms) / 60000; return m === 0 ? 'GMT' : 'GMT' + (ms < 0 ? '−' : '+') + Math.floor(m / 60) + (m % 60 ? ':' + String(m % 60).padStart(2, '0') : ''); };
  /** The offsets of the year around `now`: two where the clock changes for summer. */
  const yearly = (id, now) => [0, 91, 182, 273].map((d) => offsetAt(id, now + d * DAY));

  let list = null, byID = null, old = null;
  function all() {
    if (!list) {
      list = root.NexusZoneTable.rows.trim().split('\n').map((l) => { const [id, city, country, name, ab, words] = l.split('|'); return { id, city, country, name, abbreviations: ab ? ab.split(' ') : [], words: words ? words.split(', ') : [] }; });
      byID = new Map(list.map((p) => [p.id, p])); old = new Map(root.NexusZoneTable.old.trim().split('\n').map((l) => l.split('>')));
    }
    return list;
  }
  const fixed = (id, ms) => ({ id, city: ms === 0 ? 'UTC' : text(ms), country: '', name: 'All year, no summer time', abbreviations: [], words: [] });
  // The time zone database counts these the other way round: Etc/GMT+8 is eight hours behind.
  const fixedID = (ms) => { const h = ms / 3600000; return h === 0 ? 'Etc/UTC' : Number.isInteger(h) && h >= -12 && h <= 14 ? `Etc/GMT${h < 0 ? '+' : '-'}${Math.abs(h)}` : null; };
  /** The place of a stored name, also an old name (Asia/Calcutta, as Chrome says it) or a fixed offset. Null for a name the browser does not know. */
  function find(id) {
    all(); if (!id || offsetAt(id, 0) === null) return null;
    const p = byID.get(id) || byID.get(old.get(id)); if (p) return p;
    if (id.startsWith('Etc/') || id === 'GMT' || id === 'UTC') return fixed(id, offsetAt(id, 0));
    return { id, city: id.split('/').pop().replace(/_/g, ' '), country: '', name: '', abbreviations: [], words: [] };
  }
  function abbreviation(p, now) {
    if (p.abbreviations.length < 2) return p.abbreviations[0] || '';
    return p.abbreviations[offsetAt(p.id, now) === Math.max(...yearly(p.id, now)) ? 1 : 0];
  }
  const offsetText = (p, now) => text(offsetAt(p.id, now));
  function detail(p, now) { const a = abbreviation(p, now); return [p.name ? p.name + (a ? ` (${a})` : '') : a, p.country].filter(Boolean).join(' · '); }
  const short = (p, now) => p.id.startsWith('Etc/') ? p.city : `${p.city}, ${abbreviation(p, now) || offsetText(p, now)}`;
  function suggested(first) { const seen = new Set(); return [...first.map(find), ...all().slice(0, 13)].filter((p) => p && !seen.has(p.id) && seen.add(p.id)); }

  /** "gmt-8", "utc +5:30", "+0530", "-3" in ms; null for anything that is not an offset a clock can have. */
  function offset(q) {
    const m = /^(?:gmt|utc)? ?([+-]) ?(\d{1,2})(?::?(\d{2}))?$/.exec(q); if (!m || Number(m[2]) > 14 || Number(m[3] || 0) > 59) return null;
    return (Number(m[2]) * 60 + Number(m[3] || 0)) * 60000 * (m[1] === '-' ? -1 : 1) || 0;
  }
  function rank(p, q) {
    const city = fold(p.city), words = p.words.map(fold), ab = p.abbreviations.map(fold), names = [fold(p.country), fold(p.name)];
    if (ab.includes(q) || city === q) return 0;
    if (city.startsWith(q) || words.includes(q)) return 1;
    if (words.some((w) => w.startsWith(q))) return 2;
    if ([...names, ...ab].some((w) => w.startsWith(q))) return 3;
    const parts = [city, fold(p.id), ...words, ...names, ...ab, 'standard daylight summer time zone'].join(' ').split(' ');
    return q.split(' ').every((t) => parts.some((w) => w.startsWith(t))) ? 4 : null;
  }
  /** The best answer first; equally good ones in the list's order. */
  function search(query, now) {
    const q = fold(query); if (!q) return [];
    const order = (l) => l.filter((x) => x[0] !== null).map((x, i) => [...x, i]).sort((a, b) => a[0] - b[0] || a[2] - b[2]).map((x) => x[1]);
    const o = offset(q), known = (p) => offsetAt(p.id, 0) !== null;
    if (o !== null) { const f = fixedID(o); return [...order(all().filter(known).map((p) => [offsetAt(p.id, now) === o ? 0 : yearly(p.id, now).includes(o) ? 1 : null, p])), ...(f ? [fixed(f, o)] : [])]; }
    return [...(q === 'utc' || q === 'gmt' ? [fixed('Etc/UTC', 0)] : []), ...order(all().map((p) => [rank(p, q), p])).filter(known)];
  }
  root.NexusZones = { all, find, search, suggested, abbreviation, offsetText, detail, short };
})(globalThis);
