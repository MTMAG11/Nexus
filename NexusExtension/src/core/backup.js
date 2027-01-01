// The complete local backup: what you made and what cannot be read again from Schoology, as one JSON file, and putting
// it back. A restore only adds and, if you ask, takes the file's value where the two differ. It never deletes, never
// moves one account's records to another, and writes everything in one step or nothing. See docs/backup.md.
(function (root) {
  'use strict';
  const U = root.NexusUtil;
  const FORMAT = 'nexus-extension-backup', VERSION = 1;
  const LIMITS = { fileChars: 30_000_000, depth: 16, accounts: 8 };
  const SCOPE = /^[a-z0-9.-]{1,200}(:\d{1,5})?\|\d{1,12}$/i;
  const HISTORY_MAX = 20000, CHANGES_MAX = 5000;

  const store = () => root.NexusStore;
  const S = () => root.NexusSettings;

  /** Collected pages, the grade report and sync state are not here: Schoology gives them again. */
  const INCLUDES = ['grade history and grade changes', 'grades you entered, GPA setup, grade scales and what-ifs', 'completion marks, notes and bookmarks', 'course names, colors, order and pictures', 'school calendar and period choices', 'your own calendar events and school schedules', 'grading periods and courses that have rolled off Schoology’s grade report', 'settings, themes and background picture'];

  /**
   * `all` is everything in extension storage. `scope` is the confirmed account; `everyAccount` adds the others saved in
   * this browser. Returns the backup object.
   */
  function build(all, { scope, everyAccount, product, manifest, now }) {
    const scopes = everyAccount ? Object.keys(all).filter((k) => k.startsWith('nx:data:')).map((k) => k.slice(8)).filter((s) => SCOPE.test(s)) : [];
    if (scope && !scopes.includes(scope)) scopes.unshift(scope);
    const accounts = scopes.map((s) => {
      const data = store().sanitizeData(all[store().KEYS.data(s)]);
      const images = {};
      for (const c of Object.values(data.courses)) {
        if (!c.cover.startsWith('asset:')) continue;
        const id = c.cover.slice(6), value = all[store().KEYS.asset(s, id)];
        if (typeof value === 'string') images[id] = value;
      }
      for (const { id } of data.pictures) { const value = all[store().KEYS.asset(s, id)]; if (typeof value === 'string') images[id] = value; }
      const current = s === scope;
      const kept = root.NexusReport ? (root.NexusReport.restore(all[store().KEYS.grades(s)]) || { earlier: [] }).earlier : [];
      return { scope: s, current, data, images,
        // Courses and grading periods that rolled off Schoology's grade report: Schoology cannot give these back.
        reportEarlier: kept,
        // The account's own calendar. The unclaimed one (nx:cal) stays the file's top-level `calendar`.
        calendar: calendarOf(all[root.NexusCalStore.keyFor(s)]),
        // Courses you chose not to read, kept with the account whose course list is collected now.
        excludedCourses: current ? (all.courses || []).filter((c) => c.excluded).map((c) => String(c.id)) : [] };
    });
    const hosts = Object.fromEntries(Object.keys(all['nx:idHosts'] || {}).filter((h) => accounts.some((a) => a.scope.startsWith(h + '|'))).map((h) => [h, true]));
    return { format: FORMAT, formatVersion: VERSION, product: String(product || ''), manifest: String(manifest || ''), schema: store().SCHEMA, createdAt: new Date(now).toISOString(),
      includes: INCLUDES, cachedSchoologyPages: false, calendar: calendarOf(all['nx:cal']), settings: S().sanitize(all['nx:settings']), background: typeof all['nx:bg'] === 'string' ? all['nx:bg'] : null, idHosts: hosts, accounts };
  }

  /**
   * Your own events and school schedules and how the calendar is set up. Sharing with Nexus Desk is a link between two
   * apps, not data: it is never in a backup and a restore never switches it on.
   */
  function calendarOf(raw) {
    const clean = root.NexusCalStore.sanitize(U.isObject(raw) ? { events: raw.events, timetables: raw.timetables, prefs: raw.prefs } : {});
    return { events: clean.events, timetables: clean.timetables, prefs: clean.prefs, legacy: clean.legacy };
  }
  /** Each event or schedule once: the newer edit wins (the file's on a tie when it is preferred). A restore never deletes what is live here. */
  function combineCalendar(mine, theirs, prefer) {
    const pick = (a, b) => {
      if (!a) return b; if (!b) return a;
      const [first, second] = prefer === 'file' ? [b, a] : [a, b];
      if (!!first.deletedAt !== !!second.deletedAt) return first.deletedAt ? second : first;
      return (second.modifiedAt || 0) > (first.modifiedAt || 0) ? second : first;
    };
    const merge = (x, y) => { const out = { ...x }; for (const [id, v] of Object.entries(y)) out[id] = pick(x[id], v); return out; };
    return { events: merge(mine.events, theirs.events), timetables: merge(mine.timetables, theirs.timetables), prefs: { ...(prefer === 'file' ? theirs.prefs : mine.prefs), links: prefer === 'file' ? { ...mine.prefs.links, ...theirs.prefs.links } : { ...theirs.prefs.links, ...mine.prefs.links } } };
  }

  /** No key that could reach a prototype, and nothing nested without end. */
  function safeShape(value, depth = 0) {
    if (depth > LIMITS.depth) return false;
    if (!value || typeof value !== 'object') return true;
    for (const key of Object.keys(value)) {
      if (key === '__proto__' || key === 'constructor' || key === 'prototype') return false;
      if (!safeShape(value[key], depth + 1)) return false;
    }
    return true;
  }

  const size = (v) => (Array.isArray(v) ? v.length : U.isObject(v) ? Object.keys(v).length : 0);
  const COUNTED = ['gradeHistory', 'gradeChanges', 'setAside', 'notes', 'bookmarks', 'completed', 'starred', 'tasks', 'courses', 'sims', 'gradeConfig', 'gpaCourses', 'officialGrades'];
  const countsOf = (d) => Object.fromEntries(COUNTED.map((f) => [f, f === 'setAside' ? (Array.isArray(d && d.setAside) ? d.setAside : []).reduce((n, g) => n + size(g && g.history), 0) : size(d && d[f])]));

  const background = (v) => (typeof v === 'string' && v.length <= 1_500_000 && /^data:image\/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$/.test(v) ? v : null);

  /** Reads and checks a backup file. Returns { ok, why } or { ok, backup, notes }: `backup` holds only validated values. */
  async function read(text) {
    const no = (why) => ({ ok: false, why });
    if (typeof text !== 'string' || text.length > LIMITS.fileChars) return no('That file is too big to be a Nexus backup.');
    let file;
    try { file = JSON.parse(text); } catch (_) { return no('That file isn’t a Nexus backup, it can’t be read.'); }
    if (!U.isObject(file) || file.format !== FORMAT) return no(file && file.format === 'nexus-extension-data' ? 'That is the older partial export, which cannot be restored.' : 'That file isn’t a Nexus backup.');
    if (!safeShape(file)) return no('That file has a structure a Nexus backup never has, so nothing was read from it.');
    if (file.formatVersion !== VERSION || !(file.schema <= store().SCHEMA)) return no('That backup is from a newer version of Nexus. Update the extension first.');
    if (!Array.isArray(file.accounts) || file.accounts.length > LIMITS.accounts) return no('That file isn’t a Nexus backup.');
    const notes = [], accounts = [];
    for (const a of file.accounts) {
      if (!U.isObject(a) || !SCOPE.test(String(a.scope)) || !U.isObject(a.data) || accounts.some((x) => x.scope === a.scope)) return no('An account in that file is not named the way Nexus names one, so nothing was read.');
      const data = store().sanitizeData(a.data);
      const was = countsOf(a.data), is = countsOf(data);
      const lost = COUNTED.reduce((n, f) => n + Math.max(0, was[f] - is[f]), 0);
      if (lost) notes.push(`${lost} record${lost === 1 ? '' : 's'} in the file could not be read and will be left out.`);
      const images = {};
      let bad = 0;
      for (const [id, value] of Object.entries(U.isObject(a.images) ? a.images : {})) {
        // The name is only a label chosen when the picture was saved; what counts is that it is one and really a picture.
        const ok = /^[0-9a-f]{24}$/.test(id) && typeof value === 'string' && root.NexusImages.checkDataUrl(value).ok;
        if (ok) images[id] = value; else bad++;
      }
      if (bad) notes.push(`${bad} picture${bad === 1 ? '' : 's'} in the file ${bad === 1 ? 'is' : 'are'} damaged and will be left out.`);
      const reportEarlier = root.NexusReport ? root.NexusReport.restore({ courses: [], earlier: Array.isArray(a.reportEarlier) ? a.reportEarlier : [] }).earlier : [];
      accounts.push({ scope: a.scope, data, images, reportEarlier, calendar: a.calendar === undefined ? null : calendarOf(a.calendar), excludedCourses: (Array.isArray(a.excludedCourses) ? a.excludedCourses : []).map(String).filter((x) => /^\d{1,20}$/.test(x)).slice(0, 500) });
    }
    const calendar = calendarOf(file.calendar);
    const hosts = Object.fromEntries(Object.keys(U.isObject(file.idHosts) ? file.idHosts : {}).filter((h) => accounts.some((a) => a.scope.startsWith(h + '|'))).map((h) => [h, true]));
    return { ok: true, notes, backup: { calendar, createdAt: String(file.createdAt || '').slice(0, 30), product: String(file.product || '').slice(0, 20), settings: S().sanitize(file.settings), background: background(file.background), idHosts: hosts, accounts } };
  }

  /** What to show before restoring: no account ids, only schools and counts. */
  const summary = (backup, notes, currentScope) => ({
    createdAt: backup.createdAt, product: backup.product, notes, calendar: backup.calendar ? { events: Object.values(backup.calendar.events).filter((e) => !e.deletedAt).length, schedules: Object.values(backup.calendar.timetables).filter((t) => !t.deletedAt).length } : null, pictures: backup.accounts.reduce((n, a) => n + Object.keys(a.images).length, 0),
    accounts: backup.accounts.map((a) => ({ school: a.scope.split('|')[0], current: a.scope === currentScope, counts: countsOf(a.data) })),
  });

  // ---------- combining
  const union = (mine, theirs, key) => {
    const seen = new Set(mine.map(key)), out = [...mine];
    for (const x of theirs) if (!seen.has(key(x))) { seen.add(key(x)); out.push(x); }
    return out;
  };
  const byTime = (list) => list.map((x, i) => [x, i]).sort((a, b) => (a[0].at || 0) - (b[0].at || 0) || a[1] - b[1]).map((p) => p[0]);
  const table = (mine, theirs, prefer) => (prefer === 'file' ? { ...mine, ...theirs } : { ...theirs, ...mine });
  const listBy = (mine, theirs, prefer, key) => {
    const [first, then] = prefer === 'file' ? [theirs, mine] : [mine, theirs];
    return union(first, then, key);
  };
  const historyKey = (e) => JSON.stringify([e.c, e.p, e.l, e.pct, e.at, e.src, !!e.gap]);

  /**
   * One account's data combined. History and changes are always both kept. `prefer` ('here' | 'file') only decides
   * which value wins where both have one. Returns { data } or { why } when the result would not fit its limits.
   */
  function combine(mine, theirs, prefer) {
    const out = { ...mine };
    out.gradeHistory = byTime(union(mine.gradeHistory, theirs.gradeHistory, historyKey));
    out.gradeChanges = byTime(union(mine.gradeChanges, theirs.gradeChanges, (e) => JSON.stringify([e.c, e.p, e.t, e.n, e.from, e.to, e.at])));
    if (out.gradeHistory.length > HISTORY_MAX || out.gradeChanges.length > CHANGES_MAX) return { why: 'Together there is more grade history than Nexus can keep, so nothing was restored. Nothing was removed.' };
    for (const f of ['completed', 'starred', 'tasks', 'gone', 'courses', 'sims', 'official', 'gradeConfig', 'seenGrades', 'reportLinks']) out[f] = table(mine[f], theirs[f], prefer);
    // The backup's artwork wins: a fresh profile has only just picked its own.
    out.art = { ...mine.art, ...theirs.art };
    // A scenario is one of a list per course: both sides' scenarios stay.
    for (const id of Object.keys(out.sims)) out.sims[id] = listBy(mine.sims[id] || [], theirs.sims[id] || [], prefer, (s) => s.id);
    // Notes and official grades carry the time they were written, so "here" means the newer of the two.
    for (const f of ['notes', 'officialGrades']) {
      out[f] = table(mine[f], theirs[f], prefer);
      if (prefer !== 'file') for (const [k, v] of Object.entries(theirs[f])) if (mine[f][k] && v.at > mine[f][k].at) out[f][k] = v;
    }
    out.bookmarks = listBy(mine.bookmarks, theirs.bookmarks, prefer, (b) => b.url);
    out.gpaCourses = listBy(mine.gpaCourses, theirs.gpaCourses, prefer, (c) => c.courseId || c.id);
    out.history = byTime(union(mine.history, theirs.history, (e) => JSON.stringify(e)));
    out.recent = listBy(mine.recent, theirs.recent, 'here', (r) => r.url);
    out.pictures = union(mine.pictures, theirs.pictures, (p) => p.id);
    out.searches = [...new Set([...mine.searches, ...theirs.searches])];
    out.schedule = prefer === 'file' ? theirs.schedule || mine.schedule : mine.schedule || theirs.schedule;
    out.gpaConfig = prefer === 'file' ? theirs.gpaConfig || mine.gpaConfig : mine.gpaConfig || theirs.gpaConfig;
    // Set-aside readings, combined per report course.
    const held = new Map();
    for (const g of [...mine.setAside, ...theirs.setAside]) {
      const at = held.get(g.reportId);
      if (!at) held.set(g.reportId, g);
      else held.set(g.reportId, { ...at, history: byTime(union(at.history, g.history, historyKey)), changes: byTime(union(at.changes, g.changes, (e) => JSON.stringify(e))) });
    }
    out.setAside = [...held.values()];
    // Sharing carries on as it is here. A backup never switches it on: that is asked for, with a preview.
    out.shared = mine.shared;
    const data = store().sanitizeData(out);
    // Nothing that was here may be pushed out by a limit.
    for (const f of ['notes', 'bookmarks', 'completed', 'starred', 'tasks', 'gradeHistory', 'gradeChanges', 'courses', 'gpaCourses']) if (size(data[f]) < size(mine[f])) return { why: 'Together there are more records than Nexus can keep, so nothing was restored.' };
    return { data };
  }

  /**
   * While done marks are shared, a restore keeps the newest decision about each (so an old file can't undo a later
   * one), and marks the file brought back that have none are stamped as of when they were made.
   */
  function reshare(data, theirs, host, replica) {
    const S = root.NexusSync;
    if (!S || !S.tracks(data.shared)) return;
    S.merge(data.shared.values, S.outgoing(theirs.shared));
    S.merge(data.shared.values, S.enrolment(data, host, replica || 'ext-restored').filter((w) => !data.shared.values[w.key + '|' + w.field]));
    if (root.NexusTaskSync) root.NexusTaskSync.enrol(data.shared.values, data.tasks, replica || 'ext-restored');
    if (root.NexusKeepSync) root.NexusKeepSync.enrol(data.shared.values, data, replica || 'ext-restored');
    S.project(data, host);
  }

  /**
   * The file's appearance and preferences, without switching on anything that needs your permission here, and without
   * switching grade history off.
   */
  function combineSettings(mine, theirs) {
    const next = { ...theirs };
    next.features = { ...theirs.features, desk: mine.features.desk, notifications: mine.features.notifications, gradeHistory: mine.features.gradeHistory || theirs.features.gradeHistory };
    next.deskShare = { ...mine.deskShare };                   // whether grades may leave for Desk is answered here, never by an old file
    next.images = { ...theirs.images, remote: mine.images.remote };
    next.share = { ...mine.share };                           // so is whether this browser looks like the other devices
    next.agreement = { ...mine.agreement };                   // so is whether Nexus may read here
    next.grades = { ...theirs.grades, hidden: mine.grades.hidden || theirs.grades.hidden };      // an old file never uncovers grades
    next.onboarded = mine.onboarded || theirs.onboarded;      // a tour already done here is not shown again
    next.seenVersion = mine.seenVersion || theirs.seenVersion;
    next.customThemes = union(theirs.customThemes, mine.customThemes, (t) => t.id);
    next.themeTweaks = { ...mine.themeTweaks, ...theirs.themeTweaks };
    // What this browser wore until now stays one press away, unless the file wears the same.
    const seen = new Set(), was = S().rememberLook({ ...mine, looks: [] })[0], worn = S().rememberLook({ ...theirs, looks: [] })[0], kept = [...mine.looks, ...theirs.looks].sort((a, b) => b.at - a.at);
    next.looks = [...(S().lookKey(was) === S().lookKey(worn) ? [] : [was]), ...kept].filter((l) => { const key = S().lookKey(l); return !seen.has(key) && seen.add(key); }).slice(0, S().LOOKS);
    next.palettes = union(theirs.palettes, mine.palettes, (p) => p.id);
    next.media = { favorites: [...new Set([...theirs.media.favorites, ...mine.media.favorites])], recent: [...new Set([...theirs.media.recent, ...mine.media.recent])], themes: [...new Set([...theirs.media.themes, ...mine.media.themes])] };
    return S().sanitize(next);
  }

  /**
   * Everything a restore would write, worked out from the storage as it is (`all`). Returns { writes } to be stored in
   * one call, or { why }. `room` is the number of bytes extension storage can hold.
   */
  function plan(all, backup, { prefer, settings, currentScope, room, replica }) {
    const K = store().KEYS, writes = {};
    for (const a of backup.accounts) {
      const mine = store().sanitizeData(all[K.data(a.scope)]);
      const got = combine(mine, a.data, prefer);
      if (got.why) return got;
      reshare(got.data, a.data, a.scope.split('|')[0], replica);
      writes[K.data(a.scope)] = got.data;
      if (a.calendar && (Object.keys(a.calendar.events).length || Object.keys(a.calendar.timetables).length)) {
        const key = root.NexusCalStore.keyFor(a.scope), here = root.NexusCalStore.sanitize(all[key]);
        writes[key] = { ...here, ...combineCalendar(calendarOf(here), a.calendar, prefer) };
      }
      if (a.reportEarlier && a.reportEarlier.length && root.NexusReport) {
        const have = root.NexusReport.restore(all[K.grades(a.scope)]) || { fetchedAt: 0, courses: [], earlier: [] };
        writes[K.grades(a.scope)] = { fetchedAt: have.fetchedAt, courses: have.courses, earlier: root.NexusReport.mergeEarlier(have.earlier, a.reportEarlier) };
      }
      // Pictures a course ends up using, and the ones you added yourself.
      for (const c of Object.values(got.data.courses)) {
        const id = c.cover.startsWith('asset:') ? c.cover.slice(6) : '';
        if (id && a.images[id] && !all[K.asset(a.scope, id)]) writes[K.asset(a.scope, id)] = a.images[id];
      }
      for (const { id } of got.data.pictures) if (a.images[id] && !all[K.asset(a.scope, id)]) writes[K.asset(a.scope, id)] = a.images[id];
      if (a.scope === currentScope && a.excludedCourses.length && Array.isArray(all.courses)) writes.courses = all.courses.map((c) => (a.excludedCourses.includes(String(c.id)) ? { ...c, excluded: true } : c));
    }
    if (settings) {
      writes[K.settings] = combineSettings(S().sanitize(all[K.settings]), backup.settings);
      if (backup.background) writes[K.bg] = backup.background;
    }
    if (backup.calendar && (Object.keys(backup.calendar.events).length || Object.keys(backup.calendar.timetables).length)) {
      const here = root.NexusCalStore.sanitize(all['nx:cal']);
      writes['nx:cal'] = { ...here, ...combineCalendar(calendarOf(here), backup.calendar, prefer) };
    }
    writes['nx:idHosts'] = { ...(all['nx:idHosts'] || {}), ...backup.idHosts };
    const bytes = (o) => Object.entries(o).reduce((n, [k, v]) => n + k.length + new TextEncoder().encode(JSON.stringify(v)).length, 0);
    const after = bytes({ ...all, ...writes });
    if (after > room) return { why: `There is not enough room: restoring needs about ${Math.ceil(after / 1048576)} MB and Chrome allows ${Math.floor(room / 1048576)} MB. Nothing was changed. “Clear collected pages” under Settings frees space.` };
    return { writes };
  }

  root.NexusBackup = { FORMAT, VERSION, LIMITS, INCLUDES, build, read, summary, combine, combineSettings, combineCalendar, calendarOf, plan, countsOf };
})(globalThis);
