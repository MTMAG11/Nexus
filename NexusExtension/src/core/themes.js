// Themes: a small validated data format, never code. A theme can only hold colours, a few numbers and a choice from
// fixed lists, so importing one cannot run script, load anything remote or inject HTML or CSS.
(function (root) {
  'use strict';
  const U = root.NexusUtil;

  const COLOR_KEYS = ['accent', 'bg', 'surface', 'surface2', 'text', 'textMuted', 'border', 'sidebar', 'sidebarText', 'positive', 'warning', 'danger'];
  const FONTS = {
    system: 'system-ui, -apple-system, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif',
    humanist: '"Segoe UI", "Gill Sans", "Trebuchet MS", Candara, sans-serif',
    rounded: 'ui-rounded, "SF Pro Rounded", "Nunito", "Segoe UI", system-ui, sans-serif',
    serif: 'Charter, "Iowan Old Style", Georgia, "Times New Roman", serif',
    mono: 'ui-monospace, "SF Mono", Menlo, Consolas, monospace',
  };
  const DENSITY = { compact: 0.82, comfortable: 1, spacious: 1.2 };

  const light = { accent: '#4338ca', bg: '#f3f5fa', surface: '#ffffff', surface2: '#eaedf6', text: '#171b26', textMuted: '#545d73', border: '#d5dae8',
    sidebar: '#1d2140', sidebarText: '#eceefb', positive: '#146c47', warning: '#8f5300', danger: '#b42f26' };
  const dark = { accent: '#9a9bff', bg: '#13161d', surface: '#1b1f29', surface2: '#252a37', text: '#e8eaf4', textMuted: '#a5abc0', border: '#323849',
    sidebar: '#0f1117', sidebarText: '#dadcf0', positive: '#4cc38a', warning: '#e0a43c', danger: '#ff7f75' };

  const make = (id, name, base, colors) => ({ format: 'nexus-theme', version: 1, id, name, base, builtin: true,
    colors: { ...(base === 'dark' ? dark : light), ...colors }, density: 'comfortable', radius: 10, fontScale: 1, font: 'system',
    background: { enabled: false, opacity: 0.25, blur: 0, fit: 'cover', position: 'center' } });

  // Each theme has its own identity: neutral light, slate dark, true black, a rose palette, forest green, deep ocean.
  const BUILTIN = [
    make('nexus-light', 'Nexus Light', 'light', {}),
    make('nexus-dark', 'Nexus Dark', 'dark', {}),
    make('midnight', 'Nexus Midnight', 'dark', { bg: '#000000', surface: '#0a0a0e', surface2: '#14141b', border: '#24242e', sidebar: '#000000', accent: '#7dd3fc', text: '#f1f3fa', textMuted: '#a3a8bb' }),
    make('rose', 'Nexus Rose', 'light', { accent: '#be185d', bg: '#fff1f4', surface: '#ffffff', surface2: '#fde4ea', text: '#3a1522', textMuted: '#79465a', border: '#f0c4d1',
      sidebar: '#4a0f29', sidebarText: '#ffe4ec', positive: '#166534', warning: '#8a4b00', danger: '#b91c1c' }),
    make('forest', 'Forest', 'light', { accent: '#2f7d5b', bg: '#f1f6f2', surface: '#ffffff', surface2: '#e3eee7', border: '#c9dacf', sidebar: '#16382a', sidebarText: '#e4f1ea' }),
    make('ocean', 'Ocean', 'dark', { accent: '#38bdf8', bg: '#0b1721', surface: '#112332', surface2: '#18304a', border: '#244661', sidebar: '#07101a', sidebarText: '#d4e9f7' }),
  ];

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

  /**
   * Checks anything that claims to be a theme. Returns { ok, theme, errors }. Only known fields survive;
   * unknown ones are dropped, and out-of-range numbers are refused rather than quietly changed.
   */
  function validate(input, fallbackBase) {
    const errors = [];
    if (!U.isObject(input)) return { ok: false, errors: ['Not a theme file.'] };
    if (input.format !== 'nexus-theme') errors.push('This is not a Nexus theme file.');
    if (input.version !== 1) errors.push('Unsupported theme version.');
    const base = input.base === 'dark' ? 'dark' : input.base === 'light' ? 'light' : (fallbackBase || 'light');
    if (input.base !== undefined && input.base !== 'dark' && input.base !== 'light') errors.push('base must be "light" or "dark".');
    const name = typeof input.name === 'string' ? input.name.replace(/[\u0000-\u001f<>]/g, '').trim().slice(0, 60) : '';
    if (!name) errors.push('The theme needs a name.');
    const colors = { ...(base === 'dark' ? dark : light) };
    if (input.colors !== undefined && !U.isObject(input.colors)) errors.push('colors must be an object.');
    for (const [key, value] of Object.entries(U.isObject(input.colors) ? input.colors : {})) {
      if (!COLOR_KEYS.includes(key)) continue;
      const c = normaliseColor(value);
      if (!c) errors.push(`${key} is not a colour (use #rrggbb).`); else colors[key] = c;
    }
    const range = (key, lo, hi, dflt) => {
      if (input[key] === undefined) return dflt;
      if (!U.num(input[key]) && input[key] !== 0) { errors.push(`${key} must be a number.`); return dflt; }
      if (input[key] < lo || input[key] > hi) { errors.push(`${key} must be between ${lo} and ${hi}.`); return dflt; }
      return input[key];
    };
    const pick = (key, allowed, dflt) => {
      if (input[key] === undefined) return dflt;
      if (!allowed.includes(input[key])) { errors.push(`${key} is not one of: ${allowed.join(', ')}.`); return dflt; }
      return input[key];
    };
    const bg = U.isObject(input.background) ? input.background : {};
    const bgOpacity = bg.opacity === undefined ? 0.25 : bg.opacity, bgBlur = bg.blur === undefined ? 0 : bg.blur;
    if (!(U.num(bgOpacity) !== null && bgOpacity >= 0 && bgOpacity <= 1)) errors.push('background.opacity must be 0 to 1.');
    if (!(U.num(bgBlur) !== null && bgBlur >= 0 && bgBlur <= 24)) errors.push('background.blur must be 0 to 24.');
    const theme = {
      format: 'nexus-theme', version: 1,
      id: typeof input.id === 'string' && /^[a-z0-9-_]{1,40}$/i.test(input.id) ? input.id : U.uid('t'),
      name, base, colors,
      density: pick('density', Object.keys(DENSITY), 'comfortable'),
      radius: range('radius', 0, 20, 10), fontScale: range('fontScale', 0.8, 1.5, 1),
      font: pick('font', Object.keys(FONTS), 'system'),
      background: { enabled: bg.enabled === true, opacity: U.clamp(U.num(bgOpacity, 0.25), 0, 1), blur: U.clamp(U.num(bgBlur, 0), 0, 24),
        fit: bg.fit === 'contain' ? 'contain' : 'cover', position: ['center', 'top', 'bottom', 'left', 'right'].includes(bg.position) ? bg.position : 'center' },
    };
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
    need('accent', 'surface', 3, 'The accent colour on cards');
    return out;
  }

  const allThemes = (custom) => [...BUILTIN, ...(custom || [])];

  /** Finds the theme to use. 'system' follows the browser's light/dark preference. */
  function resolve(settings, prefersDark) {
    const id = settings.themeId;
    const all = allThemes(settings.customThemes);
    let t = id === 'system' ? all.find((x) => x.id === (prefersDark ? 'nexus-dark' : 'nexus-light')) : all.find((x) => x.id === id);
    t = t || BUILTIN[0];
    const o = U.isObject(settings.overrides) ? settings.overrides : {};
    const colors = { ...t.colors };
    if (o.accent && normaliseColor(o.accent)) colors.accent = normaliseColor(o.accent);
    return { ...t, colors, density: o.density && DENSITY[o.density] ? o.density : t.density, fontScale: U.num(o.fontScale) ? U.clamp(o.fontScale, 0.8, 1.5) : t.fontScale };
  }

  /** The CSS variables for a theme, built only from validated values. */
  function variables(theme) {
    const v = {};
    for (const k of COLOR_KEYS) v['--nx-' + k.replace(/[A-Z]/g, (m) => '-' + m.toLowerCase())] = theme.colors[k];
    // Derived tokens, so every component states hover, selection, links and inputs the same way.
    v['--nx-link'] = 'var(--nx-accent)';
    v['--nx-hover'] = 'color-mix(in srgb, var(--nx-text) 8%, transparent)';
    v['--nx-selected'] = 'color-mix(in srgb, var(--nx-accent) 16%, transparent)';
    v['--nx-input-bg'] = 'var(--nx-surface)';
    v['--nx-raised'] = 'var(--nx-surface)';
    v['--nx-focus'] = 'var(--nx-accent)';
    v['--nx-radius'] = theme.radius + 'px';
    v['--nx-space'] = String(DENSITY[theme.density] || 1);
    v['--nx-font'] = FONTS[theme.font] || FONTS.system;
    v['--nx-font-scale'] = String(theme.fontScale);
    v['--nx-bg-opacity'] = String(theme.background.opacity);
    v['--nx-bg-blur'] = theme.background.blur + 'px';
    v['--nx-bg-fit'] = theme.background.fit;
    v['--nx-bg-pos'] = theme.background.position;
    return v;
  }
  const cssText = (theme, selector) => `${selector}{${Object.entries(variables(theme)).map(([k, v]) => `${k}:${v};`).join('')}color-scheme:${theme.base};}`;

  /** The file a student exports. The background image is not included (it is large and personal). */
  const exportTheme = (theme) => JSON.stringify({ format: 'nexus-theme', version: 1, name: theme.name, base: theme.base, colors: theme.colors,
    density: theme.density, radius: theme.radius, fontScale: theme.fontScale, font: theme.font,
    background: { ...theme.background, enabled: false } }, null, 2);

  function importTheme(text) {
    const parsed = U.parseJSON(text, 200_000);
    if (parsed === undefined) return { ok: false, errors: ['That file is not valid theme data.'] };
    const r = validate({ ...parsed, id: undefined }); // an imported theme always gets a new id
    return r;
  }

  root.NexusThemes = { COLOR_KEYS, FONTS, DENSITY, BUILTIN, allThemes, validate, warnings, contrast, normaliseColor, resolve, variables, cssText, exportTheme, importTheme };
})(globalThis);
