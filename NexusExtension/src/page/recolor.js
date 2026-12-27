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
  const ATTRS = ['data-nx-bg', 'data-nx-fg', 'data-nx-bd', 'data-nx-flat', 'data-nx-ink'];
  const SHAPES = 'path, circle, ellipse, rect, polygon, polyline, line, use', ICON = 64;
  const BATCH_LIMIT = 4000;

  function parseColor(text) {
    const m = /^rgba?\(\s*([\d.]+)[ ,]+([\d.]+)[ ,]+([\d.]+)(?:[ ,/]+([\d.]+%?))?\s*\)$/.exec(text || '');
    if (!m) return null;
    let a = m[4] === undefined ? 1 : m[4].endsWith('%') ? parseFloat(m[4]) / 100 : parseFloat(m[4]);
    return { r: +m[1], g: +m[2], b: +m[3], a };
  }
  const lum = (c) => { const f = (v) => { v /= 255; return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; }; return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b); };
  const saturation = (c) => { const mx = Math.max(c.r, c.g, c.b), mn = Math.min(c.r, c.g, c.b); return mx === 0 ? 0 : (mx - mn) / mx; };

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
        if (recolored) { if (l <= 0.12) out.fg = 'text'; else if (l <= 0.4 && saturation(fg) < 0.25) out.fg = 'muted'; }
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

  function create(doc, options = {}) {
    const state = { dark: false, observer: null, timer: 0, pending: new Set(), running: false, count: 0 };
    const view = doc.defaultView;
    const ours = (el) => el.closest && el.closest(SKIP_SELECTOR);

    /** What is behind an element, from the nearest ancestor that has an opaque background. */
    function behindOf(el) {
      for (let p = el.parentElement; p; p = p.parentElement) {
        if (p.getAttribute && p.hasAttribute('data-nx-bg')) return { lum: 1, recolored: true };
        const bg = parseColor(view.getComputedStyle(p).backgroundColor);
        if (bg && bg.a >= 0.6) return { lum: lum(bg), recolored: false };
      }
      return { lum: 1, recolored: false };   // the page itself is white unless Schoology says otherwise
    }

    function icon(svg, behind) {
      if (!state.dark || !behind.recolored) return 0;
      const box = svg.getBoundingClientRect(); if (box.width > ICON || box.height > ICON) return 0;      // a drawing, not an icon
      const shapes = [...svg.querySelectorAll(SHAPES)].filter((s) => !s.closest('defs, clipPath, mask, symbol, pattern'));
      // Most of Schoology's icons only point at a drawing that is kept once for the whole page, and its lines have their colour there.
      for (const u of shapes.filter((s) => s.tagName === 'use')) {
        const id = (u.getAttribute('href') || u.getAttribute('xlink:href') || ''), drawn = id.startsWith('#') && doc.getElementById(id.slice(1));
        if (drawn) shapes.push(...[drawn, ...drawn.querySelectorAll(SHAPES)].filter((s) => s.matches(SHAPES) && !s.closest('clipPath, mask, pattern')));
      }
      for (const s of shapes) { const v = ink(view.getComputedStyle(s), behind, true); if (v) s.setAttribute('data-nx-ink', v); }
      return shapes.length;
    }

    /** Walks a subtree top-down so each element knows what is behind it. Returns how many elements it looked at. */
    function walk(rootEl, budget) {
      let used = 0;
      const visit = (el, behind) => {
        if (used >= budget || SKIP_TAGS.has(el.tagName) || ours(el)) return;
        used++;
        if (el.tagName === 'svg') { used += icon(el, behind); return; }
        const { out, behind: next } = classify(view.getComputedStyle(el), behind, state.dark);
        if (out.bg) el.setAttribute('data-nx-bg', out.bg);
        if (out.fg) el.setAttribute('data-nx-fg', out.fg);
        if (out.bd) el.setAttribute('data-nx-bd', '');
        if (out.flat) el.setAttribute('data-nx-flat', '');
        for (const child of el.children) visit(child, next);
      };
      // The page background itself belongs to the theme (it is set directly), so the walk starts below <body>.
      if (rootEl === doc.body) { for (const child of rootEl.children) visit(child, { lum: 1, recolored: false }); }
      else visit(rootEl, behindOf(rootEl));
      return used;
    }

    function clear() { for (const a of ATTRS) for (const el of doc.querySelectorAll(`[${a}]`)) el.removeAttribute(a); }

    function flush() {
      state.timer = 0;
      const batch = [...state.pending]; state.pending.clear();
      let budget = BATCH_LIMIT;
      for (const el of batch) { if (!el.isConnected || budget <= 0) continue; budget -= walk(el, budget); }
    }

    function watch() {
      if (state.observer || !view.MutationObserver) return;
      state.observer = new view.MutationObserver((records) => {
        for (const r of records) for (const n of r.addedNodes) if (n.nodeType === 1 && !ours(n)) state.pending.add(n);
        if (state.pending.size && !state.timer) state.timer = view.setTimeout(flush, 250);
      });
      state.observer.observe(doc.body, { childList: true, subtree: true });
    }

    return {
      /** Classify everything now. `dark` says whether the theme is dark (changes which colours count as "wrong"). */
      start(dark) {
        state.dark = !!dark; state.running = true;
        clear();
        state.count = walk(doc.body, 30000);
        watch();
        return state.count;
      },
      /** Same theme family: nothing to do, the attributes point at tokens. A light/dark change starts over from original colours. */
      update(dark) { if (!state.running) return this.start(dark); if (!!dark !== state.dark) return this.start(dark); return state.count; },
      stop() {
        state.running = false;
        if (state.observer) { state.observer.disconnect(); state.observer = null; }
        if (state.timer) { view.clearTimeout(state.timer); state.timer = 0; }
        state.pending.clear(); clear();
      },
      get running() { return state.running; },
    };
  }

  root.NexusRecolor = { create, classify, ink, parseColor, lum };
})(globalThis);
