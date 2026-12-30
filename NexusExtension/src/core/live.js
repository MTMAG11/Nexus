// Living artwork: which collections and scenes there are, the paints they use, and the themes made from them. Data only, so the background
// worker can check an id; the drawing is in ui/stage.js and ui/art-*.js. A picture is "live-<collection>-<scene>", with "-<colours>" when it
// keeps colours of its own instead of the page's.
(function (root) {
  'use strict';
  // `also`: the colours a second and third round of the same pictures takes, for a student with more classes than there are pictures.
  const SETS = {
    popup: { name: 'Pop-up', also: ['bluehour', 'blossom'], scenes: { harbour: ['Harbour', 'sea lighthouse boat ocean calm'], balloons: ['Balloons', 'sky travel morning clouds happy'], whale: ['Whale', 'ocean sea deep blue animal calm'], viaduct: ['Night train', 'train travel mountains bridge journey'], planets: ['Planets', 'space stars night solar system orbit'], rooftops: ['Rooftops', 'city town evening cat window cozy'], jungle: ['Jungle', 'leaves plants toucan bird tropical green'], peaks: ['Cable car', 'mountains snow winter trees ski'] } },
    garden: { name: 'Nocturne', also: ['plum', 'bluehour'], scenes: { mushrooms: ['Toadstools', 'mushroom forest cottage red'], moonflower: ['Moonflower', 'flowers white vine bloom'], moth: ['Luna moth', 'moth butterfly night insect wings'], moon: ['Moonrise', 'moon owl branch sky stars'], poppies: ['Poppies', 'flowers red poppy wind'], ferns: ['Fireflies', 'fireflies fern green light'], foxgloves: ['Foxgloves', 'flowers pink bells bee'], pond: ['Water lily', 'water lily pond koi fish'] } },
    marble: { name: 'Marbled', also: ['peacock', 'ember'], scenes: { peacock: ['Peacock comb', 'marble paper swirl feather'], curl: ['French curl', 'marble spiral swirl'], nonpareil: ['Nonpareil', 'marble comb fine classic'], stone: ['Stone', 'marble pebble drops'], bouquet: ['Bouquet', 'marble fan shell scallop'], water: ['Ink on water', 'marble rings suminagashi calm'], chevron: ['Chevron', 'marble zigzag feather'], wave: ['Spanish wave', 'marble ripple folds'] } },
    glass: { name: 'Stained glass', also: ['ember', 'peacock'], scenes: { rose: ['Rose window', 'cathedral round pattern'], koi: ['Two koi', 'fish water pond animal'], dawn: ['First light', 'sunrise hills river morning'], dragonfly: ['Dragonfly', 'insect wings reeds'], tulips: ['Tulips', 'flowers spring garden'], sail: ['Night sail', 'boat ocean moon waves'], ginkgo: ['Ginkgo', 'leaves autumn branch gold'], feathers: ['Peacock', 'feathers bird pattern'] } },
    chart: { name: 'Observatory', also: ['plum', 'peacock'], scenes: { orrery: ['Orrery', 'planets solar system brass'], phases: ['Moon dial', 'moon phases month'], astrolabe: ['Astrolabe', 'instrument clock brass'], stars: ['Star chart', 'constellations night sky'], armillary: ['Armillary', 'sphere globe rings'], sun: ['Brass sun', 'sun rays gold'], comet: ['Comet', 'space tail night'], eclipse: ['Eclipse', 'sun moon corona'] } },
    valley: { name: 'One valley', web: true, also: ['bluehour', 'plum'], scenes: { moonrise: ['Moonrise over the hills', 'moon night mountains mist calm'], lake: ['Still lake', 'lake water reflection sunset calm'], flight: ['Going south', 'birds geese sun sunset'], cabin: ['Lights on', 'snow winter cabin house cozy'], giant: ['Ringed neighbor', 'planet space rings mountains'], pines: ['Fireflies', 'forest trees moon night'], tide: ['Lighthouse', 'sea ocean waves light'], aurora: ['Northern lights', 'aurora sky stars mountains'] } },
    print: { name: 'Overprint', also: ['blossom', 'peacock'], scenes: { tiles: ['Quarter turns', 'geometric pattern shapes'], meadow: ['Meadow', 'flowers sun garden'], flock: ['Flock', 'birds sky sun'], citrus: ['Citrus', 'orange lemon fruit slices'], arches: ['Arches', 'rainbow geometric shapes'], mobile: ['Mobile', 'hanging sculpture balance'], dusk: ['Palm beach', 'sunset sea palm waves'], ripple: ['Halftone', 'dots circles pattern'] } },
  };
  // Each set of colours dresses the page and says which paints every collection uses, so any artwork fits any page.
  const COLORS = {
    daybreak: { name: 'Daybreak', tags: 'light warm bright default', page: '#fdfcfa', ink: '#33384d', nav: '#f5f2ec', on: '#454b63', accent: '#d9583f', hues: ['#e8705a', '#4f86c6', '#f0b13e', '#4c9f86', '#a77bc0', '#e58fa4', '#5fb0c9', '#d98a4e'],
      popup: ['#8ec5de', '#f7dccb', '#f7c04f', '#e5674f', '#3f82bd', '#5aa385', '#f0a27c', '#2d3760', '#fff8ec'], garden: ['#101f22', '#16302f', '#1f4640', '#2f6451', '#5d9170', '#f3e8cb', '#e9a857', '#d67f86', '#9cc7bd'], marble: ['#f6eee0', '#3f82bd', '#e5674f', '#f2b84b', '#26315a', '#c9973f'] },
    moss: { name: 'Glade', tags: 'dark green night forest', dark: 1, page: '#0f1d20', ink: '#f1e8d2', nav: '#13262a', on: '#f1e8d2', accent: '#e9a857', hues: ['#d67f86', '#9cc7bd', '#e9a857', '#79ad8a', '#b59ad0', '#e6b7a2', '#7db5c9', '#cfc07a'],
      popup: ['#1f4a4c', '#477a6c', '#f0c274', '#d67f73', '#2f6f78', '#5b8f62', '#d9a07a', '#132a30', '#f3e8cb'], garden: ['#0e1c20', '#152d2e', '#1e463f', '#2e6551', '#64997a', '#f5ead0', '#efb061', '#d9808a', '#9fcdc3'], marble: ['#12302f', '#2f6f5f', '#d8b36a', '#0d1f22', '#8fb79f', '#e6c37a'] },
    plum: { name: 'Plum', tags: 'dark purple pink night', dark: 1, page: '#1a1424', ink: '#f3e6ea', nav: '#231a31', on: '#f3e6ea', accent: '#ec8fa8', hues: ['#e27e9c', '#b7a8e0', '#f0a878', '#8fb8c9', '#c98bd0', '#f2b8b0', '#8f9be0', '#d9a0c0'],
      popup: ['#4a3a75', '#a26a94', '#f7bd7f', '#e2718f', '#5a5aa8', '#6a8f9c', '#e39a8d', '#251c42', '#fbeaea'], garden: ['#1a1426', '#291f3d', '#3f3059', '#5c4678', '#977aac', '#f8e9e7', '#f4b083', '#e680a0', '#bcaee6'], marble: ['#2a1c3f', '#7a4f96', '#e98fa8', '#150f22', '#b9a3dd', '#edb886'] },
    bluehour: { name: 'Blue hour', tags: 'dark blue night calm', dark: 1, page: '#0f192c', ink: '#eef0ea', nav: '#15233d', on: '#eef0ea', accent: '#f2b65c', hues: ['#e58c83', '#8fbbe0', '#f2b65c', '#7fc0b2', '#a9a0de', '#e9a9b8', '#6fa8d8', '#d8b98a'],
      popup: ['#274b7d', '#7a90b8', '#f7c56d', '#e2806f', '#2f66a0', '#4f8f92', '#d99a86', '#13213f', '#f5efdf'], garden: ['#0e1930', '#162748', '#223c66', '#34598a', '#729fca', '#f6efdc', '#f5bd66', '#e88f86', '#aed0ea'], marble: ['#14294a', '#3f78b3', '#e9c27d', '#0b1428', '#9fc4e2', '#f0cc86'] },
    endpaper: { name: 'Endpaper', tags: 'light red gold classic book', page: '#fbf8f4', ink: '#3b2329', nav: '#f3ebe1', on: '#5b3239', accent: '#a3352f', hues: ['#a83f3a', '#2f6d74', '#c99a45', '#6f8457', '#7d4a66', '#cf8877', '#46829a', '#8d6a48'],
      popup: ['#8fb7b5', '#f2d8bf', '#dcae58', '#b1473f', '#2f6d74', '#6f8457', '#d99a77', '#3d1f2b', '#fbf1e0'], garden: ['#1f1319', '#331d26', '#4d2b34', '#6e3d43', '#a96d66', '#f6e8d2', '#dcae58', '#c9615a', '#8fb7b5'], marble: ['#f4e8d6', '#8e2a2e', '#1f5a61', '#d9a94f', '#2c1a22', '#c8963e'] },
    peacock: { name: 'Peacock', tags: 'dark teal gold rich', dark: 1, page: '#0b2229', ink: '#eef0e2', nav: '#0f2d36', on: '#eef0e2', accent: '#e0b354', hues: ['#e0b354', '#4fb3ab', '#7f9fe0', '#e08a6a', '#8fca9a', '#c79ad6', '#5fc0d8', '#d8c890'],
      popup: ['#176a76', '#5fae9f', '#e9bd5c', '#e07b5c', '#1f7f94', '#3f9a7a', '#e0a878', '#0c2833', '#f3efdc'], garden: ['#081e25', '#0e3039', '#154a50', '#1f6f6b', '#4fa896', '#f2efd8', '#e9bd5c', '#dc7f83', '#93d3d6'], marble: ['#0f4a55', '#1f8f8f', '#e3b757', '#08202a', '#9ad0c0', '#efc868'] },
    blossom: { name: 'Blossom', tags: 'light pink soft spring pastel', page: '#fffafa', ink: '#4a2f40', nav: '#f7dfe3', on: '#5b3448', accent: '#c9476f', hues: ['#e0708f', '#7fa8d6', '#efb45f', '#74b096', '#ad8bd0', '#f09a9a', '#79bcc9', '#cf8fb8'],
      popup: ['#b9dcec', '#fde3e2', '#fbcd74', '#ea7a94', '#7fa9d8', '#86bc9d', '#f6b3a8', '#5a3b5c', '#fffaf4'], garden: ['#3a2338', '#51304b', '#6f4560', '#935f77', '#cf98a4', '#fff2ea', '#ffc98a', '#f28aa5', '#c3dbe6'], marble: ['#fdeeee', '#e58aa4', '#9cc3e0', '#f8cf8d', '#8f5f86', '#dba65c'] },
    harbor: { name: 'Fog', tags: 'light blue grey gray minimal clean', page: '#f8fafb', ink: '#26343f', nav: '#e6ecef', on: '#2e414f', accent: '#2f6f94', hues: ['#5d8aa8', '#d08a6a', '#7fa79a', '#c2a45f', '#8a8fb8', '#b87f8c', '#5fa3b0', '#97907f'],
      popup: ['#b5ced9', '#eceae3', '#eac98a', '#d08268', '#5b87a3', '#7fa594', '#d8b49c', '#2f4150', '#fcfaf5'], garden: ['#17242d', '#213541', '#314b5a', '#48697a', '#86a9b8', '#f2efe6', '#eac98a', '#d08c86', '#b8d3dc'], marble: ['#f1f0ec', '#7fa0b2', '#33495a', '#d9b98a', '#b9cad2', '#c3a066'] },
    ember: { name: 'Ember', tags: 'dark orange warm cozy brown', dark: 1, page: '#1c1613', ink: '#f5e9dc', nav: '#261d18', on: '#f5e9dc', accent: '#f0914f', hues: ['#f0914f', '#d86a55', '#e8bf62', '#9bb07a', '#c08fa0', '#e6b08f', '#8fb0b0', '#c9a06a'],
      popup: ['#8a4a3f', '#e59a63', '#ffd07a', '#d95d42', '#6a4a5e', '#7f8a55', '#e9a76e', '#2b1a1a', '#fbeedb'], garden: ['#1c1412', '#33211b', '#4e3226', '#74492f', '#b57f4f', '#fbeeda', '#ffba62', '#e4735c', '#d8c49a'], marble: ['#2d1d18', '#a84a2f', '#f0a552', '#160f0d', '#d9b48a', '#f3bd66'] },
    vesper: { name: 'Vesper', tags: 'dark jewel ruby blue violet rich', dark: 1, page: '#15121d', ink: '#f3ecf2', nav: '#1f1a2b', on: '#f3ecf2', accent: '#7fb0ff', hues: ['#e2566a', '#6fa5ee', '#efb443', '#4fb98c', '#a583e0', '#ef8f7a', '#5cc3cf', '#d6a0cf'],
      popup: ['#4f86cf', '#c77a9c', '#f3b63c', '#d6455a', '#2f62b8', '#2f9b76', '#e88a6c', '#1a1430', '#fbeed6'], garden: ['#130f1c', '#1f1830', '#33264d', '#4b3a72', '#8a76bd', '#f6ebdf', '#f3b85a', '#e4728a', '#a5c4f0'], marble: ['#221a38', '#2f62b8', '#d6455a', '#0f0b18', '#9d8fd8', '#efc264'] },
    meridian: { name: 'Meridian', tags: 'dark navy brass gold space', dark: 1, page: '#0c1324', ink: '#f2ecdc', nav: '#111b32', on: '#efe6cf', accent: '#dfb566', hues: ['#dfb566', '#7f9ede', '#d9826a', '#74b3a4', '#a793d6', '#e3c79a', '#6fb1d4', '#cf8fa2'],
      popup: ['#35548f', '#7d86a8', '#e6bd6c', '#d17a62', '#2d4d8f', '#4a8c86', '#cf9a72', '#0d1530', '#f7f0dd'], garden: ['#0b1224', '#14203c', '#213257', '#33497a', '#7f98c8', '#f6eed8', '#e6bd6c', '#d98a7c', '#a9c0e6'], marble: ['#14213f', '#34569c', '#e0b668', '#080d1c', '#93a9d6', '#f0cf8c'] },
    studio: { name: 'Primary', tags: 'light bold bright yellow blue red', page: '#fbf8ef', ink: '#1d2142', nav: '#ffd557', on: '#1d2142', accent: '#2546c9', hues: ['#ea5138', '#2f55d4', '#f2a900', '#14946f', '#8a5cc4', '#ef7f9b', '#2b9fc4', '#d0702c'],
      popup: ['#9fd0e8', '#f9dcc4', '#ffc62e', '#ee5038', '#3157d6', '#17a07a', '#f79a5e', '#1d2142', '#fff9ea'], garden: ['#131a3a', '#1d2857', '#2a3a7c', '#3d56ac', '#8ea6ee', '#fff6de', '#ffc62e', '#f2705c', '#b5d3f5'], marble: ['#fbf1da', '#3157d6', '#ee5038', '#ffc62e', '#1d2142', '#d9a02c'] }
  };
  const PAINTS = { popup: ['sky', 'haze', 'sun', 'a', 'b', 'c', 'd', 'dark', 'white'], garden: ['sky', 'deep', 'mid', 'near', 'rim', 'pale', 'warm', 'rose', 'cool'] };
  const part = (c, i) => parseInt(c.slice(i, i + 2), 16), blend = (a, b, t) => '#' + [1, 3, 5].map((i) => Math.round(part(a, i) + (part(b, i) - part(a, i)) * t).toString(16).padStart(2, '0')).join('');
  const lum = (c) => { const f = (i) => { const v = part(c, i) / 255; return v <= .04045 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4; }; return .2126 * f(1) + .7152 * f(3) + .0722 * f(5); };
  const ratio = (a, b) => { const x = lum(a), y = lum(b); return (Math.max(x, y) + .05) / (Math.min(x, y) + .05); };
  /** The colour, darkened or lightened until it can be read on that ground. */
  const readable = (c, on, want) => { let x = c; for (let i = 0; i < 14 && ratio(x, on) < want; i++) x = blend(x, lum(on) > .3 ? '#000000' : '#ffffff', .1); return x; };
  /** A set of colours as the colours of a theme (themes.js). */
  function themeColors(id) {
    const c = COLORS[id], dark = !!c.dark, surface = dark ? blend(c.page, c.ink, .055) : blend(c.page, '#ffffff', .6), hard = blend(c.page, c.ink, dark ? .15 : .09);
    return { accent: readable(c.accent, dark ? surface : '#ffffff', 4.6), bg: c.page, surface, surface2: blend(c.page, c.ink, dark ? .1 : .05), text: c.ink, textMuted: readable(blend(c.ink, c.page, .3), hard, 4.6), border: blend(c.page, c.ink, dark ? .19 : .13), sidebar: c.nav, sidebarText: c.on,
      navActive: blend(c.nav, c.accent, .17), positive: readable(dark ? '#5cc692' : '#1f7a50', hard, 4.6), warning: readable(dark ? '#e6ad4e' : '#8f5300', hard, 4.6), danger: readable(dark ? '#ff8a80' : '#b42f26', hard, 4.6) };
  }
  for (const [id, c] of Object.entries(COLORS)) { c.id = c.key = id; for (const [set, names] of Object.entries(PAINTS)) if (Array.isArray(c[set])) c[set] = Object.fromEntries(names.map((n, i) => [n, c[set][i]])); c.theme = themeColors(id); }

  const ID = /^live-([a-z]+)-([a-z]+)(?:-([a-z]+))?$/;
  /** { set, scene, colors } of a living picture's id, or null when this version does not have it. */
  function parse(id) { const m = ID.exec(String(id || '')); return m && SETS[m[1]] && SETS[m[1]].scenes[m[2]] && (!m[3] || COLORS[m[3]]) ? { set: m[1], scene: m[2], colors: m[3] || '' } : null; }
  const name = (set, scene, colors) => `live-${set}-${scene}${colors ? '-' + colors : ''}`;
  const CATALOG = Object.entries(SETS).flatMap(([set, s]) => Object.entries(s.scenes).map(([scene, [title, tags]]) => ({ id: name(set, scene), title, category: s.name, collection: set, tags, animated: true, live: true })));
  /** Paints for a page that names none: the set whose page and accent are nearest to its own. */
  function nearest(colors, base) {
    const far = (a, b) => [1, 3, 5].reduce((n, i) => n + (part(a, i) - part(b, i)) ** 2, 0); let best = '', d = Infinity;
    for (const c of Object.values(COLORS)) { if (!!c.dark !== (base === 'dark')) continue; const x = far(c.page, colors.bg) + far(c.accent, colors.accent) * .6 + far(c.nav, colors.sidebar) * .3; if (x < d) { d = x; best = c.id; } }
    return best;
  }
  const paintOf = (theme) => (COLORS[theme.paint] ? theme.paint : nearest(theme.colors, theme.base));
  /** Courses without a colour of their own take one that belongs to the page. What a student chose is never touched. */
  function tint(theme, views, chosen) {
    if (!COLORS[theme.paint]) return views;
    const hues = COLORS[theme.paint].hues, order = views.map((v) => v.id).sort();
    return views.map((v) => (chosen[v.id] && chosen[v.id].color ? v : { ...v, color: hues[order.indexOf(v.id) % hues.length] }));
  }
  /** Themes: complete starting points. [id, name, about, tags, colours, collection, more] */
  const THEMES = [
    ['popup', 'Pop-up', 'A paper world that opens like a book', 'paper colorful friendly light', 'daybreak', 'popup', { headingFont: 'soft', font: 'soft' }],
    ['nocturne', 'Nocturne', 'One garden after dark', 'night garden flowers dark calm nature', 'moss', 'nocturne', { headingFont: 'story', font: 'story', tone: 'art' }],
    ['marbled', 'Marbled', 'Ink on water, brushed with gold', 'ink gold swirl classic elegant light', 'endpaper', 'marble', { headingFont: 'serif', font: 'system', radius: 2, cardRadius: 0, nav: 'slim' }],
    ['stained', 'Stained glass', 'Jewel colors with light behind them', 'glass jewel color dark rich window', 'vesper', 'glass', { headingFont: 'editorial', font: 'humanist', cardShape: 'arch', cardRadius: 6, radius: 8 }],
    ['observatory', 'Observatory', 'Brass instruments under a clear sky', 'space stars planets gold navy science dark', 'meridian', 'chart', { headingFont: 'serif', font: 'humanist', radius: 4, cardRadius: 4, nav: 'wide' }],
    ['overprint', 'Overprint', 'Bold shapes, fresh off the press', 'poster shapes bold bright modern light geometric', 'studio', 'print', { headingFont: 'display', font: 'geometric', headingWeight: 600, radius: 0, cardRadius: 0, names: 'boxed' }],
  ];
  root.NexusLive = { SETS, COLORS, THEMES, CATALOG, parse, name, paintOf, tint, themeColors, blend, ratio, readable, isLive: (id) => !!parse(id) };
})(globalThis);
