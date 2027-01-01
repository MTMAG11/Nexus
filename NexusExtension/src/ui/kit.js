// Small building blocks. Everything is built with createElement and text nodes, never markup strings.
(function (root) {
  'use strict';
  const U = root.NexusUtil;
  const A = () => root.NexusAssignments;

  const make = (doc) => {
    const h = (tag, attrs, ...kids) => U.h(doc, tag, attrs, ...kids);
    const btn = (label, onClick, opts = {}) => h('button', { type: 'button', class: 'btn ' + (opts.kind || ''), title: opts.title, 'aria-label': opts.aria, disabled: opts.disabled, on: { click: onClick } }, label);
    const chip = (label, pressed, onClick) => h('button', { type: 'button', class: 'chip', 'aria-pressed': pressed ? 'true' : 'false', on: { click: onClick } }, label);
    const field = (label, control, hint) => h('label', { class: 'field' }, h('span', {}, label), control, hint ? h('span', { class: 'small muted' }, hint) : null);
    const dot = (color) => h('span', { class: 'dot', style: { background: color || '#64748b' }, 'aria-hidden': 'true' });
    const badge = (text, kind) => h('span', { class: 'badge ' + (kind || '') }, text);
    const empty = (text) => h('p', { class: 'muted' }, text);
    const link = (text, url, opts = {}) => {
      const safe = U.safeUrl(url);
      return h('a', { href: safe || null, target: opts.same ? null : '_blank', rel: 'noopener noreferrer' }, text);
    };
    const tabs = (items, current, onPick, label) => h('div', { class: 'tabs', role: 'tablist', 'aria-label': label || '' },
      items.map(([id, text]) => h('button', { type: 'button', role: 'tab', 'aria-selected': id === current ? 'true' : 'false', on: { click: () => onPick(id) } }, text)));
    const ico = (name, size) => icon(doc, name, size);
    // Explanations live here, in a tooltip, instead of in a paragraph under every heading.
    // A real button: hovering shows the tooltip, and a click, tap or Enter opens the same words in a bubble beside it.
    const help = (text) => {
      const b = h('button', { type: 'button', class: 'help', 'aria-label': text, 'aria-expanded': 'false', title: text }, '?');
      let bubble = null;
      const close = () => { if (bubble) bubble.remove(); bubble = null; b.setAttribute('aria-expanded', 'false'); doc.removeEventListener('scroll', close, true); };
      const open = () => {
        bubble = h('span', { class: 'helpbubble', role: 'status', on: { mousedown: (e) => e.preventDefault() } }, text);
        b.after(bubble);
        b.setAttribute('aria-expanded', 'true');
        const view = doc.defaultView, at = b.getBoundingClientRect(), size = bubble.getBoundingClientRect();
        const left = Math.max(8, Math.min(at.left, view.innerWidth - size.width - 8));
        const top = at.bottom + 6 + size.height > view.innerHeight ? Math.max(8, at.top - size.height - 6) : at.bottom + 6;
        bubble.style.left = left + 'px'; bubble.style.top = top + 'px';
        // A transformed ancestor moves what "fixed" is measured from; put it where it was meant to be.
        const got = bubble.getBoundingClientRect();
        bubble.style.left = (2 * left - got.left) + 'px'; bubble.style.top = (2 * top - got.top) + 'px';
        doc.addEventListener('scroll', close, true);
      };
      b.addEventListener('click', (e) => { e.preventDefault(); e.stopPropagation(); if (bubble) close(); else { b.focus(); open(); } });
      b.addEventListener('keydown', (e) => { if (e.key === 'Escape' && bubble) { e.stopPropagation(); close(); } });
      b.addEventListener('blur', close);
      return b;
    };
    /** Covers or shows grades on every Nexus screen at once. Nothing about reading, history or sharing changes. */
    const eye = (ctx, label) => { const off = ctx.settings.grades.hidden, say = off ? 'Show grades' : 'Hide grades';
      return h('button', { type: 'button', class: 'btn quiet eye', 'data-nx-eye': off ? 'off' : 'on', 'aria-label': say, title: off ? 'Show grades' : 'Hide grades everywhere in Nexus. They still update.', on: { click: () => ctx.act.settings({ grades: { hidden: !off } }) } }, ico(off ? 'eyeOff' : 'eye', 16), label ? h('span', {}, say) : null); };
    /** The star beside an assignment. It answers at once; the list follows when the change is saved. */
    const star = (r, op, label) => {
      const say = (on) => (on ? 'Remove from Prioritized' : 'Prioritize');
      const b = h('button', { type: 'button', class: 'star' + (label ? ' btn quiet' : ''), 'aria-pressed': String(r.starred), 'aria-label': `${say(r.starred)}: ${r.title}`, title: say(r.starred), on: { click: (e) => {
        e.preventDefault(); const on = b.getAttribute('aria-pressed') !== 'true';
        b.setAttribute('aria-pressed', String(on)); b.title = say(on); b.setAttribute('aria-label', `${say(on)}: ${r.title}`);
        Promise.resolve(op('star', { id: r.id, on })).then((x) => { if (x && x.ok === false) b.setAttribute('aria-pressed', String(!on)); });
      } } }, ico('star', 16), label ? h('span', {}, r.starred ? 'Prioritized' : 'Prioritize') : null);
      return b;
    };
    /** The one dropdown of Nexus: a line with a name, what it comes to, and the rest under it. Open or shut is remembered while the page is open. */
    const fold = (ctx, id, title, body, { note, open = false, cls = '', about, lead } = {}) => {
      const was = ctx.ui.folds = ctx.ui.folds || {}, on = was[id] === undefined ? !!open : was[id];
      const d = h('details', { class: ('fold ' + cls).trim(), 'data-nx-fold': id, open: on ? true : null },
        h('summary', { on: { click: (e) => { if (!e.defaultPrevented) was[id] = !d.open; } } }, lead || null, h('span', { class: 'ftitle' }, title, about ? help(about) : null), note === undefined || note === null ? null : h('span', { class: 'fnote' }, note), ico('down', 15)), h('div', { class: 'fbody' }, body));
      return d;
    };
    /** A small panel behind one button, for choices that are made once. Shuts when what is chosen lies elsewhere. */
    const popup = (icon2, label, body) => { const d = h('details', { class: 'popmenu', on: { focusout: (e) => { if (!d.contains(e.relatedTarget)) d.open = false; }, keydown: (e) => { if (e.key === 'Escape' && d.open) { e.stopPropagation(); d.open = false; d.firstChild.focus(); } } } },
      h('summary', { class: 'btn quiet icon', 'aria-label': label, title: label }, ico(icon2, 17)), h('div', { class: 'partpop', tabindex: '-1' }, body)); return d; };
    return { doc, h, btn, chip, field, dot, badge, empty, link, tabs, ico, help, eye, star, fold, popup };
  };

  /** "Tue, Dec 16 at 1:00 PM" from a parsed due ({date,time}); never converts time zones. */
  function dueLabel(due) {
    if (!due) return 'No due date';
    const [y, m, d] = due.date.split('-').map(Number);
    const day = new Date(y, m - 1, d).toLocaleDateString(undefined, { weekday: 'short', month: 'short', day: 'numeric' });
    if (!due.time) return day;
    const [hh, mm] = due.time.split(':').map(Number);
    return day + ' at ' + new Date(2000, 0, 1, hh, mm).toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit' });
  }
  /** The same without the usual end-of-day time, for lists where 11:59 on every line says nothing. */
  const dueShort = (due) => dueLabel(due && due.time === '23:59' ? { date: due.date } : due);
  const ago = (at) => {
    if (!at) return 'never';
    const mins = Math.round((Date.now() - at) / 60000);
    if (mins < 1) return 'just now';
    if (mins < 60) return mins + ' min ago';
    if (mins < 1440) return Math.round(mins / 60) + ' h ago';
    const days = Math.round(mins / 1440); return days === 1 ? 'yesterday' : days + ' days ago';
  };
  const pct = (v, d = 1) => (v === null || v === undefined || !Number.isFinite(v) ? '—' : (Math.round(v * 10 ** d) / 10 ** d) + '%');


  // ---- icons: small stroke icons drawn with SVG elements (no markup strings)
  const ICONS = {
    arrow: 'M4 12h15M13 6l6 6-6 6', edit: 'M4 20l1-4L16.500 4.500l3 3L8 19zM14 7l3 3',
    type: 'M5 7V4.5h14V7M12 4.500V19.500M9 19.500h6', image: 'M4 5h16v14H4zM4 16l5-5 4 4 2.500-2.500L20 17M15.500 9h.010', layers: 'M12 3.500l9 4.800-9 4.800-9-4.800zM3 13l9 4.800 9-4.800', sidebar: 'M4 5h16v14H4zM9.500 5v14',
    undo: 'M9 5L4 10l5 5M4 10h10a5 5 0 0 1 0 10h-4', expand: 'M14 4h6v6M10 20H4v-6M20 4l-7 7M4 20l7-7', shrink: 'M20 10h-6V4M4 14h6v6M14 10l6-6M10 14l-6 6',
    heart: 'M12 20S3.500 14.800 3.500 8.900A4.400 4.400 0 0 1 12 7.200a4.400 4.400 0 0 1 8.500 1.700C20.500 14.800 12 20 12 20z',
    chat: 'M5 4h14a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2h-7l-5 4v-4H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2zM8 9h8M8 12.500h5',
    brush: 'M20.500 3.500c-1.300-1.300-8 3.600-10.400 6l4.400 4.400c2.400-2.400 7.300-9.100 6-10.400zM8.500 11.500c-2.600.300-3.300 2-3.500 4-.200 1.700-.700 2.500-1.700 3.200 3 1.900 8.700 1.300 9.300-3.100',
    mail: 'M4 6h16v12H4zM4 7l8 6 8-6', bell: 'M6 16V11a6 6 0 0 1 12 0v5l1.500 2h-15zM10 20.500h4',
    play: 'M7 5l12 7-12 7z',
    pause: 'M8 5v14M16 5v14',
    eye: 'M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12zM12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z', eyeOff: 'M10 5.2A9.6 9.6 0 0 1 12 5c6.4 0 10 7 10 7a17 17 0 0 1-2.7 3.5M6.2 6.7C3.5 8.500 2 12 2 12s3.6 7 10 7a9.8 9.8 0 0 0 4.5-1.1M3 3l18 18',
    page: 'M4 4h16v16H4zM4 9h16M7 6.5h.01', star: 'M12 3.2l2.7 5.6 6.1.8-4.5 4.2 1.1 6.1L12 17l-5.400 2.900 1.1-6.1-4.5-4.2 6.1-.8z', up: 'M6 15l6-6 6 6', down: 'M6 9l6 6 6-6', across: 'M4 9h15l-4-4M20 15H5l4 4',
    home: 'M3 11l9-8 9 8v9a1 1 0 0 1-1 1h-5v-6H9v6H4a1 1 0 0 1-1-1z', courses: 'M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z',
    calendar: 'M5 5h14a1 1 0 0 1 1 1v13a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1zM4 10h16M8 3v4M16 3v4', assignments: 'M9 6h11M9 12h11M9 18h11M4 6l1 1 2-2M4 12l1 1 2-2M4 18l1 1 2-2',
    grades: 'M5 20V10M12 20V4M19 20v-7', search: 'M11 4a7 7 0 1 0 0 14 7 7 0 0 0 0-14zM20 20l-4-4', bookmark: 'M6 3h12v18l-6-4-6 4z',
    settings: 'M4 7h10M18 7h2M4 17h2M10 17h10M14 5v4M8 15v4', materials: 'M3 6a1 1 0 0 1 1-1h5l2 2h9a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1z',
    activity: 'M3 12h4l3-8 4 16 3-8h4', palette: 'M12 3a9 9 0 1 0 0 18c1.6 0 2.2-1 1.6-2.1s0-2.1 1.5-2.1H17a4 4 0 0 0 4-4c0-5-4-9.8-9-9.8zM7.5 11h.01M10 7.5h.01M14.5 7.5h.01', camera: 'M4 8h3l2-3h6l2 3h3v11H4zM12 11a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7z', more: 'M5 12h.01M12 12h.01M19 12h.01', pin: 'M12 17v5M8 3h8l-1 7 3 3v2H6v-2l3-3z',
    refresh: 'M20 11a8 8 0 1 0-2.3 5.7M20 4v7h-7', back: 'M15 5l-7 7 7 7', info: 'M12 8h.01M11 12h1v5h1M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18z', check: 'M5 12l5 5 9-10', close: 'M6 6l12 12M18 6L6 18',
  };
  function icon(doc, name, size = 18) {
    const NS = 'http://www.w3.org/2000/svg';
    const svg = doc.createElementNS(NS, 'svg');
    for (const [k, v] of Object.entries({ viewBox: '0 0 24 24', width: size, height: size, fill: 'none', stroke: 'currentColor', 'stroke-width': 1.8, 'stroke-linecap': 'round', 'stroke-linejoin': 'round', 'aria-hidden': 'true', focusable: 'false' })) svg.setAttribute(k, String(v));
    const path = doc.createElementNS(NS, 'path');
    path.setAttribute('d', ICONS[name] || ICONS.info);
    svg.append(path);
    svg.classList.add('ico');
    return svg;
  }

  // Nexus's mark (Artwork/shapes.py): the stems in the text's color, the slant between them quieter, the dot in the accent.
  const MARK = [['M3.14 2.73L7.49 2.73L20.86 21.27L16.51 21.27z', 'slant'], ['M3.47 2.73h2.62a1.39 1.39 0 0 1 1.39 1.39v15.75a1.39 1.39 0 0 1-1.39 1.39h-2.62a1.39 1.39 0 0 1-1.39-1.39v-15.75a1.39 1.39 0 0 1 1.39-1.39zM17.91 10.2h2.62a1.39 1.39 0 0 1 1.39 1.39v8.29a1.39 1.39 0 0 1-1.39 1.39h-2.62a1.39 1.39 0 0 1-1.39-1.39v-8.29a1.39 1.39 0 0 1 1.39-1.39z', 'stems'], ['M15.86 5.11a3.36 3.36 0 1 0 6.73 0a3.36 3.36 0 1 0-6.73 0z', 'dot']];
  function mark(doc, size = 18) {
    const NS = 'http://www.w3.org/2000/svg', svg = doc.createElementNS(NS, 'svg');
    for (const [k, v] of Object.entries({ viewBox: '0 0 24 24', width: size, height: size, 'aria-hidden': 'true', focusable: 'false', class: 'nxmark' })) svg.setAttribute(k, String(v));
    for (const [d, part] of MARK) { const p = doc.createElementNS(NS, 'path'); p.setAttribute('d', d); p.setAttribute('class', part); svg.append(p); }
    return svg;
  }

  // ---- the address of a Nexus view: /home#nexus/<view>?<json>. Works with back, forward, reload and bookmarks.
  const VIEW_NAMES = ['home', 'activity', 'courses', 'assignments', 'calendar', 'search', 'library', 'grades', 'gpa', 'settings'];
  function parseHash(hash) {
    const m = /^#nexus\/([a-z]+)(?:\?(.*))?$/.exec(hash || '');
    if (!m || !VIEW_NAMES.includes(m[1])) return null;
    let params = {};
    if (m[2]) { try { const p = root.NexusUtil.parseJSON(decodeURIComponent(m[2]), 20000); if (root.NexusUtil.isObject(p)) params = p; } catch (_) { /* ignore */ } }
    return { view: m[1], params };
  }
  const formatHash = (view, params) => '#nexus/' + view + (params && Object.keys(params).length ? '?' + encodeURIComponent(JSON.stringify(params)) : '');

  /** Shrinks a chosen picture to a modest JPEG data URL (it never leaves the device). */
  function shrinkImage(doc, file, maxSide, maxChars) {
    return new Promise((resolve, reject) => {
      if (!file || !/^image\/(png|jpeg|webp|gif)$/.test(file.type)) return reject(new Error('Pick a PNG, JPEG, WebP or GIF.'));
      if (file.type === 'image/gif') {        // a GIF is kept exactly as it is, so it stays animated
        if (file.size > root.NexusImages.LIMITS.gifBytes) return reject(new Error('That GIF is over 2 MB.'));
        const reader = new FileReader();
        reader.onload = () => resolve(String(reader.result));
        reader.onerror = () => reject(new Error('Couldn’t read that picture.'));
        reader.readAsDataURL(file);
        return;
      }
      const url = URL.createObjectURL(file); const img = new Image();
      img.onload = () => {
        const scale = Math.min(1, maxSide / Math.max(img.width, img.height));
        const c = doc.createElement('canvas'); c.width = Math.max(1, Math.round(img.width * scale)); c.height = Math.max(1, Math.round(img.height * scale));
        c.getContext('2d').drawImage(img, 0, 0, c.width, c.height); URL.revokeObjectURL(url);
        let q = 0.82, out = c.toDataURL('image/jpeg', q);
        while (out.length > maxChars && q > 0.3) { q -= 0.12; out = c.toDataURL('image/jpeg', q); }
        if (out.length > maxChars && maxSide > 320) { resolve(shrinkImage(doc, file, Math.round(maxSide / 2), maxChars)); return; }
        out.length > maxChars ? reject(new Error('That picture is too big.')) : resolve(out);
      };
      img.onerror = () => { URL.revokeObjectURL(url); reject(new Error('Couldn’t read that picture.')); };
      img.src = url;
    });
  }

  // What a run could not read, in words a student can act on. `retry`: asking again may help.
  const PROBLEMS = [
    ['denied', /did not allow/, false, (n) => `${n} page${n === 1 ? '' : 's'} your account is not allowed to open. Nothing to fix.`],
    ['unreachable', /could not be reached/, true, (n) => `${n} page${n === 1 ? '' : 's'} did not answer. Refreshing may get ${n === 1 ? 'it' : 'them'}.`],
    ['server', /error 5\d\d/, true, (n) => `${n} page${n === 1 ? '' : 's'} failed on Schoology’s side. Refreshing later may work.`],
    ['missing-page', /error 4\d\d/, false, (n) => `${n} page${n === 1 ? '' : 's'} no longer exist${n === 1 ? 's' : ''} or could not be opened.`],
    ['redirect', /redirect/, false, (n) => `${n} page${n === 1 ? '' : 's'} sent Nexus somewhere else and ${n === 1 ? 'was' : 'were'} not read.`],
    ['layout', /no list Nexus|not in the expected/, false, (n) => `${n} course materials page${n === 1 ? ' has' : 's have'} no list Nexus recognises (an empty course, or a layout it does not know).`],
    ['too-large', /too large/, false, (n) => `${n} page${n === 1 ? ' was' : 's were'} too large to read.`],
    ['limit', /limit|nested|left for the next/, true, () => 'Some pages are left for a later refresh.'],
    ['course-list', /course list could not/, true, () => 'The course list could not be read; your saved courses were used.'],
    ['other', /./, true, (n) => `${n} other problem${n === 1 ? '' : 's'}.`],
  ];
  function problems(last) {
    const counts = new Map();
    for (const x of (last && last.skipped) || []) {
      const p = PROBLEMS.find(([, pattern]) => pattern.test(String(x.reason || '')));
      counts.set(p, (counts.get(p) || 0) + 1);
    }
    return [...counts].map(([p, n]) => ({ kind: p[0], count: n, retry: p[2], text: p[3](n) }));
  }

  /**
   * One honest description of where syncing stands, from what is stored. Never says "up to date": it says when Schoology was
   * last checked. A run whose worker stopped answering is reported as interrupted, not as still running.
   */
  function syncState(ctx, now = Date.now()) {
    const sync = ctx.sync, last = ctx.lastSync, idx = ctx.index;
    const beat = (sync && (sync.heartbeat || sync.startedAt)) || 0;
    const live = !!(sync && sync.running && now - beat < 90000);
    const p = (sync && sync.progress) || {};
    const lost = idx && idx.gaveUp ? ` ${idx.gaveUp} older folder${idx.gaveUp === 1 ? '' : 's'} could not be read.` : '';
    const idxText = !idx ? '' : idx.status === 'done' ? (lost ? 'Older materials were read, except some.' + lost : 'Older materials are indexed.') + (idx.evicted ? ' Not everything is available here: some older items were later removed to save space.' : '') : idx.status === 'paused' ? 'Indexing older materials is paused.'
      : `Older materials are being indexed in the background${idx.done ? ` (${idx.done} folder${idx.done === 1 ? '' : 's'} so far)` : ''}.`;
    const base = { index: idxText, indexStatus: idx ? idx.status : '', stats: last && last.stats, last };
    if (live) {
      const stalled = now - beat > 30000;
      const background = sync.mode === 'index';
      const text = stalled ? 'Still working, Schoology is just being slow'
        : background ? 'Reading older materials in the background'
        : p.phase === 'courses' ? 'Finding your courses'
        : p.phase === 'calendar' ? `Reading upcoming work${p.coursesTotal ? ` · ${p.calendars || 0} of ${p.coursesTotal} courses` : ''}`
        : p.phase === 'details' ? 'Checking work that is due soon'
        : p.course ? `Reading ${p.course}` : 'Refreshing';
      return { ...base, kind: stalled ? 'stalled' : background ? 'indexing' : 'refreshing', text, background, elapsedMs: now - (sync.startedAt || now),
        detail: `${p.found || 0} assignment${p.found === 1 ? '' : 's'} found · ${p.requests || 0} requests` };
    }
    if (sync && sync.running) return { ...base, kind: 'interrupted', text: 'The last refresh got interrupted, so this is what was saved before.' };
    if (ctx.needsLogin) return { ...base, kind: 'login', text: 'Sign in to Schoology to refresh. This is what was saved before.' };
    if (!last) return { ...base, kind: 'never', text: ctx.courseViews && ctx.courseViews.length ? 'Courses found. Checking for upcoming work…' : 'Nothing’s been read yet.' };
    const ago = ctx.ago || root.NexusKit.ago;
    const when = ago(last.at);
    const text = last.status === 'failed' ? `The last refresh failed (${when}). Showing saved information.`
      : last.status === 'cancelled' ? `The last refresh was cancelled (${when}). Showing saved information.`
      : last.status === 'interrupted' ? `The last refresh was interrupted (${when}). Showing saved information.`
      : last.status === 'rate-limited' ? `Schoology asked for fewer requests (${when}). Showing saved information.`
      : last.status === 'no-courses' ? `No courses could be read (${when}). Showing saved information.`
      : last.status === 'timeout' ? `Checked ${when}; it stopped early and kept what it read.`
      : last.status === 'partial' ? (() => { const p = problems(last); return p.length && p.every((x) => x.kind === 'denied') ? `Checked ${when}. Some pages are not open to your account.` : `Checked ${when}; some pages could not be read.`; })()
      : !['done', 'partial', 'timeout'].includes(last.status) ? `The last refresh did not finish (${when}). Showing saved information.`
      : now - last.at < 3600000 ? `Checked ${when}` : `Showing saved information · last checked ${when}`;
    return { ...base, kind: ['done', 'partial', 'timeout'].includes(last.status) ? 'checked' : 'failed', text, ageMs: now - last.at, stale: now - last.at > 24 * 3600000 };
  }

  // [view, label, icon, shown?]
  const NAV = [
    ['home', 'Home', 'home', () => true], ['courses', 'Courses', 'courses', (f) => f.courseAppearance || f.navigation], ['calendar', 'Calendar', 'calendar', () => true],
    ['assignments', 'Assignments', 'assignments', (f) => f.assignments], ['grades', 'Grades', 'grades', (f) => f.grades], ['search', 'Search', 'search', (f) => f.search],
    ['library', 'Bookmarks', 'bookmark', (f) => f.bookmarks || f.notes], ['settings', 'Settings', 'settings', () => true],
  ];
  const visibleNav = (features) => NAV.filter(([, , , show]) => show(features));
  /** The side bar as the student arranged it: what stands in it, and what waits under More. `feed`: Schoology's own feed is a place too, on Schoology's pages. */
  function navPlan(settings, feed) {
    const all = [...visibleNav(settings.features), ...(feed ? [['activity', 'Activity', 'activity']] : [])], order = root.NexusSettings.placeOrder(settings);
    const mine = order.map((id) => all.find((n) => n[0] === id)).filter(Boolean), away = (n) => settings.nav.hidden.includes(n[0]);
    return { home: all.find((n) => n[0] === 'home'), settings: all.find((n) => n[0] === 'settings'), shown: mine.filter((n) => !away(n)), more: mine.filter(away) };
  }
  /** The courses that stand in the bar as shortcuts. */
  const shortcuts = (ctx) => (!ctx.settings.features.navigation || ctx.settings.nav.courses === 'none' ? [] : ctx.courseViews.filter((c) => !c.hidden && (ctx.settings.nav.courses === 'all' || c.pinned)));

  /**
   * The bar beside Schoology's pages. `o`: { layout, cur, more, onMore, home, go(event, id), href(id), course(c), art, close, foot }.
   * A place under More shows while you are in it, so that the bar always says where you are.
   */
  function rail(k, ctx, o) {
    const { h, ico } = k, plan = navPlan(ctx.settings, true), pins = shortcuts(ctx);
    const item = ([id, label, icon2]) => h('a', { class: 'ritem', 'data-nx-place': id, href: o.href(id), title: label, 'aria-current': id === o.cur ? 'page' : null, on: { click: (e) => o.go(e, id) } }, ico(icon2, 22), h('span', {}, label));
    return h('nav', { class: 'rail' + (o.layout === 'full' ? '' : ' ' + o.layout) + (ctx.settings.nav.tight ? ' tight' : ''), 'aria-label': 'Nexus' }, o.art, o.close,
      h('a', { class: 'logo', href: o.href('home'), 'aria-label': 'Nexus dashboard', on: { click: (e) => o.go(e, 'home') } }, mark(k.doc, 20)), item(plan.home), plan.shown.map(item), plan.more.filter((n) => o.more || n[0] === o.cur).map(item),
      plan.more.length ? h('button', { type: 'button', class: 'ritem morebtn', 'aria-expanded': String(!!o.more), title: o.more ? 'Show less' : plan.more.map((n) => n[1]).join(', '), on: { click: () => o.onMore() } }, ico(o.more ? 'up' : 'more', 22), h('span', {}, o.more ? 'Less' : 'More')) : null,
      pins.length && !o.more ? h('div', { class: 'rpins', role: 'group', 'aria-label': 'Courses' }, pins.map((c) => h('a', { class: 'ritem', href: o.course(c), title: c.name }, k.dot(c.color), h('span', {}, c.name)))) : null,
      h('div', { class: 'grow' }), o.foot);
  }

  /** Whether small movements are off: the system asks for less motion, the theme does, or the artwork is paused. */
  const still = (el) => { const w = el.ownerDocument.defaultView, S = root.NexusStage; return !el.animate || !w || (w.matchMedia && w.matchMedia('(prefers-reduced-motion: reduce)').matches) || !!el.closest('[data-nx-motion=reduced]') || !!(S && S.playing() === 'off'); };
  /**
   * What is chosen slides to its new place, in the side bar and in every row of choices. Screens are drawn anew each time, so the place is remembered
   * here, and a drawing in the middle of it carries on where the last one was. The new choice works from the first moment; only its background travels.
   */
  function glider() {
    const last = new Map(), TIME = 220;
    return (host) => {
      if (!host.isConnected) return; const seen = new Set(), now = Date.now(), stay = still(host), todo = [];
      for (const row of host.querySelectorAll('.side,.rail,.tabs,.views,.seg,.todotabs')) {
        if (row.closest('.mk')) continue; const on = row.querySelector('[aria-current=page],[aria-selected=true],[aria-pressed=true]'), key = row.className + '|' + (row.getAttribute('aria-label') || ''); if (!on || seen.has(key)) continue;
        seen.add(key); const a = row.getBoundingClientRect(), b = on.getBoundingClientRect(); todo.push([row, on, key, { x: b.left - a.left + row.scrollLeft - row.clientLeft, y: b.top - a.top + row.scrollTop - row.clientTop, w: b.width, h: b.height, id: on.title || on.textContent }]);
      }
      for (const [row, on, key, to] of todo) {
        const was = last.get(key); let from = null, at = 0;
        if (was && was.id !== to.id) { from = was; at = now; } else if (was && was.from && now - was.at < TIME) { from = was.from; at = was.at; }
        last.set(key, { ...to, from, at }); if (!from || stay || !to.w || !from.w) continue;
        const look = on.ownerDocument.defaultView.getComputedStyle(on), bar = on.ownerDocument.createElement('i'), t = { duration: TIME, delay: at - now, easing: 'cubic-bezier(.3,.9,.3,1)' };
        if (/^(transparent|rgba\(.*, 0\))$/.test(look.backgroundColor)) continue;
        bar.className = 'glide'; bar.setAttribute('aria-hidden', 'true'); Object.assign(bar.style, { left: to.x + 'px', top: to.y + 'px', width: to.w + 'px', height: to.h + 'px', background: look.backgroundColor, borderRadius: look.borderRadius, boxShadow: look.boxShadow });
        row.append(bar); on.animate([{ backgroundColor: 'transparent', boxShadow: 'none' }, { backgroundColor: 'transparent', boxShadow: 'none' }], { duration: Math.max(0, TIME - (now - at)) });
        bar.animate([{ transform: `translate(${from.x - to.x}px,${from.y - to.y}px)`, width: from.w + 'px', height: from.h + 'px' }, { transform: 'none', width: to.w + 'px', height: to.h + 'px' }], t).finished.then(() => bar.remove(), () => bar.remove());
      }
      for (const key of last.keys()) if (!seen.has(key)) last.delete(key);
    };
  }
  /** A number that has just changed rolls in, from below when it went up. The text is right from the first moment. */
  function roll(el, up) { if (el && !still(el)) el.animate([{ opacity: 0.25, transform: `translateY(${up ? 9 : -9}px)` }, { opacity: 1, transform: 'none' }], { duration: 190, easing: 'cubic-bezier(.2,.8,.2,1)' }); }

  root.NexusKit = { still, glider, roll, NAV, visibleNav, navPlan, shortcuts, rail, syncState, problems, icon, mark, ICONS, parseHash, formatHash, VIEW_NAMES, shrinkImage, make, dueLabel, dueShort, ago, pct };
})(globalThis);
