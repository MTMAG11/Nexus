// The stage. A living picture is a handful of parts, each drawn once at the size it is shown and then only moved, so a page of them can
// play smoothly. A collection registers itself with NexusStage.add; a scene answers {draw(ctx, t)} in a space of 320 by 200. Only what
// can be seen plays, nothing plays in a hidden tab, and nothing at all runs on a page without a living picture.
(function (root) {
  'use strict';
  const L = () => root.NexusLive, document = root.document;
  const W = 320, H = 200, sets = {}; let last = 0;
  const rnd = seed => { let a = ((seed + 1) * 2654435761) >>> 0; return () => { a = (a + 0x6D2B79F5) >>> 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; };
  const canvas = (w, h) => { const c = document.createElement('canvas'); c.width = Math.max(1, Math.round(w)); c.height = Math.max(1, Math.round(h)); return c; };
  let fibre; // paper: long soft fibres and a fine tooth
  function grain() {
    if (fibre) return fibre; const c = fibre = canvas(256, 256), g = c.getContext('2d'), r = rnd(4), d = g.createImageData(256, 256);
    for (let i = 0; i < d.data.length; i += 4) { const v = r(); d.data[i] = d.data[i + 1] = d.data[i + 2] = v > .5 ? 255 : 0; d.data[i + 3] = Math.abs(v - .5) * 34; }
    g.putImageData(d, 0, 0); for (let i = 0; i < 260; i++) { g.strokeStyle = r() > .5 ? 'rgba(255,255,255,.12)' : 'rgba(0,0,0,.06)'; g.lineWidth = .6; g.beginPath(); const x = r() * 256, y = r() * 256; g.moveTo(x, y); g.quadraticCurveTo(x + r() * 16 - 8, y + r() * 16 - 8, x + r() * 30 - 15, y + r() * 30 - 15); g.stroke(); } return c;
  }
  // A sprite covers the box x0,y0 to x1,y1 of the scene. o.paper = height above what lies behind, in scene units.
  function sprite(s, x0, y0, x1, y1, f, o = {}) {
    const m = o.paper ? 9 + o.paper * 2 : o.blur ? o.blur * 3 : 1, w = (x1 - x0 + 2 * m) * s, h = (y1 - y0 + 2 * m) * s; let c = canvas(w, h), g = c.getContext('2d'); weight += c.width * c.height * 4;
    g.setTransform(s, 0, 0, s, (m - x0) * s, (m - y0) * s); f(g); g.setTransform(1, 0, 0, 1, 0, 0);
    if (o.blur) { const b = canvas(w, h), q = b.getContext('2d'); q.filter = `blur(${o.blur * s}px)`; q.drawImage(c, 0, 0); c = b; g = q; }      // once, for the finished part: as a pen it would blur every stroke by itself
    if (o.paper) {
      g.globalCompositeOperation = 'source-atop'; const l = g.createLinearGradient(0, 0, w * .25, h); l.addColorStop(0, 'rgba(255,255,255,.13)'); l.addColorStop(.6, 'rgba(255,255,255,0)'); l.addColorStop(1, 'rgba(20,16,50,.13)'); g.fillStyle = l; g.fillRect(0, 0, w, h); g.fillStyle = g.createPattern(grain(), 'repeat'); g.fillRect(0, 0, w, h);
      const edge = (dx, dy, col) => { const e = canvas(w, h), q = e.getContext('2d'); q.drawImage(c, 0, 0); q.globalCompositeOperation = 'destination-out'; q.drawImage(c, dx * s, dy * s); q.globalCompositeOperation = 'source-in'; q.fillStyle = col; q.fillRect(0, 0, w, h); return e; };
      const hi = edge(.55, .75, 'rgba(255,255,255,.55)'), lo = edge(-.4, -.6, 'rgba(30,20,60,.22)'); g.drawImage(lo, 0, 0); g.drawImage(hi, 0, 0);
      const b = canvas(w, h), q = b.getContext('2d'); q.shadowColor = 'rgba(24,18,58,.42)'; q.shadowBlur = o.paper * 2.4 * s; q.shadowOffsetX = o.paper * .35 * s; q.shadowOffsetY = o.paper * .9 * s; q.drawImage(c, 0, 0); q.shadowColor = 'rgba(24,18,58,.25)'; q.shadowBlur = s; q.shadowOffsetX = 0; q.shadowOffsetY = .5 * s; q.drawImage(c, 0, 0); c = b;
    }
    return { c, x: x0 - m, y: y0 - m, w: w / s, h: h / s };
  }
  // Put a sprite down: moved by x,y; turned by r and stretched by sx,sy about px,py; a = opacity.
  function put(g, p, x = 0, y = 0, r = 0, px = 0, py = 0, sx = 1, sy = 1, a = 1) {
    if (a <= 0) return; const was = g.globalAlpha; if (a !== 1) g.globalAlpha = was * a;
    if (r || sx !== 1 || sy !== 1) { g.save(); g.translate(px + x, py + y); if (r) g.rotate(r); if (sx !== 1 || sy !== 1) g.scale(sx, sy); g.drawImage(p.c, p.x - px, p.y - py, p.w, p.h); g.restore(); } else g.drawImage(p.c, p.x + x, p.y + y, p.w, p.h);
    if (a !== 1) g.globalAlpha = was;
  }
  // Pens
  const pen = {
    F: (g, d, c) => { g.fillStyle = c; g.fill(new Path2D(d), 'evenodd'); }, L: (g, d, c, w, cap = 'round') => { g.strokeStyle = c; g.lineWidth = w; g.lineCap = cap; g.lineJoin = 'round'; g.stroke(new Path2D(d)); },
    O: (g, x, y, r, c, ry) => { g.fillStyle = c; g.beginPath(); g.ellipse(x, y, r, ry || r, 0, 0, 7); g.fill(); }, B: (g, x, y, w, h, c, r = 0) => { g.fillStyle = c; g.beginPath(); g.roundRect(x, y, w, h, r); g.fill(); },
    at: (g, x, y, a, s, f) => { g.save(); g.translate(x, y); g.rotate(a * Math.PI / 180); if (s !== 1) g.scale(s, s); f(g); g.restore(); },
    glow: (g, x, y, r, c, o = 1) => { const q = g.createRadialGradient(x, y, 0, x, y, r); q.addColorStop(0, c); q.addColorStop(1, 'rgba(0,0,0,0)'); const w = g.globalAlpha; g.globalAlpha = w * o; g.fillStyle = q; g.fillRect(x - r, y - r, 2 * r, 2 * r); g.globalAlpha = w; }
  };

  // ---- instances, kept so that repainting the page costs nothing
  const made = new Map(), LIMIT = 48e6; let weight = 0, held = 0; // bytes; pictures on screen are never let go
  function get(set, scene, colors, seed, scale) {
    const key = [set, scene, colors.key, seed, scale].join('|'); let e = made.get(key); if (e) { e.t = last; return e.i; }
    const S = sets[set]; weight = 0; const i = S.make(scene, colors, seed, { s: scale, r: rnd(seed * 7 + 3), sprite: (...a) => sprite(scale, ...a), put, pen }); e = { i, t: last, w: weight }; made.set(key, e); held += e.w;
    prune(); return i;
  }
  let swept = 0; function prune() { if (held > LIMIT) for (const [k, x] of [...made].sort((a, b) => a[1].t - b[1].t)) { if (held <= LIMIT || last - x.t < 1500) break; held -= x.w; made.delete(k); } }
  function render(cv, a, t, scale) {                // fills the canvas, cropping like object-fit: cover
    const g = cv.getContext('2d', { alpha: false }), i = get(a.set, a.scene, a.colors, a.seed || 0, scale), z = Math.max(cv.width / W, cv.height / H), f = cv.__at || (sets[a.set].focus || {})[a.scene] || [.5, .5];
    if (i.gl) return i.gl(g, cv, t); g.setTransform(z, 0, 0, z, (cv.width - W * z) * f[0], (cv.height - H * z) * f[1]); i.draw(g, t);
  }
  const STEPS = [.35, .5, .75, 1, 1.5, 2, 3, 4], step = v => STEPS.find((x) => x >= v - .02) || 4;

  // ---- what plays
  // How often a picture is drawn follows from how much of it changes, measured for each of them (docs/performance.md). Drawing costs little; what costs is every
  // moment at which the screen has to be put together again, half a percent of a processor core for each one a second. So the pictures move at the same moments:
  // lively ones 16 times a second, the others 8, and one that fills the page twice as often, because there a step is larger.
  const LIVELY = new Set('chart-armillary chart-sun garden-moth marble-stone popup-peaks popup-planets popup-viaduct popup-whale print-flock print-meadow print-mobile print-tiles valley-flight'.split(' ')), CALM = new Set('chart-astrolabe chart-orrery chart-phases garden-foxgloves garden-moonflower garden-poppies marble-bouquet marble-chevron marble-curl marble-nonpareil marble-peacock marble-water marble-wave popup-balloons popup-harbour print-arches print-citrus print-ripple valley-moonrise valley-lake valley-aurora valley-pines valley-tide valley-giant'.split(' ')), BEAT = 1000 / 32;
  const every = (it) => { const k = it.a.set + '-' + it.a.scene, big = it.el.width * it.el.height > 1.2e6; return ((it.over && !it.hover) || (LIVELY.has(k) && it.el.clientWidth >= 200) ? 2 : big && CALM.has(k) ? 2 : 4) / (big && LIVELY.has(k) ? 2 : 1); };
  let live = [], motion = 'on', speed = 1, clock = 40, cost = 0, half = false, beat = 0, asked = false, curtain = null, behind = new Set(), looks = 0, running = false, page = 'daybreak'; const seen = new WeakSet(), byEl = new WeakMap();
  const quiet = root.matchMedia ? root.matchMedia('(prefers-reduced-motion: reduce)') : { matches: false, addEventListener() {} };
  const looked = (doc) => !doc.hidden && !doc.documentElement.hasAttribute('data-nexus-away');
  const io = root.IntersectionObserver && new root.IntersectionObserver((l) => { l.forEach((e) => (e.isIntersecting ? seen.add(e.target) : seen.delete(e.target))); wake(); }, { rootMargin: '20px' });
  const ro = root.ResizeObserver && new root.ResizeObserver((l) => l.forEach((e) => { const it = byEl.get(e.target); if (it && size(it)) { paint(it); wake(); } }));
  /** What to draw for an id: its own colors, or the page's. */
  const act = (id, paint) => { const p = L().parse(id); return p && sets[p.set] ? { set: p.set, scene: p.scene, colors: L().COLORS[p.colors || paint || page] || L().COLORS.daybreak, seed: 0 } : null; };
  const plays = (it) => !it.frozen && (it.hover || motion === 'hover' ? it.over : motion !== 'off');
  function size(it) {
    const el = it.el, dpr = Math.min(root.devicePixelRatio || 1, it.dpr || 2), w = Math.max(2, Math.round((el.clientWidth || el.width / dpr) * dpr)), h = Math.max(2, Math.round((el.clientHeight || el.height / dpr) * dpr));
    if (Math.abs(el.width - w) < 2 && Math.abs(el.height - h) < 2) return false; el.width = w; el.height = h; it.scale = step(Math.max(w / W, h / H)); return true;
  }
  const paint = (it) => { try { render(it.el, it.a, it.at || clock, it.scale); } catch (e) { it.frozen = true; root.console.error('Nexus artwork:', e); } };
  function mount(el, a, o = {}) {
    drop(el); const it = { el, a, scale: 1, dpr: o.dpr, hover: !!o.hover, over: false, frozen: !!o.still }; it.scale = step(Math.max(el.width / W, el.height / H)); size(it);
    byEl.set(el, it); live.push(it); if (io) io.observe(el); else seen.add(el); if (ro) ro.observe(el); paint(it); wake(); return it;
  }
  function drop(where) { live = live.filter((i) => { if (i.el === where || (where.contains && where.contains(i.el))) { if (io) io.unobserve(i.el); if (ro) ro.unobserve(i.el); byEl.delete(i.el); return false; } return true; }); }
  /** Pointing at something wakes the pictures in it. */
  const point = (el, on) => { live.forEach((i) => { if (i.el === el || (el && el.contains && el.contains(i.el))) i.over = on; }); wake(); };
  const showing = () => live.filter((i) => plays(i) && seen.has(i.el) && !behind.has(i));
  /** What lies in front of the page (the drawer): a picture wholly under it is not drawn. */
  function front(el) { curtain = el; look(); wake(); }
  function look() { behind = new Set(); if (!curtain || !curtain.isConnected) { curtain = null; return; } const c = curtain.getBoundingClientRect(); for (const i of live) { const r = i.el.getBoundingClientRect(); if (r.top >= c.top && r.left >= c.left - 1 && r.right <= c.right + 1 && !curtain.contains(i.el)) behind.add(i); } }
  function wake() { if (running || !live.length || !looked(document) || (!curtain && !showing().length)) return; running = true; last = root.performance.now(); root.setTimeout(tick, 0); }
  function tick() {      // a timer, and a frame only when there is something to draw: asking for every frame keeps the whole page awake
    const now = root.performance.now(), dt = Math.min(.3, (now - last) / 1000); last = now; clock += dt * speed; if (!looked(document)) { running = false; return; }
    if (held > LIMIT && now - swept > 2000) { swept = now; prune(); } if (curtain && now - looks > 400) { looks = now; look(); }
    if (live.some((i) => !i.el.isConnected)) live.filter((i) => !i.el.isConnected).forEach((i) => drop(i.el));
    const now_ = showing(); if (!now_.length) { if (curtain) root.setTimeout(tick, 400); else running = false; return; }
    const often = now_.map((i) => every(i) * (half ? 2 : 1)), stride = Math.min(...often); beat = beat - (beat % stride) + stride; const due = now_.filter((i, n) => beat % often[n] === 0);
    if (due.length && !asked) { asked = true; root.requestAnimationFrame(() => { asked = false; const t0 = root.performance.now(); for (const i of due) if (i.el.isConnected) paint(i); cost = cost * .95 + (root.performance.now() - t0) * .05; half = half ? cost > 2.5 : cost > 5; }); }      // a slower computer gets half of them
    root.setTimeout(tick, Math.max(4, BEAT * stride - (root.performance.now() - now)));
  }
  let left = 0; document.addEventListener('visibilitychange', () => { root.clearTimeout(left); if (document.hidden) left = root.setTimeout(() => { made.clear(); thumbs.clear(); held = 0; }, 60e3); });      // a tab nobody looks at keeps its last picture, not the parts it is made of
  document.addEventListener('visibilitychange', wake); if (quiet.addEventListener) quiet.addEventListener('change', wake);
  const thumbs = new Map();                          // one still of a picture, for galleries
  function thumb(a, w = 200, h = 125) { const key = [a.set, a.scene, a.colors.key, a.seed || 0, w].join('|'); let c = thumbs.get(key); if (!c) { c = canvas(w, h); render(c, a, 41, step(Math.max(w / W, h / H))); thumbs.set(key, c); if (thumbs.size > 400) thumbs.delete(thumbs.keys().next().value); } return c; }
  const stills = new Map();
  /** The picture as an address an <img> can show. */
  function still(id, paint) { const a = act(id, paint); if (!a) return ''; const key = id + '|' + a.colors.key; if (!stills.has(key)) { if (stills.size > 60) stills.delete(stills.keys().next().value); const c = thumb(a, 640, 400); stills.set(key, c.toDataURL('image/jpeg', .88)); thumbs.delete([a.set, a.scene, a.colors.key, 0, 640].join('|')); } return stills.get(key); }
  /** A living picture as an element. It starts when `adopt` finds it on the page. */
  function picture(doc, id, o = {}) {
    if (!act(id)) return null; const c = doc.createElement('canvas'); c.width = c.height = 2; c.className = o.cls || ''; c.dataset.live = id; c.setAttribute('aria-hidden', 'true');
    if (o.paint) c.dataset.paint = o.paint; if (o.hover) c.dataset.hover = ''; if (o.still) c.dataset.still = ''; if (o.dpr) c.dataset.dpr = o.dpr; return c;
  }
  function adopt(host) {
    for (const el of host.querySelectorAll('canvas[data-live]')) { const a = act(el.dataset.live, el.dataset.paint); if (!a) continue; const sig = [a.set, a.scene, a.colors.key].join(); if (byEl.has(el) && el.__sig === sig) continue; el.__sig = sig; mount(el, a, { hover: 'hover' in el.dataset, still: 'still' in el.dataset, dpr: +el.dataset.dpr || 0 }); }
    wake();
  }
  function set(o) { if (o.motion) motion = o.motion === 'system' ? (quiet.matches ? 'off' : 'on') : o.motion === 'always' ? 'on' : o.motion === 'never' ? 'off' : o.motion; if (o.speed) speed = o.speed; if (o.paint) page = o.paint; wake(); }
  root.NexusStage = { front, render, add: (id, s) => { sets[id] = s; }, sets, act, mount, drop, point, thumb, still, picture, adopt, canvas, rnd, set, wake, reduced: () => quiet.matches, playing: () => motion, shows: (el) => { const i = byEl.get(el); return !!i && plays(i) && seen.has(el) && !behind.has(i) && looked(document); },
    stats: () => ({ cost: +cost.toFixed(2), half, running, playing: showing().length, draws: Math.round(showing().reduce((n, i) => n + 32 / every(i), 0)), kept: made.size, mb: Math.round(held / 1e6) }) };
})(globalThis);
