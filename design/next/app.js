(function () {
  'use strict';
  const $ = (s, e = document) => e.querySelector(s), $$ = (s, e = document) => [...e.querySelectorAll(s)];
  const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  const { inks, plates, faces, pages, base, scenes, plateOf } = Looks, copy = o => JSON.parse(JSON.stringify(o));
  const KEY = 'nexus-next-1', q = new URLSearchParams(location.search);
  let kept = {}; try { kept = JSON.parse(localStorage.getItem(KEY)) || {}; } catch (e) { }
  let S = kept.S || copy(base.nexus), mine = kept.mine || [], when = q.get('state') || 'day', done = new Set(), pick = null;
  if (q.get('look')) S = copy(base[q.get('look')]); ['inks', 'page', 'size', 'face', 'names', 'rail', 'shape'].forEach(k => { if (q.get(k)) S[k] = q.get(k); });
  let edit = null;                                  // {from, past, next, tab, course}
  const keep = () => { try { localStorage.setItem(KEY, JSON.stringify({ S, mine })); } catch (e) { say('That picture is too large to remember in this preview.'); } };
  let sayT; function say(t, undo) { const el = $('#say'); el.innerHTML = `<span>${esc(t)}</span>` + (undo ? '<button>Undo</button>' : ''); el.className = 'on'; if (undo) $('button', el).onclick = () => { undo(); el.className = ''; }; clearTimeout(sayT); sayT = setTimeout(() => el.className = '', 4200); }

  // ---- pictures: drawn once, then kept as addresses
  const made = new Map();
  const pic = (key, f) => { if (!made.has(key)) made.set(key, URL.createObjectURL(new Blob([f()], { type: 'image/svg+xml' }))); return made.get(key); };
  const night = s => s.look === 'nocturne';
  const hasInk = (s, id) => night(s) ? Nocturne.moods[id] : inks[id];
  function coverOf(s, c) {
    const o = s.covers[c.id] || {}, seed = o.seed || 0;
    if (night(s)) { const m = Nocturne.moods[s.inks] || Nocturne.moods.moss, sc = o.scene || scenes[c.id]; return { src: o.own || pic(`n|${sc}|${s.inks}|${seed}`, () => Nocturne.draw(sc, s.inks, seed)), p: m.sky, on: m.pale, dot: [m.rose, m.warm, m.cool, m.rim][plateOf[c.id] % 4], o, sc }; }
    const k = inks[s.inks] || inks.textbook, pl = plates[o.plate ?? plateOf[c.id]], v = { p: k[pl[0]], a: k[pl[1]], b: k[pl[2]], c: k[pl[3]], dark: pl[0] === 'ink' }, mo = o.motif || Covers.subject(c.name);
    return { src: o.own || pic(`c|${mo}|${s.inks}|${o.plate ?? plateOf[c.id]}|${seed}`, () => Covers.draw(mo, v, seed + plateOf[c.id] * 7)), p: v.p, on: v.dark ? k.bone : k.ink, dot: pl[0] === 'bone' || v.dark ? v.a : v.p, o, sc: mo };
  }
  const vars = s => {
    if (night(s)) { const m = Nocturne.moods[s.inks] || Nocturne.moods.moss; return `--ink:${m.pale};--page:${m.sky};--soft:${m.shade};--line:${m.mid};--raise:${m.deep};--now:${m.warm};--rail:${m.sky};--on-rail:${m.pale};--act:${m.pale};--on-act:${m.sky};--late:${m.rose};--face:${faces[s.face][1]}`; }
    const k = inks[s.inks] || inks.textbook, dark = s.page === 'dark';
    return `--ink:${dark ? k.bone : k.ink};--page:${dark ? `color-mix(in oklab,${k.ink} 72%,#000)` : s.page === 'tint' ? `color-mix(in oklab,${k.bone} 78%,#fff)` : '#fdfdfb'};--soft:${dark ? `color-mix(in oklab,${k.bone} 74%,${k.ink})` : `color-mix(in oklab,${k.ink} 80%,#fff)`};--line:${dark ? `color-mix(in oklab,${k.bone} 17%,${k.ink})` : `color-mix(in oklab,${k.ink} 14%,#fff)`};--raise:${dark ? `color-mix(in oklab,${k.bone} 7%,${k.ink})` : `color-mix(in oklab,${k.ink} 5%,#fff)`};--now:${k.hot};--rail:${k.ink};--on-rail:${k.bone};--act:${dark ? k.bone : k.ink};--on-act:${dark ? k.ink : k.bone};--late:${k.hot};--face:${faces[s.face][1]}`;
  };

  // ---- one set of signs, cut from the same shapes as the covers
  const sign = {
    home: '<path d="M4 21V11a8 8 0 0 1 16 0v10h-5.5v-6a2.5 2.5 0 0 0-5 0v6z"/>', courses: '<path d="M3 11V3h8a8 8 0 0 1-8 8zM13 3h8v8a8 8 0 0 1-8-8zM3 21v-8a8 8 0 0 1 8 8zM21 13v8h-8a8 8 0 0 1 8-8z"/>',
    calendar: '<path d="M6 3a3 3 0 0 0-3 3v2h18V6a3 3 0 0 0-3-3zM3 10v8a3 3 0 0 0 3 3h12a3 3 0 0 0 3-3v-8zm12.5 3.5a2.5 2.5 0 1 1 0 5 2.5 2.5 0 0 1 0-5z" fill-rule="evenodd"/>', work: '<path d="M12 2.5a9.5 9.5 0 1 0 0 19 9.5 9.5 0 0 0 0-19zm-1.3 13.6L6.6 12l1.7-1.7 2.4 2.4 5-5L17.400 9.400z" fill-rule="evenodd"/>',
    grades: '<rect x="3" y="12" width="5" height="9" rx="2.5"/><rect x="9.500" y="3" width="5" height="18" rx="2.5"/><rect x="16" y="8" width="5" height="13" rx="2.5"/>', activity: '<path d="M3 5.500A2.500 2.500 0 0 1 5.500 3h13A2.500 2.500 0 0 1 21 5.500v8a2.500 2.500 0 0 1-2.500 2.500H12l-5 5v-5H5.500A2.500 2.500 0 0 1 3 13.500z"/>',
    saved: '<path d="M6 3h12v18l-6-5.200L6 21z"/>', settings: '<path d="M3 6h9.200a3.300 3.300 0 0 1 6.200 0H21v2.600h-2.600a3.300 3.300 0 0 1-6.200 0H3zM21 15.400h-9.200a3.300 3.300 0 0 0-6.200 0H3V18h2.600a3.300 3.300 0 0 0 6.200 0H21z"/>', original: '<path d="M4 3h16v5H4zM4 10h7v11H4zM13 10h7v11h-7z"/>',
    search: '<path d="M10.500 3a7.500 7.500 0 1 0 4.500 13.500l4.300 4.300 1.800-1.800-4.300-4.300A7.500 7.500 0 0 0 10.500 3zm0 2.600a4.900 4.900 0 1 1 0 9.800 4.900 4.900 0 0 1 0-9.800z" fill-rule="evenodd"/>', mail: '<path d="M3 5h18l-9 8zM3 8v11h18V8l-9 8z"/>', bell: '<path d="M12 2.500a6.500 6.500 0 0 0-6.500 6.500v5L3.500 17.500h17L18.500 14V9A6.500 6.500 0 0 0 12 2.500zM9 19a3 3 0 0 0 6 0z"/>',
    eye: '<path d="M12 5C6.500 5 3 9.500 1.500 12 3 14.500 6.500 19 12 19s9-4.500 10.500-7C21 9.500 17.500 5 12 5zm0 3a4 4 0 1 1 0 8 4 4 0 0 1 0-8z" fill-rule="evenodd"/>', brush: '<path d="M20.800 3.200c-1.500-1.500-9 4-11.300 6.600l4.700 4.700c2.600-2.300 8.100-9.800 6.600-11.300zM8 11.300c-3 .2-3.800 2.200-4 4.400-.100 2-.800 3-2 3.800 3.500 2.200 10 1.500 10.700-3.500z"/>'
  };
  const I = k => `<svg viewBox="0 0 24 24" aria-hidden="true">${sign[k]}</svg>`;
  const mark = '<svg class="mark" viewBox="0 0 24 24" aria-hidden="true"><path d="M3 21V3h4.600l7 10.200V8.500H19V21h-4.600L7.400 10.800V21z"/><circle cx="16.800" cy="4.700" r="2.500" class="pin"/></svg>';

  // ---- the page
  const T = () => Sample.states[when], byId = id => Sample.courses.find(c => c.id === id), left = () => T().work.filter(w => !done.has(w.id));
  const dayName = d => d === 0 ? 'Today' : d === 1 ? 'Tomorrow' : ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'][(T().wd + d) % 7], brief = d => d < 2 ? dayName(d) : dayName(d).slice(0, 3);
  function sentence() { const t = T(), w = left(), n = w.filter(x => !x.d).length; if (t.off) return t.off.back; if (t.nogrades) return 'Work appears here as your teachers post it.'; const nx = w.find(x => x.d); return n ? `${n === 1 ? 'One thing' : n === 2 ? 'Two things' : n + ' things'} due today${nx ? `, then nothing until ${dayName(nx.d)}` : ''}.` : nx ? `Nothing left today. Next is ${dayName(nx.d)}.` : 'Nothing due this week.'; }
  function dayline(s) {
    const t = T();
    if (t.off) { const n = t.off.days; return `<div class="line rest" data-part="layout"><b>${t.off.name}</b><i>${t.off.from}</i><div class="ticks">${Array.from({ length: n }, (_, i) => `<u class="${i < t.off.at ? 'past' : i === t.off.at ? 'now' : ''}"></u>`).join('')}</div><i>${t.off.to}</i></div>`; }
    return `<ol class="line" data-part="layout" aria-label="Today's classes">${t.day.map(([id, a, b, label], i) => { const c = id && byId(id), v = c && coverOf(s, c), st = i < t.now ? 'past' : i === t.now ? 'now' : 'next'; return `<li class="${st}${c ? '' : ' gap'}" style="${c ? `--p:${v.p};--on:${v.on};` : ''}--done:${i === t.now ? t.done * 100 : 0}%"><b>${esc(c ? c.short : label)}</b><span>${st === 'now' ? `${t.left}<em>${c ? ' · ' + (/^\d/.test(c.room) ? 'Room ' : '') + c.room : ''}</em>` : a}</span></li>`; }).join('')}</ol>`;
  }
  function tile(s, c) {
    const v = coverOf(s, c), t = T(), g = t.nogrades || !s.grades ? '' : c.grade[0] || c.grade[1], own = !!v.o.own;
    const name = `<h3>${esc(c.name)}</h3>` + (g ? `<span class="grade">${g}</span>` : '');
    return `<article class="tile" data-course="${c.id}" data-part="covers" style="--p:${v.p};--on:${v.on}"><a href="#" class="cover${own ? ' own' : ''}" aria-label="${esc(c.name)}${g ? ', ' + g : ''}">${s.names === 'on' ? `<div class="name">${name}</div>` : ''}<div class="art"><img src="${v.src}" alt="" draggable="false"></div></a><p class="go"><button data-soon>Materials</button><button data-soon>Grades</button><button data-soon>Updates</button></p>${s.names === 'on' ? '' : `<div class="name under">${name}</div>`}</article>`;
  }
  function due(s) {
    const t = T(), w = left(), days = Array.from({ length: 7 }, (_, d) => { const n = w.filter(x => x.d === d), num = (t.first + d - 1) % (t.month || 28) + 1; return `<li class="${d ? '' : 'today'}"><button data-day="${d}" ${n.length ? '' : 'tabindex="-1"'} aria-label="${dayName(d)}, ${n.length} due"><span>${'SMTWTFS'[(t.wd + d) % 7]}</span><b>${num}</b><i>${n.slice(0, 3).map(x => `<u style="background:${coverOf(s, byId(x.c)).dot}"></u>`).join('')}</i></button></li>`; }).join('');
    let list = '', last = -1; w.forEach(x => { if (x.d !== last) { list += `<h4 data-head="${x.d}">${dayName(x.d)}</h4>`; last = x.d; } const c = byId(x.c); list += `<div class="job" data-job="${x.id}" style="--dot:${coverOf(s, c).dot}"><button class="tick" aria-label="Mark ${esc(x.t)} done"><svg viewBox="0 0 20 20"><path d="M5.500 10.500l3 3 6-7"/></svg></button><a href="#" data-soon><b>${esc(x.t)}</b><span>${esc(c.short)}</span></a><i>${x.at}</i></div>`; });
    const n = done.size, latest = t.latest.length ? `<div class="head${w.length ? ' second' : ''}"><h2>Latest</h2><button data-soon>Activity</button></div>` + t.latest.map(x => `<a href="#" data-soon class="news" style="--dot:${coverOf(s, byId(x.c)).dot}"><b>${esc(x.t)}</b><span>${esc(byId(x.c).short)} · ${esc(!s.grades && /\d/.test(x.s) ? 'Grade hidden' : x.s)}</span><i>${x.w}</i></a>`).join('') : '';
    const work = `<div class="head${t.off ? ' second' : ''}"><h2>Due</h2><button data-soon>All work</button></div>` + (t.off ? '' : `<ol class="week">${days}</ol>`) + (w.length ? list : `<p class="none">${t.nogrades ? 'No work has been posted yet.' : t.off ? 'Nothing over the break.' : 'All done for the week.'}</p>`) + (n ? `<button class="undone">${n} marked done, put back</button>` : '');
    return `<aside class="side" data-part="layout">${t.off ? latest + work : work + latest}</aside>`;
  }
  const rail = s => { const it = (k, n, on) => `<a href="#" class="${on ? 'on' : ''}" ${on ? 'aria-current="page"' : 'data-soon'} title="${n}">${I(k)}<span>${n}</span></a>`; return `<nav class="rail" data-part="inks" aria-label="Nexus">${mark}${it('home', 'Home', 1)}${it('courses', 'Courses')}${it('calendar', 'Calendar')}${it('work', 'Work')}${it('grades', 'Grades')}${it('activity', 'Activity')}${it('saved', 'Saved')}<hr>${it('settings', 'Settings')}${it('original', 'Schoology')}</nav>`; };
  const cls = s => `nx look-${s.look} page-${s.page} size-${s.size} names-${s.names} rail-${s.rail} shape-${s.shape}${s.back ? ' has-back' : ''}`;
  const style = s => vars(s) + (night(s) ? `;--vine:url(${pic('v|' + s.inks, () => Nocturne.vine(s.inks, 2))})` : '') + (s.back ? `;--back:url(${s.back});--fade:${s.fade}%` : '');
  function body(s) {
    const flies = night(s) ? `<div class="flies" aria-hidden="true">${Array.from({ length: 9 }, (_, i) => `<u style="left:${36 + (i * 37) % 58}%;top:${10 + (i * 53) % 80}%;animation-delay:-${i * 2.3}s;animation-duration:${13 + (i * 5) % 9}s"></u>`).join('')}</div>` : '';
    return `${rail(s)}<main data-part="page"><header>${flies}<div data-part="lettering"><h1>${T().date}</h1><p>${sentence()}</p></div><button class="find" data-soon>${I('search')}Search</button><button class="ic" data-soon aria-label="Messages" title="Messages">${I('mail')}</button><button class="ic dot" data-soon aria-label="Notifications" title="Notifications">${I('bell')}</button><button class="ic" data-eye aria-pressed="${!s.grades}" aria-label="${s.grades ? 'Hide grades' : 'Show grades'}" title="${s.grades ? 'Hide grades' : 'Show grades'}">${I('eye')}</button><button class="make">${I('brush')}Make it yours</button></header>${dayline(s)}<div class="cols"><section class="shelf" aria-label="Courses">${Sample.courses.map(c => tile(s, c)).join('')}</section>${due(s)}</div></main>`;
  }
  function paint(how) {
    const app = $('#app'), old = {}; $$('.tile', app).forEach(t => old[t.dataset.course] = $('img', t).src); const y = scrollY;
    app.className = cls(S) + (edit ? ' editing' : ''); app.style = style(S); app.innerHTML = body(S);
    if (how === 'print') $$('.tile', app).forEach((t, i) => { const img = $('img', t), was = old[t.dataset.course]; if (was && was !== img.src) { const g = new Image; g.src = was; g.className = 'was'; $('.art', t).prepend(g); img.classList.add('new'); img.style.animationDelay = i * 45 + 'ms'; setTimeout(() => g.remove(), 700 + i * 45); } });
    if (edit && edit.tab === 'covers') { const t = $(`.tile[data-course="${edit.course}"]`); t && t.classList.add('picked'); }
    scrollTo(0, y);
  }

  // ---- making it yours: a tray of pictures under the real page
  const set = (f, how = 'print') => { edit.past.push(copy(S)); edit.next = []; f(S); paint(how); tray(true); };
  const go = (a, b) => { if (!edit[a].length) return; edit[b].push(copy(S)); S = edit[a].pop(); paint('print'); tray(true); };
  function open(tab = 'looks', course) { if (!edit) { edit = { from: copy(S), past: [], next: [], tab, course: course || 'chem' }; } edit.tab = tab; if (course) edit.course = course; paint(); tray(); $('#tray').className = 'on'; document.body.classList.add('making'); }
  function close(save) { if (!save) S = edit.from; const changed = save && edit.past.length; edit = null; keep(); paint('print'); $('#tray').className = ''; document.body.classList.remove('making'); setTimeout(() => { if (!edit) $('#tray').innerHTML = ''; }, 450); if (changed) say('Kept. This is your Nexus now.'); }
  const mini = s => `<div class="mini"><div class="${cls(s)}" style="${esc(style(s))}" inert>${body(s)}</div></div>`;
  // (A look is shown by the real page, small. It holds buttons of its own, so its card cannot be a button element.)
  const card = (on, act, inner, label, extra = '') => { const [el, more] = extra === 'big' ? ['div', ` role="button" tabindex="0" aria-label="${esc(label)}"`] : ['button', '']; return `<${el} class="card ${extra}"${more} aria-pressed="${!!on}" data-act="${esc(act)}">${inner}<span>${esc(label)}</span></${el}>`; };
  const same = (a, b) => ['look', 'inks', 'page', 'face'].every(k => a[k] === b[k]);
  const tabs = () => [['looks', 'Looks'], ['covers', 'Covers'], ['inks', night(S) ? 'Mood' : 'Inks'], ['lettering', 'Lettering'], ['page', 'Page'], ['layout', 'Layout']];
  const deg = { // small drawings of a layout, not words for it
    size: n => { const w = { s: 13, m: 19, l: 29 }[n], h = w * .72; let o = ''; for (let y = 0; y + h < 46; y += h + 4) for (let x = 0; x + w < 66; x += w + 4) o += `<rect x="${x + 2}" y="${y + 2}" width="${w}" height="${h}" rx="2"/>`; return o; },
    on: '<rect x="8" y="5" width="52" height="38" rx="4"/><rect x="14" y="11" width="26" height="5" rx="2.500" class="k"/>', under: '<rect x="8" y="3" width="52" height="28" rx="4"/><rect x="8" y="36" width="30" height="5" rx="2.500"/>',
    labels: '<rect x="4" y="2" width="20" height="44" rx="4"/><circle cx="14" cy="10" r="3" class="k"/><rect x="8" y="15" width="12" height="2" class="k"/><circle cx="14" cy="25" r="3" class="k"/><rect x="8" y="30" width="12" height="2" class="k"/>', icons: '<rect x="4" y="2" width="13" height="44" rx="4"/><circle cx="10.500" cy="10" r="3" class="k"/><circle cx="10.500" cy="20" r="3" class="k"/><circle cx="10.500" cy="30" r="3" class="k"/>',
    soft: '<rect x="10" y="6" width="48" height="36" rx="7"/>', crisp: '<rect x="10" y="6" width="48" height="36"/>', round: '<rect x="10" y="6" width="48" height="36" rx="16"/>'
  };
  const dia = x => `<svg class="dia" viewBox="0 0 68 48" aria-hidden="true">${x}</svg>`;
  function tray(still) {
    const el = $('#tray'), n = night(S); let h = ''; const c = byId(edit.course), at = still && $('.cards', el) ? $('.cards', el).scrollLeft : 0;
    if (edit.tab === 'looks') { const all = [['nexus', base.nexus, 'Nexus'], ['nexus-dark', { ...copy(base.nexus), page: 'dark' }, 'Nexus, lights off'], ['nocturne', base.nocturne, 'Nocturne']]; h = all.map(([k, s, l]) => card(same(S, s), 'look:' + k, mini(s), l, 'big')).join('') + mine.map((s, i) => card(false, 'mine:' + i, mini(s), s.title || 'Yours', 'big')).join('') + `<button class="card add" data-act="save"><div>+</div><span>Save this one</span></button>`; }
    if (edit.tab === 'covers') { const v = coverOf(S, c), list = n ? Nocturne.scenes : Covers.motifs, o = v.o, seed = o.seed || 0; const pl = o.plate ?? plateOf[c.id], k = inks[S.inks];
      const thumb = m => { const x = { ...S, covers: { [c.id]: { ...o, own: null, [n ? 'scene' : 'motif']: m } } }; return coverOf(x, c).src; };
      h = `<div class="who"><small>Cover for</small><b>${esc(c.name)}</b><em>Click any other class above</em><div><button data-act="again">${n ? 'Regrow' : 'Rearrange'}</button><label>Your picture<input type="file" accept="image/*" data-file="cover"></label></div></div>` + (n ? '' : `<div class="plates" role="group" aria-label="Colours">${plates.map((p, i) => `<button aria-pressed="${i === pl}" aria-label="Colours ${i + 1}" data-act="plate:${i}" style="background:${k[p[0]]}"><u style="background:${k[p[1]]}"></u><u style="background:${k[p[2]]}"></u><u style="background:${k[p[3]]}"></u></button>`).join('')}</div>`)
        + list.map(m => card(!o.own && v.sc === m, 'motif:' + m, `<img src="${thumb(m)}" alt="">`, (n ? Nocturne : Covers).names[m], 'pic')).join(''); }
    if (edit.tab === 'inks') h = Object.entries(n ? Nocturne.moods : inks).map(([k, v]) => { const x = { ...S, inks: k }; return card(S.inks === k, 'inks:' + k, `<div class="fan">${['chem', 'lit', 'geo', 'hist'].map(id => `<img src="${coverOf({ ...x, covers: {} }, byId(id)).src}" alt="">`).join('')}</div>`, v.name, 'pic wide'); }).join('');
    if (edit.tab === 'lettering') h = Object.entries(faces).map(([k, [l, f]]) => card(S.face === k, 'face:' + k, `<div class="say" style="font-family:${esc(f)}"><b>Chemistry</b>94.2% · due Thu</div>`, l, 'pic wide')).join('');
    if (edit.tab === 'page') h = (n ? '' : Object.entries(pages).map(([k, l]) => card(!S.back && S.page === k, 'page:' + k, `<div class="sheet page-${k}" style="${esc(vars({ ...S, page: k }))}"></div>`, l, 'pic')).join('')) + `<label class="card pic up"><div class="sheet" ${S.back ? `style="background:center/cover url(${S.back})"` : ''}>${S.back ? '' : '+'}</div><span>${S.back ? 'Change your picture' : 'Your own picture'}</span><input type="file" accept="image/*" data-file="back"></label>` + (S.back ? `<div class="who"><small>How much the picture fades</small><input type="range" min="40" max="95" value="${S.fade}" data-fade aria-label="Fade"><div><button data-act="noback">Take it off</button></div></div>` : n ? '<div class="who"><em>Nocturne has a ground of its own. Your picture can lie under it.</em></div>' : '');
    if (edit.tab === 'layout') h = [['size', [['s', 'Small'], ['m', 'Medium'], ['l', 'Large']]], ['names', [['on', 'Name on cover'], ['under', 'Name below']]], ['shape', [['crisp', 'Square'], ['soft', 'Soft'], ['round', 'Round']]], ['rail', [['labels', 'Bar with words'], ['icons', 'Slim bar']]]].map(([k, l]) => `<div class="group">${l.map(([v, t]) => card(S[k] === v, k + ':' + v, dia(k === 'size' ? deg.size(v) : deg[v]), t, 'dg')).join('')}</div>`).join('');
    el.innerHTML = `<div class="top"><div role="tablist">${tabs().map(([k, l]) => `<button role="tab" aria-selected="${k === edit.tab}" data-tab="${k}">${l}</button>`).join('')}</div><button data-act="luck">Surprise me</button><button data-act="undo" ${edit.past.length ? '' : 'disabled'}>Undo</button><button data-act="redo" ${edit.next.length ? '' : 'disabled'}>Redo</button><i></i><button data-act="cancel">Cancel</button><button data-act="keep" class="yes">Keep it</button></div><div class="cards" data-tab-is="${edit.tab}">${h}</div>`;
    $('.cards', el).scrollLeft = at; const on = $('[aria-pressed="true"]', $('.cards', el)); if (!still && on && on.offsetLeft > innerWidth - 200) $('.cards', el).scrollLeft = on.offsetLeft - 200;
    el.style = vars(S);
  }
  const any = a => a[Math.floor(Math.random() * a.length)];
  const cov = f => set(s => { const o = s.covers[edit.course] = { ...(s.covers[edit.course] || {}) }; f(o); });
  function act(a) {
    const [k, v] = a.split(':');
    if (k === 'undo') return go('past', 'next'); if (k === 'redo') return go('next', 'past'); if (k === 'cancel') return close(false); if (k === 'keep') return close(true);
    if (k === 'look') return set(s => { Object.assign(s, copy(v === 'nexus-dark' ? { ...base.nexus, page: 'dark' } : base[v])); }); if (k === 'mine') return set(s => { Object.assign(s, copy(mine[+v])); delete s.title; });
    if (k === 'save') { mine.push({ ...copy(S), title: 'Yours ' + (mine.length + 1) }); tray(true); $('.cards').scrollLeft = 1e5; return say('Saved beside the others.', () => { mine.pop(); tray(true); }); }
    if (k === 'plate') return cov(o => o.plate = +v); if (k === 'motif') return cov(o => { o[night(S) ? 'scene' : 'motif'] = v; delete o.own; }); if (k === 'again') return cov(o => { o.seed = (o.seed || 0) + 1; delete o.own; });
    if (k === 'noback') return set(s => s.back = null, ''); if (k === 'page') return set(s => { s.page = v; s.back = null; }, '');
    if (k === 'luck') return set(s => { if (night(s)) { s.inks = any(Object.keys(Nocturne.moods)); const l = [...Nocturne.scenes].sort(() => Math.random() - .5); Sample.courses.forEach((c, i) => { if (!(s.covers[c.id] || {}).own) s.covers[c.id] = { scene: l[i], seed: Math.floor(Math.random() * 99) }; }); } else { s.inks = any(Object.keys(inks).filter(x => x !== s.inks)); s.page = any(['white', 'tint', 'grid', 'dark']); const l = plates.map((_, i) => i).sort(() => Math.random() - .5); Sample.courses.forEach((c, i) => { const o = s.covers[c.id] || {}; if (!o.own) s.covers[c.id] = { ...o, plate: l[i], seed: Math.floor(Math.random() * 99) }; }); } });
    set(s => s[k] = v, k === 'inks' ? 'print' : '');
  }
  const shrink = (file, max, f) => { const g = new Image; g.onload = () => { const z = Math.min(1, max / g.width), c = document.createElement('canvas'); c.width = g.width * z; c.height = g.height * z; c.getContext('2d').drawImage(g, 0, 0, c.width, c.height); URL.revokeObjectURL(g.src); f(c.toDataURL('image/jpeg', .82)); }; g.onerror = () => say('That file could not be opened as a picture.'); g.src = URL.createObjectURL(file); };

  // ---- one listener each
  document.addEventListener('click', e => {
    const b = e.target.closest('button,a,label,[role=button]'), t = $('#tray');
    if (t.contains(e.target)) { if (b && b.dataset.tab) { edit.tab = b.dataset.tab; paint(); return tray(); } if (b && b.dataset.act) act(b.dataset.act); return; }
    if ($('#bar').contains(e.target)) { if (b && b.dataset.state) { when = b.dataset.state; done.clear(); bar(); paint(); if (edit) tray(true); } if (b && b.dataset.reset != null) { localStorage.removeItem(KEY); S = copy(base.nexus); mine = []; if (edit) close(true); paint('print'); say('Back to the look everyone starts with.'); } return; }
    if (!$('#app').contains(e.target)) return;
    if (edit) { e.preventDefault(); const p = e.target.closest('[data-part]'); if (p) { const c = p.dataset.course; edit.tab = p.dataset.part; if (c) edit.course = c; paint(); tray(); } return; }
    if (!b) return; e.preventDefault();
    if (b.matches('.make')) return open(); if (b.matches('[data-eye]')) { S.grades = !S.grades; keep(); return paint(); }
    if (b.matches('.tick')) { const j = b.closest('.job'), id = j.dataset.job; if (j.classList.contains('done')) return; j.classList.add('done'); return setTimeout(() => { done.add(id); paint(); say('Marked done.', () => { done.delete(id); paint(); }); }, 620); }
    if (b.matches('.undone')) { done.clear(); return paint(); } if (b.dataset.day) { const h = $(`[data-head="${b.dataset.day}"]`); if (h) { h.scrollIntoView({ block: 'nearest', behavior: 'smooth' }); h.classList.remove('hit'); void h.offsetWidth; h.classList.add('hit'); } return; }
    if (b.matches('.cover')) return say('The course page is not part of this preview.'); if (b.dataset.soon != null) say('Not part of this preview. Only Home and Make it yours are.');
  });
  document.addEventListener('change', e => { const f = e.target.dataset && e.target.dataset.file; if (f && e.target.files[0]) shrink(e.target.files[0], f === 'back' ? 1600 : 640, d => f === 'back' ? set(s => s.back = d, '') : cov(o => o.own = d)); });
  document.addEventListener('input', e => { if (e.target.dataset && e.target.dataset.fade != null) { S.fade = +e.target.value; $('#app').style.setProperty('--fade', S.fade + '%'); } });
  document.addEventListener('keydown', e => { if (!edit) return; if ((e.key === 'Enter' || e.key === ' ') && e.target.matches('div[role=button]')) { e.preventDefault(); act(e.target.dataset.act); } if (e.key === 'Escape') close(false); else if ((e.metaKey || e.ctrlKey) && e.key === 'z') { e.preventDefault(); act(e.shiftKey ? 'redo' : 'undo'); } });
  function bar() { $('#bar').innerHTML = `<b>Preview</b><span>invented classes, nothing here is yours</span><i></i>${Object.entries(Sample.states).map(([k, v]) => `<button data-state="${k}" aria-pressed="${k === when}">${v.label}</button>`).join('')}<button data-reset>Start over</button>`; }
  bar(); paint(); requestAnimationFrame(() => requestAnimationFrame(() => document.body.classList.add('ready'))); if (q.get('make')) open(q.get('make'), q.get('course'));
})();
