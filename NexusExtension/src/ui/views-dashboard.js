// The dashboard: courses first (large cards with covers), a compact To Do beside them, and honest refresh status.
(function (root) {
  'use strict';
  const { make, dueShort: dueLabel, formatHash } = root.NexusKit;
  const A = root.NexusAssignments, U = root.NexusUtil;

  const hrefFor = (ctx, view, params) => `${ctx.origin || ''}/home${formatHash(view, params)}`;
  const courseUrl = (ctx, id, tab) => (ctx.origin ? `${ctx.origin}/course/${id}/${tab}` : '');
  const COVER_COLORS = ['#4338ca', '#0e7490', '#15803d', '#b45309', '#be123c', '#7c3aed', '#0369a1', '#a16207', '#9d174d', '#047857', '#475569', '#c2410c'];

  // ---------- refresh status
  function elapsed(since) { const s = Math.max(0, Math.round((Date.now() - since) / 1000)); return s < 60 ? `${s}s` : `${Math.floor(s / 60)}m ${s % 60}s`; }

  /** What is happening, whether what is shown is saved information, and how the last check ended. No made-up percentages. */
  function status(ctx, k, opts = {}) {
    const { h, btn, badge, ico } = k;
    const st = root.NexusKit.syncState(ctx);
    const busy = st.kind === 'refreshing' || st.kind === 'stalled';
    const parts = [];
    if (busy) {
      parts.push(h('div', { class: 'progressbar', 'aria-hidden': 'true' }, h('span')));
      parts.push(h('span', { class: 'small' }, st.text));
      if (!opts.compact) parts.push(h('span', { class: 'small muted' }, `${elapsed(Date.now() - st.elapsedMs)} · ${st.detail} · you can keep using Nexus`));
      if (st.kind === 'stalled') parts.push(btn('Try again', () => ctx.act.retryRefresh(), { kind: 'quiet', title: 'Stops this attempt and starts a new one' }));
      parts.push(btn('Cancel', () => ctx.act.cancelRefresh(), { kind: 'quiet' }));
    } else {
      parts.push(h('span', { class: 'small muted' }, st.kind === 'indexing' ? `${st.text} · ready to use` : st.text));
      if (st.stale) parts.push(badge('may be out of date', 'warn'));
      if (st.kind === 'login') { parts.push(badge('sign in to Schoology', 'warn')); if (ctx.origin) parts.push(k.link('Open Schoology to sign in', ctx.origin + '/home', { same: false })); }
      if (!opts.compact) {
        parts.push(btn(ico('refresh', 16), () => ctx.act.refresh('quick'), { disabled: !ctx.origin, aria: 'Refresh recent work', title: 'Checks Schoology for recent work (not a full scan)' }));
        if (!opts.quiet) {
        if (st.index) parts.push(h('span', { class: 'small muted' }, st.index));
        if (st.indexStatus === 'running' || st.indexStatus === 'pending') parts.push(btn('Pause', () => ctx.act.index('pause'), { kind: 'quiet' }));
        else if (st.indexStatus === 'paused') parts.push(btn('Resume', () => ctx.act.index('resume'), { kind: 'quiet' }));
        else if (st.indexStatus === 'done' && ctx.index && ctx.index.evicted) parts.push(btn('Read older materials again', () => ctx.act.index('restart'), { kind: 'quiet', title: 'Some older items were removed to save space. This reads the older folders once more.' }));
        else if (!st.indexStatus && ctx.courseViews.length) parts.push(btn('Search older materials', () => ctx.act.index('resume'), { kind: 'quiet', title: 'Reads older folders in the background, a little at a time' }));
        }
        if (!opts.quiet && ctx.env === 'app') parts.push(h('details', { class: 'small' }, h('summary', {}, 'More'), btn('Full scan of all courses', async () => { if (await ctx.act.confirm('A full scan reads every course and folder, so it can take a long time. You can keep using Nexus meanwhile and cancel at any time. Continue?')) ctx.act.refresh('full'); }, { disabled: !ctx.origin })));
      }
    }
    const missed = !busy && !opts.compact ? root.NexusKit.problems(ctx.lastSync) : [];
    if (missed.length) parts.push(h('details', { class: 'small missed', open: !!ctx.ui.missedOpen, on: { toggle: (e) => { ctx.ui.missedOpen = e.target.open; } } }, h('summary', {}, 'What was missed'),
      h('ul', {}, missed.map((m) => h('li', {}, m.text)))));
    return h('div', { class: 'status', role: 'status', 'aria-live': 'polite', 'data-nx-status': 'dashboard' }, parts);
  }

  // ---------- course cards
  function nextDue(ctx, id) {
    const list = ctx.rows.filter((r) => r.courseId === id && r.state === 'upcoming').sort(A.SORTS.due);
    return { next: list[0], week: list.filter((r) => r.instant < ctx.now + 7 * 86400000).length, past: ctx.rows.filter((r) => r.courseId === id && r.pastDue).length };
  }

  // The cover height: this course's own choice, else the dashboard-wide one. Pictures are only sized by the browser, never re-encoded.
  const coverHeight = (ctx, c) => (Number.isFinite(c.coverHeight) ? c.coverHeight : (ctx.settings.dashboard && ctx.settings.dashboard.coverHeight) || 132);
  const PATTERNS = (() => {
    const line = 'fill="none" stroke="#fff" stroke-opacity=".3" stroke-width="1.5"';
    const svg = (body) => 'url("data:image/svg+xml,' + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 200" preserveAspectRatio="xMidYMid slice">' + body + '</svg>') + '")';
    const n = (count, f) => [...Array(count).keys()].map(f).join('');
    return [
      svg(n(9, (i) => `<ellipse cx="300" cy="70" rx="${14 + i * 22}" ry="${10 + i * 16}" transform="rotate(${i * 9} 300 70)" ${line}/>`)),
      svg(n(11, (i) => `<path d="M32 ${24 + i * 16}h${130 + ((i * 7) % 5) * 34}" ${line}/>`)),
      svg(n(12, (i) => `<path d="M0 ${170 - i * 14}Q200 ${170 - i * 14 - 110 + i * 15} 400 ${80 - i * 5}" ${line}/>`)),
      svg(n(7, (i) => `<path d="M${24 + i * 54} 150V74a20 20 0 0 1 40 0v76" ${line}/>`)),
      svg(n(8, (i) => `<path d="M0 ${28 + i * 22}q50 -26 100 0t100 0t100 0t100 0" ${line}/>`)),
      svg(n(6, (i) => n(4, (j) => `<circle cx="${40 + i * 66}" cy="${30 + j * 48}" r="${5 + ((i + j) % 4) * 6}" fill="#fff" fill-opacity="${0.1 + ((i * j) % 3) * 0.07}"/>`))),
    ];
  })();
  const patternFor = (id) => PATTERNS[[...String(id)].reduce((a, ch) => (a * 31 + ch.charCodeAt(0)) >>> 0, 0) % PATTERNS.length];
    // A course without a picture of yours gets one of the packaged pixel-art scenes: shown still, moving while you point
  // at the card. Each course keeps the same scene. Nothing is stored; choose your own, or "Color lines", to change it.
  const ART = ['aurora', 'koi-pond', 'sunset-bridge', 'snow-fox', 'study-desk', 'ringed-planet', 'cherry-blossom', 'whale', 'lake-mirror', 'school-bus', 'autumn-path', 'balloons', 'ramen', 'campfire', 'globe-desk', 'jellyfish', 'rooftops', 'windmill'];
  /**
   * The scene of every course: the remembered one, or for a course seen for the first time, one no other course has.
   * The very first time, scenes follow the order of the course ids, which is what 1.3.8 showed before it remembered them.
   */
  function artPlan(ctx) {
    const saved = ctx.data.art || {}, ids = ctx.courseViews.map((x) => x.id).slice().sort();
    const first = !Object.keys(saved).length, used = new Set(Object.values(saved)), plan = {};
    ids.forEach((id, i) => {
      if (saved[id]) { plan[id] = saved[id]; return; }
      const name = (!first && ART.find((n) => !used.has(n))) || ART[i % ART.length];
      plan[id] = name; used.add(name);
    });
    return plan;
  }
  /** What courses without a picture of their own wear in this world. Worked out, never stored, so a change of world changes it and a chosen cover is never touched. */
  function wardrobe(ctx) {
    const now = root.NexusViewsStudio ? root.NexusViewsStudio.current(ctx) : root.NexusThemes.resolve(ctx.settings, ctx.prefersDark);
    const taken = ctx.courseViews.map((v) => v.coverRef || '').filter((r) => /^lib:(art|live|own)-/.test(r)).map((r) => r.slice(4)), key = [now.id, now.covers, taken.join(), ctx.courseViews.map((v) => v.id).join()].join('|');
    if (!ctx.ui || ctx.ui.wardrobeKey !== key) { const w = root.NexusWorlds.wear(now, ctx.courseViews.map((v) => v.id), taken); if (!ctx.ui) return w; ctx.ui.wardrobeKey = key; ctx.ui.wardrobe = w; }
    return ctx.ui.wardrobe;
  }
  function artFor(ctx, c) {
    if (c.cover || ctx.settings.dashboard.defaultArt === 'lines') return '';
    return wardrobe(ctx)[c.id] || '';
  }
  function coverStyle(ctx, c) {
    const art = artFor(ctx, c), live = root.NexusPicture.isLive(art);
    return { 'background-color': c.color, '--nx-course': c.color, '--nx-cover-h': coverHeight(ctx, c) + 'px',
      ...(c.cover || live ? {} : { 'background-image': art ? `url("${root.NexusMedia.url(art, false)}")` : patternFor(c.id), ...((root.NexusMedia.art(art) || {}).own ? { 'background-position': '50% ' + root.NexusMedia.art(art).y + '%' } : {}) }) };
  }

  /** The next few unfinished tasks of one course, and the ones marked done here. One completion store serves every screen. */
  function cardTasks(ctx, k, c) {
    const { h } = k;
    const mine = ctx.rows.filter((r) => r.courseId === c.id && !r.pastDue);
    const open = mine.filter((r) => r.state === 'upcoming').sort((a, b) => b.priority - a.priority || A.SORTS.due(a, b)).slice(0, 2);
    const done = mine.filter((r) => r.completedLocal).sort(A.SORTS.due).slice(0, 8);
    const set = (r, v) => root.NexusViewsToday.finish(ctx, [r], v);
    const line = (r, isDone) => h('li', { class: isDone ? 'done' : '' },
      h('input', { type: 'checkbox', checked: isDone, 'aria-label': (isDone ? 'Mark not done: ' : 'Mark done: ') + r.title, title: 'Your own mark. This does not submit anything to Schoology.', on: { change: (e) => set(r, e.target.checked) } }), r.priority ? h('span', { class: 'starred', title: 'Prioritized' }, k.ico('star', 13)) : null,
      h('span', { class: 't' }, r.url ? h('a', { href: r.url, title: r.title }, r.title) : r.title), h('span', { class: 'when' }, root.NexusViewsToday.whenText(ctx, r).replace(/^\w+, (?=\w{3} \d)/, '')));
    return h('div', { class: 'stack', style: { gap: '4px' } },
      open.length ? h('ul', { class: 'ctasks', 'aria-label': 'Next up in ' + c.name }, open.map((r) => line(r, false))) : h('p', { class: 'next' }, h('span', { class: 'muted' }, 'Nothing due soon')),
      done.length ? h('details', { class: 'cdone' }, h('summary', {}, `Marked done (${done.length})`), h('ul', { class: 'ctasks' }, done.map((r) => line(r, true)))) : null);
  }
  /** What a card says about its work. The To do list has everything, so a card names only the next thing unless the student asked for the list. */
  function cardLine(ctx, k, c, nd) {
    const how = ctx.settings.dashboard.cardDetail;
    if (how === 'tasks') return cardTasks(ctx, k, c);
    if (how === 'none') return null;
    const r = nd.next; if (!r) return k.h('p', { class: 'next small clear' }, k.ico('check', 14), 'All clear');
    return k.h('p', { class: 'next small', style: { '--c': c.color } }, k.h('input', { type: 'checkbox', class: 'tick', checked: false, 'aria-label': `Mark "${r.title}" done`, title: 'Mark done, only in Nexus. This does not submit it.', on: { change: (e) => root.NexusViewsToday.finish(ctx, [r], e.target.checked, e.target) } }), r.url ? k.h('a', { href: r.url, title: r.title }, r.title) : k.h('span', { class: 't' }, r.title), k.h('span', { class: 'muted' }, root.NexusViewsToday.whenText(ctx, r).replace(/^\w+, (?=\w{3} \d)/, '')));
  }
  const editCover = (ctx, c, file) => root.NexusViewsCover.open(ctx, c, file);

  function cardMenu(ctx, k, c, ids) {
    const { h, btn, field } = k;
    const set = (patch) => ctx.act.op('setCourse', { id: c.id, patch });
    const move = (d) => { const o = [...ids]; const i = o.indexOf(c.id); const j = i + d; if (j < 0 || j >= o.length) return; [o[i], o[j]] = [o[j], o[i]]; ctx.act.op('reorderCourses', { ids: o }); };
    const msg = h('p', { class: 'small', role: 'status' });
    return h('div', { class: 'stack cardmenu', style: { padding: '12px 14px', 'border-top': '1px solid var(--nx-border)' } },
      ctx.settings.dashboard.form === 'list' ? h('div', { class: 'row' }, courseUrl(ctx, c.id, 'materials') ? h('a', { href: courseUrl(ctx, c.id, 'materials') }, 'Materials') : null, h('a', { href: hrefFor(ctx, 'assignments', { courseId: c.id, view: 'all' }) }, 'Work'), h('a', { href: hrefFor(ctx, 'grades', { courseId: c.id }) }, 'Grades')) : null,
      h('div', { class: 'swatches', role: 'group', 'aria-label': 'Color' }, COVER_COLORS.map((col) => h('button', { type: 'button', class: 'swatch-btn', style: { background: col }, 'aria-label': 'Color ' + col, 'aria-pressed': String(c.color === col), on: { click: () => set({ color: col }) } })),
        root.NexusColorPicker.field(k, { value: COVER_COLORS.includes(c.color) ? '' : c.color, fallback: c.color, label: 'Custom color for ' + c.name, presets: COVER_COLORS, recent: (ctx.settings.courseColors || {}).recent || [],
          onApply: (hex) => set({ color: hex }), onReset: () => set({ color: '' }), onRemember: (list) => ctx.act.settings({ courseColors: { recent: list } }) })),
      h('div', { class: 'row' }, field('Name (only here)', h('input', { type: 'text', value: c.nickname, maxlength: 60, placeholder: c.original, on: { change: (e) => set({ nickname: e.target.value.trim() }) } })),
        field('Icon', h('input', { type: 'text', value: c.icon, maxlength: 2, size: 3, placeholder: '📘', on: { change: (e) => set({ icon: e.target.value.trim() }) } }))),
      h('div', { class: 'row' }, btn(c.cover ? 'Edit cover…' : 'Add a cover…', () => editCover(ctx, c), { title: 'Choose a picture or GIF, paste a link, adjust it and see a preview' })),
      h('div', { class: 'row' }, field('Cover height (this course)', h('input', { type: 'range', min: 60, max: 320, step: 4, value: coverHeight(ctx, c), 'aria-label': 'Cover height for ' + c.name, on: { change: (e) => set({ coverHeight: Number(e.target.value) }) } })),
        btn('Use the dashboard height', () => set({ coverHeight: null }), { disabled: !Number.isFinite(c.coverHeight), title: 'Remove this course’s own height' })),
      h('div', { class: 'row' }, btn(c.pinned ? 'Unpin' : 'Pin to top', () => set({ pinned: !c.pinned })), btn('Hide', () => set({ hidden: true }), { title: 'Hides it here only. You can restore it below the courses.' }),
        btn('Earlier', () => move(-1)), btn('Later', () => move(1)), btn('All cards…', () => { ctx.ui.cardMenu = null; root.NexusViewsMake.open(ctx, 'layout', 'courses'); }, { title: 'What every card shows, and its size and shape' }), btn('Done', () => { ctx.ui.cardMenu = null; ctx.act.rerender(); })), msg);
  }

  /** `manage` draws the card for the Courses screen: what the course is, not its task list. */
  function courseCard(ctx, k, c, ids, manage) {
    const { h, ico, badge } = k;
    const nd = nextDue(ctx, c.id);
    const open = ctx.ui.cardMenu === c.id;
    const mats = courseUrl(ctx, c.id, 'materials');
    const grade = ctx.settings.features.grades && ctx.settings.grades.cards && !ctx.restricted ? root.NexusViewsGrades.brief(ctx, c.id) : null;
    const wears = artFor(ctx, c), living = root.NexusPicture.isLive(wears), art = living ? '' : wears, pictured = !!(c.cover || wears);      // the icon never sits on a picture
    const always = ctx.settings.images.animate !== 'hover';
    const play = (on) => {
      if (root.NexusStage) root.NexusStage.point(card, on);      // a cover that is drawn as it moves
      const own = card.querySelector('.cimg'); if (own && own.__play) own.__play(on);
      if (!art || !root.NexusViewsCover.animationOn(ctx.settings, ctx.doc.defaultView)) return;
      const cover = card.querySelector('.cover');
      const film = root.NexusMedia.art(art), show = (go) => { cover.style.backgroundImage = `url("${root.NexusMedia.card(art, go)}")`; };
      if (cover && film && !film.pixel) root.NexusPicture.seat(cover, on, show); else if (cover) show(on);
    };
    const pill = grade && grade.text !== '—' ? h('a', { class: 'gradepill' + (grade.derived ? ' derived' : '') + (grade.covered ? ' covered' : ''), href: hrefFor(ctx, 'grades', { courseId: c.id }), title: grade.title || 'Grade' }, grade.text) : null, listed = !manage && ctx.settings.dashboard.form === 'list';
    const card = h('article', { class: 'ccard', draggable: 'true', style: { '--ink': root.NexusViewsToday.inkOf(ctx, c.color) }, 'data-course': c.id, 'aria-label': c.name,
      on: {
        // A finger does not point: iOS takes a touch that changes the page for pointing, and the press is lost.
        pointerenter: (e) => { if (e.pointerType !== 'touch' && !always) play(true); }, pointerleave: (e) => { if (e.pointerType !== 'touch' && !always) play(false); },
        pointerdown: (e) => { card.__down = e.target; },
        dragstart: (e) => { const t = card.__down; if (t && t.closest && t.closest('input,select,textarea,button,a,label,[role=slider],.cardmenu,.cpop')) { e.preventDefault(); return; } ctx.ui.dragging = c.id; card.classList.add('dragging'); try { e.dataTransfer.setData('text/plain', c.id); e.dataTransfer.effectAllowed = 'move'; } catch (_) { /* synthetic event */ } },
        dragend: () => { ctx.ui.dragging = null; card.classList.remove('dragging'); },
        dragover: (e) => { const hasFile = e.dataTransfer && Array.from(e.dataTransfer.types || []).includes('Files'); if (hasFile || (ctx.ui.dragging && ctx.ui.dragging !== c.id)) { e.preventDefault(); card.classList.add('drop'); } },
        dragleave: () => card.classList.remove('drop'),
        drop: (e) => {
          e.preventDefault(); card.classList.remove('drop');
          const pic = e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0];
          if (pic && !ctx.ui.dragging) { editCover(ctx, c, pic); return; }
          const from = ctx.ui.dragging; ctx.ui.dragging = null;
          if (!from || from === c.id) return;
          const o = ids.filter((x) => x !== from); o.splice(o.indexOf(c.id), 0, from);
          ctx.act.op('reorderCourses', { ids: o });
        },
      } },
      h('div', { class: 'cover' + (c.cover ? ' img' : wears ? ' art' + ((root.NexusMedia.art(art) || {}).pixel ? ' px' : '') : ''), style: coverStyle(ctx, c), title: root.NexusViewsCover.note(c) || null },
        living ? h('div', { class: 'cimg', 'aria-hidden': 'true' }, root.NexusPicture.living(ctx, wears)) : root.NexusViewsCover.art(ctx, c, { card: true }),
        c.pinned || (pill && !listed) ? h('div', { class: 'cchips' }, listed ? null : pill, c.pinned ? h('span', { class: 'pinned' }, 'Pinned') : null) : null,
        h('button', { type: 'button', class: 'menubtn photobtn', title: 'Edit the cover picture', 'aria-label': 'Edit cover for ' + c.name, on: { click: () => editCover(ctx, c) } }, ico('camera', 18)),
        h('button', { type: 'button', class: 'menubtn', 'aria-label': 'Customize ' + c.name, 'aria-expanded': String(open), on: { click: () => { ctx.ui.cardMenu = open ? null : c.id; ctx.act.rerender(); } } }, ico('more', 18)),
        c.icon && !pictured ? h('span', { class: 'glyph', 'aria-hidden': 'true' }, c.icon) : null),
      h('div', { class: 'cbody' },
        h('div', { class: 'ctitle' }, h('h3', {}, c.icon && pictured ? h('span', { class: 'cicon', 'aria-hidden': 'true' }, c.icon) : null, mats ? h('a', { href: mats, title: c.name }, c.name) : c.name),
          listed ? pill : null),
        c.nickname ? h('p', { class: 'small muted' }, 'Schoology: ' + c.original) : (c.section && ctx.settings.dashboard.showCodes ? h('p', { class: 'small muted' }, c.section) : null),
        manage ? h('p', { class: 'next small muted' }, nd.next ? `${nd.next.title} · ${dueLabel(nd.next.due)}` : 'Nothing due') : cardLine(ctx, k, c, nd),
        nd.past ? h('div', { class: 'row' }, nd.past ? badge(`${nd.past} past due`, 'bad') : null) : null),
      open ? cardMenu(ctx, k, c, ids) : null,
      h('div', { class: 'cactions' },
        mats ? h('a', { href: mats, title: 'Course materials' }, ico('materials', 16), h('span', {}, 'Materials')) : null,
        h('a', { href: hrefFor(ctx, 'assignments', { courseId: c.id, view: 'all' }), title: 'Assignments in this course' }, ico('assignments', 16), h('span', {}, 'Work'), nd.week ? h('b', { class: 'num', title: `${nd.week} due this week` }, String(nd.week)) : null),
        h('a', { href: hrefFor(ctx, 'grades', { courseId: c.id }), title: 'Grades for this course' }, ico('grades', 16), h('span', {}, 'Grades'))));
    if (art && always) root.NexusViewsCover.watch(ctx.doc, card.querySelector('.cover'), play);
    return card;
  }

  // ---------- GPA (off unless chosen): the same numbers as Grades > GPA
  function gpaPanel(ctx, k) {
    const { h, btn } = k;
    if (!ctx.settings.features.grades || ctx.restricted) return null;
    const { cfg, calc } = root.NexusViewsGrades.gpaSummary(ctx, ctx.courseViews.filter((c) => !c.hidden));
    const value = (n) => (n === null ? '—' : ctx.settings.grades.hidden ? '•••' : n.toFixed(2));
    const unlinked = (ctx.report && ctx.report.unmatched.length) || 0;
    const figure = (label, n) => h('div', {}, h('div', { class: 'big' }, value(n)), h('div', { class: 'small muted' }, label));
    return h('aside', { class: 'panel gpapanel', 'aria-label': 'GPA' },
      h('div', { class: 'sechead' }, h('h2', {}, 'GPA'), h('span', { class: 'acts' }, btn('Details', () => ctx.act.go('grades', { tab: 'gpa' }), { kind: 'quiet', aria: 'Open the GPA calculator' }), root.NexusViewsParts.menu(ctx, k, 'gpa'))),
      h('div', { class: 'row' }, figure(cfg.weighted ? 'Unweighted' : 'Calculated by Nexus', calc.unweighted), cfg.weighted ? figure('Weighted', calc.weighted) : null),
      h('p', { class: 'small muted' }, calc.unweighted === null ? 'No course has a grade to count yet.'
        : `${cfg.period || 'All courses'} · ${calc.counted} of ${calc.eligible} courses counted${cfg.weighted ? ' · calculated by Nexus' : ''}`),
      calc.incomplete || unlinked ? h('p', { class: 'small notice' }, [calc.incomplete ? 'Incomplete: some courses have no grade Nexus can count.' : '', unlinked ? `${unlinked} grade report entr${unlinked === 1 ? 'y is' : 'ies are'} not linked to a course.` : ''].filter(Boolean).join(' ')) : null);
  }

  // ---------- the home screen
  const hiddenList = (ctx, k, hidden) => (hidden.length ? k.h('details', { class: 'hiddenlist' }, k.h('summary', {}, `Hidden courses (${hidden.length})`), k.h('ul', { class: 'list' }, hidden.map((c) => k.h('li', {}, k.h('div', { class: 'grow' }, c.name), k.btn('Restore', () => ctx.act.op('setCourse', { id: c.id, patch: { hidden: false } })))))) : null);

  /** The GPA as a card among the courses: one number on rings in the courses' own colors. */
  function gpaCard(ctx, k) {
    const { h } = k, list = ctx.courseViews.filter((c) => !c.hidden);
    if (!ctx.settings.dashboard.gpaCard || !ctx.settings.features.grades || ctx.restricted || !list.length) return null;
    const { cfg, calc } = root.NexusViewsGrades.gpaSummary(ctx, list), say = (n) => (ctx.settings.grades.hidden ? '•••' : n === null ? '—' : n.toFixed(2)), main = say(cfg.weighted ? calc.weighted : calc.unweighted);
    const small = ctx.settings.dashboard.form === 'list', step = 35 / list.length, rings = list.map((c, i) => `${c.color} ${(9 + i * step).toFixed(1)}% ${(9 + (i + 0.72) * step).toFixed(1)}%, transparent ${(9 + (i + 0.72) * step).toFixed(1)}% ${(9 + (i + 1) * step).toFixed(1)}%`).join(',');
    return h('article', { class: 'ccard gpacard', 'aria-label': 'GPA ' + main, title: `Calculated by Nexus from ${calc.counted} of ${calc.eligible} courses. Not an official GPA.` },
      h('a', { class: 'cover', href: hrefFor(ctx, 'grades', { tab: 'gpa' }), 'aria-label': 'GPA ' + main + '. Open the GPA calculator', style: { '--nx-cover-h': ctx.settings.dashboard.coverHeight + 'px', '--gpa': `radial-gradient(circle at 100% 100%, transparent 9%, ${rings}, transparent 45%)` } }, small ? null : [h('span', { class: 'gpaname' }, 'GPA'), h('b', { class: 'gpanum' }, main), h('span', { class: 'gpafoot' }, cfg.weighted ? h('span', {}, `${say(calc.unweighted)} unweighted`) : null, h('span', {}, calc.counted ? `${calc.counted} of ${calc.eligible} classes` : 'No grades yet'))]),
      small ? h('div', { class: 'cbody' }, h('div', { class: 'ctitle' }, h('h3', {}, 'GPA'), h('span', { class: 'gradepill' }, main))) : null);
  }

  function courseGrid(ctx, k, manage) {
    const visible = ctx.courseViews.filter((c) => !c.hidden);
    const ids = visible.map((c) => c.id);
    const own = manage ? null : gpaCard(ctx, k), cell = (x) => k.h('div', { role: 'listitem', style: { display: 'contents' } }, x), cards = visible.map((c) => cell(courseCard(ctx, k, c, ids, manage)));
    if (own) cards[ctx.settings.dashboard.gpaCard === 'first' ? 'unshift' : 'push'](cell(own));
    return visible.length ? k.h('div', { class: 'cgrid', role: 'list' }, cards)
      : ctx.restricted ? null : k.empty(ctx.courses.length ? 'All courses are hidden. Restore them below.' : 'Your courses appear here after the first refresh. Open your Schoology home page, then press refresh.');
  }

  const dashboard = (ctx) => root.NexusViewsToday.today(ctx);

  root.NexusViewsDashboard = { gpaPanel, artPlan, artFor, dashboard, status, courseCard, courseGrid, hiddenList, hrefFor, courseUrl, COVER_COLORS };
})(globalThis);
