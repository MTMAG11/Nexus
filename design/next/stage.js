/* The stage. A picture is a handful of parts, each drawn once at the size it is shown and then only moved, so eight of them can play at
   the screen's own speed. A collection registers itself with Stage.add; a scene answers {draw(ctx, t)} in a space of 320 by 200. */
(function () {
  'use strict';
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
    if (o.blur) g.filter = `blur(${o.blur * s}px)`;
    g.setTransform(s, 0, 0, s, (m - x0) * s, (m - y0) * s); f(g); g.setTransform(1, 0, 0, 1, 0, 0); g.filter = 'none';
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
  const made = new Map(), LIMIT = 150e6; let weight = 0, held = 0; // bytes; pictures on screen are never let go
  function get(set, scene, colors, seed, scale) {
    const key = [set, scene, colors.key, seed, scale].join('|'); let e = made.get(key); if (e) { e.t = last; return e.i; }
    const S = sets[set]; weight = 0; const i = S.make(scene, colors, seed, { s: scale, r: rnd(seed * 7 + 3), sprite: (...a) => sprite(scale, ...a), put, pen }); e = { i, t: last, w: weight }; made.set(key, e); held += e.w;
    prune(); return i;
  }
  let swept = 0; function prune() { if (held > LIMIT) for (const [k, x] of [...made].sort((a, b) => a[1].t - b[1].t)) { if (held <= LIMIT || last - x.t < 1500) break; held -= x.w; made.delete(k); } }
  function render(cv, a, t, scale) {                // fills the canvas, cropping like object-fit: cover
    const g = cv.getContext('2d'), i = get(a.set, a.scene, a.colors, a.seed || 0, scale), z = Math.max(cv.width / W, cv.height / H), f = (sets[a.set].scenes[a.scene] || {}).focus || [.5, .5];
    if (i.gl) return i.gl(g, cv, t); g.setTransform(z, 0, 0, z, (cv.width - W * z) * f[0], (cv.height - H * z) * f[1]); i.draw(g, t);
  }
  const step = v => [.35, .5, .75, 1, 1.5, 2, 3, 4, 6][[.35, .5, .75, 1, 1.5, 2, 3, 4, 6].findIndex(x => x >= v - .02)] || 6;

  // ---- what plays
  let live = [], motion = 'on', speed = 1, clock = 40, cost = 0, half = false, flip = 0; const seen = new WeakSet();
  const still = matchMedia('(prefers-reduced-motion: reduce)');
  const io = new IntersectionObserver(l => l.forEach(e => e.isIntersecting ? seen.add(e.target) : seen.delete(e.target)), { rootMargin: '20px' });
  function mount(el, a, o = {}) {
    const b = el.getBoundingClientRect(), dpr = Math.min(devicePixelRatio || 1, o.dpr || 2), w = o.w || el.clientWidth || b.width, h = o.h || el.clientHeight || b.height; el.width = Math.round(w * dpr) || 2; el.height = Math.round(h * dpr) || 2;
    const it = { el, a, scale: step(Math.max(el.width / W, el.height / H)), hover: !!o.hover, over: false, frozen: !!o.still }; io.observe(el); live.push(it); render(el, a, clock, it.scale); return it;
  }
  const drop = root => { live = live.filter(i => { if (root.contains(i.el)) { io.unobserve(i.el); return false; } return true; }); };
  const point = (el, on) => live.forEach(i => { if (i.el === el || (el && el.contains && el.contains(i.el))) i.over = on; });
  function tick(now) {
    requestAnimationFrame(tick); const dt = Math.min(.1, (now - last) / 1000); last = now; if (document.hidden) return; if (held > LIMIT && now - swept > 2000) { swept = now; prune(); }
    if (motion === 'off' && !live.some(i => i.over && i.hover)) return; flip ^= 1; clock += dt * speed; if (half && flip) return;
    const t0 = performance.now(); let n = 0;
    for (const i of live) { if (i.frozen || !seen.has(i.el)) continue; if (i.hover ? !i.over : motion === 'off' || (motion === 'hover' && !i.over)) continue; render(i.el, i.a, clock, i.scale); n++; }
    if (n) { cost = cost * .95 + (performance.now() - t0) * .05; half = half ? cost > 5 : cost > 9; }
  }
  requestAnimationFrame(tick);
  const thumbs = new Map();                          // one still of a picture, for the gallery
  function thumb(a, w = 200, h = 125) { const key = [a.set, a.scene, a.colors.key, a.seed || 0, w].join('|'); let c = thumbs.get(key); if (!c) { c = canvas(w, h); render(c, a, 41, step(Math.max(w / W, h / H))); thumbs.set(key, c); if (thumbs.size > 900) thumbs.delete(thumbs.keys().next().value); } return c; }
  window.Stage = { add: (id, s) => { sets[id] = s; }, sets, mount, drop, point, thumb, canvas, rnd, set: o => { if (o.motion) motion = o.motion; if (o.speed) speed = o.speed; }, reduced: () => still.matches, stats: () => ({ cost: +cost.toFixed(2), half, playing: live.filter(i => !i.frozen && !i.hover && seen.has(i.el)).length, kept: made.size, mb: Math.round(held / 1e6), thumbs: thumbs.size }) };
})();
