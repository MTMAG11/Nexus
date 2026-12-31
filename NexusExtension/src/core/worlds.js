// A world is more than colours: the family of pictures its courses wear.
// Data only. The pictures are the ones packed with the extension (art-list.js).
(function (root) {
  'use strict';
  /** Families of covers. The first ones are the world itself; `then` says where to go on when there are more courses than pictures. */
  const COVERS = {
    neon: { name: 'Neon city', art: ['noodle-bar', 'last-train', 'rooftop', 'arcade-row', 'night-shift', 'neon-alley', 'signal-tower', 'sky-lanes', 'wet-glass', 'hologram', 'data-core'], then: ['space', 'retro'] },
    pixel: { name: 'Pixel places', art: ['moon-village', 'sky-islands', 'galleon', 'crystal-cave', 'side-scroller', 'dungeon'], then: ['neon', 'retro'] },
    space: { name: 'Deep space', art: ['ringed-giant', 'spiral', 'ice-moon', 'event-horizon', 'star-nursery', 'totality'], then: ['neon', 'horizon'] },
    garden: { name: 'Gardens', art: ['lily-pond', 'hanami', 'meadow', 'cathedral-wood', 'dahlia', 'understory'], then: ['horizon', 'studio'] },
    horizon: { name: 'Horizons', art: ['cloud-sea', 'ridgelines', 'open-sea', 'last-dune', 'northern-lake', 'thunderhead'], then: ['garden', 'studio'] },
    cozy: { name: 'Indoors', art: ['rainy-sill', 'tea-time', 'hearth', 'snow-globe', 'knit', 'lanterns'], then: ['garden', 'horizon'] },
    retro: { name: 'Old machines', art: ['mixtape', 'chrome', 'desktop-95', 'vector-hills', 'bulb-wall', 'home-row'], then: ['pixel', 'neon'] },
    studio: { name: 'Studio shapes', art: ['still-life', 'silk', 'cut-paper', 'arcade', 'pendulums', 'zen-garden'], then: ['horizon', 'garden'] },
    woodblock: { name: 'Floating world', art: ['red-fuji', 'night-rain', 'evening-snow', 'moon-bridge', 'whirlpools', 'white-sails', 'storm-below', 'sudden-shower'], then: ['horizon', 'garden'] },
  };
  /** Living collections (core/live.js): the browser draws them, the apps carry films of them (Artwork/living.py). The night garden goes by its own name, since Gardens is a family too. */
  const LIVE = Object.fromEntries(Object.entries((root.NexusLive || { SETS: {} }).SETS).filter(([, s]) => !s.web).map(([set, s]) => [set === 'garden' ? 'nocturne' : set, { name: s.name, art: Object.keys(s.scenes).map((x) => `live-${set}-${x}`), also: s.also || [] }]));
  const has = (name) => typeof name === 'string' && (Object.prototype.hasOwnProperty.call(COVERS, name) || Object.prototype.hasOwnProperty.call(LIVE, name) || /^own-[a-z0-9-]{1,40}$/.test(name));
  /** Sets of the student's own, kept in the extension's folder on this computer (core/media.js, docs/own-covers.md). Their names are always kept, their pictures are only there. */
  const add = (id, name, art, then = []) => { COVERS[id] = { name, art, then: then.filter((x) => COVERS[x]), own: true }; };
  const pic = (n) => (/^(live|own)-/.test(n) ? n : 'art-' + n);
  const WEARS = { neon: 'after-hours neon-alley data-core wet-glass signal-tower', pixel: 'sky-islands crystal-cave side-scroller dungeon retro', space: 'event-horizon ringed-giant ice-moon star-nursery midnight lights-out nexus-dark',
    garden: 'understory hanami dahlia meadow forest rose', horizon: 'cloud-sea ridgelines northern-lake last-dune ocean glass nexus-light', cozy: 'rainy-sill hearth knit lanterns paper', retro: 'chrome vector-hills desktop-95 mixtape terminal y2k blueprint',
    studio: 'cut-paper arcade silk zen-garden minimal pastel brutalist', woodblock: 'red-fuji moon-bridge' };
  const OF = new Map(Object.entries(WEARS).flatMap(([set, ids]) => ids.split(' ').map((id) => [id, set])));
  /** The family a theme's courses wear: the one it names, the one Nexus gave it, or one that suits its ground. */
  const familyOf = (theme) => (COVERS[theme.covers] || LIVE[theme.covers] ? theme.covers : OF.get(theme.id) || (theme.base === 'dark' ? 'space' : 'horizon'));
  /** Every picture of a family in the order it is handed out, each once. */
  function pictures(set) {
    if (LIVE[set]) { const l = Object.values(LIVE), at = l.indexOf(LIVE[set]); const other = LIVE[set].also.flatMap((c) => l[at].art.map((n) => n + '-' + c)); return [...l[at].art, ...other, ...l.slice(at + 1).concat(l.slice(0, at)).flatMap((s) => s.art)]; }
    const out = [], seen = new Set(), go = (name) => { if (seen.has(name) || !COVERS[name]) return; seen.add(name); out.push(...COVERS[name].art); };
    go(set); for (const n of COVERS[set].then) go(n); for (const n of Object.keys(COVERS)) if (!COVERS[n].own) go(n);
    return [...new Set(out)];
  }
  /** { course id: picture id }. A world made from one picture leads with it. No picture twice while there are enough; what the student chose somewhere is not handed out again; a course keeps its place when others come and go. */
  function dress(theme, ids, taken = []) {
    const used = new Set(taken), set = pictures(familyOf(theme)), all = set.includes(theme.id) ? [theme.id, ...set.filter((n) => n !== theme.id)] : set, list = all.filter((n) => !used.has(pic(n))), out = {};
    [...ids].sort().forEach((id, i) => { out[id] = pic((list.length ? list : all)[i % (list.length || all.length)]); });
    return out;
  }
  // One valley (ui/art-valley.js) is painted in the colors of the page, so it is what plain themes wear, and themes students made, unless a collection was chosen.
  // The apps have no films of it yet: there these themes keep the family above, which is the one in the contract.
  const PLAIN = new Set('nexus-light nexus-dark midnight lights-out ocean forest rose glass minimal pastel'.split(' '));
  function valley(theme) {
    const s = root.NexusLive && root.NexusLive.SETS.valley; if (!s || has(theme.covers) || (OF.has(theme.id) && !PLAIN.has(theme.id))) return null;
    const own = Object.keys(s.scenes).map((x) => 'live-valley-' + x); return [...own, ...s.also.flatMap((c) => own.map((n) => n + '-' + c))];
  }
  /** What a browser hands out: like `dress`, with the valley where it belongs. */
  function wear(theme, ids, taken = []) {
    const all = valley(theme); if (!all) return dress(theme, ids, taken);
    const list = all.filter((n) => !taken.includes(n)), out = {}; [...ids].sort().forEach((id, i) => { out[id] = list[i % list.length]; }); return out;
  }
  root.NexusWorlds = { add, wear, COVERS, LIVE, has, pic, familyOf, pictures, dress };
})(globalThis);
