// A colour picker for course colours: a rainbow button opens a spectrum (hue strip plus a saturation and brightness
// square), HEX and RGB entry, a live preview, recently used colours and a way back to the default. Colours are stored as
// lowercase "#rrggbb" and nothing else, the same form themes use, so they can travel with a shared appearance.
(function (root) {
  'use strict';
  const U = root.NexusUtil;
  const clamp = (n, lo, hi) => Math.min(hi, Math.max(lo, n));
  const RECENT_MAX = 8;

  /** "#rgb" or "#rrggbb" (any case, hash optional) to "#rrggbb", or null. */
  function parseHex(v) {
    const s = String(v == null ? '' : v).trim().toLowerCase().replace(/^#/, '');
    if (/^[0-9a-f]{6}$/.test(s)) return '#' + s;
    if (/^[0-9a-f]{3}$/.test(s)) return '#' + s.split('').map((c) => c + c).join('');
    return null;
  }
  function toRgb(hex) { const h = parseHex(hex) || '#000000'; return { r: parseInt(h.slice(1, 3), 16), g: parseInt(h.slice(3, 5), 16), b: parseInt(h.slice(5, 7), 16) }; }
  const toHex = ({ r, g, b }) => '#' + [r, g, b].map((n) => clamp(Math.round(n), 0, 255).toString(16).padStart(2, '0')).join('');
  /** h 0..360, s and v 0..100. */
  function rgbToHsv({ r, g, b }) {
    const R = r / 255, G = g / 255, B = b / 255, max = Math.max(R, G, B), min = Math.min(R, G, B), d = max - min;
    let h = 0;
    if (d) h = max === R ? ((G - B) / d + 6) % 6 : max === G ? (B - R) / d + 2 : (R - G) / d + 4;
    return { h: Math.round(h * 60) % 360, s: max ? Math.round((d / max) * 100) : 0, v: Math.round(max * 100) };
  }
  function hsvToRgb({ h, s, v }) {
    const S = clamp(s, 0, 100) / 100, V = clamp(v, 0, 100) / 100, H = ((h % 360) + 360) % 360 / 60, i = Math.floor(H), f = H - i;
    const p = V * (1 - S), q = V * (1 - S * f), t = V * (1 - S * (1 - f));
    const [r, g, b] = [[V, t, p], [q, V, p], [p, V, t], [p, q, V], [t, p, V], [V, p, q]][i % 6];
    return { r: r * 255, g: g * 255, b: b * 255 };
  }
  /** The recent list after using `hex`: newest first, once each, at most RECENT_MAX. */
  const remember = (recent, hex) => { const c = parseHex(hex); return c ? [c, ...(recent || []).filter((x) => x !== c)].slice(0, RECENT_MAX) : (recent || []).slice(0, RECENT_MAX); };

  /**
   * The button and its panel. opts: { value, fallback, label, recent, onApply(hex), onReset(), onRemember(list) }.
   * `value` is the chosen colour ('' when the course uses its default), `fallback` what the default looks like.
   */
  function field(k, opts) {
    const { h } = k;
    const start = parseHex(opts.value) || parseHex(opts.fallback) || '#4338ca';
    // The hex is the truth: typing a colour keeps its exact value; only the spectrum controls derive one from hue, saturation and brightness.
    let hsv = rgbToHsv(toRgb(start)), cur = start, open = false;
    const hexNow = () => cur;
    const fromHsv = (next) => { hsv = next; cur = toHex(hsvToRgb(hsv)); };
    const fromHex = (hex) => { cur = parseHex(hex) || cur; hsv = rgbToHsv(toRgb(cur)); };

    const button = h('button', { type: 'button', class: 'swatch-btn rainbow', 'aria-label': opts.label || 'Custom colour', 'aria-expanded': 'false', title: 'Choose any colour',
      on: { click: () => toggle() } });
    const panel = h('div', { class: 'cpop', role: 'dialog', 'aria-label': 'Choose a colour', hidden: true });
    // Nothing inside the panel may start a drag of whatever card or list it was opened from, or be taken for a click outside it.
    for (const t of ['pointerdown', 'mousedown', 'dragstart', 'click']) panel.addEventListener(t, (e) => { e.stopPropagation(); if (t === 'dragstart') e.preventDefault(); });
    let off = null;
    const wrap = h('span', { class: 'cpwrap' }, button);

    const hostOf = () => { const r = button.getRootNode(); return (r && r.querySelector && r.querySelector('.nx')) || (r && r.host ? r : button.ownerDocument.body); };
    function place() {
      const win = button.ownerDocument.defaultView, vw = win.innerWidth, vh = win.innerHeight, b = button.getBoundingClientRect();
      const w = panel.offsetWidth || 360, ph = panel.offsetHeight || 520;
      let left = Math.min(Math.max(12, b.left), vw - w - 12); left = Math.max(12, left);
      let top = b.bottom + 8; if (top + ph > vh - 12) top = b.top - ph - 8; if (top < 12) top = Math.max(12, Math.min(12, vh - ph - 12));
      panel.style.left = left + 'px'; panel.style.top = top + 'px';
    }
    function toggle(force) {
      const next = force === undefined ? !open : force;
      if (next === open) return;
      open = next; button.setAttribute('aria-expanded', String(open));
      const doc = button.ownerDocument, win = doc.defaultView;
      if (open) {
        fromHex(parseHex(opts.value) || parseHex(opts.fallback) || start); draw();
        hostOf().append(panel); panel.hidden = false; place();
        const away = (e) => { const path = e.composedPath ? e.composedPath() : []; if (!path.includes(panel) && !path.includes(button)) toggle(false), opts.onLive && opts.onLive(null); };
        const key = (e) => { if (e.key === 'Escape') { e.stopPropagation(); e.preventDefault(); if (opts.onLive) opts.onLive(null); toggle(false); button.focus(); } };
        const resize = () => place();
        doc.addEventListener('pointerdown', away, true); doc.addEventListener('keydown', key, true); win.addEventListener('resize', resize); win.addEventListener('scroll', resize, true);
        off = () => { doc.removeEventListener('pointerdown', away, true); doc.removeEventListener('keydown', key, true); win.removeEventListener('resize', resize); win.removeEventListener('scroll', resize, true); };
        const first = panel.querySelector('.cp-sv'); if (first) first.focus({ preventScroll: true });
      } else { panel.hidden = true; panel.remove(); if (off) { off(); off = null; } }
    }

    function draw() {
      const hex = hexNow(), rgb = toRgb(hex);
      const sv = h('div', { class: 'cp-sv', tabindex: '0', role: 'slider', 'aria-label': 'Saturation and brightness', 'aria-valuetext': `Saturation ${hsv.s}%, brightness ${hsv.v}%`,
        style: { background: `linear-gradient(to top,#000,transparent),linear-gradient(to right,#fff,hsl(${hsv.h} 100% 50%))` } },
        h('i', { class: 'cp-knob', style: { left: hsv.s + '%', top: (100 - hsv.v) + '%', background: hex } }));
      const move = (e) => { const r = sv.getBoundingClientRect(); fromHsv({ ...hsv, s: Math.round(clamp((e.clientX - r.left) / r.width, 0, 1) * 100), v: Math.round((1 - clamp((e.clientY - r.top) / r.height, 0, 1)) * 100) }); live(true); };
      sv.addEventListener('pointerdown', (e) => { try { sv.setPointerCapture(e.pointerId); } catch (_) { /* synthetic */ } move(e); const up = () => { sv.removeEventListener('pointermove', move); sv.removeEventListener('pointerup', up); }; sv.addEventListener('pointermove', move); sv.addEventListener('pointerup', up); });
      sv.addEventListener('keydown', (e) => {
        const d = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, 1], ArrowDown: [0, -1] }[e.key]; if (!d) return; e.preventDefault();
        fromHsv({ ...hsv, s: clamp(hsv.s + d[0] * (e.shiftKey ? 10 : 1), 0, 100), v: clamp(hsv.v + d[1] * (e.shiftKey ? 10 : 1), 0, 100) }); live(true);
      });
      const slider = (label, key, max, extra) => h('label', { class: 'cp-row' }, h('span', {}, label), h('input', { type: 'range', min: 0, max, value: hsv[key], class: extra || '', 'aria-label': label, on: { input: (e) => { fromHsv({ ...hsv, [key]: Number(e.target.value) }); live(true); } } }), h('output', {}, key === 'h' ? hsv.h + '°' : hsv[key] + '%'));
      const hexIn = h('input', { type: 'text', value: hex, maxlength: 7, size: 8, spellcheck: 'false', 'aria-label': 'Hex colour', on: { change: (e) => {
        const c = parseHex(e.target.value); if (!c) { e.target.setAttribute('aria-invalid', 'true'); return; } fromHex(c); live(); } } });
      const num = (key) => h('input', { type: 'number', min: 0, max: 255, value: Math.round(rgb[key]), 'aria-label': key.toUpperCase() === 'R' ? 'Red' : key === 'g' ? 'Green' : 'Blue', class: 'tiny',
        on: { change: (e) => { fromHex(toHex({ ...toRgb(hexNow()), [key]: clamp(Number(e.target.value) || 0, 0, 255) })); live(); } } });
      const recent = (opts.recent || []).filter((c) => parseHex(c));
      const presets = (opts.presets || []).filter((c) => parseHex(c));
      U.setChildren(panel,
        h('div', { class: 'cpop-head' }, h('h3', {}, 'Custom colour'), k.btn('Close', () => { if (opts.onLive) opts.onLive(null); toggle(false); button.focus(); }, { kind: 'quiet' })),
        sv,
        slider('Hue', 'h', 359, 'cp-hue'), slider('Saturation', 's', 100), slider('Brightness', 'v', 100),
        h('div', { class: 'cp-row' }, h('span', {}, 'Hex'), hexIn),
        h('div', { class: 'cp-row' }, h('span', {}, 'RGB'), h('span', { class: 'cp-rgb' }, num('r'), num('g'), num('b'))),
        h('div', { class: 'cp-preview', 'aria-label': 'Preview' }, h('span', { class: 'cp-old', style: { background: parseHex(opts.value) || parseHex(opts.fallback) || start }, title: 'Current' }, 'Current'), h('span', { class: 'cp-new', style: { background: hex }, title: 'New' }, 'New'), h('b', {}, hex)),
        recent.length ? h('div', { class: 'cp-recent' }, h('span', { class: 'small muted' }, 'Recent'), recent.map((c) => h('button', { type: 'button', class: 'swatch-btn', style: { background: c }, 'aria-label': 'Recent colour ' + c, title: c, on: { click: () => { fromHex(c); live(); } } }))) : null,
        presets.length ? h('div', { class: 'cp-presets' }, h('span', { class: 'small muted' }, 'Preset colours'), presets.map((c) => h('button', { type: 'button', class: 'swatch-btn', style: { background: c }, 'aria-label': 'Preset colour ' + c, title: c, on: { click: () => { fromHex(c); live(); } } }))) : null,
        h('div', { class: 'cp-actions' },
          k.btn('Use this colour', () => { const c = hexNow(); const list = remember(opts.recent, c); opts.recent = list; if (opts.onRemember) opts.onRemember(list); opts.value = c; opts.onApply(c); toggle(false); }, { kind: 'primary' }),
          k.btn('Cancel', () => { if (opts.onLive) opts.onLive(null); toggle(false); }, { kind: 'quiet' }),
          opts.onReset ? k.btn('Reset to default', () => { opts.value = ''; opts.onReset(); toggle(false); }, { kind: 'quiet', title: 'Go back to the colour Nexus picks for this course' }) : null));
    }
    // Redrawing the panel while a slider is dragged would drop it: only the values around it are refreshed then.
    function live(fromSlider) {
      if (opts.onLive) opts.onLive(hexNow());
      if (fromSlider) { const hex = hexNow(), rgb = toRgb(hex); const q = (s) => panel.querySelector(s);
        const knob = q('.cp-knob'), svEl = q('.cp-sv');
        if (knob) { knob.style.left = hsv.s + '%'; knob.style.top = (100 - hsv.v) + '%'; knob.style.background = hex; }
        if (svEl) svEl.style.background = `linear-gradient(to top,#000,transparent),linear-gradient(to right,#fff,hsl(${hsv.h} 100% 50%))`;
        const rngs = panel.querySelectorAll('input[type=range]'); if (rngs.length === 3) { rngs[0].value = hsv.h; rngs[1].value = hsv.s; rngs[2].value = hsv.v; }
        const outs = panel.querySelectorAll('output'); if (outs[0]) outs[0].textContent = hsv.h + '°'; if (outs[1]) outs[1].textContent = hsv.s + '%'; if (outs[2]) outs[2].textContent = hsv.v + '%';
        const hx = q('input[aria-label="Hex colour"]'); if (hx) hx.value = hex;
        const nums = panel.querySelectorAll('.cp-rgb input'); if (nums.length === 3) { nums[0].value = Math.round(rgb.r); nums[1].value = Math.round(rgb.g); nums[2].value = Math.round(rgb.b); }
        const nw = q('.cp-new'); if (nw) nw.style.background = hex; const hp = q('.cp-hex'); if (hp) hp.textContent = hex; const pb = q('.cp-preview b'); if (pb) pb.textContent = hex;
      } else draw();
    }
    return wrap;
  }

  root.NexusColorPicker = { parseHex, toRgb, toHex, rgbToHsv, hsvToRgb, remember, field, RECENT_MAX };
})(globalThis);
