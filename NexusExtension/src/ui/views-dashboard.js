// The dashboard: courses first (large cards with covers), a compact To Do beside them, and honest refresh status.
(function (root) {
  'use strict';
  const { make, dueLabel, ago, formatHash } = root.NexusKit;
  const A = root.NexusAssignments, U = root.NexusUtil;

  const hrefFor = (ctx, view, params) => `${ctx.origin || ''}/home${formatHash(view, params)}`;
  const courseUrl = (ctx, id, tab) => (ctx.origin ? `${ctx.origin}/course/${id}/${tab}` : '');
  const COVER_COLORS = ['#4338ca', '#0e7490', '#15803d', '#b45309', '#be123c', '#7c3aed', '#0369a1', '#a16207', '#9d174d', '#047857', '#475569', '#c2410c'];

  // ---------- refresh status
  function elapsed(since) { const s = Math.max(0, Math.round((Date.now() - since) / 1000)); return s < 60 ? `${s}s` : `${Math.floor(s / 60)}m ${s % 60}s`; }

  /** One honest sentence from what the scanner actually reported. */
  function progressText(p) {
    const part = [];
    if (p.course) part.push(p.phase === 'details' ? `Reading ${p.course}` : `Scanning ${p.course}`);
    else part.push(p.phase === 'courses' ? 'Finding your courses' : 'Working');
    if (p.courses) part.push(`${p.courses} course${p.courses === 1 ? '' : 's'} done`);
    if (p.found) part.push(`${p.found} assignment${p.found === 1 ? '' : 's'} found`);
    if (p.requests) part.push(`${p.requests} requests`);
    return part.join(' · ');
  }

  /** What is happening, what was found, whether what is shown is cached, and how it ended. No made-up percentages. */
  function status(ctx, k, opts = {}) {
    const { h, btn, badge, ico } = k;
    const running = !!(ctx.sync && ctx.sync.running);
    const last = ctx.lastSync;
    const age = last ? Date.now() - last.at : null;
    if (running) {
      const p = ctx.sync.progress || {};
      return h('div', { class: 'status', role: 'status', 'aria-live': 'polite' },
        h('div', { class: 'progressbar', 'aria-hidden': 'true' }, h('span')),
        h('span', { class: 'small' }, progressText(p)),
        h('span', { class: 'small muted' }, `${ctx.sync.mode === 'full' ? 'Full scan' : 'Refresh'} · ${elapsed(ctx.sync.startedAt || Date.now())} · showing saved information meanwhile`),
        btn('Cancel', () => ctx.act.cancelRefresh(), { kind: 'quiet' }));
    }
    const result = last ? (last.status === 'done' ? 'Up to date' : last.status === 'partial' ? 'Finished with gaps' : last.status === 'cancelled' ? 'Cancelled' : last.status === 'login' ? 'Sign in to Schoology' : last.status === 'rate-limited' ? 'Schoology asked for fewer requests' : last.status === 'interrupted' ? 'Interrupted' : 'Failed') : '';
    return h('div', { class: 'status', role: 'status' },
      last ? h('span', { class: 'small muted' }, `${result} · last refreshed ${ago(last.at)} · ${ctx.rows.length} assignments saved`) : h('span', { class: 'small muted' }, 'Nothing collected yet. Open Schoology, then refresh.'),
      age !== null && age > 86400000 ? badge('may be out of date', 'warn') : null,
      last && last.status === 'partial' ? badge('some pages could not be read', 'warn') : null,
      ctx.needsLogin ? badge('sign in to Schoology to refresh', 'warn') : null,
      opts.compact ? null : btn(ico('refresh', 16), () => ctx.act.refresh('quick'), { disabled: !ctx.origin, aria: 'Refresh recent work', title: 'Quick refresh: recent work only' }),
      opts.compact || ctx.env !== 'app' ? null : h('details', { class: 'small' }, h('summary', {}, 'More'), btn('Full scan of all courses', () => { if (ctx.act.confirm('A full scan reads every course and folder. It can take several minutes. Continue?')) ctx.act.refresh('full'); }, { disabled: !ctx.origin })));
  }

  // ---------- course cards
  function nextDue(ctx, id) {
    const list = ctx.rows.filter((r) => r.courseId === id && r.deadline === 'future' && !r.completedLocal && !A.isSubmitted(r)).sort(A.SORTS.due);
    return { next: list[0], week: list.filter((r) => r.instant < ctx.now + 7 * 86400000).length, past: ctx.rows.filter((r) => r.courseId === id && r.pastDue).length };
  }

  function coverStyle(c) {
    const style = { 'background-color': c.color };
    if (c.cover && /^data:image\/(png|jpeg|webp|gif);base64,/.test(c.cover)) style['background-image'] = `url("${c.cover}")`;
    return style;
  }

  // Reads a chosen or dropped picture, shrinks it and saves it as the course cover.
  async function takePhoto(ctx, c, file, say) {
    try { await ctx.act.op('setCourse', { id: c.id, patch: { cover: await root.NexusKit.shrinkImage(ctx.doc, file, 640, 150000) } }); }
    catch (err) { if (say) say.textContent = err.message; else ctx.ui.photoError = { id: c.id, text: err.message }, ctx.ui.cardMenu = c.id, ctx.act.rerender(); }
  }
  function photoPicker(ctx, k, c, say) {
    return k.h('input', { type: 'file', accept: 'image/png,image/jpeg,image/webp,image/gif', style: { display: 'none' }, 'aria-label': 'Photo for ' + c.name, on: { change: (e) => { const f = e.target.files[0]; if (f) takePhoto(ctx, c, f, say); e.target.value = ''; } } });
  }

  function cardMenu(ctx, k, c, ids) {
    const { h, btn, field } = k;
    const set = (patch) => ctx.act.op('setCourse', { id: c.id, patch });
    const move = (d) => { const o = [...ids]; const i = o.indexOf(c.id); const j = i + d; if (j < 0 || j >= o.length) return; [o[i], o[j]] = [o[j], o[i]]; ctx.act.op('reorderCourses', { ids: o }); };
    const msg = h('p', { class: 'small', role: 'status' }, ctx.ui.photoError && ctx.ui.photoError.id === c.id ? ctx.ui.photoError.text : '');
    ctx.ui.photoError = null;
    return h('div', { class: 'stack', style: { padding: '12px 14px', 'border-top': '1px solid var(--nx-border)' } },
      h('div', { class: 'swatches', role: 'group', 'aria-label': 'Colour' }, COVER_COLORS.map((col) => h('button', { type: 'button', class: 'swatch-btn', style: { background: col }, 'aria-label': 'Colour ' + col, 'aria-pressed': String(c.color === col), on: { click: () => set({ color: col }) } }))),
      h('div', { class: 'row' }, field('Name (only here)', h('input', { type: 'text', value: c.nickname, maxlength: 60, placeholder: c.original, on: { change: (e) => set({ nickname: e.target.value.trim() }) } })),
        field('Icon', h('input', { type: 'text', value: c.icon, maxlength: 2, size: 3, placeholder: '📘', on: { change: (e) => set({ icon: e.target.value.trim() }) } }))),
      h('input', { type: 'text', class: 'pastebox', placeholder: 'Paste a picture or GIF here (Ctrl/⌘ V)', 'aria-label': 'Paste a picture for ' + c.name, on: {
        paste: (e) => {
          const cd = e.clipboardData; const f = cd && Array.from(cd.files || []).find((x) => /^image\//.test(x.type));
          e.preventDefault();
          if (f) takePhoto(ctx, c, f, msg);
          else msg.textContent = 'Nexus does not download pictures from the internet. Save the GIF to your computer, then choose it, drop it on the card or paste the file.';
        } } }),
      h('div', { class: 'row' }, (() => { const pick = photoPicker(ctx, k, c, msg); return [pick, btn(c.cover ? 'Change photo' : 'Add photo', () => pick.click()), c.cover ? btn('Remove photo', () => set({ cover: '' }), { kind: 'quiet' }) : null]; })()),
      h('div', { class: 'row' }, btn(c.pinned ? 'Unpin' : 'Pin to top', () => set({ pinned: !c.pinned })), btn('Hide', () => set({ hidden: true }), { title: 'Hides it here only. You can restore it below the courses.' }),
        btn('Earlier', () => move(-1)), btn('Later', () => move(1)), btn('Done', () => { ctx.ui.cardMenu = null; ctx.act.rerender(); })), msg);
  }

  function courseCard(ctx, k, c, ids) {
    const { h, ico, badge } = k;
    const nd = nextDue(ctx, c.id);
    const open = ctx.ui.cardMenu === c.id;
    const mats = courseUrl(ctx, c.id, 'materials');
    const card = h('article', { class: 'ccard', draggable: 'true', 'data-course': c.id, 'aria-label': c.name,
      on: {
        dragstart: (e) => { ctx.ui.dragging = c.id; card.classList.add('dragging'); try { e.dataTransfer.setData('text/plain', c.id); e.dataTransfer.effectAllowed = 'move'; } catch (_) { /* synthetic event */ } },
        dragend: () => { ctx.ui.dragging = null; card.classList.remove('dragging'); },
        dragover: (e) => { const hasFile = e.dataTransfer && Array.from(e.dataTransfer.types || []).includes('Files'); if (hasFile || (ctx.ui.dragging && ctx.ui.dragging !== c.id)) { e.preventDefault(); card.classList.add('drop'); } },
        dragleave: () => card.classList.remove('drop'),
        drop: (e) => {
          e.preventDefault(); card.classList.remove('drop');
          const pic = e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0];
          if (pic && !ctx.ui.dragging) { takePhoto(ctx, c, pic); return; }
          const from = ctx.ui.dragging; ctx.ui.dragging = null;
          if (!from || from === c.id) return;
          const o = ids.filter((x) => x !== from); o.splice(o.indexOf(c.id), 0, from);
          ctx.act.op('reorderCourses', { ids: o });
        },
      } },
      h('div', { class: 'cover' + (c.cover ? ' img' : ''), style: coverStyle(c) },
        c.pinned ? h('span', { class: 'pinned' }, 'Pinned') : null,
        (() => { const pick = photoPicker(ctx, k, c); return [pick, h('button', { type: 'button', class: 'menubtn photobtn', title: c.cover ? 'Change photo' : 'Add a photo', 'aria-label': (c.cover ? 'Change photo for ' : 'Add a photo to ') + c.name, on: { click: () => pick.click() } }, ico('camera', 18))]; })(),
        h('button', { type: 'button', class: 'menubtn', 'aria-label': 'Customize ' + c.name, 'aria-expanded': String(open), on: { click: () => { ctx.ui.cardMenu = open ? null : c.id; ctx.act.rerender(); } } }, ico('more', 18)),
        c.icon ? h('span', { class: 'glyph', 'aria-hidden': 'true' }, c.icon) : null),
      h('div', { class: 'cbody' },
        h('h3', {}, mats ? h('a', { href: mats }, c.name) : c.name),
        c.nickname ? h('p', { class: 'small muted' }, 'Schoology: ' + c.original) : (c.section ? h('p', { class: 'small muted' }, c.section) : null),
        h('p', { class: 'next' }, nd.next ? [h('span', { class: 'muted' }, 'Next: '), nd.next.title, h('span', { class: 'muted' }, ' · ' + dueLabel(nd.next.due))] : h('span', { class: 'muted' }, 'Nothing due soon')),
        h('div', { class: 'row' }, nd.week ? badge(`${nd.week} due this week`) : null, nd.past ? badge(`${nd.past} past due`, 'bad') : null)),
      open ? cardMenu(ctx, k, c, ids) : null,
      h('div', { class: 'cactions' },
        mats ? h('a', { href: mats, title: 'Course materials' }, ico('materials', 16), h('span', {}, 'Materials')) : null,
        h('a', { href: hrefFor(ctx, 'assignments', { courseId: c.id, view: 'all' }), title: 'Assignments in this course' }, ico('assignments', 16), h('span', {}, 'Work')),
        h('a', { href: hrefFor(ctx, 'grades', { courseId: c.id }), title: 'Grades for this course' }, ico('grades', 16), h('span', {}, 'Grades'))));
    return card;
  }

  // ---------- to do
  function todo(ctx, k) {
    const { h, btn } = k;
    const past = ctx.rows.filter((r) => r.pastDue && !r.courseHidden).sort(A.SORTS.due).slice(-4).reverse();
    const upcoming = A.select(ctx.rows, { view: 'upcoming', offset: ctx.offset }, 'due', ctx.now).slice(0, 8);
    const line = (r) => h('li', {},
      h('input', { type: 'checkbox', checked: r.completedLocal, 'aria-label': `Mark "${r.title}" done on this device`, title: 'Marks it done here only. This does not submit anything to Schoology.', on: { change: (e) => ctx.act.op('toggleComplete', { id: r.id, done: e.target.checked }) } }),
      h('div', { class: 'grow' }, h('div', { class: 'title' }, r.url ? h('a', { href: r.url }, r.title) : r.title),
        h('div', { class: 'small muted row' }, k.dot(r.courseColor), r.courseName, '·', dueLabel(r.due), r.discrepancy ? k.badge('Schoology says overdue', 'warn') : null)));
    return h('aside', { class: 'card todo', 'aria-label': 'To do' },
      h('h2', {}, 'To do', btn('All', () => ctx.act.go('assignments', { view: 'upcoming' }), { kind: 'quiet' })),
      !ctx.rows.length ? h('p', { class: 'muted' }, 'Assignments appear here after a refresh.') : null,
      past.length ? [h('div', { class: 'grp' }, `Past due (${ctx.rows.filter((r) => r.pastDue).length})`), h('ul', { class: 'list' }, past.map(line))] : null,
      upcoming.length ? [h('div', { class: 'grp' }, 'Coming up'), h('ul', { class: 'list' }, upcoming.map(line))] : (ctx.rows.length ? h('p', { class: 'muted' }, 'Nothing coming up that Schoology has shown.') : null));
  }

  // ---------- the dashboard
  function dashboard(ctx) {
    const k = make(ctx.doc); const { h, btn, empty } = k;
    const visible = ctx.courseViews.filter((c) => !c.hidden);
    const hidden = ctx.courseViews.filter((c) => c.hidden);
    const ids = visible.map((c) => c.id);
    const grid = visible.length ? h('div', { class: 'cgrid', role: 'list' }, visible.map((c) => h('div', { role: 'listitem', style: { display: 'contents' } }, courseCard(ctx, k, c, ids))))
      : ctx.restricted ? null : empty(ctx.courses.length ? 'All courses are hidden. Restore them below.' : 'Your courses appear here after the first refresh. Open your Schoology home page, then press refresh.');
    return h('div', { class: 'stack' },
      h('div', { class: 'head' }, h('div', {}, h('h1', {}, 'Dashboard'), status(ctx, k)),
        ctx.env === 'page' ? btn([k.ico('palette', 16), 'Appearance'], () => { ctx.ui.lookOpen = !ctx.ui.lookOpen; ctx.act.rerender(); }, { title: 'Look, theme and colour' }) : null),
      h('div', { class: 'dash' },
        h('div', { class: 'stack' }, h('div', { class: 'row between' }, h('h2', {}, 'Courses'), h('span', { class: 'small muted' }, visible.length > 1 ? 'Drag to reorder, or use ⋯ on a card' : '')), grid,
          hidden.length ? h('details', { class: 'card' }, h('summary', {}, `Hidden courses (${hidden.length})`), h('ul', { class: 'list' }, hidden.map((c) => h('li', {}, h('div', { class: 'grow' }, c.name), btn('Restore', () => ctx.act.op('setCourse', { id: c.id, patch: { hidden: false } }))))))
            : null),
        todo(ctx, k)));
  }

  root.NexusViewsDashboard = { dashboard, status, courseCard, todo, hrefFor, courseUrl, COVER_COLORS };
})(globalThis);
