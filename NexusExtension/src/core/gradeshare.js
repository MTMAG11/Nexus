// What the extension may show Nexus Desk about grades, when the student has turned that on. Pure: data in, a small
// snapshot out, and the same checks Nexus Desk applies on receipt (Contracts/grade-share-vectors.json is run by both).
//
//   * One way: extension to Desk. Desk reads and shows; nothing Desk sends ever changes a grade or a reading.
//   * Opt-in: nothing is built or sent unless settings.deskShare.grades is on. Turning it off asks Desk to erase what it holds.
//   * Local: it travels only over the Native Messaging link to the app on this computer. No server, no account.
//   * Small: per course the current reading, a short series for a sparkline and the latest few changes. Not assignment scores.
(function (root) {
  'use strict';
  const U = root.NexusUtil;
  const LIMITS = { courses: 60, series: 120, changes: 8 };
  const COURSE_ID = /^\d{4,20}$/;
  const KINDS = /^(graded|rescored|withdrawn|missing|unmissing|exempt|unexempt|category|weight)$/;
  const clean = (v, n) => String(v === undefined || v === null ? '' : v).replace(/[\u0000-\u001f\u007f]/g, ' ').trim().slice(0, n);
  const pct = (v) => (typeof v === 'number' && Number.isFinite(v) && v >= 0 && v <= 1000 ? Math.round(v * 100) / 100 : null);
  const ms = (v) => (typeof v === 'number' && Number.isFinite(v) && v >= 0 && v < 4e12 ? Math.round(v) : null);

  /** One course's entry, or null when there is nothing worth showing. */
  function courseEntry(raw) {
    if (!raw || typeof raw !== 'object') return null;
    const series = (Array.isArray(raw.series) ? raw.series : []).filter((p) => Array.isArray(p) && p.length === 2 && ms(p[0]) !== null && pct(p[1]) !== null)
      .map((p) => [ms(p[0]), pct(p[1])]).slice(-LIMITS.series);
    const changes = (Array.isArray(raw.changes) ? raw.changes : []).filter((c) => c && typeof c === 'object' && KINDS.test(c.t) && ms(c.at) !== null)
      .map((c) => ({ t: c.t, n: clean(c.n, 80), from: clean(c.from, 30), to: clean(c.to, 30), at: ms(c.at), p: clean(c.p, 30) })).slice(-LIMITS.changes);
    const e = { period: clean(raw.period, 30), letter: clean(raw.letter, 6).toUpperCase(), pct: pct(raw.pct), at: ms(raw.at) || 0, src: raw.src === 'schoology' ? 'schoology' : 'entered', series, changes };
    return e.letter || e.pct !== null ? e : null;
  }

  /** Checks a whole snapshot. Returns the clean version, or null if it is not one. */
  function sanitize(s) {
    if (!s || typeof s !== 'object' || s.v !== 1 || ms(s.at) === null || !s.courses || typeof s.courses !== 'object') return null;
    const ids = Object.keys(s.courses);
    if (ids.length > LIMITS.courses || ids.some((id) => !COURSE_ID.test(id))) return null;
    const courses = {};
    for (const id of ids) { const e = courseEntry(s.courses[id]); if (!e) return null; courses[id] = e; }
    return { v: 1, at: ms(s.at), courses };
  }

  /** The snapshot for this account's stored data. `officials` is the grade the extension shows for each course (resolved by the dashboard); typed ones fill in only where it has none. Only courses with a Schoology number Desk can match are included. */
  function build(data, now, officials) {
    const courses = {}, shown = officials && typeof officials === 'object' ? officials : {};
    const ids = new Set([...Object.keys(shown), ...Object.keys(data.officialGrades || {}), ...(data.gradeHistory || []).map((r) => r.c)].filter((id) => COURSE_ID.test(String(id))));
    for (const id of [...ids].slice(0, LIMITS.courses)) {
      const official = shown[id] ? { letter: shown[id].letter, percent: shown[id].percent, period: shown[id].period, at: shown[id].at, src: shown[id].src } : (data.officialGrades || {})[id];
      // The course's total where there is one: a total and a single period are two lines, and mixed they would be a zigzag.
      const every = (data.gradeHistory || []).filter((r) => r.c === id && !r.gap && typeof r.pct === 'number').sort((a, b) => a.at - b.at), total = every.filter((r) => !r.p), readings = total.length ? total : every;
      const last = readings[readings.length - 1];
      const e = courseEntry({
        period: official ? official.period : last ? last.p : '', letter: official ? official.letter : last ? last.l : '',
        pct: official && official.percent !== null && official.percent !== undefined ? official.percent : last ? last.pct : null,
        at: official ? official.at : last ? last.at : 0, src: official ? official.src : last ? last.src : 'entered',
        series: readings.map((r) => [r.at, r.pct]),
        changes: (data.gradeChanges || []).filter((c) => c.c === id).sort((a, b) => a.at - b.at).map((c) => ({ ...c })),
      });
      if (e) courses[id] = e;
    }
    return { v: 1, at: ms(now) || 0, courses };
  }

  /** A short fingerprint, so an unchanged snapshot is not sent again. */
  const digest = (s) => { let h = 5381; const t = JSON.stringify(s.courses); for (let i = 0; i < t.length; i++) h = ((h * 33) ^ t.charCodeAt(i)) >>> 0; return h.toString(36) + ':' + t.length; };

  /**
   * What to do about grades this round. Everything remembered (what was sent, what the dashboard resolved) belongs to one account;
   * another account's never counts as this one's. Consent off means: erase what was sent, for the account it was sent for.
   */
  function plan({ on, sent, held, scope }) {
    if (!on) return { action: sent ? 'clear' : 'none', clearFor: sent ? (sent.scope || scope) : null, dropOfficial: true };
    const official = held && held.scope === scope ? held.map : undefined;
    return { action: 'put', official, lastDigest: sent && sent.scope === scope ? sent.digest : null };
  }

  /**
   * Whether grades already sent for `sent.scope` must now be withdrawn: sharing was turned off, the Nexus Desk link as a whole was
   * switched off, or that account was unlinked. Independent of any exchange, so it can be decided with Desk closed.
   */
  function withdrawn({ consent, deskOn, linked, sent }) {
    return !!sent && !!sent.scope && !(consent === true && deskOn === true && linked === true);
  }
  /** The durable list of withdrawals still to be delivered, one per account, newest last, bounded. */
  function enqueue(list, scope, at) {
    const out = Array.isArray(list) ? list.filter((e) => e && typeof e.scope === 'string' && e.scope !== scope) : [];
    if (typeof scope === 'string' && scope.includes('|')) out.push({ scope, at: Number.isFinite(at) ? at : 0 });
    return out.slice(-20);
  }

  const ORIGIN = /^[a-z0-9-]{1,40}$/, line = (r) => JSON.stringify([r.c, r.p, r.l, r.pct, r.at]);
  /**
   * The whole grade history for the student's other devices, by the device that read it, so that it outlives any one of them (DeviceExchange.swift, GradeRecord). This
   * browser's own goes only while it is shared (`since`, null otherwise); what others gave is passed on. Typed-in grades stay here.
   */
  function records(data, replica, since) {
    const out = {}, put = (by, at, list) => { const l = list.filter((r) => !r.gap && r.src === 'schoology' && COURSE_ID.test(r.c)).map((r) => ({ course: r.c, period: r.p, letter: r.l, ...(r.pct === null ? {} : { pct: r.pct }), at: r.at })); if (l.length) out[by] = { since: at, list: l }; };
    if (since !== null) put(replica, Math.max(since, data.historyCleared || 0), (data.gradeHistory || []).filter((r) => !r.by));
    for (const [by, at] of Object.entries(data.gradeFrom || {})) if (by !== replica) put(by, at, (data.gradeHistory || []).filter((r) => r.by === by));
    return out;
  }
  /** Files histories from other devices into `d`, beside this browser's own. Only adds, until a device took its own back or began anew. Returns whether something changed. */
  function receive(d, { records: given, takenBack, replica, max }) {
    const num = (v) => typeof v === 'number' && Number.isFinite(v), from = { ...d.gradeFrom }, back = { ...d.gradeBack }; let list = d.gradeHistory, changed = false;
    const drop = (by) => { const l = list.filter((r) => r.by !== by); if (l.length !== list.length) list = l; };
    for (const [by, at] of Object.entries(takenBack || {})) { if (!ORIGIN.test(by) || by === replica || !num(at) || at <= (back[by] ?? -1)) continue; back[by] = at; changed = true; if ((from[by] ?? -1) <= at) { drop(by); delete from[by]; } }
    for (const [by, r] of Object.entries(given || {})) {
      if (!ORIGIN.test(by) || by === replica || !r || !num(r.since) || !Array.isArray(r.list) || r.since <= (back[by] ?? -1) || r.since < (from[by] ?? -1)) continue;
      const before = list; if (r.since > (from[by] ?? r.since)) drop(by);
      const held = new Set(list.map(line)), fresh = [];
      for (const x of r.list) {
        if (!x || !COURSE_ID.test(String(x.course)) || !num(x.at) || x.at < 0 || x.at >= 4e12 || x.at <= (d.historyCleared || 0) || (x.pct !== undefined && x.pct !== null && (!num(x.pct) || x.pct < 0 || x.pct > 1000))) continue;
        const e = { c: String(x.course), p: String(x.period || '').slice(0, 30), l: String(x.letter || '').slice(0, 6), pct: x.pct ?? null, at: x.at, src: 'schoology', by }; if (!e.l && e.pct === null) continue;
        if (!held.has(line(e))) { held.add(line(e)); fresh.push(e); }
      }
      if (list.length + fresh.length > max) { list = before; continue; }          // never thinned to make room
      if (fresh.length) list = [...list, ...fresh].sort((a, b) => a.at - b.at); if (from[by] !== r.since) { from[by] = r.since; changed = true; }
    }
    if (list !== d.gradeHistory) changed = true; if (changed) { d.gradeHistory = list; d.gradeFrom = from; d.gradeBack = back; } return changed;
  }

  root.NexusGradeShare = { records, receive, withdrawn, enqueue, plan, LIMITS, sanitize, build, digest };
})(typeof self !== 'undefined' ? self : this);
