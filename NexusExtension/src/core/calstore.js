// Where personal events and school schedules are kept: one place, independent of any Schoology account, so the
// calendar is fully useful without Schoology or Nexus Desk. Everything changes through mutate(), the one place that
// stamps changes for sharing, so no screen can forget to. Nothing is ever hard-deleted: a removed event or schedule is
// marked removed, which is what lets a deletion travel to Nexus Desk and be undone.
(function (root) {
  'use strict';
  const U = root.NexusUtil, E = root.NexusEvents, S = root.NexusSync, C = root.NexusCalSync, T = root.NexusTimetable;
  // 'nx:cal' is the calendar kept before events belonged to an account (and the calendar of a browser that has never
  // met a Schoology account). Nothing assumes who its events belong to: it stays as it is, and an account chooses
  // whether to take them. A confirmed account's own calendar is 'nx:cal:<scope>'.
  const KEY = 'nx:cal';
  const keyFor = (scope) => (scope ? KEY + ':' + scope : KEY);
  const LIMITS = { events: 5000, timetables: 60, values: 50000 };
  const VIEWS = ['month', 'week', 'day', 'agenda'];
  const FILTERS = ['assignments', 'school', 'personal'];

  const empty = () => ({ v: 1, legacy: '', events: {}, timetables: {}, prefs: { view: 'month', hide: [], hiddenCourses: [], links: {}, weekStart: 1, dayStart: 7, dayEnd: 21 }, shared: { on: false, values: {} } });

  function sanitizeTimetable(t) {
    if (!U.isObject(t) || typeof t.id !== 'string' || !/^[\w-]{1,64}$/.test(t.id) || !T || T.parse(t.start) === null || typeof t.name !== 'string') return null;
    const clean = JSON.parse(JSON.stringify(t));           // plain data only; the engine reads it defensively
    clean.id = t.id.toLowerCase(); clean.name = t.name.slice(0, 80);
    if (clean.end && T.parse(clean.end) === null) delete clean.end;
    for (const k of ['classes', 'activities', 'templates', 'periods', 'exceptions', 'rotationDays', 'anchors']) clean[k] = Array.isArray(clean[k]) ? clean[k].slice(0, 400) : [];
    clean.schoolWeekdays = (Array.isArray(clean.schoolWeekdays) ? clean.schoolWeekdays : [2, 3, 4, 5, 6]).filter((d) => d >= 1 && d <= 7);
    clean.pattern = clean.pattern === 'weekly' ? 'weekly' : 'rotation';
    clean.cycleWeeks = Math.min(8, Math.max(1, Math.floor(clean.cycleWeeks) || 1));
    clean.weeklyTemplates = U.isObject(clean.weeklyTemplates) ? clean.weeklyTemplates : {};
    if (typeof clean.modifiedAt !== 'number') clean.modifiedAt = 0;
    return clean;
  }

  function sanitize(input) {
    const out = empty();
    if (!U.isObject(input)) return out;
    out.legacy = input.legacy === 'added' || input.legacy === 'dismissed' ? input.legacy : '';
    for (const e of Object.values(U.isObject(input.events) ? input.events : {}).slice(0, LIMITS.events)) {
      const clean = E.sanitize(e); if (clean) { clean.modifiedAt = Number.isFinite(e.modifiedAt) ? e.modifiedAt : 0; clean.createdAt = Number.isFinite(e.createdAt) ? e.createdAt : clean.modifiedAt; out.events[clean.id] = clean; }
    }
    for (const t of Object.values(U.isObject(input.timetables) ? input.timetables : {}).slice(0, LIMITS.timetables)) { const clean = sanitizeTimetable(t); if (clean) out.timetables[clean.id] = clean; }
    const p = U.isObject(input.prefs) ? input.prefs : {};
    out.prefs = { view: VIEWS.includes(p.view) ? p.view : 'month', hide: (Array.isArray(p.hide) ? p.hide : []).filter((x) => FILTERS.includes(x)),
      hiddenCourses: (Array.isArray(p.hiddenCourses) ? p.hiddenCourses : []).filter((x) => typeof x === 'string' && x.length < 40).slice(0, 200),
      // Which Schoology course a class of the schedule is: { class id: course id }. It stays here, since course numbers mean nothing to another app's schedule.
      links: Object.fromEntries(Object.entries(U.isObject(p.links) ? p.links : {}).filter(([k, v]) => /^[\w-]{1,64}$/.test(k) && /^[\w-]{1,40}$/.test(String(v))).slice(0, 400).map(([k, v]) => [k.toLowerCase(), String(v)])),
      weekStart: p.weekStart === 2 ? 2 : 1, dayStart: U.clamp(Math.floor(p.dayStart) || 7, 0, 12), dayEnd: U.clamp(Math.floor(p.dayEnd) || 21, 13, 24) };
    const sh = U.isObject(input.shared) ? input.shared : {};
    const values = {};
    if (U.isObject(sh.values)) for (const [k, e] of Object.entries(sh.values).slice(0, LIMITS.values)) {
      const cut = k.lastIndexOf('|');
      if (cut < 0 || !C.kindOf(k.slice(0, cut)) || !U.isObject(e) || !Array.isArray(e.at) || e.v === undefined) continue;
      values[k] = e.base ? { v: e.v, at: e.at, base: e.base } : { v: e.v, at: e.at };
    }
    out.shared = { on: sh.on === true, values };
    return out;
  }

  function create(area, { replica, key = KEY }) {
    async function read() { const r = await area.get(key); return sanitize(r[key]); }
    async function write(cal) { await area.set({ [key]: cal }); }
    // Changes are applied one at a time, so two quick edits can never overwrite each other.
    let queue = Promise.resolve();
    /** change(cal) edits the copy it is given and may return a value. quiet: do not stamp (restores, applying the other side). */
    function mutate(change, { quiet = false, now = Date.now() } = {}) {
      const run = queue.then(async () => {
        const cal = await read();
        const before = JSON.parse(JSON.stringify({ events: cal.events, timetables: cal.timetables }));
        const result = await change(cal);
        const by = cal.shared.on && !quiet ? await replica() : null;
        for (const [id, e] of Object.entries(cal.events)) {
          const was = before.events[id];
          if (JSON.stringify(was) === JSON.stringify(e)) continue;
          if (!quiet) { e.modifiedAt = now; if (!was) e.createdAt = e.createdAt || now; }
          if (by) C.capture(S, cal.shared, C.eventKey(id), was || null, e, C.eventFields, by, now, was ? {} : E.inherited(e, before.events, cal.events, C.eventFields));
        }
        for (const [id, t] of Object.entries(cal.timetables)) {
          const was = before.timetables[id];
          if (JSON.stringify(was) === JSON.stringify(t)) continue;
          if (!quiet) t.modifiedAt = now;
          if (by) C.capture(S, cal.shared, C.scheduleKey(id), was || null, t, C.scheduleFields, by, now);
        }
        await write(cal);
        return result;
      });
      queue = run.catch(() => {});
      return run;
    }
    /** What to send: every value (a whole set is idempotent), and how many Desk has not yet confirmed. */
    async function outgoing() { const cal = await read(); return { wires: S.outgoing(cal.shared), pending: S.pending(cal.shared), on: cal.shared.on }; }
    /** Takes in what the other side saved. Returns how many things it changed here. */
    function absorb(wires, host, { agree = true } = {}) {
      return mutate((cal) => {
        const touched = new Set();
        for (const w of wires) {
          if (!C.isValid(w, host) || !S.isStamp(w.at) || w.at[0] > Date.now() + S.MAX_FUTURE) continue;
          S.merge(cal.shared.values, [w]);
          const mine = cal.shared.values[w.key + '|' + w.field];
          if (mine && agree) mine.base = w.at;
          touched.add(w.key);
        }
        const kept = {};
        for (const k of touched) { const id = k.slice(k.indexOf(':') + 1); kept[k] = cal.events[id] || cal.timetables[id] || null; }
        C.project(cal, cal.shared.values, touched);
        for (const k of touched) { const id = k.slice(k.indexOf(':') + 1), now = cal.events[id] || cal.timetables[id]; if (now && kept[k]) { now.modifiedAt = kept[k].modifiedAt; now.createdAt = kept[k].createdAt || now.createdAt; } else if (now) now.modifiedAt = Date.now(); if (now && now.deletedAt === 1) { const d = cal.shared.values[k + '|deleted']; now.deletedAt = d ? d.at[0] : 1; } }
        return touched.size;
      }, { quiet: true });
    }
    /** Turns sharing on: stamps what is already here as of when it was made, so it can be sent. */
    function enrol(by) {
      return mutate((cal) => { cal.shared.on = true; S.merge(cal.shared.values, C.enrolment(cal, by)); }, { quiet: true });
    }
    const disable = () => mutate((cal) => { cal.shared.on = false; cal.shared.values = {}; }, { quiet: true });
    return { read, mutate, outgoing, absorb, enrol, disable, KEY: key };
  }

  /** Everything the calendar needs for one stretch of days, in one list. */
  const active = (cal) => ({ events: Object.values(cal.events).filter((e) => !e.deletedAt), timetables: Object.values(cal.timetables).filter((t) => !t.deletedAt) });

  /** What an account is offered from the unclaimed calendar: the live events and schedules it holds. */
  const offered = (legacy, mine) => {
    const a = active(legacy);
    return { events: a.events.length, timetables: a.timetables.length, open: !!(a.events.length || a.timetables.length) && !(mine && mine.legacy) };
  };

  /** Copies the unclaimed calendar's events and schedules into an account's calendar. What the account already has wins. */
  function adopt(mine, legacy) {
    let events = 0, timetables = 0;
    for (const [id, e] of Object.entries(legacy.events)) if (!e.deletedAt && !mine.events[id]) { mine.events[id] = JSON.parse(JSON.stringify(e)); events++; }
    for (const [id, t] of Object.entries(legacy.timetables)) if (!t.deletedAt && !mine.timetables[id]) { mine.timetables[id] = JSON.parse(JSON.stringify(t)); timetables++; }
    mine.legacy = 'added';
    return { events, timetables };
  }

  root.NexusCalStore = { KEY, keyFor, offered, adopt, VIEWS, FILTERS, empty, sanitize, create, active };
})(globalThis);
