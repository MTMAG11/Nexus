// Applies a theme to the page's own (native) Schoology elements without inverting the page. It looks at the colours an
// element actually has: near-white backgrounds become the theme's surface, dark text becomes the theme's text colour
// when it sits on such a background, and light borders become the theme's border colour. Images, video, canvas, frames,
// the student's own editors and everything Nexus draws are never touched, and a background picture or a coloured
// button keeps its colour. A small picture that only decorates (a column's hairline, an icon, a button's shading) is not
// something text stands on: what is behind it counts. Everything is done with attributes, so stopping removes it completely.
(function (root) {
  'use strict';

  const SKIP_TAGS = new Set(['IMG', 'VIDEO', 'CANVAS', 'IFRAME', 'SVG', 'PICTURE', 'SCRIPT', 'STYLE', 'LINK', 'NOSCRIPT', 'OBJECT', 'EMBED', 'AUDIO', 'MAP', 'AREA', 'META', 'TEMPLATE']);
  const SKIP_SELECTOR = '[contenteditable], .mce-content-body, [data-nx-skip], [id^="nexus-ext"]';
  const ATTRS = ['data-nx-bg', 'data-nx-fg', 'data-nx-bd', 'data-nx-flat', 'data-nx-ink', 'data-nx-bar', 'data-nx-barink'];
  const SHAPES = 'path, circle, ellipse, rect, polygon, polyline, line, use', ICON = 64;
  const LIMIT = 30000;

  // A page has thousands of elements and a few dozen colours: each is worked out once.
  const known = new Map();
  function parseColor(text) {
    let c = known.get(text);
    if (c === undefined) { c = readColor(text); if (known.size > 500) known.clear(); known.set(text, c); }
    return c;
  }
  function readColor(text) {
    const m = /^rgba?\(\s*([\d.]+)[ ,]+([\d.]+)[ ,]+([\d.]+)(?:[ ,/]+([\d.]+%?))?\s*\)$/.exec(text || '');
    if (!m) return null;
    let a = m[4] === undefined ? 1 : m[4].endsWith('%') ? parseFloat(m[4]) / 100 : parseFloat(m[4]);
    const c = { r: +m[1], g: +m[2], b: +m[3], a }; c.lum = lum(c); c.sat = saturation(c);
    return Object.freeze(c);
  }
  const lum = (c) => { if (c.lum !== undefined) return c.lum; const f = (v) => { v /= 255; return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; }; return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b); };
  const saturation = (c) => { if (c.sat !== undefined) return c.sat; const mx = Math.max(c.r, c.g, c.b), mn = Math.min(c.r, c.g, c.b); return mx === 0 ? 0 : (mx - mn) / mx; };

  /** 'texture': shading that repeats at its own small size. 'icon': one picture at its own size. 'cover': whatever may fill the element. */
  function pictureKind(style) {
    const image = style.backgroundImage;
    if (!image || image === 'none') return null;
    if (!/^url\([^)]*\)$/.test(image) || !/^(auto|auto auto)?$/.test(style.backgroundSize || '')) return 'cover';
    const r = style.backgroundRepeat || 'repeat';
    return r === 'no-repeat' || r === 'no-repeat no-repeat' ? 'icon' : r === 'repeat' || r === 'repeat repeat' ? 'tile' : 'texture';
  }

  /**
   * Decides what to do with one element from its computed colours. `behind` is what is behind it: { lum, recolored }
   * (the luminance of the nearest opaque background above, and whether that background is one we recolour);
   * `dark` whether the theme is dark. Pure: used by the page and by tests.
   */
  function classify(style, behind, dark) {
    const out = {};
    const bg = parseColor(style.backgroundColor);
    const picture = pictureKind(style);
    let ownLum = behind.lum, recolored = behind.recolored;
    if (bg && bg.a >= 0.6 && picture !== 'cover') {
      const l = lum(bg);
      ownLum = l; recolored = false;
      if (saturation(bg) < 0.18) {
        if (l >= 0.93) { out.bg = 'surface'; recolored = true; }
        else if (l >= (picture && picture !== 'icon' ? 0.55 : 0.78)) { out.bg = 'surface2'; recolored = true; ownLum = 1; }   // a shaded button's ground is a little darker
      }
      if (picture && picture !== 'icon') { if (out.bg) out.flat = true; else { ownLum = 0.5; recolored = false; } }   // light shading goes with the light ground it shades
    } else if (picture === 'cover' || picture === 'tile') { ownLum = 0.5; recolored = false; }   // text over a picture is left alone
    const fg = parseColor(style.color);
    if (fg && fg.a >= 0.6 && ownLum >= 0.78) {
      const l = lum(fg);
      if (dark) {
        if (recolored) { if (l <= 0.12) out.fg = 'text'; else if (l <= 0.4 && saturation(fg) < 0.35) out.fg = 'muted'; }
      } else if (l <= 0.06 && saturation(fg) < 0.25) out.fg = 'text';
    }
    const side = parseFloat(style.borderTopWidth) > 0 ? 'Top' : 'Bottom', bd = parseColor(style[`border${side}Color`]);      // rows have only a lower line
    if (bd && bd.a >= 0.5 && parseFloat(style[`border${side}Width`]) > 0 && saturation(bd) < 0.2 && lum(bd) >= 0.55) out.bd = true;
    return { out, behind: { lum: ownLum, recolored } };
  }

  /** The dark grey lines of a small drawn icon, on a ground that has become dark, are drawn in light. Its colours stay. */
  function ink(style, behind, dark) {
    if (!dark || !behind.recolored) return '';
    const dim = (text) => { const c = parseColor(text); return !!c && c.a >= 0.3 && lum(c) <= 0.4 && saturation(c) < 0.25; };
    return [dim(style.fill) && 'fill', dim(style.stroke) && 'line'].filter(Boolean).join(' ');
  }

  /** Lifted above the rest: a menu or a dialog. */
  const floats = (style) => /^(absolute|fixed)$/.test(style.position || '') && /^\d+$/.test(style.zIndex || '');
  const FIELDS = new Set(['INPUT', 'TEXTAREA', 'SELECT', 'BUTTON']), SVG = /\.svg([?#"')]|$)|^(url\(["']?)?data:image\/svg/i;
  const line = (style, side) => { const c = parseColor(style[`border${side}Color`]); return parseFloat(style[`border${side}Width`]) > 0 && style[`border${side}Style`] !== 'none' && !!c && c.a > 0.1; };
  /** Something one sees the edge of. White on the white page without one is only words on the page. */
  const edged = (style) => ['Top', 'Right', 'Bottom', 'Left'].some((x) => line(style, x)) || !/^(none)?$/.test(style.boxShadow || '');

  /**
   * Schoology's own top bar wears the school's colour, which fits no world. The bar (and what is painted the same) takes the navigation's colours,
   * light and dark words on it take the navigation's text colour; menus that open from it, badges and pictures are left to the rules above.
   * Some schools have a white bar. It is one too, as long as it is no taller than a bar; a white menu over it is not.
   */
  function bar(style, behind, wide, low = () => false) {
    const bg = parseColor(style.backgroundColor), fg = parseColor(style.color), solid = bg && bg.a >= 0.6;
    const light = solid && lum(bg) >= 0.6 && saturation(bg) < 0.3, over = floats(style);
    const is = light ? low() && !(over && behind.bar) && (behind.bar === style.backgroundColor || wide()) : solid ? behind.bar === style.backgroundColor || wide() : !!behind.bar && !(over && behind.pale);
    return { paint: !!(solid && is), on: is ? (solid ? style.backgroundColor : behind.bar) : '', pale: !!is && (solid ? light : !!behind.pale), ink: !!is && !!fg && (lum(fg) > 0.45 || ((light || behind.pale) && lum(fg) < 0.2)) };
  }

  function create(doc, options = {}) {
    const state = { dark: false, bar: false, observer: null, timer: 0, pending: new Set(), running: false, count: 0 };
    const view = doc.defaultView;
    const ours = (el) => el.closest && el.closest(SKIP_SELECTOR);

    /** What is behind an element, from the nearest ancestor that has an opaque background. */
    function behindOf(el) {
      for (let p = el.parentElement; p; p = p.parentElement) {
        if (p.getAttribute && p.hasAttribute('data-nx-bg')) return { lum: 1, recolored: true, page: p.getAttribute('data-nx-bg') === 'ground' };
        const text = view.getComputedStyle(p).backgroundColor, bg = parseColor(text);
        const was = p.getAttribute && p.getAttribute('data-nx-bar'); if (was !== null) return { lum: was ? 0 : lum(bg || { r: 0, g: 0, b: 0 }), recolored: false, header: true, bar: was || text, pale: !!was };      // a white bar keeps in the mark what it was
        if (bg && bg.a >= 0.6) return { lum: lum(bg), recolored: false };
      }
      return { lum: 1, recolored: true, page: true };   // the page itself, which wears the theme
    }

    const small = (el) => el.offsetWidth <= ICON && el.offsetHeight <= ICON;
    function icon(svg, behind) {
      if (!behind.bar && (!state.dark || !behind.recolored)) return [];
      const box = svg.getBoundingClientRect(); if (box.width > ICON || box.height > ICON) return [];      // a drawing, not an icon
      const shapes = [...svg.querySelectorAll(SHAPES)].filter((s) => !s.closest('defs, clipPath, mask, symbol, pattern'));
      // Most of Schoology's icons only point at a drawing that is kept once for the whole page, and its lines have their colour there.
      for (const u of shapes.filter((s) => s.tagName === 'use')) {
        const id = (u.getAttribute('href') || u.getAttribute('xlink:href') || ''), drawn = id.startsWith('#') && doc.getElementById(id.slice(1));
        if (drawn) shapes.push(...[drawn, ...drawn.querySelectorAll(SHAPES)].filter((s) => s.matches(SHAPES) && !s.closest('clipPath, mask, pattern')));
      }
      const plain = (text) => { const c = parseColor(text); return !!c && c.a >= 0.3 && ((lum(c) > 0.45 && !(behind.pale && saturation(c) >= 0.25)) || (behind.pale && lum(c) < (saturation(c) < 0.25 ? 0.4 : 0.05))); };
      // A drawing that isn't there yet, or is kept in another file, can't be drawn in another color: the whole icon is turned over instead.
      if (behind.pale && shapes.length && (shapes.every((s) => s.tagName === 'use') || !shapes.some((s) => { const c = view.getComputedStyle(s); return parseColor(c.fill) || parseColor(c.stroke); }))) return [[svg, 'flip']];
      if (behind.bar) return shapes.map((s) => { const c = view.getComputedStyle(s); return [s, [plain(c.fill) && 'barfill', plain(c.stroke) && 'barline'].filter(Boolean).join(' ')]; });
      return shapes.map((s) => [s, ink(view.getComputedStyle(s), behind, true)]);
    }

    /**
     * Walks subtrees a level at a time: everything one level needs is read, then written, so the browser works the page's styles out once per level and
     * not once per element. An element still sees what was decided for what it stands in. Returns how many elements it looked at.
     */
    function walk(starts, budget) {
      let used = 0, level = starts;
      while (level.length && used < budget) {
        const next = [], decided = [], icons = [], turned = [];
        for (const [el, behind] of level) {
          if (used >= budget) break;
          if (behind.pale && el.tagName === 'IMG' && SVG.test(el.getAttribute('src') || '') && !ours(el) && small(el)) { turned.push(el); continue; }
          if (SKIP_TAGS.has(el.tagName) || ours(el)) continue;
          used++;
          if (el.tagName === 'svg') { icons.push([el, behind]); continue; }
          const style = view.getComputedStyle(el), { out, behind: here } = classify(style, behind, state.dark);
          // The sheet a whole page is written on is the page, not a card on it, and so is the strip at its foot. So is whatever has no edge: the words in the foot are painted white one by one.
          if (behind.page && out.bg === 'surface' && !behind.header && el.id !== 'header' && !floats(style) && (el.tagName === 'BUTTON' || !FIELDS.has(el.tagName)) && (!edged(style) || (el.tagName !== 'BUTTON' && el.offsetWidth >= view.innerWidth * 0.6))) { out.bg = 'ground'; if (out.bd && (line(style, 'Left') || line(style, 'Right'))) out.bd = 'none'; }      // a frame around the page goes, a line under a row stays
          here.page = !!behind.page && (!out.bg || out.bg === 'ground') && here.lum === (out.bg ? here.lum : behind.lum);
          if (state.bar && (behind.header || el.id === 'header')) {
            here.header = true;
            const b = bar(style, behind, () => el.id === 'header' || el.offsetWidth >= Math.min(view.innerWidth, (doc.getElementById('header') || {}).offsetWidth || Infinity) * 0.9, () => el.offsetHeight <= 120);
            here.bar = b.on; here.pale = b.pale; if (b.paint) out.bar = b.pale ? style.backgroundColor : true; if (b.ink) out.barink = true;
            if (b.pale) { here.lum = 0; here.recolored = false; for (const a of ['bg', 'fg', 'flat']) delete out[a]; if (out.bd) out.bd = 'bar'; }
          }
          if (here.pale && SVG.test(style.backgroundImage || '') && !el.childElementCount && !el.textContent.trim() && small(el)) turned.push(el);
          if (out.bg || out.fg || out.bd || out.flat || out.bar || out.barink) decided.push([el, out]);
          for (const child of el.children) next.push([child, here]);
        }
        const inks = icons.map(([svg, behind]) => icon(svg, behind));
        for (const [el, out] of decided) {
          if (out.bg) el.setAttribute('data-nx-bg', out.bg);
          if (out.fg) el.setAttribute('data-nx-fg', out.fg);
          if (out.bd) el.setAttribute('data-nx-bd', out.bd === true ? '' : out.bd);
          if (out.flat) el.setAttribute('data-nx-flat', '');
          if (out.bar) el.setAttribute('data-nx-bar', out.bar === true ? '' : out.bar);
          if (out.barink) el.setAttribute('data-nx-barink', '');
        }
        for (const el of turned) el.setAttribute('data-nx-ink', 'flip');
        for (const found of inks) { used += found.length; for (const [s, v] of found) if (v) s.setAttribute('data-nx-ink', v); }
        level = next;
      }
      return used;
    }
    // The page background itself belongs to the theme (it is set directly), so the walk starts below <body>.
    // What stands straight on it stands on a ground that changed.
    const whole = () => [...doc.body.children].map((child) => [child, { lum: 1, recolored: true, page: true }]);

    function clear() { for (const a of ATTRS) for (const el of doc.querySelectorAll(`[${a}]`)) el.removeAttribute(a); }

    function flush() {
      state.timer = 0;
      // What arrived inside something else that arrived is reached from there.
      const inside = (el) => { for (let p = el.parentElement; p; p = p.parentElement) if (state.pending.has(p)) return true; return false; };
      const batch = [...state.pending].filter((el) => el.isConnected && !inside(el)); state.pending.clear();
      // The drawings of Schoology's icons may come after the icons that point at them.
      if (batch.some((el) => el.matches('symbol') || el.querySelector('symbol'))) for (const use of doc.querySelectorAll('svg use')) { const svg = use.closest('svg'); if (!use.closest('symbol, defs') && !batch.includes(svg) && !ours(svg)) { svg.removeAttribute('data-nx-ink'); batch.push(svg); } }
      walk(batch.map((el) => [el, behindOf(el)]), LIMIT);
    }

    function watch() {
      if (state.observer || !view.MutationObserver) return;
      state.observer = new view.MutationObserver((records) => {
        for (const r of records) for (let n of r.addedNodes) if (n.nodeType === 1 && !ours(n)) { n = (!n.closest('symbol') && n.parentElement && n.parentElement.closest('svg')) || n; state.pending.add(n); }      // an icon that is filled later is looked at whole
        if (state.pending.size && !state.timer) state.timer = view.setTimeout(flush, 250);
      });
      state.observer.observe(doc.body, { childList: true, subtree: true });
    }

    return {
      /** Classify everything now. `dark` says whether the theme is dark (changes which colours count as "wrong"). */
      start(dark) {
        state.dark = !!dark; state.running = true;
        clear();
        state.count = walk(whole(), LIMIT);
        watch();
        return state.count;
      },
      /** Same theme family: nothing to do, the attributes point at tokens. A light/dark change starts over from original colours. */
      update(dark, bar = false) { const same = state.bar === bar; state.bar = bar; if (!state.running || !same) return this.start(dark); if (!!dark !== state.dark) return this.start(dark); return state.count; },
      stop() {
        state.running = false;
        if (state.observer) { state.observer.disconnect(); state.observer = null; }
        if (state.timer) { view.clearTimeout(state.timer); state.timer = 0; }
        state.pending.clear(); clear();
      },
      get running() { return state.running; },
    };
  }

  root.NexusRecolor = { create, classify, ink, bar, parseColor, lum };
})(globalThis);
