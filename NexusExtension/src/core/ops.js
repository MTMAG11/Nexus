// Every change to a person's local data is one of these named operations. The background worker applies them one at a
// time, so two tabs cannot overwrite each other, and each is validated again on the way in.
(function (root) {
  'use strict';
  const U = root.NexusUtil;
  const ID = /^[\w-]{1,40}$/;
  const itemKey = (k) => typeof k === 'string' && /^[ac]:[\w-]{1,40}$/.test(k);

  const OPS = {
    toggleComplete(d, { id, done }) {
      if (!ID.test(String(id))) return;
      if (done) d.completed[id] = Date.now(); else delete d.completed[id];
    },
    /** Prioritized: it stands first in To do until it is done or the star is taken off. Handing it in or ticking it does not remove the star. */
    star(d, { id, on }) {
      if (!ID.test(String(id))) return;
      if (on) d.starred[id] = d.starred[id] || Date.now(); else delete d.starred[id];
    },
    /** A task of the student's own: made, changed (only what is given), ticked, or deleted with `gone`. */
    setTask(d, { id, patch, gone }) {
      if (!/^t[\w-]{1,39}$/.test(String(id))) return;
      if (gone) { if (d.tasks[id]) d.gone[id] = { ...d.tasks[id], goneAt: Date.now() }; delete d.tasks[id]; return; }
      if (!U.isObject(patch) || (!d.tasks[id] && Object.keys(d.tasks).length >= root.NexusStore.LIMITS.tasks)) return;
      const next = root.NexusStore.task({ at: Date.now(), ...d.tasks[id], ...patch }); if (next) { d.tasks[id] = next; delete d.gone[id]; }
    },
    setNote(d, { key, text }) {
      if (!itemKey(key)) return;
      const t = String(text ?? '').slice(0, root.NexusStore.LIMITS.noteChars);
      if (!t.trim()) delete d.notes[key]; else d.notes[key] = { text: t, at: Date.now() };
    },
    addBookmark(d, { key, title, url, courseId, label }) {
      const safe = U.safeUrl(url);
      if (!safe || !U.isSchoologyUrl(safe) || typeof title !== 'string') return;
      if (d.bookmarks.some((b) => b.url === safe)) return;
      d.bookmarks.unshift({ id: U.uid('b'), key: key || '', title: title.slice(0, 200), url: safe, courseId: courseId || '', label: String(label || '').slice(0, 40), at: Date.now() });
    },
    removeBookmark(d, { id }) { d.bookmarks = d.bookmarks.filter((b) => b.id !== id); },
    setBookmarkLabel(d, { id, label }) { const b = d.bookmarks.find((x) => x.id === id); if (b) b.label = String(label || '').slice(0, 40); },
    setCourse(d, { id, patch }) {
      if (!ID.test(String(id)) || !U.isObject(patch)) return;
      const c = d.courses[id] || { nickname: '', color: '', icon: '', pinned: false, hidden: false, order: null };
      // Pictures change only through the cover handler, which also looks after the stored picture files.
      for (const k of ['nickname', 'color', 'icon', 'pinned', 'hidden', 'order']) if (k in patch) c[k] = k === 'color' ? (root.NexusThemes.normaliseColor(patch.color) || '') : patch[k];
      if ('coverHeight' in patch) c.coverHeight = U.num(patch.coverHeight) === null ? null : U.clamp(Math.round(patch.coverHeight), 60, 320);
      d.courses[id] = c;
    },
    /** Remembers default artwork. A course keeps the first scene it was given. */
    assignArt(d, { art }) {
      for (const [id, name] of Object.entries(U.isObject(art) ? art : {}).slice(0, 200)) if (ID.test(id) && !d.art[id] && /^[a-z0-9-]{1,40}$/.test(String(name))) d.art[id] = name;
    },
    reorderCourses(d, { ids }) { (Array.isArray(ids) ? ids : []).forEach((id, i) => { if (ID.test(String(id))) { d.courses[id] = { nickname: '', color: '', icon: '', pinned: false, hidden: false, order: null, ...(d.courses[id] || {}), order: i }; } }); },
    saveSim(d, { courseId, sim }) {
      if (!ID.test(String(courseId)) || !U.isObject(sim)) return;
      const list = d.sims[courseId] || [];
      const i = list.findIndex((s) => s.id === sim.id);
      const next = { id: sim.id || U.uid('s'), name: String(sim.name || 'Scenario').slice(0, 60), changes: sim.changes || {}, added: sim.added || [], removed: sim.removed || [] };
      if (i >= 0) list[i] = next; else list.push(next);
      d.sims[courseId] = list;
    },
    deleteSim(d, { courseId, id }) { if (d.sims[courseId]) d.sims[courseId] = d.sims[courseId].filter((s) => s.id !== id); },
    setOfficial(d, { courseId, percent }) { if (!ID.test(String(courseId))) return; if (U.num(percent) === null) delete d.official[courseId]; else d.official[courseId] = U.clamp(percent, 0, 1000); },
    /** An official grade, typed in (or later read from Schoology). A letter, a percentage, or both; stored exactly as given. */
    setOfficialGrade(d, { courseId, letter, percent, period, record, src }) {
      if (!ID.test(String(courseId))) return;
      const G = root.NexusGradebook;
      const l = String(letter ?? '').trim().toUpperCase().slice(0, 6);
      const p = U.num(percent) === null ? null : U.clamp(percent, 0, 1000);
      const per = String(period || '').slice(0, 30);
      if (l && !/^[A-Z][A-Z0-9+\-]{0,5}$/.test(l)) return;
      if (!l && p === null) { delete d.officialGrades[courseId]; if (record) d.gradeHistory = G.observe(d.gradeHistory, { courseId, period: per, letter: '', percent: null }); return; }
      d.officialGrades[courseId] = { letter: l, percent: p, period: per, at: Date.now(), src: src === 'schoology' ? 'schoology' : 'entered' };
      if (record) d.gradeHistory = G.observe(d.gradeHistory, { courseId, period: per, letter: l, percent: p, src });
    },
    /** You say which course a report course is. */
    linkReport(d, { reportId, courseId, heading, meta, from }) {
      if (!ID.test(String(reportId)) || !ID.test(String(courseId))) return;
      for (const [k, l] of Object.entries(d.reportLinks)) if (l.c === String(courseId)) delete d.reportLinks[k];
      const held = d.setAside.find((g) => g.reportId === String(reportId));
      // Only when they fit: history is never trimmed to make room.
      if (held && d.gradeHistory.length + held.history.length <= root.NexusGradebook.HISTORY_MAX && d.gradeChanges.length + held.changes.length <= root.NexusInsights.CHANGES_MAX) {
        const back = (e) => ({ ...e, c: String(courseId) }), byTime = (a, b) => a.at - b.at;
        d.gradeHistory = [...d.gradeHistory, ...held.history.map(back)].sort(byTime);
        d.gradeChanges = [...d.gradeChanges, ...held.changes.map(back)].sort(byTime);
        d.setAside = d.setAside.filter((g) => g !== held);
      }
      d.reportLinks[reportId] = { c: String(courseId), m: 'user', h: root.NexusReport.heading(heading), n: 0, meta: ID.test(String(meta)) ? String(meta) : '', from: U.num(from, 0), at: Date.now() };
    },
    /**
     * Takes your choice back. What was recorded for the course only because of it is set aside, never deleted: it stops
     * being shown there, and follows the report course to whichever course it is linked with next.
     */
    unlinkReport(d, { reportId }) {
      const l = d.reportLinks[reportId];
      if (!l || l.m !== 'user') return;
      delete d.reportLinks[reportId];
      const because = (e) => e.c === l.c && e.at >= l.from && e.src !== 'entered';
      const history = d.gradeHistory.filter(because), changes = d.gradeChanges.filter(because);
      if (!history.length && !changes.length) return;
      d.gradeHistory = d.gradeHistory.filter((e) => !because(e));
      d.gradeChanges = d.gradeChanges.filter((e) => !because(e));
      const old = d.setAside.find((g) => g.reportId === String(reportId));
      if (old) { old.history.push(...history); old.changes.push(...changes); old.at = Date.now(); }
      else d.setAside.push({ reportId: String(reportId), at: Date.now(), history, changes });
    },
    /** You chose to delete the set-aside readings. */
    deleteSetAside(d) { d.setAside = []; },
    /** A school calendar the student chose to import. The course chosen for a period name is kept across imports. */
    setSchedule(d, { events }) {
      const next = root.NexusSchedule.sanitize({ events, map: (d.schedule && d.schedule.map) || {}, at: Date.now() });
      if (next) d.schedule = next;
    },
    setPeriodCourse(d, { name, courseId }) {
      if (!d.schedule || typeof name !== 'string' || !/^[\w-]{0,40}$/.test(String(courseId))) return;
      d.schedule.map[name.slice(0, 80)] = String(courseId);
    },
    clearSchedule(d) { d.schedule = null; },
    setGpaConfig(d, { config }) {
      if (!U.isObject(config)) return;
      const g = root.NexusGradebook.gpaConfig(config, d.gpaCourses, null);
      d.gpaConfig = { ...g, weighted: typeof config.weighted === 'boolean' ? config.weighted : g.weighted };
    },
    clearGradeHistory(d) { d.gradeHistory = []; d.gradeChanges = []; d.setAside = []; d.historyCleared = Date.now(); },
    setGradeConfig(d, { courseId, config }) { if (ID.test(String(courseId)) && U.isObject(config)) d.gradeConfig[courseId] = config; },
    setGpaCourses(d, { courses }) { if (Array.isArray(courses)) d.gpaCourses = courses.slice(0, 200); },
    addRecent(d, { key, title, url }) {
      if (!U.isSchoologyUrl(U.safeUrl(url))) return;
      d.recent = [{ key, title: String(title || '').slice(0, 150), url, at: Date.now() }, ...d.recent.filter((r) => r.url !== url)].slice(0, root.NexusStore.LIMITS.recent);
    },
    addSearch(d, { q }) { const s = String(q || '').trim().slice(0, 80); if (s) d.searches = [s, ...d.searches.filter((x) => x !== s)].slice(0, root.NexusStore.LIMITS.searches); },
    clearSearches(d) { d.searches = []; },
    clearNotes(d) { d.notes = {}; },
    clearBookmarks(d) { d.bookmarks = []; },
    clearHistory(d) { d.history = []; d.seenGrades = {}; },        // grade history has its own button
    clearSims(d) { d.sims = {}; },
    clearCompleted(d) { d.completed = {}; },
    clearStarred(d) { d.starred = {}; },
    clearTasks(d) { for (const [id, t] of Object.entries(d.tasks)) d.gone[id] = { ...t, goneAt: Date.now() }; d.tasks = {}; },
    /** A task that was deleted lately, back as it was. */
    takeBack(d, { id }) { const t = d.gone[id]; if (!t || Object.keys(d.tasks).length >= root.NexusStore.LIMITS.tasks) return; const { goneAt, ...was } = t; d.tasks[id] = was; delete d.gone[id]; },
    clearAll(d) { Object.assign(d, root.NexusStore.emptyData()); },
    recordChanges(d, { found }) { if (Array.isArray(found)) d.gradeChanges = root.NexusInsights.record(d.gradeChanges, found); },
    /** Moves what you made about an item to the id it has now. Never writes over something already there. */
    adoptIds(d, { moves }) {
      let moved = 0;
      const move = (map, from, to) => { if (map && from in map && !(to in map)) { map[to] = map[from]; delete map[from]; moved++; } };
      for (const [from, to] of Array.isArray(moves) ? moves : []) {
        move(d.completed, from, to); move(d.starred, from, to); move(d.seenGrades, from, to); move(d.notes, 'a:' + from, 'a:' + to);
        for (const cfg of Object.values(d.gradeConfig)) move(cfg.assignCat, from, to);
        for (const list of Object.values(d.sims)) for (const sim of list) {
          move(sim.changes, from, to);
          if (Array.isArray(sim.removed) && sim.removed.includes(from)) { sim.removed = sim.removed.map((x) => (x === from ? to : x)); moved++; }
        }
      }
      return moved;
    },
    pushHistory(d, { events }) { if (Array.isArray(events)) d.history = [...d.history, ...events.filter(U.isObject)].slice(-root.NexusStore.LIMITS.history); },
    markSeenGrades(d, { map }) { if (U.isObject(map)) Object.assign(d.seenGrades, map); },
  };

  /** Applies one operation by name. Unknown names do nothing. */
  function apply(d, name, args) {
    if (!Object.prototype.hasOwnProperty.call(OPS, name)) return d;
    OPS[name](d, U.isObject(args) ? args : {});
    return d;
  }

  root.NexusOps = { names: Object.keys(OPS), apply };
})(globalThis);
