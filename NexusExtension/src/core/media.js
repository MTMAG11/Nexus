// The built-in cover library. Patterns are original artwork drawn by the code below as small SVGs; the pixel-art loops are
// original GIF files packaged with the extension. Neither downloads anything, and a course keeps only "lib:<id>".
// ONLINE lists public-domain works elsewhere, used as ordinary picture addresses and only with permission.
(function (root) {
  'use strict';

  // [sky or ground, horizon, far shape, near shape, light]
  const COLORWAYS = {
    ember: { name: 'Ember', c: ['#2b0f16', '#c8502f', '#8e2f2a', '#3a1219', '#ffd089'] },
    tide: { name: 'Tide', c: ['#06202e', '#1f7f95', '#155a72', '#082c3d', '#bdf3ea'] },
    moss: { name: 'Moss', c: ['#10251a', '#5d8a4a', '#35603a', '#173522', '#eaf2b0'] },
    dusk: { name: 'Dusk', c: ['#1b1440', '#b0579a', '#6a3f8f', '#241a55', '#ffc7d9'] },
    ink: { name: 'Ink', c: ['#101114', '#5c6068', '#3a3d44', '#1a1b1f', '#f2f0e9'] },
  };

  /** The same picture every time: a small seeded generator. */
  const rng = (seed) => { let a = 0; for (const ch of seed) a = (a * 31 + ch.charCodeAt(0)) >>> 0; return () => { a = (a + 0x6d2b79f5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; };
  const n = (v) => Math.round(v * 10) / 10;
  const many = (count, f) => Array.from({ length: count }, (_, i) => f(i)).join('');
  const rect = (x, y, w, h, fill, more = '') => `<rect x="${n(x)}" y="${n(y)}" width="${n(w)}" height="${n(h)}" fill="${fill}" ${more}/>`;
  const circle = (x, y, r, fill, more = '', inner = '') => `<circle cx="${n(x)}" cy="${n(y)}" r="${n(r)}" fill="${fill}" ${more}>${inner}</circle>`;
  const path = (d, fill, more = '', inner = '') => `<path d="${d}" fill="${fill}" ${more}>${inner}</path>`;
  const sky = (a, b) => `<defs><linearGradient id="s" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${a}"/><stop offset="1" stop-color="${b}"/></linearGradient></defs><rect width="400" height="160" fill="url(#s)"/>`;
  const ridge = (r, base, amp, step, fill) => { let d = `M0 160 L0 ${n(base)}`; for (let x = step; x <= 400 + step; x += step) d += ` L${x} ${n(base - r() * amp)}`; return path(d + ' L400 160 Z', fill); };
  const wave = (y, amp, len, fill, more, inner) => { let d = `M${-len} ${y}`; for (let x = -len; x < 400 + len; x += len) d += ` q${len / 4} ${-amp} ${len / 2} 0 t${len / 2} 0`; return path(d + ` V170 H${-len} Z`, fill, more, inner); };
  // Movement is only added when asked for, so the still version of a picture is the same drawing.
  const move = (anim, attr, values, dur, begin = 0) => (anim ? `<animate attributeName="${attr}" values="${values}" dur="${dur}s" begin="${-begin}s" repeatCount="indefinite"/>` : '');
  const shift = (anim, from, to, dur, begin = 0) => (anim ? `<animateTransform attributeName="transform" type="translate" from="${from}" to="${to}" dur="${dur}s" begin="${-begin}s" repeatCount="indefinite"/>` : '');
  const turn = (anim, cx, cy, dur, back) => (anim ? `<animateTransform attributeName="transform" type="rotate" from="${back ? 360 : 0} ${cx} ${cy}" to="${back ? 0 : 360} ${cx} ${cy}" dur="${dur}s" repeatCount="indefinite"/>` : '');
  const stars = (r, c, anim, count, height) => many(count, () => circle(r() * 400, r() * height, r() * 1.3 + 0.4, c, `opacity="${n(0.4 + r() * 0.6)}"`, r() < 0.35 ? move(anim, 'opacity', '1;.15;1', 2 + n(r() * 3), r() * 3) : ''));
  const falling = (r, anim, count, shape, speed) => many(count, () => { const x = r() * 420 - 10, y = r() * 160, d = speed + r() * speed; return `<g>${shape(x, y, r)}${shift(anim, '0 -170', '0 170', n(d), r() * d)}</g>`; });

  // id, title, category, tags, moves?, draw(colours, random, animate)
  const DESIGNS = [
    ['ridges', 'Ridgelines', 'Mountains', 'mountain landscape layers', false, (c, r) => sky(c[0], c[1]) + circle(290, 52, 22, c[4]) + ridge(r, 108, 58, 50, c[2]) + ridge(r, 138, 42, 40, c[3]) + ridge(r, 156, 22, 32, c[0])],
    ['peaks', 'Snow peaks', 'Mountains', 'mountain snow alpine', false, (c, r) => sky(c[1], c[2]) + many(5, (i) => { const x = i * 90 - 20 + r() * 30, h = 70 + r() * 60, w = 70 + r() * 30; return path(`M${n(x - w)} 160 L${n(x)} ${n(160 - h)} L${n(x + w)} 160Z`, i % 2 ? c[3] : c[0]) + path(`M${n(x - w * 0.22)} ${n(160 - h * 0.78)} L${n(x)} ${n(160 - h)} L${n(x + w * 0.22)} ${n(160 - h * 0.78)} l-8 -4 -7 8 -8 -6 -8 7z`, c[4]); })],
    ['dunes', 'Dunes', 'Landscapes', 'desert sand calm', false, (c, r) => sky(c[0], c[1]) + circle(96, 62, 26, c[4], 'opacity=".9"') + many(4, (i) => { const y = 88 + i * 18, m = r() * 120; return path(`M0 160 V${y} C ${n(80 + m)} ${n(y - 34)} ${n(180 + m)} ${n(y + 24)} 400 ${n(y - 10 - r() * 20)} V160Z`, [c[2], c[3], c[2], c[0]][i], i === 2 ? 'opacity=".85"' : ''); })],
    ['meadow', 'Rolling fields', 'Landscapes', 'hills nature fields', false, (c, r) => sky(c[4], c[1]) + many(4, (i) => { const y = 78 + i * 22; return path(`M0 160 V${y + r() * 14} Q ${n(90 + r() * 90)} ${y - 26} 210 ${y + 4} T 400 ${y - 6} V160Z`, [c[2], c[1], c[2], c[3]][i]); }) + many(24, () => rect(r() * 400, 120 + r() * 36, 2, 5, c[4], 'opacity=".5"'))],
    ['swell', 'Swell', 'Oceans', 'ocean sea waves water', true, (c, r, a) => sky(c[0], c[1]) + circle(300, 46, 20, c[4]) + many(4, (i) => wave(92 + i * 18, 12 - i, 100 + i * 14, [c[1], c[2], c[3], c[0]][i], '', shift(a, '0 0', `${100 + i * 14} 0`, 7 + i * 2)))],
    ['lighthouse', 'Lighthouse', 'Night', 'ocean night coast light', true, (c, r, a) => sky(c[0], c[3]) + stars(r, c[4], a, 40, 90) + path('M306 58 L40 20 L40 108Z', c[4], 'opacity=".22"', move(a, 'opacity', '.28;.04;.28', 6)) + path('M296 138 L301 62 H313 L318 138Z', c[4]) + rect(300, 52, 14, 11, c[1]) + path('M297 52 L307 42 L317 52Z', c[0]) + rect(299, 88, 16, 10, c[1]) + ridge(r, 146, 20, 44, c[0]) + wave(150, 6, 90, c[2], 'opacity=".8"', shift(a, '0 0', '90 0', 8))],
    ['rain', 'Rain', 'Rain', 'weather calm night', true, (c, r, a) => sky(c[3], c[2]) + ridge(r, 140, 34, 26, c[0]) + falling(r, a, 70, (x, y) => `<path d="M${n(x)} ${n(y)} l-5 14" stroke="${c[4]}" stroke-width="1" opacity=".55"/>`, 0.8)],
    ['window-rain', 'Rainy window', 'Rain', 'cozy indoor weather', true, (c, r, a) => rect(0, 0, 400, 160, c[3]) + rect(70, 14, 260, 132, c[1]) + many(12, () => circle(90 + r() * 220, 90 + r() * 40, 3 + r() * 7, c[4], 'opacity=".28"')) + falling(r, a, 30, (x, y) => `<path d="M${n(70 + (x % 260 + 260) % 260)} ${n(y)} v10" stroke="${c[4]}" stroke-width="1.4" opacity=".6"/>`, 1.6) + rect(70, 0, 260, 14, c[3]) + rect(70, 146, 260, 14, c[0]) + rect(196, 14, 7, 132, c[0]) + rect(70, 76, 260, 6, c[0])],
    ['starfield', 'Starfield', 'Space', 'stars night sky', true, (c, r, a) => sky(c[0], c[3]) + stars(r, c[4], a, 130, 160) + path('M40 30 l70 26', 'none', `stroke="${c[4]}" stroke-width="1.5" opacity="0"`, move(a, 'opacity', '0;0;.9;0;0;0', 9))],
    ['planet', 'Ringed planet', 'Space', 'planet orbit cosmos', true, (c, r, a) => sky(c[0], c[3]) + stars(r, c[4], a, 60, 160) + circle(270, 84, 48, c[1]) + path('M232 58 q38 18 80 6 M224 84 q48 20 94 4 M232 108 q36 12 74 2', 'none', `stroke="${c[2]}" stroke-width="7"`) + `<ellipse cx="270" cy="88" rx="86" ry="18" fill="none" stroke="${c[4]}" stroke-width="3" opacity=".8" transform="rotate(-12 270 88)"/>` + `<g>${circle(270, 20, 7, c[4])}${turn(a, 270, 84, 26)}</g>`],
    ['aurora', 'Aurora', 'Night', 'northern lights sky', true, (c, r, a) => sky(c[0], c[3]) + stars(r, c[4], false, 50, 90) + many(3, (i) => path(`M-20 ${60 + i * 16} C 80 ${10 + i * 22}, 160 ${110 - i * 10}, 260 ${46 + i * 14} S 380 ${70 + i * 10}, 420 ${36 + i * 16}`, 'none', `stroke="${[c[4], c[1], c[2]][i]}" stroke-width="${26 - i * 5}" stroke-linecap="round" opacity=".38"`, move(a, 'opacity', '.22;.55;.22', 7 + i * 2, i))) + ridge(r, 148, 28, 20, c[0])],
    ['skyline', 'City at night', 'Cities', 'city buildings windows night', true, (c, r, a) => sky(c[0], c[1]) + circle(330, 40, 14, c[4]) + many(14, (i) => { const w = 24 + r() * 14, h = 46 + r() * 72, x = i * 30 - 6; return rect(x, 160 - h, w, h, i % 2 ? c[3] : c[0]) + many(9, (j) => (r() < 0.55 ? rect(x + 5 + (j % 3) * 7, 166 - h + Math.floor(j / 3) * 11, 4, 5, c[4], `opacity="${n(0.4 + r() * 0.6)}"`).replace('/>', `>${r() < 0.12 ? move(a, 'opacity', '1;1;.1;1', 5 + n(r() * 5), r() * 5) : ''}</rect>`) : '')); })],
    ['bridge', 'Bridge', 'Cities', 'city river harbour', false, (c, r) => sky(c[1], c[2]) + circle(200, 98, 30, c[4]) + rect(0, 108, 400, 52, c[3]) + many(20, () => rect(r() * 380, 114 + r() * 40, 8 + r() * 26, 1.5, c[4], 'opacity=".35"')) + path('M0 96 Q70 96 110 34 Q200 130 290 34 Q330 96 400 96', 'none', `stroke="${c[0]}" stroke-width="2.5"`) + rect(105, 30, 10, 86, c[0]) + rect(285, 30, 10, 86, c[0]) + rect(0, 96, 400, 7, c[0]) + many(30, (i) => rect(12 + i * 13, 66 + Math.abs(((i * 13 + 12) % 180) - 90) / 5, 1, 34 - Math.abs(((i * 13 + 12) % 180) - 90) / 5, c[0]))],
    ['pines', 'Pine forest', 'Forests', 'trees woods nature', false, (c, r) => sky(c[1], c[2]) + circle(70, 46, 18, c[4], 'opacity=".85"') + many(3, (k) => many(20 - k * 4, () => { const x = r() * 420 - 10, h = 34 + k * 20 + r() * 18, y = 112 + k * 24; return path(`M${n(x - h / 4)} ${y} L${n(x)} ${n(y - h)} L${n(x + h / 4)} ${y}Z`, [c[2], c[3], c[0]][k]); }) + rect(0, 112 + k * 24, 400, 48, [c[2], c[3], c[0]][k]))],
    ['fireflies', 'Fireflies', 'Forests', 'trees night glow', true, (c, r, a) => sky(c[3], c[0]) + many(12, (i) => rect(i * 36 + r() * 16, 0, 5 + r() * 9, 160, c[0], `opacity="${n(0.5 + r() * 0.5)}"`)) + many(28, () => `<g>${circle(r() * 400, 40 + r() * 110, 2.2, c[4], '', move(a, 'opacity', '0;1;.3;1;0', 3 + n(r() * 4), r() * 4))}${shift(a, '0 6', '0 -10', 5 + n(r() * 5), r() * 5)}</g>`)],
    ['pixel-hills', 'Pixel hills', 'Pixel art', 'pixel 8bit retro landscape', false, (c, r) => rect(0, 0, 400, 160, c[1]) + rect(0, 0, 400, 56, c[2], 'opacity=".55"') + rect(288, 24, 32, 32, c[4]) + rect(280, 32, 48, 16, c[4]) + many(3, (k) => { let h = 60 - k * 12; return many(25, (i) => { h = Math.max(16, Math.min(92 - k * 14, h + (Math.floor(r() * 3) - 1) * 8)); return rect(i * 16, 160 - h + k * 8, 16, h, [c[2], c[3], c[0]][k]); }); })],
    ['pixel-night', 'Pixel night', 'Pixel art', 'pixel 8bit stars house', true, (c, r, a) => rect(0, 0, 400, 160, c[0]) + many(46, () => rect(Math.floor(r() * 100) * 4, Math.floor(r() * 24) * 4, 4, 4, c[4], `opacity="${n(0.3 + r() * 0.7)}"`).replace('/>', `>${r() < 0.4 ? move(a, 'opacity', '1;1;0;1', 2 + n(r() * 4), r() * 4) : ''}</rect>`)) + rect(0, 128, 400, 32, c[3]) + rect(72, 88, 64, 40, c[2]) + rect(64, 80, 80, 8, c[1]) + rect(80, 72, 48, 8, c[1]) + rect(84, 100, 12, 12, c[4]) + rect(112, 100, 12, 28, c[0]) + rect(120, 56, 8, 16, c[2]) + many(3, (i) => `<g>${rect(120, 48, 8, 8, c[4], 'opacity=".4"')}${shift(a, '0 0', '12 -40', 4, i * 1.3)}</g>`)],
    ['desktop', 'Old desktop', 'Retro computing', 'window computer vintage', false, (c, r) => rect(0, 0, 400, 160, c[2]) + many(3, (i) => { const x = 34 + i * 96 + r() * 14, y = 22 + (i % 2) * 26, w = 130, h = 92; return rect(x + 5, y + 5, w, h, '#000', 'opacity=".35"') + rect(x, y, w, h, c[4], `stroke="${c[0]}" stroke-width="2"`) + rect(x + 2, y + 2, w - 4, 15, c[3]) + rect(x + 6, y + 6, 7, 7, c[4]) + many(5, (j) => rect(x + 10, y + 28 + j * 12, 30 + r() * 80, 4, c[0], 'opacity=".55"')); })],
    ['console', 'Console', 'Technology', 'terminal code cursor', true, (c, r, a) => rect(0, 0, 400, 160, c[0]) + many(9, (i) => { let x = 24 + (i % 3 === 0 ? 0 : 18); return many(2 + Math.floor(r() * 4), () => { const w = 14 + r() * 52, out = rect(x, 16 + i * 15, w, 6, r() < 0.2 ? c[4] : c[1], 'opacity=".85"'); x += w + 9; return x < 390 ? out : ''; }); }) + rect(24, 148, 9, 8, c[4]).replace('/>', `>${move(a, 'opacity', '1;1;0;0', 1.1)}</rect>`)],
    ['circuit', 'Circuit', 'Technology', 'electronics board lines', true, (c, r, a) => rect(0, 0, 400, 160, c[3]) + many(20, (i) => { const x = r() * 380, y = 8 + i * 7.6, mid = 30 + r() * 90, drop = (r() - 0.5) * 50, d = `M${n(x - 90)} ${n(y)} h${n(mid)} l18 ${n(drop)} h${n(40 + r() * 60)}`; return path(d, 'none', `stroke="${c[2]}" stroke-width="2"`) + circle(x - 90, y, 3, c[4], 'opacity=".8"') + (i % 4 === 0 ? path(d, 'none', `stroke="${c[4]}" stroke-width="2.4" stroke-dasharray="14 300"`, move(a, 'stroke-dashoffset', '314;0', 4 + n(r() * 3), r() * 4)) : ''); })],
    ['sun-grid', 'Horizon grid', 'Synthwave', 'synthwave 80s sun', true, (c, r, a) => sky(c[0], c[2]) + circle(200, 100, 56, c[4]) + many(5, (i) => rect(140, 72 + i * 8, 120, 1.5 + i * 0.8, c[2])) + rect(0, 104, 400, 56, c[0]) + many(17, (i) => path(`M200 104 L${-600 + i * 100} 180`, 'none', `stroke="${c[1]}" stroke-width="1.2"`)) + many(6, (i) => rect(0, 104, 400, 1.4, c[1]).replace('/>', `>${move(a, 'y', '104;110;122;160', 3, i * 0.5)}</rect>`))],
    ['palms', 'Palm shore', 'Vaporwave', 'vaporwave palm sunset', false, (c, r) => sky(c[2], c[1]) + circle(268, 74, 40, c[4]) + rect(0, 112, 400, 48, c[3]) + many(14, (i) => rect(228 - i * 4 + r() * 12, 116 + i * 3, 80 + i * 8, 1.5, c[4], 'opacity=".5"')) + many(2, (k) => { const x = 62 + k * 46, y = 58 + k * 26; return path(`M${x - 8} 160 Q${x + 4} 110 ${x} ${y}`, 'none', `stroke="${c[0]}" stroke-width="7"`) + path(`M${x} ${y} q-34 -14 -52 14 q30 -16 52 -14 q-22 -30 -48 -22 q30 0 48 22 q4 -34 36 -36 q-28 12 -36 36 q28 -20 52 0 q-28 -8 -52 0 q30 2 38 28 q-16 -22 -38 -28z`, c[0]); })],
    ['columns', 'Checker hall', 'Vaporwave', 'vaporwave checker arches', false, (c, r) => sky(c[1], c[2]) + rect(0, 104, 400, 56, c[4]) + many(6, (j) => many(18, (i) => ((i + j) % 2 ? path(`M${n(200 + (i - 9) * (14 + j * 7))} ${104 + j * j * 1.8 + j * 3} h${14 + j * 7} l${n((i - 8) * 3.5)} ${n(3.6 * j + 4.8)} h${-(14 + j * 7 + 3.5)}z`, c[0]) : ''))) + many(4, (i) => path(`M${38 + i * 92} 104 v-50 a24 24 0 0 1 48 0 v50 h-9 v-50 a15 15 0 0 0 -30 0 v50z`, c[3])) + circle(200, 30, 14 + r() * 4, c[4])],
    ['lamp', 'Reading lamp', 'Cozy', 'desk indoor warm books', true, (c, r, a) => rect(0, 0, 400, 160, c[3]) + path('M112 52 L60 132 H214 L162 52Z', c[4], 'opacity=".2"') + rect(0, 132, 400, 28, c[0]) + path('M110 34 h54 l12 20 h-78z', c[1]) + rect(135, 54, 4, 78, c[4]) + rect(118, 128, 38, 6, c[4]) + many(5, (i) => rect(250 + i * 15, 132 - (34 + r() * 26), 12, 60, [c[1], c[2], c[4]][i % 3], 'opacity=".92"')) + rect(250, 132, 90, 28, c[0]) + rect(196, 112, 24, 20, c[2]) + path('M220 116 q12 4 0 12', 'none', `stroke="${c[2]}" stroke-width="3"`) + many(3, (i) => path(`M${202 + i * 6} 106 q-6 -10 0 -18 t0 -16`, 'none', `stroke="${c[4]}" stroke-width="1.6" opacity=".5"`, move(a, 'opacity', '0;.7;0', 3.4, i * 1.1)))],
    ['snowfall', 'Snowfall', 'Seasonal', 'winter snow', true, (c, r, a) => sky(c[2], c[1]) + ridge(r, 132, 30, 80, c[4]) + many(9, () => { const x = r() * 400, h = 20 + r() * 28; return path(`M${n(x - h / 3)} 140 L${n(x)} ${n(140 - h)} L${n(x + h / 3)} 140Z`, c[3]); }) + rect(0, 140, 400, 20, c[4]) + falling(r, a, 60, (x, y) => circle(x, y, 1 + r() * 2.2, c[4]), 6)],
    ['leaves', 'Autumn leaves', 'Seasonal', 'fall autumn leaves', true, (c, r, a) => sky(c[4], c[1]) + ridge(r, 148, 20, 50, c[3]) + falling(r, a, 30, (x, y) => `<path transform="translate(${n(x)} ${n(y)}) rotate(${Math.floor(r() * 360)}) scale(${n(0.7 + r() * 0.8)})" d="M0 -9 C7 -5 7 4 0 9 C-7 4 -7 -5 0 -9Z" fill="${[c[2], c[3], c[0]][Math.floor(r() * 3)]}"/>`, 7)],
    ['blossom', 'Blossom', 'Seasonal', 'spring petals flowers', true, (c, r, a) => sky(c[1], c[4]) + path('M-10 34 Q90 40 150 18 T280 30 M90 36 q20 24 56 28 M200 22 q20 22 54 20', 'none', `stroke="${c[3]}" stroke-width="5" stroke-linecap="round"`) + many(34, () => { const x = r() * 280, y = 12 + r() * 52; return many(5, (i) => circle(x + Math.cos(i * 1.257) * 4, y + Math.sin(i * 1.257) * 4, 3.2, c[4])) + circle(x, y, 1.8, c[2]); }) + falling(r, a, 22, (x, y) => circle(x, y, 2.6, c[4], 'opacity=".9"'), 8)],
    ['orbits', 'Orbits', 'Geometric', 'circles motion rings', true, (c, r, a) => rect(0, 0, 400, 160, c[0]) + many(3, (k) => { const x = 80 + k * 120, rr = 30 + r() * 26; return many(3, (i) => `<circle cx="${x}" cy="80" r="${n(rr - i * 10)}" fill="none" stroke="${c[2]}" stroke-width="1.5"/>`) + `<g>${circle(x, 80 - rr, 6, c[4])}${turn(a, x, 80, 7 + k * 3, k === 1)}</g>` + circle(x, 80, 7, c[1]); })],
    ['prisms', 'Turning squares', 'Geometric', 'squares rotation shapes', true, (c, r, a) => rect(0, 0, 400, 160, c[3]) + many(4, (i) => many(2, (j) => { const x = 50 + i * 100, y = 40 + j * 80; return `<g><rect x="${x - 22}" y="${y - 22}" width="44" height="44" fill="none" stroke="${(i + j) % 2 ? c[4] : c[1]}" stroke-width="3"/>${turn(a, x, y, 9 + ((i + j) % 3) * 4, (i + j) % 2)}</g>` + circle(x, y, 5, c[2]); }))],
    ['bauhaus', 'Blocks', 'Abstract', 'bauhaus shapes modern', false, (c, r) => rect(0, 0, 400, 160, c[4]) + many(5, (i) => many(2, (j) => { const x = i * 80, y = j * 80, k = Math.floor(r() * 4), f = [c[0], c[1], c[2], c[3]][Math.floor(r() * 4)]; return k === 0 ? rect(x, y, 80, 80, f) : k === 1 ? circle(x + 40, y + 40, 34, f) : k === 2 ? path(`M${x} ${y + 80} A80 80 0 0 1 ${x + 80} ${y} V${y + 80}Z`, f) : path(`M${x} ${y} L${x + 80} ${y + 80} H${x}Z`, f); }))],
    ['contours', 'Contour map', 'Abstract', 'topographic lines map', false, (c, r) => rect(0, 0, 400, 160, c[3]) + many(2, (k) => { const x = 90 + k * 220 + r() * 40, y = 50 + k * 60, a = r() * 6, b = r() * 6; return many(9, (i) => { let d = ''; for (let s = 0; s <= 24; s++) { const t = (s / 24) * 6.283, m = (i + 1) * 13 * (1 + 0.18 * Math.sin(3 * t + a) + 0.1 * Math.sin(5 * t + b)); d += `${s ? 'L' : 'M'}${n(x + Math.cos(t) * m * 1.3)} ${n(y + Math.sin(t) * m * 0.8)} `; } return path(d + 'Z', 'none', `stroke="${i % 3 ? c[2] : c[4]}" stroke-width="1.2" opacity=".8"`); }); })],
    ['bands', 'Bands', 'Minimal', 'stripes simple', false, (c) => rect(0, 0, 400, 160, c[0]) + many(4, (i) => path(`M${-60 + i * 62} 160 L${60 + i * 62} 0 h34 L${-26 + i * 62} 160Z`, [c[1], c[2], c[4], c[3]][i]))],
    ['horizon', 'Horizon', 'Minimal', 'sun line simple calm', false, (c) => rect(0, 0, 400, 160, c[4]) + circle(200, 108, 44, c[1]) + rect(0, 108, 400, 52, c[3]) + rect(0, 108, 400, 2, c[0])],
    ['dotfield', 'Dot field', 'Minimal', 'dots pattern simple', false, (c) => rect(0, 0, 400, 160, c[3]) + many(19, (i) => many(8, (j) => circle(20 + i * 20, 10 + j * 20, 0.8 + 3.4 * Math.max(0, 1 - Math.hypot(i - 13, j - 3) / 9), c[4])))],
  ];

  const CATALOG = [];
  for (const [design, title, category, tags, moves] of DESIGNS) for (const [way, w] of Object.entries(COLORWAYS))
    CATALOG.push({ id: `${design}-${way}`, design, colorway: way, title: `${title}, ${w.name}`, category, tags: `${tags} ${w.name.toLowerCase()} ${moves ? 'animated' : 'still'}`, animated: moves });
  const BY_ID = new Map(CATALOG.map((e) => [e.id, e]));
  const CATEGORIES = [...new Set(DESIGNS.map((d) => d[2]))].sort();
  const SOURCE = 'Made for Nexus.';

  // Original pixel-art loops, real GIF files packaged with the extension (drawn by scripts/pixel-art.py): [name, title, category].
  const PIXEL = [
    ['chalkboard', 'Chalkboard', 'School'],
    ['lab-bench', 'Lab bench', 'School'],
    ['school-bus', 'School bus', 'School'],
    ['globe-desk', 'Turning globe', 'School'],
    ['snow-fox', 'Snow fox', 'Animals'],
    ['whale', 'Whale', 'Animals'],
    ['ducklings', 'Ducklings', 'Animals'],
    ['butterflies', 'Butterflies', 'Animals'],
    ['rainy-street', 'Neon rain', 'City'],
    ['rooftops', 'Rooftop night', 'City'],
    ['sunset-bridge', 'Bridge at sunset', 'City'],
    ['snowy-town', 'Snow in town', 'City'],
    ['night-train', 'Night train', 'City'],
    ['study-desk', 'Study desk', 'Cozy rooms'],
    ['fireplace', 'Fireplace', 'Cozy rooms'],
    ['sleeping-cat', 'Sleeping cat', 'Cozy rooms'],
    ['candle-library', 'Candlelit shelves', 'Cozy rooms'],
    ['cafe-window', 'Café window', 'Cozy rooms'],
    ['shooting-stars', 'Shooting stars', 'Night sky'],
    ['moon-clouds', 'Moon and clouds', 'Night sky'],
    ['aurora', 'Aurora', 'Night sky'],
    ['fireflies', 'Fireflies', 'Night sky'],
    ['lighthouse', 'Lighthouse', 'Night sky'],
    ['ringed-planet', 'Ringed planet', 'Space'],
    ['warp', 'Warp speed', 'Space'],
    ['rocket', 'Lift-off', 'Space'],
    ['moon-base', 'Moon base', 'Space'],
    ['comet', 'Comet', 'Space'],
    ['sunrise-range', 'Sunrise range', 'Mountains'],
    ['snow-peaks', 'Snow peaks', 'Mountains'],
    ['lake-mirror', 'Mirror lake', 'Mountains'],
    ['volcano', 'Volcano', 'Mountains'],
    ['balloons', 'Balloons', 'Mountains'],
    ['misty-pines', 'Misty pines', 'Forest'],
    ['autumn-path', 'Autumn path', 'Forest'],
    ['campfire', 'Campfire', 'Forest'],
    ['waterfall', 'Waterfall', 'Forest'],
    ['bamboo', 'Bamboo', 'Forest'],
    ['dusk-waves', 'Waves at dusk', 'Ocean'],
    ['aquarium', 'Aquarium', 'Ocean'],
    ['sailboat', 'Sailboat', 'Ocean'],
    ['jellyfish', 'Jellyfish', 'Ocean'],
    ['palm-beach', 'Palm beach', 'Ocean'],
    ['crt-terminal', 'Green screen', 'Retro computing'],
    ['oscilloscope', 'Oscilloscope', 'Retro computing'],
    ['cassette', 'Cassette', 'Retro computing'],
    ['synth-grid', 'Synth horizon', 'Retro computing'],
    ['boot-screen', 'Desktop startup', 'Retro computing'],
    ['desert', 'Desert noon', 'Atmosphere'],
    ['windmill', 'Windmill', 'Atmosphere'],
    ['koi-pond', 'Koi pond', 'Atmosphere'],
    ['rain-glass', 'Rain on glass', 'Atmosphere'],
    ['lava-lamp', 'Lava lamps', 'Abstract'],
    ['clockwork', 'Clockwork', 'Abstract'],
    ['ramen', 'Ramen', 'Treats and tunes'],
    ['record-player', 'Record player', 'Treats and tunes'],
    ['cherry-blossom', 'Cherry blossom', 'Treats and tunes'],
    ['stargazer', 'Stargazer', 'Treats and tunes'],
  ].map(([name, title, category]) => ({ id: 'px-' + name, name, title, category, tags: 'pixel gif animated', animated: true }));
  const PIXEL_ID = new Map(PIXEL.map((e) => [e.id, e]));
  /** The artwork made for Nexus (Artwork/, listed in art-list.js): a moving picture, a still of it and a wide still for behind the pages. */
  const ART = ((root.NexusArtList || {}).art || []).map((e) => ({ ...e, animated: true }));
  const ART_ID = new Map(ART.map((e) => [e.id, e]));
  /** Where the packaged files are: inside the extension, or beside the test pages. */
  const pixelBase = () => (root.chrome && root.chrome.runtime && root.chrome.runtime.getURL ? root.chrome.runtime.getURL('src/media/pixel/') : '../src/media/pixel/');
  const artBase = () => pixelBase().replace(/pixel\/$/, 'art/');

  /**
   * Covers of one person on one computer: the folder own/ beside src/, which is in no package and not in the repository (docs/own-covers.md).
   * The packages do not name the folder in their manifest, and then it is never looked for. Read once, before anything is drawn (ui/model.js).
   */
  const ownBase = () => pixelBase().replace(/src\/media\/pixel\/$/, 'own/'), WORD = /^[a-z0-9-]{1,30}$/;
  let reading = null;
  const own = () => reading || (reading = (async () => {
    try {
      const man = root.chrome.runtime.getManifest(); if (!(man.web_accessible_resources || []).some((r) => (r.resources || []).includes('own/*'))) return;
      const kept = await (await fetch(ownBase() + 'covers.json')).json();
      for (const s of kept.sets) {
        const m = /^own-([a-z0-9-]{1,30})$/.exec(s.id); if (!m) continue;
        const list = s.art.filter((a) => WORD.test(a.name) && ['gif', 'webp'].includes(a.file)).map((a) => ({ id: s.id + '-' + a.name, name: a.name, title: String(a.title).slice(0, 60), category: String(s.name).slice(0, 40), collection: s.id, tags: String(a.tags || ''), animated: true, own: ownBase() + m[1] + '/' + a.name, file: a.file, y: Math.max(0, Math.min(100, Number(a.y) || 50)) }));
        for (const a of list) if (!ART_ID.has(a.id)) { ART.unshift(a); ART_ID.set(a.id, a); }
        root.NexusWorlds.add(s.id, String(s.name).slice(0, 40), list.map((a) => a.id), s.then);
      }
      for (const t of kept.themes || []) root.NexusThemes.addOwn(t);
    } catch (_) { /* no such folder here */ }
  })());

  // Public-domain and CC0 works on Wikimedia Commons, licence checked item by item. Nothing here is fetched unless the
  // student allows pictures from the internet, and choosing one keeps only its address.
  // [id, title, category, credit, licence, animated, kilobytes, picture, small preview, page about it]
  const ONLINE = [
    ['pd-uranus-from-europa-clipper', 'Uranus from Europa Clipper', 'Space', 'NASA', 'Public domain', true, 382, 'https://upload.wikimedia.org/wikipedia/commons/9/9b/Europa_Clipper_Captures_Uranus_With_Star_Tracker_Camera_%28PIA26544_figB%29.gif', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/9/9b/Europa_Clipper_Captures_Uranus_With_Star_Tracker_Camera_%28PIA26544_figB%29.gif/500px-Europa_Clipper_Captures_Uranus_With_Star_Tracker_Camera_%28PIA26544_figB%29.gif', 'https://commons.wikimedia.org/wiki/File:Europa_Clipper_Captures_Uranus_With_Star_Tracker_Camera_(PIA26544_figB).gif'],
    ['pd-curiosity-at-sunset', 'Curiosity at sunset', 'Space', 'NASA', 'Public domain', true, 3549, 'https://upload.wikimedia.org/wikipedia/commons/5/5a/Curiosity_Works_Its_Robotic_Arm_During_Sunset_%28PIA26673%29.gif', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/5a/Curiosity_Works_Its_Robotic_Arm_During_Sunset_%28PIA26673%29.gif/500px-Curiosity_Works_Its_Robotic_Arm_During_Sunset_%28PIA26673%29.gif', 'https://commons.wikimedia.org/wiki/File:Curiosity_Works_Its_Robotic_Arm_During_Sunset_(PIA26673).gif'],
    ['pd-saturn-s-hexagon', 'Saturn’s hexagon', 'Space', 'NASA', 'Public domain', true, 4112, 'https://upload.wikimedia.org/wikipedia/commons/a/a9/Colorful_Hexagon.gif', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/a/a9/Colorful_Hexagon.gif/500px-Colorful_Hexagon.gif', 'https://commons.wikimedia.org/wiki/File:Colorful_Hexagon.gif'],
    ['pd-saturn-toward-solstice', 'Saturn toward solstice', 'Space', 'NASA', 'Public domain', true, 1788, 'https://upload.wikimedia.org/wikipedia/commons/f/f0/PIA21611_-_Saturn%27s_Hexagon_as_Summer_Solstice_Approaches%2C_2013_Animation.gif', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/f/f0/PIA21611_-_Saturn%27s_Hexagon_as_Summer_Solstice_Approaches%2C_2013_Animation.gif/500px-PIA21611_-_Saturn%27s_Hexagon_as_Summer_Solstice_Approaches%2C_2013_Animation.gif', 'https://commons.wikimedia.org/wiki/File:PIA21611_-_Saturn%27s_Hexagon_as_Summer_Solstice_Approaches,_2013_Animation.gif'],
    ['pd-saturn-s-f-ring', 'Saturn’s F ring', 'Space', 'NASA', 'Public domain', true, 3511, 'https://upload.wikimedia.org/wikipedia/commons/8/8e/PIA07712_-_F_ring_animation.gif', 'https://upload.wikimedia.org/wikipedia/commons/8/8e/PIA07712_-_F_ring_animation.gif', 'https://commons.wikimedia.org/wiki/File:PIA07712_-_F_ring_animation.gif'],
    ['pd-jupiter-turning', 'Jupiter turning', 'Space', 'NASA', 'Public domain', true, 747, 'https://upload.wikimedia.org/wikipedia/commons/9/93/Hubble_Maps_Jupiter.gif', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/9/93/Hubble_Maps_Jupiter.gif/500px-Hubble_Maps_Jupiter.gif', 'https://commons.wikimedia.org/wiki/File:Hubble_Maps_Jupiter.gif'],
    ['pd-martian-dust-devil', 'Martian dust devil', 'Space', 'NASA', 'Public domain', true, 4257, 'https://upload.wikimedia.org/wikipedia/commons/b/b7/Martian_Dust_Devil_Movie%2C_Phoenix_Sol_104.gif', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/b/b7/Martian_Dust_Devil_Movie%2C_Phoenix_Sol_104.gif/500px-Martian_Dust_Devil_Movie%2C_Phoenix_Sol_104.gif', 'https://commons.wikimedia.org/wiki/File:Martian_Dust_Devil_Movie,_Phoenix_Sol_104.gif'],
    ['pd-dust-gust-jezero-crater', 'Dust gust, Jezero crater', 'Space', 'NASA', 'Public domain', true, 672, 'https://upload.wikimedia.org/wikipedia/commons/5/5d/PIA24752-Dust_gust_in_Jezero_crater_on_Mars.gif', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/5d/PIA24752-Dust_gust_in_Jezero_crater_on_Mars.gif/500px-PIA24752-Dust_gust_in_Jezero_crater_on_Mars.gif', 'https://commons.wikimedia.org/wiki/File:PIA24752-Dust_gust_in_Jezero_crater_on_Mars.gif'],
    ['pd-dust-devils-jezero-crater', 'Dust devils, Jezero crater', 'Space', 'NASA', 'Public domain', true, 4911, 'https://upload.wikimedia.org/wikipedia/commons/3/39/PIA25290_Perseverance_Views_Dust_Devils_Swirling_Across_Jezero_Crater.gif', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/3/39/PIA25290_Perseverance_Views_Dust_Devils_Swirling_Across_Jezero_Crater.gif/500px-PIA25290_Perseverance_Views_Dust_Devils_Swirling_Across_Jezero_Crater.gif', 'https://commons.wikimedia.org/wiki/File:PIA25290_Perseverance_Views_Dust_Devils_Swirling_Across_Jezero_Crater.gif'],
    ['pd-dust-devils-on-mars', 'Dust devils on Mars', 'Space', 'NASA', 'Public domain', true, 4307, 'https://upload.wikimedia.org/wikipedia/commons/f/fe/Marsdustdevil2.gif', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/f/fe/Marsdustdevil2.gif/500px-Marsdustdevil2.gif', 'https://commons.wikimedia.org/wiki/File:Marsdustdevil2.gif'],
    ['pd-seasonal-flows-on-mars', 'Seasonal flows on Mars', 'Space', 'NASA', 'Public domain', true, 2835, 'https://upload.wikimedia.org/wikipedia/commons/5/5b/Warm_Season_Flows_on_Slope_in_Newton_Crater_%28animated-cropped%29.gif', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/5b/Warm_Season_Flows_on_Slope_in_Newton_Crater_%28animated-cropped%29.gif/500px-Warm_Season_Flows_on_Slope_in_Newton_Crater_%28animated-cropped%29.gif', 'https://commons.wikimedia.org/wiki/File:Warm_Season_Flows_on_Slope_in_Newton_Crater_(animated-cropped).gif'],
    ['pd-shadows-on-the-moon', 'Shadows on the Moon', 'Space', 'NASA', 'Public domain', true, 1792, 'https://upload.wikimedia.org/wikipedia/commons/8/85/Casting_a_Long_Shadow_%28LROC813%29.gif', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/8/85/Casting_a_Long_Shadow_%28LROC813%29.gif/500px-Casting_a_Long_Shadow_%28LROC813%29.gif', 'https://commons.wikimedia.org/wiki/File:Casting_a_Long_Shadow_(LROC813).gif'],
    ['pd-apollo-launch-16-mm-film', 'Apollo launch, 16 mm film', 'Space', 'NASA', 'Public domain', true, 2534, 'https://upload.wikimedia.org/wikipedia/commons/3/34/AnimApolloLaunch%2C16mm.gif', 'https://upload.wikimedia.org/wikipedia/commons/3/34/AnimApolloLaunch%2C16mm.gif', 'https://commons.wikimedia.org/wiki/File:AnimApolloLaunch,16mm.gif'],
    ['pd-digital-rain', 'Digital rain', 'Retro computing', 'Jahobr', 'CC0', true, 1897, 'https://upload.wikimedia.org/wikipedia/commons/0/0a/Digital_rain_animation_medium_letters_clear.gif', 'https://upload.wikimedia.org/wikipedia/commons/0/0a/Digital_rain_animation_medium_letters_clear.gif', 'https://commons.wikimedia.org/wiki/File:Digital_rain_animation_medium_letters_clear.gif'],
    ['pd-digital-rain-large', 'Digital rain, large', 'Retro computing', 'Jahobr', 'CC0', true, 482, 'https://upload.wikimedia.org/wikipedia/commons/7/7e/Digital_rain_animation_big_letters_clear.gif', 'https://upload.wikimedia.org/wikipedia/commons/7/7e/Digital_rain_animation_big_letters_clear.gif', 'https://commons.wikimedia.org/wiki/File:Digital_rain_animation_big_letters_clear.gif'],
    ['pd-life-galaxy', 'Life: galaxy', 'Abstract', 'Ryota Minami', 'CC0', true, 18, 'https://upload.wikimedia.org/wikipedia/commons/8/85/Galaxy%28Conway%27s_Game_of_Life%29.gif', 'https://upload.wikimedia.org/wikipedia/commons/8/85/Galaxy%28Conway%27s_Game_of_Life%29.gif', 'https://commons.wikimedia.org/wiki/File:Galaxy(Conway%27s_Game_of_Life).gif'],
    ['pd-life-firework', 'Life: firework', 'Abstract', 'Pixelmaniac pictures', 'Public domain', true, 46, 'https://upload.wikimedia.org/wikipedia/commons/2/2c/Conway%27s_firework.gif', 'https://upload.wikimedia.org/wikipedia/commons/2/2c/Conway%27s_firework.gif', 'https://commons.wikimedia.org/wiki/File:Conway%27s_firework.gif'],
    ['pd-fractal-mountain', 'Fractal mountain', 'Mountains', 'António Miguel de Campos', 'Public domain', true, 187, 'https://upload.wikimedia.org/wikipedia/commons/6/6d/Animated_fractal_mountain.gif', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/6/6d/Animated_fractal_mountain.gif/500px-Animated_fractal_mountain.gif', 'https://commons.wikimedia.org/wiki/File:Animated_fractal_mountain.gif'],
    ['pd-the-great-wave-hokusai', 'The Great Wave · Hokusai', 'Paintings and prints', 'Hokusai', 'Public domain', false, 2621, 'https://thumb.wikimedia.org/wikipedia/commons/thumb/0/0a/The_Great_Wave_off_Kanagawa.jpg/1280px-The_Great_Wave_off_Kanagawa.jpg', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/0/0a/The_Great_Wave_off_Kanagawa.jpg/500px-The_Great_Wave_off_Kanagawa.jpg', 'https://commons.wikimedia.org/wiki/File:The_Great_Wave_off_Kanagawa.jpg'],
    ['pd-red-fuji-hokusai', 'Red Fuji · Hokusai', 'Paintings and prints', 'Hokusai', 'Public domain', false, 2773, 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/57/Red_Fuji_southern_wind_clear_morning.jpg/1280px-Red_Fuji_southern_wind_clear_morning.jpg', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/57/Red_Fuji_southern_wind_clear_morning.jpg/500px-Red_Fuji_southern_wind_clear_morning.jpg', 'https://commons.wikimedia.org/wiki/File:Red_Fuji_southern_wind_clear_morning.jpg'],
    ['pd-sudden-shower-hiroshige', 'Sudden shower · Hiroshige', 'Paintings and prints', 'Hiroshige', 'Public domain', false, 15739, 'https://thumb.wikimedia.org/wikipedia/commons/thumb/7/72/Hiroshige%2C_Sudden_shower_over_Shin-%C5%8Chashi_bridge_and_Atake%2C_1857.jpg/1280px-Hiroshige%2C_Sudden_shower_over_Shin-%C5%8Chashi_bridge_and_Atake%2C_1857.jpg', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/7/72/Hiroshige%2C_Sudden_shower_over_Shin-%C5%8Chashi_bridge_and_Atake%2C_1857.jpg/500px-Hiroshige%2C_Sudden_shower_over_Shin-%C5%8Chashi_bridge_and_Atake%2C_1857.jpg', 'https://commons.wikimedia.org/wiki/File:Hiroshige,_Sudden_shower_over_Shin-%C5%8Chashi_bridge_and_Atake,_1857.jpg'],
    ['pd-the-starry-night-van-gogh', 'The Starry Night · Van Gogh', 'Paintings and prints', 'Van Gogh', 'Public domain', false, 210024, 'https://thumb.wikimedia.org/wikipedia/commons/thumb/e/ea/Van_Gogh_-_Starry_Night_-_Google_Art_Project.jpg/1280px-Van_Gogh_-_Starry_Night_-_Google_Art_Project.jpg', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/e/ea/Van_Gogh_-_Starry_Night_-_Google_Art_Project.jpg/500px-Van_Gogh_-_Starry_Night_-_Google_Art_Project.jpg', 'https://commons.wikimedia.org/wiki/File:Van_Gogh_-_Starry_Night_-_Google_Art_Project.jpg'],
    ['pd-water-lilies-monet', 'Water Lilies · Monet', 'Paintings and prints', 'Monet', 'Public domain', false, 1610, 'https://thumb.wikimedia.org/wikipedia/commons/thumb/a/aa/Claude_Monet_-_Water_Lilies_-_1906%2C_Ryerson.jpg/1280px-Claude_Monet_-_Water_Lilies_-_1906%2C_Ryerson.jpg', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/a/aa/Claude_Monet_-_Water_Lilies_-_1906%2C_Ryerson.jpg/500px-Claude_Monet_-_Water_Lilies_-_1906%2C_Ryerson.jpg', 'https://commons.wikimedia.org/wiki/File:Claude_Monet_-_Water_Lilies_-_1906,_Ryerson.jpg'],
    ['pd-impression-sunrise-monet', 'Impression, Sunrise · Monet', 'Paintings and prints', 'Monet', 'Public domain', false, 1832, 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/54/Claude_Monet%2C_Impression%2C_soleil_levant.jpg/1280px-Claude_Monet%2C_Impression%2C_soleil_levant.jpg', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/54/Claude_Monet%2C_Impression%2C_soleil_levant.jpg/500px-Claude_Monet%2C_Impression%2C_soleil_levant.jpg', 'https://commons.wikimedia.org/wiki/File:Claude_Monet,_Impression,_soleil_levant.jpg'],
    ['pd-wanderer-above-the-fog-friedrich', 'Wanderer above the fog · Friedrich', 'Paintings and prints', 'Friedrich', 'Public domain', false, 30503, 'https://thumb.wikimedia.org/wikipedia/commons/thumb/a/af/Caspar_David_Friedrich_-_Wanderer_above_the_Sea_of_Fog.jpeg/1280px-Caspar_David_Friedrich_-_Wanderer_above_the_Sea_of_Fog.jpeg', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/a/af/Caspar_David_Friedrich_-_Wanderer_above_the_Sea_of_Fog.jpeg/500px-Caspar_David_Friedrich_-_Wanderer_above_the_Sea_of_Fog.jpeg', 'https://commons.wikimedia.org/wiki/File:Caspar_David_Friedrich_-_Wanderer_above_the_Sea_of_Fog.jpeg'],
    ['pd-the-ninth-wave-aivazovsky', 'The Ninth Wave · Aivazovsky', 'Paintings and prints', 'Aivazovsky', 'Public domain', false, 14874, 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/54/Aivazovsky%2C_Ivan_-_The_Ninth_Wave.jpg/1280px-Aivazovsky%2C_Ivan_-_The_Ninth_Wave.jpg', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/54/Aivazovsky%2C_Ivan_-_The_Ninth_Wave.jpg/500px-Aivazovsky%2C_Ivan_-_The_Ninth_Wave.jpg', 'https://commons.wikimedia.org/wiki/File:Aivazovsky,_Ivan_-_The_Ninth_Wave.jpg'],
    ['pd-the-blue-marble', 'The Blue Marble', 'Space', 'NASA', 'Public domain', false, 5570, 'https://thumb.wikimedia.org/wikipedia/commons/thumb/c/cb/The_Blue_Marble_%28remastered%29.jpg/1280px-The_Blue_Marble_%28remastered%29.jpg', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/c/cb/The_Blue_Marble_%28remastered%29.jpg/500px-The_Blue_Marble_%28remastered%29.jpg', 'https://commons.wikimedia.org/wiki/File:The_Blue_Marble_(remastered).jpg'],
    ['pd-earthrise', 'Earthrise', 'Space', 'NASA', 'Public domain', false, 303, 'https://thumb.wikimedia.org/wikipedia/commons/thumb/a/a8/NASA-Apollo8-Dec24-Earthrise.jpg/1280px-NASA-Apollo8-Dec24-Earthrise.jpg', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/a/a8/NASA-Apollo8-Dec24-Earthrise.jpg/500px-NASA-Apollo8-Dec24-Earthrise.jpg', 'https://commons.wikimedia.org/wiki/File:NASA-Apollo8-Dec24-Earthrise.jpg'],
    ['pd-pillars-of-creation', 'Pillars of Creation', 'Space', 'NASA', 'Public domain', false, 45831, 'https://thumb.wikimedia.org/wikipedia/commons/thumb/6/68/Pillars_of_creation_2014_HST_WFC3-UVIS_full-res_denoised.jpg/1280px-Pillars_of_creation_2014_HST_WFC3-UVIS_full-res_denoised.jpg', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/6/68/Pillars_of_creation_2014_HST_WFC3-UVIS_full-res_denoised.jpg/500px-Pillars_of_creation_2014_HST_WFC3-UVIS_full-res_denoised.jpg', 'https://commons.wikimedia.org/wiki/File:Pillars_of_creation_2014_HST_WFC3-UVIS_full-res_denoised.jpg'],
    ['pd-cosmic-cliffs', 'Cosmic Cliffs', 'Space', 'NASA', 'Public domain', false, 46314, 'https://thumb.wikimedia.org/wikipedia/commons/thumb/4/44/NASA%E2%80%99s_Webb_Reveals_Cosmic_Cliffs%2C_Glittering_Landscape_of_Star_Birth.jpg/1280px-NASA%E2%80%99s_Webb_Reveals_Cosmic_Cliffs%2C_Glittering_Landscape_of_Star_Birth.jpg', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/4/44/NASA%E2%80%99s_Webb_Reveals_Cosmic_Cliffs%2C_Glittering_Landscape_of_Star_Birth.jpg/500px-NASA%E2%80%99s_Webb_Reveals_Cosmic_Cliffs%2C_Glittering_Landscape_of_Star_Birth.jpg', 'https://commons.wikimedia.org/wiki/File:NASA%E2%80%99s_Webb_Reveals_Cosmic_Cliffs,_Glittering_Landscape_of_Star_Birth.jpg'],
  ].map(([id, title, category, credit, license, animated, kb, url, thumb, page]) => ({ id, title, category, credit, license, animated, kb, url, thumb, page }));

  const cache = new Map();
  /** The picture as SVG text, or '' for an id this version does not have. */
  function svg(id, animate) {
    const e = BY_ID.get(id);
    if (!e) return '';
    const anim = !!animate && e.animated;
    const d = DESIGNS.find((x) => x[0] === e.design);
    return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 160" width="400" height="160" preserveAspectRatio="xMidYMid slice">${d[5](COLORWAYS[e.colorway].c, rng(e.design), anim)}</svg>`;
  }
  /** The picture as an address an <img> can show. Made once and kept. */
  function url(id, animate) {
    if (/^live-/.test(id)) return root.NexusStage ? root.NexusStage.still(id) : '';      // drawn here, once, by the page that shows it
    const art = ART_ID.get(id);
    if (art && art.own) return art.own + (animate ? '.' + art.file : '-still.webp');
    if (art) return artBase() + art.name + (animate ? '.avif' : '-still.avif');
    const px = PIXEL_ID.get(id);
    if (px) return pixelBase() + px.name + (animate ? '.gif' : '.png');
    const key = id + (animate ? '+' : '');
    if (!cache.has(key)) {
      const text = svg(id, animate);
      if (!text) return '';
      if (cache.size > 80) cache.delete(cache.keys().next().value);
      cache.set(key, 'data:image/svg+xml,' + encodeURIComponent(text));
    }
    return cache.get(key);
  }
  /** The same on something the size of a card: a film with fewer points, since a browser keeps every frame of what plays. Drawn pixels are small as they are. */
  const card = (id, animate) => { const a = animate && ART_ID.get(id); return a && !a.pixel && !a.own ? artBase() + a.name + '-card.avif' : url(id, animate); };
  /** Entries matching a category ('' = all, or 'favorites' / 'recent' with `ids`) and every word of the search. */
  function find({ category = '', query = '', motion = '', ids } = {}) {
    const words = String(query).toLowerCase().split(/\s+/).filter(Boolean);
    const from = ids ? ids.map(entry).filter(Boolean) : CATALOG;
    return from.filter((e) => (!category || e.category === category) && (!motion || e.animated === (motion === 'animated'))
      && words.every((w) => `${e.title} ${e.category} ${e.tags}`.toLowerCase().includes(w)));
  }
  const live = (id) => (root.NexusLive ? root.NexusLive.CATALOG.find((e) => id === e.id || String(id).startsWith(e.id + '-')) : null);
  const isId = (id) => (/^live-/.test(id) ? !!(root.NexusLive && root.NexusLive.parse(id)) : ART_ID.has(id) || BY_ID.has(id) || PIXEL_ID.has(id));
  const entry = (id) => (/^live-/.test(id) ? live(id) : null) || ART_ID.get(id) || PIXEL_ID.get(id) || BY_ID.get(id) || null;
  /** The picture as it stands behind the pages: a still made for a whole window where there is one. */
  const wide = (id, animate) => (ART_ID.has(id) && !animate && !ART_ID.get(id).own ? artBase() + ART_ID.get(id).name + '-wide.avif' : url(id, animate));

  root.NexusMedia = { own, ART, entry, wide, art: (id) => ART_ID.get(id) || null, PIXEL, ONLINE, CATALOG, CATEGORIES, COLORWAYS, SOURCE, designs: DESIGNS.length, svg, url, card, find, isId };
})(globalThis);
