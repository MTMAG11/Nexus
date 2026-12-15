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

  const light = { accent: '#4f46e5', bg: '#f6f7fb', surface: '#ffffff', surface2: '#eef0f7', text: '#1b1f2a', textMuted: '#5a6275', border: '#d9dcea',
    sidebar: '#1f2340', sidebarText: '#e8eaf6', positive: '#157f55', warning: '#9a5b00', danger: '#c0352b' };
  const dark = { accent: '#8b8cff', bg: '#12141c', surface: '#1b1e2a', surface2: '#242838', text: '#e9ebf5', textMuted: '#a2a8bd', border: '#323750',
    sidebar: '#0e1018', sidebarText: '#d8dbee', positive: '#4cc38a', warning: '#e0a43c', danger: '#ff7a70' };

  const make = (id, name, base, colors) => ({ format: 'nexus-theme', version: 1, id, name, base, builtin: true,
    colors: { ...(base === 'dark' ? dark : light), ...colors }, density: 'comfortable', radius: 10, fontScale: 1, font: 'system',
    background: { enabled: false, opacity: 0.25, blur: 0, fit: 'cover', position: 'center' } });

  const BUILTIN = [
    make('nexus-light', 'Nexus Light', 'light', {}),
    make('nexus-dark', 'Nexus Dark', 'dark', {}),
    make('midnight', 'Midnight (true black)', 'dark', { bg: '#000000', surface: '#0b0b0f', surface2: '#15151c', border: '#26262f', sidebar: '#000000', accent: '#7dd3fc' }),
    make('forest', 'Forest', 'light', { accent: '#2f7d5b', bg: '#f3f7f4', surface: '#ffffff', surface2: '#e6efe9', border: '#cfdcd3', sidebar: '#183a2c', sidebarText: '#e4f1ea' }),
    make('rose', 'Rose', 'light', { accent: '#c2410c', bg: '#fbf6f3', surface: '#ffffff', surface2: '#f5e9e3', border: '#e6d3c9', sidebar: '#3b1d14', sidebarText: '#f7e6df' }),
    make('ocean', 'Ocean', 'dark', { accent: '#38bdf8', bg: '#0c1822', surface: '#122434', surface2: '#18304a', border: '#244661', sidebar: '#08111a', sidebarText: '#d4e9f7' }),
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
