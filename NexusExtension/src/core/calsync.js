// How calendar events, school schedules and course colours travel between Nexus Desk and the extension.
// Each thing is a set of small stamped values (see sync.js); this file says which values make up each thing and how
// they merge. The same mapping is Shared/Sources/NexusCore/Sync/CalendarValues.swift; Contracts/calendar-sync-vectors.json
// is run by both. See docs/sync.md.
//
//   event      key ev:<id>   fields: title start end allDay notes location category rule deleted, and skip:<occurrence>
//   schedule   key tt:<id>   fields: scalars, whole lists (weekdays rotation weekly anchors removedIDs removedPeriods)
//                            and one field per element (class:<id> activity:<id> template:<id> period:<label> exception:<id>)
//   colour     key crs:<school>/<course number>   field: color
//
// Merge rules (every field keeps the value with the newer stamp, but what a "field" is differs per kind):
//   * An event edited in two places keeps both edits when they touched different fields.
//   * A repeat skipped on one side stays skipped (each skipped repeat is its own field).
//   * A deleted event stays deleted. Edits made elsewhere do not bring it back; only restoring it does (a later stamp). Saving an editor
//     that was open while the deletion arrived is such a later stamp.
//   * A schedule is merged by element: two people adding different classes or exceptions keep both; changing the same
//     class, template or the rotation order on both sides keeps the later one, whole.
(function (root) {
  'use strict';
  const U = root.NexusUtil, E = root.NexusEvents;

  const EVENT_SCALARS = ['title', 'start', 'end', 'allDay', 'notes', 'location', 'category'];
  const TT_SCALARS = ['name', 'start', 'end', 'pattern', 'cycleWeeks', 'defaultClosure', 'parentID', 'periodKind', 'inherits', 'ownDays', 'restartRotation', 'archivedAt'];
  const TT_LISTS = { schoolWeekdays: 'weekdays', rotationDays: 'rotation', weeklyTemplates: 'weekly', anchors: 'anchors', removedIDs: 'removedIDs', removedPeriods: 'removedPeriods' };
  const TT_ELEMENTS = { classes: ['class', (x) => x.id], activities: ['activity', (x) => x.id], templates: ['template', (x) => x.id], periods: ['period', (x) => String(x.label).toLowerCase()], exceptions: ['exception', (x) => x.id] };
  const UUID = '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}';
  const clone = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)));
  const lowId = (s) => String(s).toLowerCase();

  // ---------- keys
  const eventKey = (id) => 'ev:' + lowId(id);
  const scheduleKey = (id) => 'tt:' + lowId(id);
  const colourKey = (host, courseNumber) => /^\d{4,20}$/.test(String(courseNumber)) ? `crs:${String(host).toLowerCase()}/${courseNumber}` : null;
  const kindOf = (key) => (/^ev:/.test(key) ? 'event' : /^tt:/.test(key) ? 'schedule' : /^crs:/.test(key) ? 'colour' : /^sgy:/.test(key) ? 'assignment' : null);

  // ---------- entity -> fields
  /** An event as the values that describe it. Absent optional things are null, so removing one is a value too. */
  function eventFields(e) {
    const f = {};
    for (const k of EVENT_SCALARS) f[k] = clone(e[k]);
    f.rule = e.recurrence ? clone(e.recurrence) : null;
    for (const s of e.skipped || []) f['skip:' + s] = true;
    f.deleted = !!e.deletedAt;
    return f;
  }
  function scheduleFields(t) {
    const f = {};
    for (const k of TT_SCALARS) f[k] = t[k] === undefined ? null : clone(t[k]);
    for (const [k, name] of Object.entries(TT_LISTS)) f[name] = t[k] === undefined ? null : clone(t[k]);
    for (const [k, [prefix, id]] of Object.entries(TT_ELEMENTS)) for (const x of t[k] || []) f[prefix + ':' + id(x)] = clone(x);
    f.deleted = !!t.deletedAt;
    return f;
  }

  // ---------- fields -> entity (null while a required field has not arrived)
  function eventFrom(id, v) {
    const need = ['title', 'start', 'end', 'allDay'];
    if (need.some((k) => v[k] === undefined || v[k] === null)) return null;
    const e = { id: lowId(id), recurrence: v.rule || null, skipped: [], deletedAt: v.deleted === true ? 1 : null };
    for (const k of EVENT_SCALARS) if (v[k] !== undefined && v[k] !== null) e[k] = v[k];
    for (const [k, val] of Object.entries(v)) if (k.startsWith('skip:') && val === true) e.skipped.push(k.slice(5));
    e.skipped.sort();
    return E ? E.sanitize(e) : e;
  }
  function scheduleFrom(id, v) {
    if (['name', 'start'].some((k) => v[k] === undefined || v[k] === null)) return null;
    const t = { id: lowId(id), classes: [], activities: [], templates: [], periods: [], exceptions: [] };
    for (const k of TT_SCALARS) if (v[k] !== undefined && v[k] !== null) t[k] = clone(v[k]);
    for (const [k, name] of Object.entries(TT_LISTS)) if (v[name] !== undefined && v[name] !== null) t[k] = clone(v[name]);
    for (const [k, [prefix]] of Object.entries(TT_ELEMENTS)) {
      const rows = Object.entries(v).filter(([f, val]) => f.startsWith(prefix + ':') && val !== null && val !== undefined).sort(([a], [b]) => (a < b ? -1 : 1));
      t[k] = rows.map(([, val]) => clone(val));
    }
    // Exceptions keep the order they were made in: the last covering one wins.
    t.exceptions.sort((a, b) => (a.createdAt || 0) - (b.createdAt || 0) || (a.id < b.id ? -1 : 1));
    if (v.deleted === true) t.deletedAt = 1;
    return t;
  }

  // ---------- values
  const same = (a, b) => JSON.stringify(a === undefined ? null : a) === JSON.stringify(b === undefined ? null : b);
  /**
   * Stamps what changed between two states of one thing. `store` is { values } (see sync.js); `kindFields` maps an
   * entity to its fields. A field that existed and is now gone becomes null (an element removed). `from`: see NexusEvents.inherited.
   */
  function capture(S, store, key, before, after, kindFields, replica, now, from = {}) {
    const a = before ? kindFields(before) : {}, b = after ? kindFields(after) : {};
    let seen = Object.values(store.values).reduce((n, e) => (!n || S.compare(e.at, n) > 0 ? e.at : n), null);
    const changed = [];
    for (const f of new Set([...Object.keys(a), ...Object.keys(b)])) {
      const was = a[f], is = b[f] === undefined ? null : b[f];
      if (same(was, is) && (before || store.values[key + '|' + f])) continue;
      if (!before && is === null) continue;
      const mine = store.values[key + '|' + f];
      if (mine && same(mine.v, is)) continue;
      const old = from[f] && store.values[from[f]];
      if (old) { changed.push({ key, field: f, value: is, at: old.at }); continue; }      // taken over from its series, not chosen now
      const at = S.nextStamp(seen, replica, now); seen = at;
      changed.push({ key, field: f, value: is, at });
    }
    S.merge(store.values, changed);
    return changed;
  }

  /** The fields of every thing under one key, from the stored values. */
  function gather(values) {
    const things = {};
    for (const [slot, e] of Object.entries(values)) {
      const cut = slot.lastIndexOf('|'), key = slot.slice(0, cut), field = slot.slice(cut + 1);
      if (!kindOf(key)) continue;
      (things[key] = things[key] || {})[field] = e.v;
    }
    return things;
  }

  /** Writes what the values say into `cal` ({ events, timetables }), for the keys in `only` (a Set) or all. */
  function project(cal, values, only) {
    for (const [key, v] of Object.entries(gather(values))) {
      if (only && !only.has(key)) continue;
      const kind = kindOf(key);
      if (kind === 'event') { const e = eventFrom(key.slice(3), v); if (e) cal.events[e.id] = e; }
      else if (kind === 'schedule') { const t = scheduleFrom(key.slice(3), v); if (t) cal.timetables[t.id] = t; }
    }
  }

  /** Stamps every event and schedule that is already here, as of its own modified time (first connection). */
  function enrolment(cal, replica) {
    const out = [];
    const put = (key, fields, at) => { for (const [f, v] of Object.entries(fields)) if (v !== null || f === 'deleted') out.push({ key, field: f, value: v, at: [Math.max(0, Math.round(Number(at)) || 0), 0, replica] }); };
    for (const e of Object.values(cal.events || {})) put(eventKey(e.id), eventFields(e), e.modifiedAt);
    for (const t of Object.values(cal.timetables || {})) put(scheduleKey(t.id), scheduleFields(t), t.modifiedAt);
    return out;
  }

  const FIELD = /^[a-zA-Z][a-zA-Z0-9:._ -]{0,63}$/;
  /** Whether a value from the other side is safe to take. Hosts: only the one linked school. */
  function isValid(w, host) {
    if (!w || typeof w.key !== 'string' || typeof w.field !== 'string' || !FIELD.test(w.field) || w.value === undefined) return false;
    const kind = kindOf(w.key);
    if (kind === 'event') return new RegExp('^ev:' + UUID + '$').test(w.key) && validEventValue(w.field, w.value);
    if (kind === 'schedule') return new RegExp('^tt:' + UUID + '$').test(w.key) && JSON.stringify(w.value).length <= 20000;
    if (kind === 'colour') return w.key.startsWith(`crs:${host}/`) && w.field === 'color' && (w.value === null || /^#[0-9a-fA-F]{6}$/.test(w.value));
    return false;
  }
  function validEventValue(field, v) {
    if (field === 'deleted' || field === 'allDay' || field.startsWith('skip:')) return typeof v === 'boolean';
    if (field === 'rule') return v === null || U.isObject(v);
    if (EVENT_SCALARS.includes(field)) return typeof v === 'string' && v.length <= 4000;
    return false;
  }

  root.NexusCalSync = { eventKey, scheduleKey, colourKey, kindOf, eventFields, scheduleFields, eventFrom, scheduleFrom, capture, gather, project, enrolment, isValid, EVENT_SCALARS, TT_SCALARS };
})(globalThis);
