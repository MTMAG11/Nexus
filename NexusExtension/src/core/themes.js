// Themes: a small validated data format, never code. A theme can only hold colours, a few numbers and a choice from
// fixed lists, so importing one cannot run script, load anything remote or inject HTML or CSS.
(function (root) {
  'use strict';
  const U = root.NexusUtil;

  const COLOR_KEYS = ['accent', 'bg', 'surface', 'surface2', 'text', 'textMuted', 'border', 'sidebar', 'sidebarText', 'positive', 'warning', 'danger'];
  /** Colours a theme may leave out: they then follow other colours. */
  const EXTRA_COLORS = ['link', 'navActive', 'topBar'];
  // Fonts already on the computer. Nothing is downloaded.
  const FONTS = {
    system: 'system-ui, -apple-system, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif',
    humanist: '"Segoe UI", "Gill Sans", "Trebuchet MS", Candara, sans-serif',
    rounded: 'ui-rounded, "SF Pro Rounded", "Nunito", "Segoe UI", system-ui, sans-serif',
    serif: 'Charter, "Iowan Old Style", Georgia, "Times New Roman", serif',
    mono: 'ui-monospace, "SF Mono", Menlo, Consolas, monospace',
    grotesk: '"Helvetica Neue", Helvetica, "Nimbus Sans", Arial, sans-serif',
    geneva: 'Geneva, Tahoma, "DejaVu Sans", Verdana, sans-serif',
    editorial: '"Palatino", "Palatino Linotype", "Book Antiqua", "Iowan Old Style", Georgia, serif',
    geometric: 'Futura, "Century Gothic", "Avenir Next", Avenir, "Trebuchet MS", sans-serif',
    pixel: '"Nexus Pixelify", ui-monospace, "SF Mono", Menlo, monospace',
    display: '"Nexus Bricolage", system-ui, sans-serif',
    tech: '"Nexus Grotesk", "Helvetica Neue", Arial, sans-serif',
    soft: '"Nexus Nunito", ui-rounded, system-ui, sans-serif',
    story: '"Nexus Fraunces", Georgia, serif',
    typewriter: '"American Typewriter", "Courier Prime", "Courier New", Courier, monospace',
  };
  const FONT_NAMES = { system: 'System', humanist: 'Humanist', rounded: 'Rounded', serif: 'Book serif', mono: 'Monospace', grotesk: 'Grotesque', geneva: 'Classic desktop', editorial: 'Editorial serif', geometric: 'Geometric', typewriter: 'Typewriter', display: 'Nexus Display', tech: 'Technical', soft: 'Soft', story: 'Storybook', pixel: 'Pixel' };
  const DENSITY = { compact: 0.82, comfortable: 1, spacious: 1.2 };
  /** A skin is a set of rules in the one stylesheet (styles.js), chosen by name. A theme file cannot bring its own. */
  const SKINS = ['classic', 'minimal', 'retro', 'terminal', 'paper', 'midnight', 'pastel', 'y2k', 'glass', 'blueprint', 'brutalist', 'neon'];
  const TEXTURES = ['none', 'grain', 'ruled', 'grid', 'dots', 'stripes'];
  /** Numeric tokens: [lowest, highest, default, label, step]. Out of range is refused, never quietly changed. */
  const NUMBERS = {
    radius: [0, 20, 6, 'Corner rounding', 1], cardRadius: [0, 28, 8, 'Card corner rounding', 1], borderWidth: [0, 3, 1, 'Border thickness', 1],
    shadow: [0, 3, 0, 'Shadow', 1], surfaceAlpha: [0.55, 1, 1, 'Surface opacity', 0.05], blur: [0, 20, 0, 'Blur behind surfaces', 1],
    fontScale: [0.8, 1.5, 1, 'Text size', 0.05], headingWeight: [400, 800, 700, 'Heading weight', 100], bodyWeight: [400, 600, 400, 'Text weight', 100],
    tracking: [-0.02, 0.08, 0, 'Letter spacing', 0.005], contentWidth: [880, 1800, 1180, 'Content width', 20], navWidth: [180, 320, 192, 'Sidebar width', 4],
    cardMin: [200, 380, 250, 'Course card width', 10], control: [0.85, 1.3, 1, 'Control size', 0.05],
  };
  /** Choices a theme may leave open ('' or absent: the skin decides). What each does is in styles.js. */
  const CHOICES = {
    names: ['below', 'on', 'boxed'], cardShape: ['plain', 'arch'], nav: ['side', 'wide', 'slim', 'float', 'top'], tone: ['quiet', 'art'], schedule: ['line', 'blocks'],
    paint: Object.keys((root.NexusLive || { COLORS: {} }).COLORS),
  };
  /** The choices a theme wears, each settled. A theme with a material of its own keeps the boxed cards and the wide bar it was drawn for. */
  function choices(theme) {
    const own = theme.skin && theme.skin !== 'classic', set = root.NexusWorlds && root.NexusWorlds.LIVE[theme.covers] ? theme.covers : '';
    return { names: theme.names || (own ? 'boxed' : 'below'), cardShape: theme.cardShape || 'plain', nav: theme.nav || (own ? 'wide' : 'side'), tone: theme.tone || 'quiet', schedule: theme.schedule || 'line', set };
  }
  const BG_KINDS = ['picture', 'gradient', 'color', 'library'];
  const POSITIONS = ['center', 'top', 'bottom', 'left', 'right'];
  const MEDIA_ID = /^[a-z0-9-]{1,60}$/;

  const light = { accent: '#4338ca', bg: '#f3f5fa', surface: '#ffffff', surface2: '#eaedf6', text: '#171b26', textMuted: '#545d73', border: '#d5dae8',
    sidebar: '#1d2140', sidebarText: '#eceefb', positive: '#146c47', warning: '#8f5300', danger: '#b42f26' };
  const dark = { accent: '#9a9bff', bg: '#13161d', surface: '#1b1f29', surface2: '#252a37', text: '#e8eaf4', textMuted: '#a5abc0', border: '#323849',
    sidebar: '#0f1117', sidebarText: '#dadcf0', positive: '#4cc38a', warning: '#e0a43c', danger: '#ff7f75' };

  // Nexus Light and Dark: layered neutral surfaces and one iris accent for actions, so course colours stay readable.
  const day = { accent: '#5550d6', bg: '#f2f2ef', surface: '#ffffff', surface2: '#ecebe7', text: '#191a1d', textMuted: '#5c5f66', border: '#e0dfda', sidebar: '#eae9e5', sidebarText: '#474a52', navActive: '#ffffff' };
  const night = { accent: '#9b97ff', bg: '#161719', surface: '#202226', surface2: '#2a2c32', text: '#eef0f3', textMuted: '#a4a8b2', border: '#32353c', sidebar: '#111214', sidebarText: '#b9bdc7', navActive: '#2a2c36' };

  const noBackground = () => ({ enabled: false, kind: 'picture', opacity: 0.25, blur: 0, fit: 'cover', position: 'center', color: '#335577', color2: '#112233', angle: 160, media: '', animate: false });
  const defaults = () => Object.fromEntries(Object.entries(NUMBERS).map(([k, n]) => [k, n[2]]));
  const make = (id, name, base, colors, more = {}) => ({ format: 'nexus-theme', version: 2, id, name, base, builtin: true, skin: 'classic',
    colors: { ...(base === 'dark' ? dark : light), ...colors }, density: 'comfortable', ...defaults(), font: 'system', headingFont: 'system', texture: 'none',
    background: noBackground(), ...more });

  // The first six are the look Nexus has had; their ids never change. The rest each have their own type, shapes and surfaces.
  const BUILTIN = [
    make('nexus-light', 'Nexus Light', 'light', day, { headingFont: 'display', cardRadius: 12, radius: 8 }),
    make('nexus-dark', 'Nexus Dark', 'dark', night, { headingFont: 'display', cardRadius: 12, radius: 8 }),
    // One rainy city at night, drawn pixel by pixel (Artwork/afterhours.py).
    make('after-hours', 'After Hours', 'dark', { accent: '#ff5fb0', bg: '#06041a', surface: '#0d0a2a', surface2: '#1a1444', text: '#f4efff', textMuted: '#aaa0d6', border: '#2b2160', sidebar: '#2a0a3a', sidebarText: '#f0dcff', navActive: '#5a1a68', link: '#7ad7ff', positive: '#5ff0b8', warning: '#ffc27a', danger: '#ff7f8f' },
      { skin: 'neon', font: 'soft', headingFont: 'pixel', headingWeight: 500, radius: 4, cardRadius: 4, covers: 'neon', background: { ...noBackground(), kind: 'library', media: 'art-rooftop', opacity: 0.4 } }),
    // Old woodblock prints that move (Artwork/prints.py). Paper, indigo and the red of the mountain are taken from the prints.
    make('red-fuji', 'Floating World', 'light', { accent: '#a8412c', bg: '#f4ecdc', surface: '#fbf6ea', surface2: '#e9dfc9', text: '#1d2a3f', textMuted: '#5a6072', border: '#d3c5a8', sidebar: '#22375c', sidebarText: '#f3ead6', navActive: '#35507f', link: '#24508a', positive: '#2f6440', warning: '#855000', danger: '#9c2f1f' },
      { font: 'humanist', headingFont: 'editorial', headingWeight: 600, radius: 4, cardRadius: 3, covers: 'woodblock', background: { ...noBackground(), kind: 'library', media: 'art-red-fuji' }, texture: 'grain' }),
    make('moon-bridge', 'Moonlit Road', 'dark', { accent: '#e9b872', bg: '#101c2e', surface: '#17273e', surface2: '#213552', text: '#f1ebdc', textMuted: '#a9b6c9', border: '#33496a', sidebar: '#0b1524', sidebarText: '#e2dcca', navActive: '#263f63', link: '#94bfe8', positive: '#83c9a0', warning: '#edc07a', danger: '#f2958a' },
      { font: 'humanist', headingFont: 'editorial', headingWeight: 600, radius: 4, cardRadius: 3, covers: 'woodblock', background: { ...noBackground(), kind: 'library', media: 'art-moon-bridge' } }),
    make('midnight', 'Nexus Midnight', 'dark', { bg: '#000000', surface: '#0a0a0e', surface2: '#14141b', border: '#24242e', sidebar: '#000000', accent: '#7dd3fc', text: '#f1f3fa', textMuted: '#a3a8bb' }, { headingFont: 'display' }),
    make('rose', 'Nexus Rose', 'light', { accent: '#be185d', bg: '#fff1f4', surface: '#ffffff', surface2: '#fde4ea', text: '#3a1522', textMuted: '#79465a', border: '#f0c4d1',
      sidebar: '#4a0f29', sidebarText: '#ffe4ec', positive: '#166534', warning: '#8a4b00', danger: '#b91c1c' }, { headingFont: 'story' }),
    make('forest', 'Forest', 'light', { accent: '#2f7d5b', bg: '#f1f6f2', surface: '#ffffff', surface2: '#e3eee7', border: '#c9dacf', sidebar: '#16382a', sidebarText: '#e4f1ea' }, { headingFont: 'story' }),
    make('ocean', 'Ocean', 'dark', { accent: '#38bdf8', bg: '#0b1721', surface: '#112332', surface2: '#18304a', border: '#244661', sidebar: '#07101a', sidebarText: '#d4e9f7' }, { headingFont: 'display' }),

    make('minimal', 'Minimal', 'light', { accent: '#111111', bg: '#ffffff', surface: '#ffffff', surface2: '#f4f4f2', text: '#141414', textMuted: '#62625e', border: '#e4e4e0', sidebar: '#ffffff', sidebarText: '#1a1a1a' },
      { skin: 'minimal', radius: 2, cardRadius: 0, headingWeight: 600, tracking: -0.005, font: 'grotesk', headingFont: 'tech', contentWidth: 1040, navWidth: 200 }),
    make('retro', 'Retro', 'light', { accent: '#1f4e8c', bg: '#5f8f8b', surface: '#ece7da', surface2: '#dcd5c2', text: '#17150f', textMuted: '#2e2b22', border: '#3b382e', sidebar: '#d9d2bf', sidebarText: '#17150f', positive: '#1d5c33', warning: '#7a4300', danger: '#8f1f16' },
      { skin: 'retro', radius: 0, cardRadius: 0, borderWidth: 2, shadow: 2, font: 'geneva', headingFont: 'geneva', headingWeight: 700 }),
    make('terminal', 'Terminal', 'dark', { accent: '#5ee27a', bg: '#0a0f0a', surface: '#0d140d', surface2: '#142014', text: '#d3ead3', textMuted: '#86a886', border: '#28462c', sidebar: '#070b07', sidebarText: '#b7dcb7', positive: '#5ee27a', warning: '#f2c14e', danger: '#ff8270' },
      { skin: 'terminal', radius: 0, cardRadius: 0, font: 'mono', headingFont: 'mono', headingWeight: 600, density: 'compact', fontScale: 0.95, contentWidth: 1240 }),
    make('paper', 'Paper', 'light', { accent: '#8a3b1c', bg: '#f1e9d8', surface: '#fbf6ea', surface2: '#ece2cc', text: '#2b2418', textMuted: '#665a43', border: '#cfc0a0', sidebar: '#e8ddc4', sidebarText: '#2b2418', positive: '#3d6327', warning: '#855100', danger: '#9c2f1f' },
      { skin: 'paper', radius: 3, cardRadius: 2, font: 'editorial', headingFont: 'editorial', headingWeight: 600, fontScale: 1.05, texture: 'grain', contentWidth: 1040 }),
    make('lights-out', 'Midnight (OLED)', 'dark', { accent: '#c8b6ff', bg: '#000000', surface: '#000000', surface2: '#101012', text: '#ececee', textMuted: '#97979f', border: '#1f1f23', sidebar: '#000000', sidebarText: '#c9c9d0' },
      { skin: 'midnight', radius: 8, cardRadius: 12, headingWeight: 500, tracking: -0.01 }, { headingFont: 'tech' }),
    make('pastel', 'Pastel', 'light', { accent: '#6b4bb8', bg: '#f6f0fb', surface: '#fffdfd', surface2: '#ece4f7', text: '#2c2340', textMuted: '#5f5478', border: '#ddd0ee', sidebar: '#dceee6', sidebarText: '#1f3a30', positive: '#1f6b4a', warning: '#855000', danger: '#a8324a', navActive: '#fbe3d0' },
      { skin: 'pastel', radius: 12, cardRadius: 18, borderWidth: 0, font: 'rounded', headingFont: 'soft', density: 'spacious' }),
    make('y2k', 'Y2K', 'light', { accent: '#2b3fd6', bg: '#c9d3e6', surface: '#eef1f8', surface2: '#dce2f1', text: '#12163a', textMuted: '#464b74', border: '#8e99c4', sidebar: '#2a2f8f', sidebarText: '#eef0ff', positive: '#0f6b52', warning: '#7d4a00', danger: '#a5164f' },
      { skin: 'y2k', radius: 14, cardRadius: 14, shadow: 2, font: 'geneva', headingFont: 'tech', headingWeight: 700, tracking: 0.01 }),
    make('glass', 'Glass', 'dark', { accent: '#8fd3ff', bg: '#1b2333', surface: '#25304a', surface2: '#313e5c', text: '#f2f5ff', textMuted: '#bcc6e0', border: '#5a6a92', sidebar: '#141b2b', sidebarText: '#e4eaff' },
      { skin: 'glass', radius: 10, cardRadius: 16, surfaceAlpha: 0.7, blur: 10, shadow: 1, background: { ...noBackground(), enabled: true, kind: 'gradient', color: '#3d4f86', color2: '#1d5160', opacity: 1, angle: 140 } }, { headingFont: 'tech' }),
    make('blueprint', 'Blueprint', 'dark', { accent: '#ffd866', bg: '#143a66', surface: '#17427a', surface2: '#1d4d8c', text: '#eef6ff', textMuted: '#b7d0ee', border: '#6f9bd1', sidebar: '#0f2e54', sidebarText: '#dcebff', positive: '#8ff0b8', warning: '#ffd866', danger: '#ffb0a3' },
      { skin: 'blueprint', radius: 0, cardRadius: 0, font: 'grotesk', headingFont: 'geometric', headingWeight: 500, tracking: 0.02, texture: 'grid' }),
    make('brutalist', 'Brutalist', 'light', { accent: '#c22500', bg: '#e9e6df', surface: '#ffffff', surface2: '#f2ef3a', text: '#0a0a0a', textMuted: '#38383a', border: '#0a0a0a', sidebar: '#0a0a0a', sidebarText: '#ffffff' },
      { skin: 'brutalist', radius: 0, cardRadius: 0, borderWidth: 3, shadow: 3, font: 'grotesk', headingFont: 'display', headingWeight: 800, tracking: -0.01 }),
    // Made with the artwork (Artwork/presets.py): each one stands on its own picture.
    ...(root.NexusLive ? root.NexusLive.THEMES : []).map(([id, name, about, tags, paint, covers, more]) => make(id, name, root.NexusLive.COLORS[paint].dark ? 'dark' : 'light', root.NexusLive.COLORS[paint].theme,
      { about, tags, paint, covers, names: 'below', headingWeight: 500, radius: 9, cardRadius: 12, contentWidth: 1520, ...more })),
    ...(root.NexusArtThemes || []).map(([id, name, base, colors, { background, ...more }]) => make(id, name, base, colors, { ...more, background: { ...noBackground(), ...background, enabled: false } })),
  ];

  /** Coordinated colour sets that can be put on any theme. Course colours are never part of one. */
  const PALETTES = [
    { id: 'p-ink', name: 'Ink and paper', base: 'light', colors: { accent: '#1d3a8a', bg: '#f7f5f0', surface: '#ffffff', surface2: '#ebe7dd', text: '#16181d', textMuted: '#55585f', border: '#d8d3c6', sidebar: '#16213f', sidebarText: '#eef0f8' } },
    { id: 'p-clay', name: 'Clay', base: 'light', colors: { accent: '#9a3b1f', bg: '#f6eee8', surface: '#fffaf6', surface2: '#eedfd3', text: '#2e1d15', textMuted: '#6b5247', border: '#dcc4b4', sidebar: '#4a2416', sidebarText: '#fbeadf' } },
    { id: 'p-moss', name: 'Moss', base: 'light', colors: { accent: '#46601f', bg: '#f0f2e7', surface: '#fbfcf6', surface2: '#e2e6d2', text: '#1f2415', textMuted: '#545c43', border: '#c8cfb2', sidebar: '#2c3818', sidebarText: '#ecf2da' } },
    { id: 'p-harbor', name: 'Harbor', base: 'dark', colors: { accent: '#6fd0c5', bg: '#0e1a1f', surface: '#14252c', surface2: '#1d343d', text: '#e5f1f2', textMuted: '#9fbcc0', border: '#2b4952', sidebar: '#08131a', sidebarText: '#cfe8e8' } },
    { id: 'p-plum', name: 'Plum', base: 'dark', colors: { accent: '#e2a8f0', bg: '#19121e', surface: '#221929', surface2: '#2f2338', text: '#f1e8f5', textMuted: '#bba9c4', border: '#43334e', sidebar: '#110b16', sidebarText: '#e6d8ec' } },
    { id: 'p-amber', name: 'Amber', base: 'dark', colors: { accent: '#ffb547', bg: '#14110b', surface: '#1c1810', surface2: '#29221480', text: '#f4ead5', textMuted: '#b9a985', border: '#40361f', sidebar: '#0c0a06', sidebarText: '#eadcb8' } },
  ].map((p) => (p.id === 'p-amber' ? { ...p, colors: { ...p.colors, surface2: '#292214' } } : p));

  const normaliseColor = (v) => {
    const s = String(v ?? '').trim().toLowerCase();
    let m = /^#([0-9a-f]{6})$/.exec(s);
    if (m) return '#' + m[1];
    m = /^#([0-9a-f])([0-9a-f])([0-9a-f])$/.exec(s);
    return m ? '#' + m[1] + m[1] + m[2] + m[2] + m[3] + m[3] : null;
  };

  const lum = (hex) => {
    const c = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255).map((v) => (v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4));
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];
  };
  /** WCAG contrast ratio between two #rrggbb colours. */
  function contrast(a, b) {
    const [x, y] = [lum(a), lum(b)].sort((p, q) => q - p);
    return (x + 0.05) / (y + 0.05);
  }

  const numberIn = (key, v) => typeof v === 'number' && Number.isFinite(v) && v >= NUMBERS[key][0] && v <= NUMBERS[key][1];

  /** Only the parts of `input` that are valid theme values. Used for what you changed on top of a theme. */
  function tweaks(input) {
    const out = {};
    if (!U.isObject(input)) return out;
    const colors = {};
    if (U.isObject(input.colors)) for (const k of [...COLOR_KEYS, ...EXTRA_COLORS]) { const c = Object.prototype.hasOwnProperty.call(input.colors, k) ? normaliseColor(input.colors[k]) : null; if (c) colors[k] = c; }
    if (Object.keys(colors).length) out.colors = colors;
    for (const k of Object.keys(NUMBERS)) if (numberIn(k, input[k])) out[k] = input[k];
    if (Object.prototype.hasOwnProperty.call(DENSITY, input.density)) out.density = input.density;
    for (const k of ['font', 'headingFont']) if (Object.prototype.hasOwnProperty.call(FONTS, input[k])) out[k] = input[k];
    if (TEXTURES.includes(input.texture)) out.texture = input.texture;
    if (root.NexusWorlds && root.NexusWorlds.has(input.covers)) out.covers = input.covers === 'garden' && CHOICES.paint.includes(input.paint) ? 'nocturne' : input.covers;      // the night garden shared a name with Gardens until December 30, 2026
    if (SKINS.includes(input.skin)) out.skin = input.skin;      // the material: chosen under Cards. Nexus Desk leaves it out
    for (const k of Object.keys(CHOICES)) if (CHOICES[k].includes(input[k])) out[k] = input[k];
    if (U.isObject(input.background)) {
      const b = input.background, o = {};
      for (const k of ['enabled', 'animate']) if (typeof b[k] === 'boolean') o[k] = b[k];
      if (BG_KINDS.includes(b.kind)) o.kind = b.kind;
      if (b.fit === 'cover' || b.fit === 'contain') o.fit = b.fit;
      if (POSITIONS.includes(b.position)) o.position = b.position;
      for (const [k, lo, hi] of [['opacity', 0, 1], ['blur', 0, 24], ['angle', 0, 360]]) if (typeof b[k] === 'number' && b[k] >= lo && b[k] <= hi) o[k] = b[k];
      for (const k of ['color', 'color2']) { const c = normaliseColor(b[k]); if (c) o[k] = c; }
      if (b.media === '' || (typeof b.media === 'string' && MEDIA_ID.test(b.media))) o.media = b.media;
      if (Object.keys(o).length) out.background = o;
    }
    return out;
  }
  const layer = (theme, t) => ({ ...theme, ...t, colors: { ...theme.colors, ...(t.colors || {}) }, background: { ...theme.background, ...(t.background || {}) } });

  /**
   * Checks anything that claims to be a theme. Returns { ok, theme, errors }. Only known fields survive;
   * unknown ones are dropped, and wrong or out-of-range values are refused rather than quietly changed.
   * Version 1 themes (before 1.3.6) are read and keep looking as they did.
   */
  /** What a file may ask of the Nexus that opens it. A theme that needs more than this is refused whole, never worn in part. */
  const KNOWS = ['live-covers', 'home-type'];
  const LICENSES = ['CC0', 'CC BY', 'CC BY-SA', 'CC BY-NC', 'All rights reserved'];
  /** Where a theme comes from: who made it, from what, under which terms and with which Nexus. Words only; nothing here is ever opened as an address. */
  function about(input) {
    if (!U.isObject(input)) return null;
    const words = (v, n) => (typeof v === 'string' ? v.replace(/[\u0000-\u001f<>]/g, '').replace(/\s+/g, ' ').trim().slice(0, n) : ''), out = {};
    for (const [key, n] of [['by', 40], ['from', 60], ['source', 120]]) { const v = words(input[key], n); if (v) out[key] = v; }
    if (LICENSES.includes(input.license)) out.license = input.license;
    if (/^\d{1,3}(\.\d{1,3}){1,3}$/.test(input.made || '')) out.made = input.made;
    return Object.keys(out).length ? out : null;
  }
  function validate(input, fallbackBase) {
    const errors = [];
    if (!U.isObject(input)) return { ok: false, errors: ['Not a theme file.'] };
    if (input.format !== 'nexus-theme') errors.push('This isn’t a Nexus theme file.');
    if (input.version !== 1 && input.version !== 2) errors.push(input.version > 2 ? 'This theme was made with a newer Nexus. Update Nexus to use it.' : 'Unsupported theme version.');
    if (input.needs !== undefined && !(Array.isArray(input.needs) && input.needs.every((x) => KNOWS.includes(x)))) errors.push('This theme was made with a newer Nexus. Update Nexus to use it.');
    const base = input.base === 'dark' ? 'dark' : input.base === 'light' ? 'light' : (fallbackBase || 'light');
    if (input.base !== undefined && input.base !== 'dark' && input.base !== 'light') errors.push('base must be "light" or "dark".');
    const name = typeof input.name === 'string' ? input.name.replace(/[\u0000-\u001f<>]/g, '').trim().slice(0, 60) : '';
    if (!name) errors.push('The theme needs a name.');
    if (input.colors !== undefined && !U.isObject(input.colors)) errors.push('colors must be an object.');
    const given = U.isObject(input.colors) ? input.colors : {};
    for (const k of [...COLOR_KEYS, ...EXTRA_COLORS]) if (Object.prototype.hasOwnProperty.call(given, k) && !normaliseColor(given[k])) errors.push(`${k} is not a color (use #rrggbb).`);
    for (const k of Object.keys(NUMBERS)) if (input[k] !== undefined && !numberIn(k, input[k])) errors.push(`${k} must be a number from ${NUMBERS[k][0]} to ${NUMBERS[k][1]}.`);
    for (const [k, allowed] of [['density', Object.keys(DENSITY)], ['font', Object.keys(FONTS)], ['headingFont', Object.keys(FONTS)], ['texture', TEXTURES], ['skin', SKINS]])
      if (input[k] !== undefined && !allowed.includes(input[k])) errors.push(`${k} is not one of: ${allowed.join(', ')}.`);
    const bg = U.isObject(input.background) ? input.background : {};
    if (bg.opacity !== undefined && !(typeof bg.opacity === 'number' && bg.opacity >= 0 && bg.opacity <= 1)) errors.push('background.opacity must be 0 to 1.');
    if (bg.blur !== undefined && !(typeof bg.blur === 'number' && bg.blur >= 0 && bg.blur <= 24)) errors.push('background.blur must be 0 to 24.');
    const start = make(typeof input.id === 'string' && /^[a-z0-9-_]{1,40}$/i.test(input.id) ? input.id : U.uid('t'), name, base, {});
    delete start.builtin;
    if (input.version === 1) start.headingFont = tweaks(input).font || 'system';
    // Version 1 drew card corners two pixels rounder than its one radius.
    if (input.version === 1) start.cardRadius = Math.min(28, (numberIn('radius', input.radius) ? input.radius : start.radius) + 2);
    const theme = layer(start, tweaks(input));
    theme.skin = SKINS.includes(input.skin) ? input.skin : 'classic';
    const origin = about(input.about); if (origin) theme.about = origin; else delete theme.about;
    return { ok: errors.length === 0, theme, errors };
  }

  /** Warnings about readability. Not errors: the student decides. */
  function warnings(theme) {
    const c = theme.colors, out = [];
    const need = (a, b, min, what) => { const r = contrast(c[a], c[b]); if (r < min) out.push(`${what} is hard to read (contrast ${r.toFixed(1)}:1, aim for at least ${min}:1).`); };
    need('text', 'bg', 4.5, 'Text on the background');
    need('text', 'surface', 4.5, 'Text on cards');
    need('textMuted', 'surface', 3, 'Secondary text on cards');
    need('sidebarText', 'sidebar', 4.5, 'Text in the sidebar');
    need('accent', 'surface', 3, 'The accent color on cards');
    if (c.link) need('link', 'surface', 4.5, 'Links on cards');
    return out;
  }

  /** A theme of one person on one computer, from the folder own/ (core/media.js, docs/own-covers.md). Checked like a file somebody imports. */
  function addOwn(input) {
    if (!U.isObject(input) || !/^own-[a-z0-9-]{1,30}$/.test(input.id) || BUILTIN.some((t) => t.id === input.id)) return;
    const r = validate(input); if (r.ok) BUILTIN.push({ ...r.theme, builtin: true, own: true });
  }

  const allThemes = (custom) => [...BUILTIN, ...(custom || [])];

  const builtin = (id) => BUILTIN.find((t) => t.id === id);

  /**
   * The theme to draw: the preset or saved theme, then what you chose everywhere (accent, density, text size), then what
   * you changed on this theme. 'system' follows the browser's light or dark preference. `draft` stands in for your saved
   * changes while you are still previewing.
   */
  function resolve(settings, prefersDark, draft) {
    const id = settings.themeId;
    const all = allThemes(settings.customThemes);
    let t = id === 'system' ? all.find((x) => x.id === (prefersDark ? 'nexus-dark' : 'nexus-light')) : all.find((x) => x.id === id);
    t = t || BUILTIN[0];
    // The heavy headings of the earlier look are quiet now. A weight the student set, or that belongs to a theme's character, stays.
    if (t.builtin && t.headingWeight === NUMBERS.headingWeight[2] && t.skin === 'classic') t = { ...t, headingWeight: 500 };
    const o = U.isObject(settings.overrides) ? settings.overrides : {};
    const everywhere = tweaks({ density: o.density, fontScale: o.fontScale, colors: { accent: o.accent } });
    const mine = draft !== undefined ? draft : (settings.themeTweaks || {})[t.id];
    return { ...layer(layer(t, everywhere), tweaks(mine)), motion: settings.images && settings.images.animate === 'never' ? 'reduced' : 'full' };
  }

  const SHADOWS = ['none', '0 1px 3px rgba(0,0,0,.14)', '0 4px 14px rgba(0,0,0,.18)', '0 10px 30px rgba(0,0,0,.26)'];

  /** The CSS variables for a theme, built only from validated values. */
  function variables(theme) {
    const v = {};
    const c = theme.colors;
    for (const k of COLOR_KEYS) v['--nx-' + k.replace(/[A-Z]/g, (m) => '-' + m.toLowerCase())] = c[k];
    // Derived tokens, so every component states hover, selection, links and inputs the same way.
    v['--nx-link'] = c.link || 'var(--nx-accent)';
    v['--nx-nav-active'] = c.navActive || 'color-mix(in srgb, var(--nx-sidebar-text) 16%, transparent)';
    // Schoology's own bar goes with the side bar until it is given a color. Its words stay readable on any.
    v['--nx-top'] = c.topBar || 'var(--nx-sidebar)';
    v['--nx-top-text'] = !c.topBar || contrast(c.sidebarText, c.topBar) >= 4.5 ? 'var(--nx-sidebar-text)' : contrast('#ffffff', c.topBar) >= contrast('#111111', c.topBar) ? '#ffffff' : '#111111';
    v['--nx-top-flip'] = lum(c.topBar || c.sidebar) < 0.4 ? 'invert(1) hue-rotate(180deg)' : 'none';
    v['--nx-hover'] = 'color-mix(in srgb, var(--nx-text) 8%, transparent)';
    v['--nx-selected'] = 'color-mix(in srgb, var(--nx-accent) 16%, transparent)';
    const alpha = Math.round(theme.surfaceAlpha * 100);
    v['--nx-card'] = alpha >= 100 ? 'var(--nx-surface)' : `color-mix(in srgb, ${c.surface} ${alpha}%, transparent)`;
    v['--nx-sheet'] = alpha >= 100 ? 'var(--nx-bg)' : `color-mix(in srgb, ${c.bg} ${alpha}%, transparent)`;      // what a page is mostly made of: as see-through as the cards, in the page's own color
    v['--nx-input-bg'] = 'var(--nx-surface)';
    v['--nx-raised'] = 'var(--nx-surface)';
    v['--nx-focus'] = 'var(--nx-accent)';
    v['--nx-radius'] = theme.radius + 'px';
    v['--nx-card-radius'] = theme.cardRadius + 'px';
    v['--nx-border-w'] = theme.borderWidth + 'px';
    v['--nx-shadow'] = SHADOWS[theme.shadow] || 'none';
    v['--nx-blur'] = theme.blur + 'px';
    v['--nx-space'] = String(DENSITY[theme.density] || 1);
    v['--nx-font'] = FONTS[theme.font] || FONTS.system;
    v['--nx-head-font'] = FONTS[theme.headingFont] || v['--nx-font'];
    v['--nx-font-scale'] = String(theme.fontScale);
    v['--nx-head-weight'] = String(theme.headingWeight);
    v['--nx-body-weight'] = String(theme.bodyWeight);
    v['--nx-tracking'] = theme.tracking + 'em';
    v['--nx-content-w'] = theme.contentWidth + 'px';
    v['--nx-nav-w'] = theme.navWidth + 'px';
    v['--nx-card-min'] = theme.cardMin + 'px';
    v['--nx-control'] = String(theme.control);
    v['--nx-bg-opacity'] = String(theme.background.opacity);
    v['--nx-bg-blur'] = theme.background.blur + 'px';
    v['--nx-bg-fit'] = theme.background.fit;
    v['--nx-bg-pos'] = theme.background.position;
    return v;
  }
  const cssText = (theme, selector) => `${selector}{${Object.entries(variables(theme)).map(([k, v]) => `${k}:${v};`).join('')}color-scheme:${theme.base};}`;

  /** The file a student shares: appearance only. The background picture itself is not included. */
  function exportTheme(theme, made) {
    const out = { format: 'nexus-theme', version: 2, name: theme.name, base: theme.base, skin: theme.skin, colors: theme.colors, density: theme.density };
    for (const k of Object.keys(NUMBERS)) out[k] = theme[k];
    Object.assign(out, { font: theme.font, headingFont: theme.headingFont, texture: theme.texture, ...Object.fromEntries(['covers', ...Object.keys(CHOICES)].filter((k) => theme[k]).map((k) => [k, theme[k]])),
      background: { ...theme.background, enabled: theme.background.enabled && ['color', 'gradient', 'library'].includes(theme.background.kind) } });
    const origin = about({ ...theme.about, made: made || (theme.about || {}).made }); if (origin) out.about = origin;
    return JSON.stringify(out, null, 2);
  }

  function importTheme(text) {
    const parsed = U.parseJSON(text, 200_000);
    if (parsed === undefined) return { ok: false, errors: ['That file is not valid theme data.'] };
    const r = validate({ ...parsed, id: undefined }); // an imported theme always gets a new id
    return r;
  }

  /** The most custom themes kept (Contracts/theme-tokens.json: both products accept what the other sends). */
  const MAX_CUSTOM = 60;

  root.NexusThemes = { addOwn, about, LICENSES, KNOWS, CHOICES, choices, MAX_CUSTOM, EXTRA_COLORS, FONT_NAMES, SKINS, TEXTURES, NUMBERS, BG_KINDS, PALETTES, builtin, tweaks, layer, COLOR_KEYS, FONTS, DENSITY, BUILTIN, allThemes, validate, warnings, contrast, normaliseColor, resolve, variables, cssText, exportTheme, importTheme };
})(globalThis);
