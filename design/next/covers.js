/* The cover series: one drawing per subject, made from a few flat inks that overprint each other. No pictures are stored: a cover is
   a subject, a set of inks and a number that arranges it. draw() answers an SVG as text. */
(function () {
  'use strict';
  const W = 240, H = 124;
  function rnd(seed) { let a = (seed * 2654435761) >>> 0; return () => { a = (a + 0x6D2B79F5) >>> 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }
  const n = v => Math.round(v * 10) / 10;
  const C = (x, y, r, f, e = '') => `<circle cx="${n(x)}" cy="${n(y)}" r="${n(r)}" fill="${f}" ${e}/>`;
  const R = (x, y, w, h, f, rx = 0, e = '') => `<rect x="${n(x)}" y="${n(y)}" width="${n(w)}" height="${n(h)}" rx="${rx}" fill="${f}" ${e}/>`;
  const P = (d, f, e = '') => `<path d="${d}" fill="${f}" ${e}/>`;
  const L = (d, s, w, e = '') => `<path d="${d}" fill="none" stroke="${s}" stroke-width="${w}" ${e}/>`;

  const motifs = {
    // Chemistry: a lattice of atoms, large enough to be shapes first and a molecule second
    lattice(k, r) {
      const o = [], R = 31, sx = R * Math.sqrt(3), ox = r() * 30 - 30; let b = ''; const at = [];
      for (let j = -1; j < 4; j++) for (let i = -1; i < 6; i++) { const x = ox + i * sx + (j % 2 ? sx / 2 : 0), y = 14 + j * R * 1.5; b += `M${n(x)} ${n(y - R / 2)}V${n(y + R / 2)}M${n(x)} ${n(y + R / 2)}L${n(x + sx / 2)} ${n(y + R)}M${n(x)} ${n(y + R / 2)}L${n(x - sx / 2)} ${n(y + R)}`; at.push([x, y + R / 2, i + j * 2], [x, y - R / 2, i * 2 + j + 1]); }
      const s = Math.floor(r() * 7); at.forEach(([x, y, t]) => { const q = ((t * 3 + s) % 7 + 7) % 7; if (q === 0) o.push(C(x, y, 22, k.a)); else if (q === 3) o.push(C(x, y, 14, k.b)); });
      o.push(L(b, k.c, 3.4, 'class="no" stroke-linejoin="round"')); at.forEach(([x, y, t]) => { const q = ((t * 3 + s) % 7 + 7) % 7; o.push(q === 0 ? C(x, y, 8, k.p, 'class="no"') : C(x, y, 5.5, k.c, 'class="no"')); });
      return o.join('');
    },
    // Geometry: quarter turns of a compass
    turns(k, r) {
      const t = 41.4, o = [], f = [k.a, k.b, k.c, k.a, k.b];
      for (let y = 0; y < 3; y++) for (let x = 0; x < 6; x++) {
        const q = Math.floor(r() * 4), c = f[Math.floor(r() * f.length)], X = x * t, Y = y * t, kind = r(), cx = X + (q % 2) * t, cy = Y + (q > 1 ? t : 0), sx = q % 2 ? -1 : 1, sy = q > 1 ? -1 : 1, sw = sx * sy > 0 ? 0 : 1;
        const quarter = R => `M${n(cx)} ${n(cy)}h${n(sx * R)}A${R} ${R} 0 0 ${1 - sw} ${n(cx)} ${n(cy + sy * R)}Z`;
        if (kind < .6) o.push(P(quarter(t), c));
        else if (kind < .82) o.push(P(quarter(t), c), P(quarter(t * .66), k.p, 'class="no"'), P(quarter(t * .33), c));
        else o.push(P(`M${n(X)} ${n(Y)}h${t}L${n(X)} ${n(Y + t)}Z`, c));
      }
      return o.join('');
    },
    // Literature: quotation marks in conversation
    quotes(k, r) {
      const mark = (x, y, s, f, up) => `<g transform="translate(${n(x)} ${n(y)}) scale(${up ? -s : s})">` + P('M21 -4C21 22 8 42 -18 52L-24 41C-10 34 -3 26 -2 16C-14 17 -22 8 -22 -3C-22 -15 -13 -24 -1 -24C13 -24 21 -16 21 -4Z', f) + '</g>';
      const a = r() < .5, k1 = a ? k.b : k.a, k2 = a ? k.a : k.b;
      return mark(34, 74, 1.28, k1, true) + mark(92, 74, 1.28, k1, true) + mark(154, 44, 1.28, k2) + mark(212, 44, 1.28, k2) + R(122, -4, 3.4, 140, k.c, 0, 'class="no" transform="rotate(14 124 62)"');
    },
    // History: an arcade, one age built on the last
    arcade(k, r) {
      const o = [], w = 48, f = [k.a, k.b, k.c]; const arch = (x, y, R, c, e) => P(`M${n(x - R)} ${H}V${n(y)}A${R} ${R} 0 0 1 ${n(x + R)} ${n(y)}V${H}Z`, c, e);
      const h = [52, 34, 66, 40, 58]; const s = Math.floor(r() * 5);
      for (let i = 0; i < 5; i++) { const x = 24 + i * w, y = h[(i + s) % 5], c = f[(i + s) % 3], d = f[(i + s + 1) % 3]; o.push(arch(x, y, 24, c), arch(x, y + 4, 17, k.p, 'class="no"'), arch(x, y + 9, 12, d)); if ((i + s) % 2) o.push(arch(x, y + 18, 5.5, k.p, 'class="no"')); }
      o.push(R(0, H - 9, W, 9, k.c)); return o.join('');
    },
    // Languages: people talking over each other
    voices(k, r) {
      const b = (x, y, w, h, f, t) => '<g class="no">' + R(x, y, w, h, f, h / 2) + P(t > 0 ? `M${n(x + w * .7)} ${n(y + h - 12)}l6 25l-27 -14Z` : `M${n(x + w * .3)} ${n(y + h - 12)}l-6 25l27 -14Z`, f) + '</g>';
      const s = r() * 14 - 7, o = [b(-22, 14 + s, 128, 58, k.a, -1), b(74, 40 - s, 116, 52, k.b, 1), b(150, 6 + s, 112, 50, k.c, -1), b(-10, 88, 74, 34, k.c, 1), b(176, 78, 84, 40, k.a, 1)];
      [0, 1, 2].forEach(i => o.push(C(110 + i * 20, 66 - s, 4.6, k.p, 'class="no"'))); return o.join('');
    },
    // Computer science: bits, some of them joined up into words
    bits(k, r) {
      const o = [], s = 20, f = [k.a, k.a, k.b, k.c];
      for (let y = 0; y < 7; y++) for (let x = 0; x < 12;) { const len = r() < .3 ? 2 + Math.floor(r() * 3) : 1, c = f[Math.floor(r() * 4)], X = x * s + 2, Y = y * s - 6; if (r() < .8) o.push(R(X, Y, Math.min(len, 12 - x) * s - 4, s - 4, c, 8)); else o.push(C(X + 8, Y + 8, 2.6, k.c)); x += len; }
      return o.join('');
    },
    // Physical education: lanes of a track, from above
    lanes(k, r) {
      const o = [], dx = r() * 60 - 10, f = [k.a, k.b, k.a, k.b, k.a]; const ring = (i) => { const g = i * 15; return `x="${n(20 + dx + g)}" y="${n(-46 + g)}" width="${n(290 - 2 * g)}" height="${n(200 - 2 * g)}" rx="${n(100 - g)}"`; };
      f.forEach((c, i) => o.push(`<rect ${ring(i)} fill="none" stroke="${c}" stroke-width="12"/>`));
      o.push(`<rect x="${n(103 + dx)}" y="37" width="124" height="34" rx="17" fill="${k.c}"/>`);
      [[0, 82], [1, 60], [2, 96], [4, 74]].forEach(([i, y]) => o.push(C(20 + dx + i * 15, Math.min(y, 62) - 2 + i * 3, 5, k.c, 'class="no"'))); return o.join('');
    },
    // Music: strings, struck at different moments
    strings(k, r) {
      const o = [], hs = [.35, .6, .95, .7, .45, .82, 1, .66, .38, .74, .9, .5]; const s = Math.floor(r() * 12);
      for (let i = 0; i < 12; i++) { const h = hs[(i + s) % 12] * 108; o.push(R(5 + i * 20, 62 - h / 2, 11, h, [k.a, k.c, k.a, k.b][i % 4], 5.5)); }
      return o.join('') + R(0, 60.5, W, 3, k.c, 0, 'class="no"');
    },
    // Biology: petals and cells are the same shape
    petals(k, r) {
      const o = [], v = R => `M0 0C${n(R * .55)} ${n(-R * .28)} ${n(R * .55)} ${n(-R * .82)} 0 ${-R}C${n(-R * .55)} ${n(-R * .82)} ${n(-R * .55)} ${n(-R * .28)} 0 0Z`;
      const fl = (x, y, R, m, a, c, d) => { let s = `<g transform="translate(${x} ${y}) rotate(${a})">`; for (let i = 0; i < m; i++) s += `<g transform="rotate(${360 / m * i})">${P(v(R), i % 2 ? c : d)}</g>`; return s + C(0, 0, R * .17, k.p, 'class="no"') + '</g>'; };
      const a = r() * 40; o.push(fl(58, 64, 64, 8, a, k.a, k.b), fl(172, 32, 50, 6, a + 12, k.b, k.b), fl(212, 104, 46, 8, a, k.b, k.a), fl(124, 118, 32, 6, a, k.a, k.a)); [[116, 20, 40], [150, 96, -60], [8, 6, 120], [232, 14, 200], [100, 122, 250]].forEach(([x, y, q]) => o.push(`<g transform="translate(${x} ${y}) rotate(${q})">${P(v(30), k.c)}</g>`)); return o.join('');
    },
    // Algebra: a family of curves
    curves(k, r) {
      const o = [], x = 96 + r() * 50, f = [k.a, k.p, k.b, k.p, k.c, k.p, k.a]; f.forEach((c, i) => { const w = 132 - i * 19, y = 6 + i * 13; o.push(P(`M${n(x - w)} ${H + 4}Q${n(x)} ${n(2 * y - H - 8)} ${n(x + w)} ${H + 4}Z`, c, c === k.p ? 'class="no"' : '')); });
      o.push(R(0, 92, W, 5, k.c), C(x + 63, 94.5, 9, k.b), C(x - 63, 94.5, 9, k.b)); return o.join('');
    },
    // Earth and environmental science: contour lines
    contours(k, r) {
      const o = [], ph = r() * 6; const blob = (x, y, R, e, c) => { let d = ''; for (let i = 0; i <= 48; i++) { const t = i / 48 * Math.PI * 2, q = R * (1 + .13 * Math.sin(3 * t + ph) + .08 * Math.sin(5 * t - ph)); d += (i ? 'L' : 'M') + n(x + q * 1.35 * Math.cos(t)) + ' ' + n(y + q * Math.sin(t)); } return P(d + 'Z', c, e); };
      [[70, 74, [92, 74, 57, 41, 26, 12]], [204, 24, [66, 50, 35, 20, 8]]].forEach(([x, y, Rs], j) => Rs.forEach((R, i) => o.push(blob(x, y, R, i % 2 ? 'class="no"' : '', i % 2 ? k.p : (i + j * 2) % 3 === 0 ? k.a : (i + j) % 4 ? k.b : k.c)))); return o.join('');
    },
    // Art: paper cut with scissors
    cutouts(k, r) {
      const sea = (x, y, s, a, c) => `<g transform="translate(${x} ${y}) rotate(${a}) scale(${s})">` + P('M0 60C-6 34 -8 20 -6 8C-14 20 -28 26 -36 20C-42 14 -34 6 -26 4C-18 2 -10 -4 -7 -12C-16 -6 -32 -8 -34 -18C-35 -27 -24 -28 -17 -24C-11 -21 -6 -26 -5 -32C-12 -34 -20 -44 -14 -52C-7 -60 3 -56 5 -47C7 -40 6 -34 7 -28C13 -34 24 -38 30 -31C35 -24 28 -16 20 -14C12 -12 8 -8 8 -2C16 -8 30 -8 35 1C38 10 28 16 20 13C13 11 8 16 8 24C8 38 9 48 12 60Z', c) + '</g>';
      const a = r() * 16 - 8; return sea(40, 60, 1.15, a, k.a) + sea(120, 66, 1.2, 180 + a, k.b) + sea(200, 58, 1.15, -a, k.c) + C(82, 18, 12, k.c) + C(160, 108, 13, k.a) + C(161, 14, 7, k.b) + C(80, 110, 7, k.b);
    },
    // Physics: two waves meeting
    waves(k, r) {
      const o = [], d = r() * 24; for (let i = 8; i > 0; i--) o.push(`<circle cx="${n(54 + d)}" cy="62" r="${i * 16}" fill="none" stroke="${k.a}" stroke-width="7"/>`, `<circle cx="${n(196 - d)}" cy="62" r="${i * 16}" fill="none" stroke="${k.b}" stroke-width="7"/>`);
      o.push(C(54 + d, 62, 7, k.c), C(196 - d, 62, 7, k.c)); return o.join('');
    }
  };
  const names = { lattice: 'Lattice', turns: 'Compass', quotes: 'Dialogue', arcade: 'Arcade', voices: 'Voices', bits: 'Bits', lanes: 'Lanes', strings: 'Strings', petals: 'Petals', curves: 'Curves', contours: 'Contours', cutouts: 'Cutouts', waves: 'Waves' };
  const subject = name => { const s = name.toLowerCase(), t = [[/chem/, 'lattice'], [/geom|trig/, 'turns'], [/algebra|calc|math|stat/, 'curves'], [/liter|english|writing|reading/, 'quotes'], [/hist|govern|civic|econ/, 'arcade'], [/french|spanish|latin|german|chinese|japanese|language/, 'voices'], [/comput|program|robot|engineer/, 'bits'], [/physical ed|health|p\.?e\.?$|fitness|sport|strength/, 'lanes'], [/band|music|choir|orchestra/, 'strings'], [/bio|botany|life/, 'petals'], [/physics/, 'waves'], [/earth|environ|geog/, 'contours'], [/art|design|photo|ceram/, 'cutouts']].find(([re]) => re.test(s)); return t ? t[1] : 'cutouts'; };
  /* inks: {p: the cover's own colour, a, b, c: what is printed on it, dark: true when p is dark (dark covers cannot be overprinted)} */
  function draw(motif, inks, seed) {
    const mix = inks.dark ? '' : '.x>*:not(.no),.x g:not(.no) path:not(.no){mix-blend-mode:multiply}.x g{mix-blend-mode:normal}';
    return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${H}" width="${W * 3}" height="${H * 3}" preserveAspectRatio="xMidYMid slice"><style>${mix}</style>${R(0, 0, W, H, inks.p)}<g class="x">${motifs[motif](inks, rnd(seed + 1))}</g></svg>`;
  }
  window.Covers = { draw, motifs: Object.keys(motifs), names, subject, rnd };
})();
