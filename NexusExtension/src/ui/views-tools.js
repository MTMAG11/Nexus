// Search, bookmarks and notes.
(function (root) {
  'use strict';
  const { make, ago } = root.NexusKit;
  const Q = root.NexusSearch, U = root.NexusUtil;

  const TYPES = { assignment: 'Assignments', course: 'Courses', folder: 'Folders', resource: 'Files and links', bookmark: 'Bookmarks', note: 'Notes' };

  /** The list of results for a query. Used by the Search page and the command palette. */
  function searchIndex(ctx) {
    return Q.build({ rows: ctx.rows, courses: ctx.courseViews.map((c) => ({ id: c.id, name: c.name, original: c.original, section: c.section, code: c.code })), bookmarks: ctx.data.bookmarks, notes: ctx.data.notes });
  }

  function resultLine(ctx, k, r, terms) {
    const { h, badge, link } = k;
    const url = r.url ? U.safeUrl(r.url, ctx.origin || undefined) : '';
    return h('li', {}, h('div', { class: 'grow' },
      h('div', { class: 'title' }, url ? h('a', { href: url, target: '_blank', rel: 'noopener noreferrer' }, U.highlight(ctx.doc, r.title, terms)) : U.highlight(ctx.doc, r.title, terms)),
      h('div', { class: 'small muted' }, badge(TYPES[r.type] || r.type), ' ', r.extra || '', r.snippet ? ' · ' + r.snippet : '')));
  }

  /** Before anything is typed: where most searches end up anyway. */
  function jump(ctx, k) {
    const { h } = k, go = (view, p) => (e) => { e.preventDefault(); ctx.act.go(view, p); }, dot = (c) => h('span', { class: 'dot', style: { background: c }, 'aria-hidden': 'true' });
    const courses = ctx.courseViews.filter((c) => !c.hidden).slice(0, 9), recent = ctx.data.recent.filter((r) => U.isSchoologyUrl(r.url)).slice(0, 6);
    return h('div', { class: 'stack' }, courses.length ? [h('h3', {}, 'Jump to a course'), h('div', { class: 'jump' }, courses.map((c) => h('a', { href: ctx.origin ? `${ctx.origin}/course/${c.id}/materials` : '#courses', ...(ctx.origin ? {} : { on: { click: go('courses') } }) }, dot(c.color), h('span', {}, c.name))))] : null,
      recent.length ? [h('h3', {}, 'Where you were'), h('div', { class: 'jump' }, recent.map((r) => h('a', { href: r.url }, k.ico('page', 16), h('span', {}, r.title || r.url))))] : null);
  }
  function search(ctx, params) {
    const k = make(ctx.doc); const { h, chip, field, empty } = k;
    const p = { q: '', types: [], ...(params || {}) };
    const index = searchIndex(ctx);
    const cov = Q.coverage(ctx.courseViews.map((c) => ({ id: c.id })), ctx.rows, ctx.lastSync && ctx.lastSync.at, ctx.index);
    const out = h('div', { class: 'stack' });
    const input = h('input', { type: 'search', class: 'searchfield', value: p.q, placeholder: 'Search your courses, assignments, files, bookmarks and notes', 'aria-label': 'Search', style: { width: '100%' } });
    const draw = () => {
      const { terms, results } = Q.query(index, input.value, { types: p.types, courseId: p.courseId, limit: 80 });
      U.setChildren(out, !terms.length
        ? h('div', {}, ctx.data.searches.length ? h('div', { class: 'stack' }, h('h3', {}, 'Recent searches'), h('div', { class: 'chips' }, ctx.data.searches.map((s) => chip(s, false, () => { input.value = s; draw(); }))),
            h('button', { class: 'btn quiet', type: 'button', on: { click: () => ctx.act.op('clearSearches', {}) } }, 'Clear recent searches')) : null, jump(ctx, k))
        : results.length ? h('ul', { class: 'list card' }, results.map((r) => resultLine(ctx, k, r, terms))) : empty('Nothing found. Search only covers what has already been collected: ' + cov.text + (cov.indexing ? ' ' + cov.indexing : '')));
    };
    let timer; input.addEventListener('input', () => { clearTimeout(timer); timer = setTimeout(draw, 120); });
    input.addEventListener('change', () => { if (input.value.trim()) ctx.act.op('addSearch', { q: input.value }, { quiet: true }); });
    draw();
    return h('div', { class: 'stack' }, h('div', { class: 'head' }, h('h1', {}, 'Search'), p.courseId ? h('p', { class: 'small muted' }, 'Only in this course. ', h('a', { href: '#search', on: { click: (e) => { e.preventDefault(); ctx.act.go('search', { q: input.value }); } } }, 'Search everything')) : null), input,
      h('div', { class: 'chips', role: 'group', 'aria-label': 'Limit to' }, Object.entries(TYPES).map(([t, label]) => chip(label, p.types.includes(t), () => ctx.act.go('search', { q: input.value, types: p.types.includes(t) ? p.types.filter((x) => x !== t) : [...p.types, t] })))),
      h('p', { class: cov.complete && !cov.indexing ? 'small muted' : 'notice info small', role: 'status' }, cov.text + (cov.indexing ? ' ' + cov.indexing : '')), out);
  }

  function library(ctx, params) {
    const k = make(ctx.doc); const { h, btn, field, empty, link, tabs, badge } = k;
    const tab = (params && params.tab) || 'bookmarks';
    let body;
    if (tab === 'bookmarks') {
      const url = h('input', { type: 'text', placeholder: 'https://yourschool.schoology.com/…', size: 38, 'aria-label': 'Page address' });
      const title = h('input', { type: 'text', placeholder: 'Title', maxlength: 200, 'aria-label': 'Title' });
      const msg = h('p', { class: 'small', role: 'status' });
      body = h('div', { class: 'stack' },
        h('div', { class: 'card row sheet' }, field('Page address', url), field('Title', title), btn('Add bookmark', () => {
          const safe = U.safeUrl(url.value);
          if (!safe || !U.isSchoologyUrl(safe)) { msg.textContent = 'Put in a full https link from schoology.com.'; return; }
          ctx.act.op('addBookmark', { title: title.value.trim() || safe, url: safe });
        }, { kind: 'primary' }), msg),
        ctx.data.bookmarks.length ? h('ul', { class: 'list card' }, ctx.data.bookmarks.map((b) => h('li', {}, h('div', { class: 'grow' }, h('div', { class: 'title' }, link(b.title, b.url)), h('div', { class: 'small muted' }, b.url)),
          h('input', { type: 'text', value: b.label, placeholder: 'Label', size: 10, maxlength: 40, 'aria-label': 'Label for ' + b.title, on: { change: (e) => ctx.act.op('setBookmarkLabel', { id: b.id, label: e.target.value }) } }),
          btn('Remove', () => ctx.act.op('removeBookmark', { id: b.id }), { kind: 'quiet' })))) : empty('No bookmarks yet. On any Schoology page, press Bookmark, or Ctrl/⌘ K.'));
    } else if (tab === 'deleted') {
      const since = Date.now() - 60 * 86400000, cal = ctx.cal || { events: {} };
      const gone = [...Object.entries(ctx.data.gone || {}).map(([id, t]) => ({ title: t.title, what: 'Task', at: t.goneAt, back: () => ctx.act.op('takeBack', { id }) })),
        ...Object.values(cal.events).filter((e) => e.deletedAt > since).map((e) => ({ title: e.title, what: 'Event', at: e.deletedAt, back: () => ctx.act.cal('restoreEvent', { id: e.id }) }))].sort((a, b) => b.at - a.at).slice(0, 200);
      body = gone.length ? h('ul', { class: 'list card' }, gone.map((g) => h('li', {}, h('div', { class: 'grow' }, h('div', { class: 'title' }, g.title || 'No title'), h('div', { class: 'small muted' }, g.what + ' · deleted ' + ago(g.at))), btn('Put back', g.back, { kind: 'quiet', aria: 'Put back ' + (g.title || g.what) })))) : empty('Nothing here. Tasks and events you delete stay here for 60 days.');
    } else {
      const entries = Object.entries(ctx.data.notes).sort((a, b) => b[1].at - a[1].at);
      body = entries.length ? h('ul', { class: 'list card' }, entries.map(([key, n]) => {
        const row = ctx.rows.find((r) => r.key === key);
        const area = h('textarea', { 'aria-label': 'Note', maxlength: 18000 }); area.value = n.text;
        return h('li', {}, h('div', { class: 'grow stack' }, h('div', { class: 'title' }, row ? row.title : 'Note ' + key, row ? h('span', { class: 'small muted' }, ' · ' + row.courseName) : badge('assignment no longer collected')),
          area, h('div', { class: 'row' }, btn('Save', () => ctx.act.op('setNote', { key, text: area.value })), btn('Delete', () => ctx.act.op('setNote', { key, text: '' }), { kind: 'danger' }), h('span', { class: 'small muted' }, 'Edited ' + ago(n.at)))));
      })) : empty('No notes yet. Add one to an assignment from the Assignments page.');
    }
    return h('div', { class: 'stack' }, h('div', { class: 'head' }, h('h1', {}, tab === 'deleted' ? 'Recently deleted' : 'Bookmarks and notes')),
      tabs([['bookmarks', 'Bookmarks'], ['notes', 'Notes'], ['deleted', 'Recently deleted']], tab, (t) => ctx.act.go('library', { tab: t }), 'Library'), body);
  }

  root.NexusViewsTools = { search, library, searchIndex, TYPES };
})(globalThis);
