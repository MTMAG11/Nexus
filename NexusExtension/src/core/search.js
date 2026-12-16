// Search over what has actually been collected and what the student wrote. It never queries Schoology, so it can
// only find what is already in the local cache, and it says how much of that cache there is.
(function (root) {
  'use strict';

  const norm = (s) => String(s ?? '').toLowerCase().normalize('NFKD').replace(/[̀-ͯ]/g, '');
  const tokens = (q) => norm(q).split(/[^a-z0-9]+/).filter(Boolean);

  /**
   * source: { rows (NexusAssignments.rows), courses (courseList), bookmarks, notes: {key: {text}} }
   * Entry types: course, assignment, folder, resource, bookmark, note.
   */
  function build(source) {
    const entries = [];
    for (const c of source.courses || []) entries.push({ type: 'course', key: 'c:' + c.id, title: c.name, extra: c.original !== c.name ? c.original : c.section, courseId: c.id, url: c.id ? `/course/${c.id}/materials` : '', text: norm([c.name, c.original, c.section, c.code].join(' ')) });
    const folders = new Set();
    for (const r of source.rows || []) {
      entries.push({ type: 'assignment', key: r.key, title: r.title, extra: r.courseName, courseId: r.courseId, url: r.url, text: norm([r.title, r.courseName, r.description, r.category].join(' ')) });
      const path = [];
      for (const f of r.folder || []) {
        path.push(f);
        const fk = r.courseId + '|' + path.join('/');
        if (!folders.has(fk)) { folders.add(fk); entries.push({ type: 'folder', key: 'f:' + fk, title: f, extra: [r.courseName, ...path.slice(0, -1)].filter(Boolean).join(' › '), courseId: r.courseId, url: '', text: norm(f + ' ' + r.courseName) }); }
      }
      for (const res of r.resources || []) entries.push({ type: 'resource', key: 'r:' + r.id + ':' + res.url, title: res.title || res.url, extra: r.title, courseId: r.courseId, url: res.url, text: norm((res.title || '') + ' ' + r.title) });
    }
    for (const b of source.bookmarks || []) entries.push({ type: 'bookmark', key: 'b:' + b.id, title: b.title, extra: b.label || '', courseId: b.courseId || '', url: b.url, text: norm([b.title, b.label].join(' ')) });
    for (const [key, n] of Object.entries(source.notes || {})) {
      const row = (source.rows || []).find((r) => r.key === key);
      entries.push({ type: 'note', key: 'n:' + key, title: row ? row.title : key, extra: 'Note', courseId: row ? row.courseId : '', url: row ? row.url : '', text: norm(n.text + ' ' + (row ? row.title : '')), snippet: String(n.text).slice(0, 160) });
    }
    return entries;
  }

  /** query: string; options: { types: [], courseId, limit }. Returns { terms, results }. */
  function query(index, q, options) {
    const o = options || {};
    const terms = tokens(q);
    if (!terms.length) return { terms, results: [] };
    const results = [];
    for (const e of index) {
      if (o.types && o.types.length && !o.types.includes(e.type)) continue;
      if (o.courseId && e.courseId !== o.courseId) continue;
      let score = 0, ok = true;
      const title = norm(e.title);
      for (const t of terms) {
        if (!e.text.includes(t)) { ok = false; break; }
        score += title.startsWith(t) ? 6 : title.split(/[^a-z0-9]+/).some((w) => w.startsWith(t)) ? 4 : title.includes(t) ? 3 : 1;
      }
      if (ok) results.push({ ...e, score });
    }
    results.sort((a, b) => b.score - a.score || a.title.localeCompare(b.title));
    return { terms, results: results.slice(0, o.limit || 50) };
  }

  /** How complete the index is, in words the student can act on. */
  function coverage(courses, rows, lastSync, index) {
    const listed = (courses || []).filter((c) => c.listed !== false);
    const withWork = new Set((rows || []).map((r) => r.courseId));
    const indexed = listed.filter((c) => withWork.has(c.id)).length;
    return { courses: listed.length, indexed, complete: listed.length > 0 && indexed === listed.length, lastSync: lastSync || null,
      text: !listed.length ? 'No courses have been read yet. Open Schoology and run a refresh.'
        : indexed === listed.length ? `Searching ${rows.length} assignments from all ${listed.length} courses.`
        : `Searching ${rows.length} assignments from ${indexed} of ${listed.length} courses. Courses not yet read are not searched.`,
      indexing: index && index.status !== 'done' ? 'Older materials are still being indexed, so results may be missing some of them.' : '' };
  }

  root.NexusSearch = { norm, tokens, build, query, coverage };
})(globalThis);
