/* Nocturne: one garden after dark. Every picture is the same bed of leaves with one thing lit in it, so any six belong together. */
(function () {
  'use strict';
  const W = 320, H = 168, n = v => Math.round(v * 10) / 10, rnd = s => window.Covers.rnd(s);
  // Three moods of the same garden: sky, three depths of leaf, and the lights.
  const moods = {
    moss: { name: 'Moss', sky: '#101f22', deep: '#16302f', mid: '#1f4640', near: '#2f6451', rim: '#5d9170', pale: '#f3e8cb', warm: '#e9a857', rose: '#d67f86', cool: '#9cc7bd', shade: '#b9a988' },
    plum: { name: 'Plum', sky: '#1d1628', deep: '#2b2140', mid: '#403059', near: '#5b4576', rim: '#9073a6', pale: '#f6e6e4', warm: '#f0a878', rose: '#e27e9c', cool: '#b7a8e0', shade: '#bfa3ae' },
    blue: { name: 'Blue hour', sky: '#0f1b33', deep: '#17294a', mid: '#223d66', near: '#335886', rim: '#6c97c0', pale: '#f4ecd8', warm: '#f2b65c', rose: '#e58c83', cool: '#a7cbe6', shade: '#b5ab9a' }
  };
  const P = (d, f, e = '') => `<path d="${d}" fill="${f}" ${e}/>`, C = (x, y, r, f, e = '') => `<circle cx="${n(x)}" cy="${n(y)}" r="${n(r)}" fill="${f}" ${e}/>`, G = (x, y, a, s, b) => `<g transform="translate(${n(x)} ${n(y)}) rotate(${n(a)}) scale(${n(s * 100) / 100})">${b}</g>`;
  const S = (d, c, w, e = '') => `<path d="${d}" fill="none" stroke="${c}" stroke-width="${w}" stroke-linecap="round" ${e}/>`;
  // A leaf painted in two tones with its rib left light. It grows up from 0,0.
  const leaf = (l, w, a, b, rib) => P(`M0 0C${n(-w)} ${n(-l * .25)} ${n(-w * .8)} ${n(-l * .75)} 0 ${n(-l)}Z`, a) + P(`M0 0C${n(w)} ${n(-l * .25)} ${n(w * .8)} ${n(-l * .75)} 0 ${n(-l)}Z`, b) + (rib ? S(`M0 0V${n(-l * .9)}` + [.25, .42, .58, .73].map(t => `M0 ${n(-l * t)}L${n(-w * .52)} ${n(-l * (t + .13))}M0 ${n(-l * t)}L${n(w * .52)} ${n(-l * (t + .13))}`).join(''), rib, .7) : '');
  // A frond: leaflets shrinking along a bending stem.
  function frond(len, bend, a, b, rib, m = 13, wide = .34) {
    let o = '', x = 0, y = 0, t = 0, d = 'M0 0'; const st = len / m;
    for (let i = 0; i < m; i++) { t += bend / m; x += Math.sin(t) * st; y -= Math.cos(t) * st; d += `L${n(x)} ${n(y)}`; const q = i / m, l = len * wide * Math.sin(Math.PI * (.22 + q * .78)) + 2, g = t * 57.3; o += G(x, y, g + 62 - q * 20, 1, leaf(l, Math.min(l * .15, st * .42), a, a)) + G(x, y, g - 62 + q * 20, 1, leaf(l, Math.min(l * .15, st * .42), b, b)); }
    return o + S(d, rib, 1.2);
  }
  const blade = (h, bend, w, c) => P(`M${-w} 0C${n(-w)} ${n(-h * .5)} ${n(bend * .4)} ${n(-h * .8)} ${n(bend)} ${n(-h)}C${n(bend * .4 + w)} ${n(-h * .7)} ${n(w)} ${n(-h * .4)} ${w} 0Z`, c);
  function bed(m, r, part) {                       // the leaves everything stands in
    let o = '';
    if (part === 'back') {
      for (let i = 0; i < 26; i++) o += G(r() * W, r() * H, r() * 360, .7 + r() * .7, leaf(52, 15, m.deep, m.deep));
      for (let i = 0; i < 9; i++) o += G(i * 40 + r() * 20 - 10, H + 6, r() * 50 - 25, .8 + r() * .5, frond(120, r() * 1.2 - .6, m.deep, m.deep, m.sky, 13));
      for (let i = 0; i < 15; i++) { const e = r() < .5; o += G(e ? r() * 70 - 20 : W - 50 + r() * 70, r() * H, e ? 40 + r() * 70 : -40 - r() * 70, .7 + r() * .4, leaf(58, 15, m.mid, m.deep, m.deep)); }
    } else {
      for (let i = 0; i < 8; i++) { const x = i * 46 + r() * 18 - 8; o += G(x, H + 14, r() * 70 - 35, .75 + r() * .35, i % 3 === 1 ? frond(78, r() - .5, m.near, m.mid, m.rim, 11) : leaf(66, 17, m.near, m.mid, m.rim)); }
      for (let i = 0; i < 12; i++) o += G(r() * W, H + 3, 0, 1, blade(18 + r() * 26, r() * 26 - 13, 1.8, m.mid));
    }
    return o;
  }
  const glow = (id, x, y, r, c, o) => `<radialGradient id="${id}" gradientUnits="userSpaceOnUse" cx="${x}" cy="${y}" r="${r}"><stop offset="0" stop-color="${c}" stop-opacity="${o}"/><stop offset="1" stop-color="${c}" stop-opacity="0"/></radialGradient>`;

  const scenes = {
    moth(m) {
      const eye = (x, y, s) => C(x, y, 5.4 * s, m.shade) + C(x, y, 3.9 * s, m.rose) + C(x, y, 2.1 * s, m.sky) + C(x - 1 * s, y - 1 * s, .8 * s, m.pale);
      const wing = P('M2 -8C14 -34 44 -50 74 -46C80 -45 80 -39 75 -34C68 -24 60 -6 44 2C30 8 12 4 2 2Z', m.pale) + P('M2 -8C14 -34 44 -50 74 -46C76 -45.6 77.4 -44.7 78 -43.4C48 -46 20 -31 4 -5Z', m.rose) + P('M62 -28C54 -14 40 -3 24 -1C36 1 52 -4 66 -21Z', m.shade)
        + P('M2 0C18 -2 40 4 46 16C50 26 42 34 40 46C38 60 44 72 36 84C32 78 28 70 27 58C26 44 14 30 4 12Z', m.pale) + P('M27 58C26 44 14 30 4 12L6 9C20 24 33 40 33 58C33 68 35 76 36 84C32 78 28 70 27 58Z', m.cool) + S('M6 -8C22 -20 44 -30 64 -34M7 -4C22 -12 40 -18 56 -20M8 6C18 10 28 18 32 28', m.shade, .8) + eye(43, -22, 1.15) + eye(29, 20, 1);
      return { light: [160, 70, 120], art: G(160, 66, 8, 1.06, wing + `<g transform="scale(-1 1)">${wing}</g>` + P('M0 -20C5 -18 6 -8 5 2C4 14 2 24 0 28C-2 24 -4 14 -5 2C-6 -8 -5 -18 0 -20Z', m.shade) + P('M-5 -10Q0 -5 5 -10L5 -4Q0 1 -5 -4Z', m.pale) + S('M-1 -19C-6 -27 -12 -30 -19 -30M1 -19C6 -27 12 -30 19 -30', m.warm, 1.8) + S([1, 2, 3, 4, 5].map(i => `M${-3 * i - 2} ${-22 - i * 1.7}l-2 5M${3 * i + 2} ${-22 - i * 1.7}l2 5`).join(''), m.warm, .9)) };
    },
    moonflower(m, r) {
      const f = (x, y, s, a) => { let p = ''; for (let i = 0; i < 5; i++) p += G(0, 0, i * 72, 1, P('M0 0C-20 -8 -27 -27 -14 -38C-8 -43 -4 -40 0 -37C4 -40 8 -43 14 -38C27 -27 20 -8 0 0Z', i % 2 ? m.pale : '#fff8e6') + P('M0 0C-3 -12 -3 -24 0 -36C3 -24 3 -12 0 0Z', m.cool, 'opacity=".55"') + S('M-4 -8C-10 -16 -13 -24 -12 -32M4 -8C10 -16 13 -24 12 -32', m.shade, .6, 'opacity=".6"')); return G(x, y, a, s, p + C(0, 0, 6.5, m.warm) + C(0, 0, 3.4, m.pale) + [0, 1, 2, 3, 4].map(i => G(0, 0, i * 72 + 36, 1, C(0, -8.5, 1.4, m.warm))).join('')); };
      const bud = (x, y, a, s) => G(x, y, a, s, P('M0 0C-8 -8 -7 -24 0 -36C7 -24 8 -8 0 0Z', m.pale) + P('M0 0C-1 -10 2 -24 0 -36C7 -24 8 -8 0 0Z', m.cool) + P('M-7 2C-8 -6 -4 -12 0 -14C4 -12 8 -6 7 2Z', m.near));
      return { light: [176, 70, 130], art: S('M-10 40C60 20 90 110 170 90S280 20 336 60', m.rim, 2.2) + S('M170 90C190 120 230 120 250 140M80 72C90 50 84 30 100 14', m.rim, 1.6) + [[40, 34, -30], [112, 96, 150], [230, 60, 20], [280, 44, 160], [200, 104, 100], [66, 60, 190], [144, 92, -20]].map(([x, y, a]) => G(x, y, a, .62, leaf(56, 24, m.rim, m.near, m.mid))).join('') + f(176, 70, 1.15, 6) + f(84, 92, .78, 30) + f(262, 96, .7, -14) + bud(101, 16, 18, .8) + bud(300, 46, 60, .7) };
    },
    ferns(m, r) {
      const curl = (x, y, a, s) => G(x, y, a, s, S('M0 0C-4 -30 -2 -56 8 -72C16 -84 34 -82 36 -68C37 -57 24 -52 19 -60C16 -66 22 -71 27 -67', m.rim, 5) + S('M0 0C-4 -30 -2 -56 8 -72C16 -84 34 -82 36 -68', m.pale, 1, 'opacity=".5"') + [18, 30, 42, 54].map(h => G(-2 + (h > 45 ? 2 : 0), -h, -70, 1, leaf(9, 3, m.rim, m.near)) + G(-1 + (h > 45 ? 2 : 0), -h, 70, 1, leaf(9, 3, m.rim, m.near))).join(''));
      return { light: [150, 96, 130], art: G(104, 180, -22, 1, frond(176, -.9, m.rim, m.near, m.rim, 20, .3)) + G(206, 180, 20, 1, frond(176, .9, m.rim, m.near, m.rim, 20, .3)) + G(156, 180, 2, .8, frond(150, .2, m.near, m.near, m.rim, 18, .28)) + curl(112, 172, -6, 1.02) + curl(196, 174, 4, .8) + `<g>${[[92, 40], [136, 62], [182, 36], [214, 78], [160, 108], [236, 28], [66, 96], [118, 18]].map(([x, y], i) => C(x, y, i % 3 ? 1.9 : 2.7, m.warm) + C(x, y, i % 3 ? 5 : 8, m.warm, 'opacity=".22"')).join('')}</g>` };
    },
    mushrooms(m) {
      const cap = (x, y, s, a, c, d) => G(x, y, a, s, P('M-7 0C-5 20 -8 40 -11 58C-6 64 8 64 12 58C8 40 6 20 7 0Z', m.pale) + P('M1 0C2 20 3 42 2 62C6 62 10 61 12 58C8 40 6 20 7 0Z', m.shade) + P('M-13 12C-5 17 6 17 13 11C12 18 8 21 0 21S-12 18 -13 12Z', m.pale) + P('M-40 2C-30 9 30 9 40 2C30 -4 -30 -4 -40 2Z', m.shade) + S('M-30 3L-6 0M-20 5L-4 0M30 3L6 0M20 5L4 0M0 6V0', m.pale, .8) + P('M-42 2C-42 -26 -20 -42 0 -42S42 -26 42 2C30 -5 -30 -5 -42 2Z', c) + P('M10 -41C28 -37 42 -22 42 2C36 -1 30 -3 22 -3.6C26 -18 22 -32 10 -41Z', d) + [[-22, -16, 5], [-4, -30, 4.4], [-6, -12, 3.4], [14, -20, 5.4], [30, -9, 3.2], [-32, -5, 2.6]].map(([u, v, q]) => `<ellipse cx="${u}" cy="${v}" rx="${q}" ry="${q * .8}" fill="${m.pale}"/>`).join(''));
      return { light: [160, 76, 125], art: cap(158, 80, 1.28, -3, m.rose, '#a94f63') + cap(226, 112, .8, 9, m.rose, '#a94f63') + cap(92, 116, .72, -10, m.warm, '#b87434') + cap(262, 138, .42, 6, m.warm, '#b87434') + cap(56, 142, .4, -6, m.rose, '#a94f63') };
    },
    poppies(m) {
      const pop = (x, y, s, a) => G(x, y, a, s, P('M-34 -8C-40 -34 -18 -44 0 -36C18 -44 40 -34 34 -8C30 10 12 14 0 12C-12 14 -30 10 -34 -8Z', '#a94f63') + P('M-33 -4C-30 -26 -12 -30 0 -20C12 -30 30 -26 33 -4C28 14 12 18 0 15C-12 18 -28 14 -33 -4Z', m.rose) + P('M-24 2C-16 -8 -6 -9 0 -4C6 -9 16 -8 24 2C16 13 6 13 0 11C-6 13 -16 13 -24 2Z', m.warm) + C(0, 1, 5, m.sky) + [0, 1, 2, 3, 4, 5, 6, 7, 8].map(i => G(0, 1, i * 40, 1, S('M0 -6V-10', m.sky, 1) + C(0, -11, 1.3, m.sky))).join(''));
      const pod = (x, y, s, a) => G(x, y, a, s, P('M-10 0C-14 -14 -8 -22 0 -22S14 -14 10 0C6 5 -6 5 -10 0Z', m.cool) + P('M2 -22C10 -21 14 -14 10 0C8 3 5 4 2 4Z', m.near) + P('M-12 -22Q0 -29 12 -22L9 -19Q0 -23 -9 -19Z', m.pale));
      const st = (d) => S(d, m.rim, 2);
      return { light: [150, 60, 130], art: st('M128 176C130 130 116 90 122 62M210 176C206 140 222 110 216 90M58 176C66 150 52 120 60 100M270 176C264 130 276 80 268 48M170 176C168 130 176 60 168 26') + [[126, 128, 50], [212, 130, -50], [62, 140, 60], [268, 110, -60], [171, 104, 48], [126, 116, -52]].map(([x, y, a]) => G(x, y, a, .6, frond(60, a > 0 ? .5 : -.5, m.rim, m.near, m.near, 8, .36))).join('') + pop(122, 58, 1.12, -8) + pop(216, 88, .8, 10) + pop(60, 98, .6, -14) + pod(268, 48, .95, 8) + pod(168, 26, .75, -6) };
    },
    moon(m, r) {
      const br = 'M-10 128C50 120 70 90 130 92S220 70 332 30'; const at = [[14, 122], [44, 112], [70, 101], [98, 94], [126, 92], [156, 91], [186, 85], [214, 77], [244, 66], [272, 54], [300, 42]];
      return { light: [196, 62, 140], art: C(196, 62, 46, m.pale) + C(182, 50, 7, m.shade, 'opacity=".45"') + C(208, 76, 10, m.shade, 'opacity=".4"') + C(212, 46, 4.5, m.shade, 'opacity=".45"') + C(188, 82, 4, m.shade, 'opacity=".4"') + S(br, m.sky, 6) + S(br, m.near, 3.4) + S('M98 94C104 116 122 124 128 142M214 77C222 100 244 108 250 128', m.near, 2.2) + at.map(([x, y], i) => G(x, y, i % 2 ? 22 : 150, .56 + (i % 3) * .1, leaf(54, 15, i % 3 ? m.near : m.rim, m.mid, m.deep))).join('') + [[112, 120], [122, 130], [128, 146], [116, 132], [232, 104], [242, 112], [251, 130], [238, 122], [80, 106], [170, 100]].map(([x, y]) => C(x, y, 5, m.rose) + C(x - 1.6, y - 1.6, 1.3, m.pale)).join('') };
    },
    pond(m) {
      const pad = (x, y, s, a) => `<g transform="translate(${x} ${y}) scale(${s} ${s * .42}) rotate(${a})">` + P('M0 0L38 -12A40 40 0 1 0 38 12Z', m.near) + S('M0 0L-38 0M0 0L-28 26M0 0L-28 -26M0 0L4 38M0 0L4 -38', m.rim, 1.4) + '</g>';
      const pet = (a, l, w, c) => G(0, 0, a, 1, P(`M0 0C${-w} ${-l * .3} ${-w * .7} ${-l * .8} 0 ${-l}C${w * .7} ${-l * .8} ${w} ${-l * .3} 0 0Z`, c));
      const lily = (x, y, s) => G(x, y, 0, s, [-78, 78, -56, 56].map(a => pet(a, 44, 11, m.rose)).join('') + [-38, 38, -18, 18, 0].map(a => pet(a, 46, 12, a % 38 ? m.pale : '#fff8e6')).join('') + [-60, 60, -28, 28].map(a => pet(a, 30, 9, m.pale)).join('') + pet(-10, 22, 7, m.warm) + pet(10, 22, 7, m.warm) + pet(0, 20, 6, m.shade));
      const rip = (x, y, a) => [1, 1.7, 2.5].map(q => `<ellipse cx="${x}" cy="${y}" rx="${n(a * q)}" ry="${n(a * q * .3)}" fill="none" stroke="${m.cool}" stroke-width=".9" opacity="${n(.75 / q)}"/>`).join('');
      return { water: 62, light: [150, 92, 130], art: rip(250, 88, 14) + rip(52, 124, 12) + `<ellipse cx="262" cy="118" rx="26" ry="3" fill="${m.pale}" opacity=".5"/><ellipse cx="254" cy="126" rx="16" ry="2" fill="${m.pale}" opacity=".35"/><ellipse cx="268" cy="133" rx="10" ry="1.6" fill="${m.pale}" opacity=".3"/>` + pad(96, 108, 1.15, 200) + pad(210, 134, 1.25, 20) + pad(150, 128, 1.6, 90) + pad(296, 100, .8, 160) + pad(28, 90, .7, 40) + lily(150, 122, 1.35) + lily(232, 134, .62) };
    },
    foxgloves(m) {
      const bell = (x, y, s, a, c, d) => G(x, y, a, s, P('M-4 0C-7 8 -11 18 -12 27C-7 33 7 33 12 27C11 18 7 8 4 0Z', c) + P('M-12 27C-7 21 7 21 12 27C7 33 -7 33 -12 27Z', d) + C(-3, 27, 1.1, m.sky) + C(3, 28.4, 1.1, m.sky) + C(1, 25, .9, m.sky));
      const spire = (x, base, h, s, a, c, d) => { let o = S(`M0 0V${-h}`, m.rim, 2.6); const k = Math.floor(h / 11); for (let i = 0; i < k; i++) { const q = i / k, y = -h * .28 - q * h * .7, z = 1.15 - q * .8; o += bell(i % 2 ? 4 : -4, y, z, i % 2 ? -48 : 48, c, d); if (i % 3 === 1) o += bell(0, y, z * .95, 0, c, d); } return G(x, base, a, s, o + G(0, -h, 0, .5, leaf(20, 6, m.rim, m.near)) + G(0, -h * .1, 60, .9, leaf(54, 16, m.rim, m.near, m.mid)) + G(0, -h * .13, -60, .9, leaf(54, 16, m.rim, m.near, m.mid))); };
      return { light: [160, 70, 130], art: spire(158, 176, 164, 1, 2, m.rose, m.pale) + spire(86, 182, 140, .86, -7, m.cool, m.pale) + spire(232, 182, 138, .84, 8, m.pale, m.warm) + spire(290, 186, 110, .7, 12, m.rose, m.pale) + spire(30, 188, 108, .7, -12, m.pale, m.warm) };
    }
  };
  const names = { moth: 'Luna moth', moonflower: 'Moonflower', ferns: 'Fireflies', mushrooms: 'Toadstools', poppies: 'Poppies', moon: 'Moonrise', pond: 'Water lily', foxgloves: 'Foxgloves' };
  function draw(scene, mood, seed) {
    const m = moods[mood] || moods.moss, r = rnd(seed + 11), s = scenes[scene](m, r), [x, y, R] = s.light;
    const water = s.water ? `<rect y="${s.water}" width="${W}" height="${H}" fill="${m.deep}"/><rect y="${s.water}" width="${W}" height="${H}" fill="url(#g)"/>` : '';
    return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${H}" width="${W * 2}" height="${H * 2}" preserveAspectRatio="xMidYMid slice"><defs>${glow('g', x, y, R, m.cool, .34)}</defs><rect width="${W}" height="${H}" fill="${m.sky}"/>${bed(m, r, 'back')}<rect width="${W}" height="${H}" fill="url(#g)"/>${water}${s.art}${bed(m, r, 'front')}</svg>`;
  }
  // The side bar's own picture: a climbing plant, tall and narrow.
  function vine(mood, seed) {
    const m = moods[mood] || moods.moss, r = rnd(seed + 5); let o = '', d = 'M40 720'; for (let y = 700; y > 0; y -= 20) d += `L${n(40 + Math.sin(y / 52) * 17)} ${y}`;
    for (let i = 0; i < 24; i++) o += G(r() * 80, 720 - r() * 560, r() * 360, .8, leaf(52, 14, m.deep, m.deep));
    o += S(d, m.near, 2.4); for (let y = 700, i = 0; y > 230; y -= 27, i++) { const x = 40 + Math.sin(y / 52) * 17; o += G(x, y, i % 2 ? 62 : -62, .5 + (y / 720) * .36, leaf(50, 17, m.near, m.mid, m.rim)); }
    [[52, 556, .92], [24, 512, .5]].forEach(([x, y, s]) => { o += G(x, y, 14, s * .62, [0, 72, 144, 216, 288].map(a => G(0, 0, a, 1, P('M0 0C-20 -8 -27 -27 -14 -38C-8 -43 -4 -40 0 -37C4 -40 8 -43 14 -38C27 -27 20 -8 0 0Z', m.pale) + P('M0 0C-3 -12 -3 -24 0 -36C3 -24 3 -12 0 0Z', m.cool))).join('') + C(0, 0, 6, m.warm)); });
    return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 80 720" width="160" height="1440" preserveAspectRatio="xMidYMax slice"><defs><linearGradient id="f" x1="0" y1="0" x2="0" y2="1"><stop offset=".42" stop-color="${m.sky}"/><stop offset=".72" stop-color="${m.sky}" stop-opacity="0"/><stop offset=".8" stop-color="${m.sky}" stop-opacity="0"/><stop offset=".86" stop-color="${m.sky}" stop-opacity=".8"/></linearGradient></defs><rect width="80" height="720" fill="${m.sky}"/>${o}<rect width="80" height="720" fill="url(#f)"/></svg>`;
  }
  window.Nocturne = { draw, vine, moods, scenes: Object.keys(scenes), names };
})();
