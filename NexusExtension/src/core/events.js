// Personal events: the model both Nexus products share, and how repeating ones expand into occurrences.
// An event is wall-clock ("floating"): 09:00 stays 09:00 when the clocks change or you travel. It follows Nexus Desk's
// recurrence rules; Contracts/event-vectors.json holds cases both languages answer identically.
//   { id, title, start, end, allDay, notes, location, category, recurrence, skipped, deletedAt }
//   timed:   start/end 'YYYY-MM-DDTHH:mm'         all day: start/end 'YYYY-MM-DD', end is the LAST day (inclusive)
//   recurrence: { frequency: daily|weekdays|weekly|monthly|yearly, interval, weekdays: [1..7], weekStart: 1|2, until: 'YYYY-MM-DD' }
//   skipped: occurrence starts removed from a repeating event ("delete just this one"); the date is what counts
(function (root) {
  'use strict';
  const U = root.NexusUtil;
  const CATEGORIES = ['personal', 'school', 'work', 'activity', 'appointment', 'other'];
  const LIMITS = { title: 200, notes: 4000, location: 200, skipped: 400, occurrences: 5000, days: 4000 };
  const MIN = 1440;

  const dayOf = (iso) => { const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(iso); return Date.UTC(+m[1], +m[2] - 1, +m[3]) / 86400000; };
  const dayIso = (n) => new Date(n * 86400000).toISOString().slice(0, 10);
  const valid = (s, timed) => (timed ? /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/ : /^\d{4}-\d{2}-\d{2}$/).test(String(s)) && dayIso(dayOf(s)) === String(s).slice(0, 10)
    && (!timed || (+s.slice(11, 13) < 24 && +s.slice(14, 16) < 60));
  /** Minutes since 1970-01-01 00:00 wall clock. */
  const wall = (s) => dayOf(s) * MIN + (s.length > 10 ? +s.slice(11, 13) * 60 + +s.slice(14, 16) : 0);
  const fromWall = (w) => { const d = Math.floor(w / MIN), r = w - d * MIN; return dayIso(d) + 'T' + String(Math.floor(r / 60)).padStart(2, '0') + ':' + String(r % 60).padStart(2, '0'); };
  const weekday = (day) => (((day % 7) + 7) % 7 + 4) % 7 + 1;       // 1 = Sunday
  const ymd = (day) => { const d = new Date(day * 86400000); return [d.getUTCFullYear(), d.getUTCMonth() + 1, d.getUTCDate()]; };
  const daysIn = (y, m) => new Date(Date.UTC(y, m, 0)).getUTCDate();
  /** The day n months / years after a day, clamped to the end of a short month (31 January + 1 month = 28 February). */
  function addMonths(day, n) { const [y, m, d] = ymd(day); const t = (y * 12 + (m - 1)) + n; const ny = Math.floor(t / 12), nm = t - ny * 12 + 1; return Date.UTC(ny, nm - 1, Math.min(d, daysIn(ny, nm))) / 86400000; }

  /** Length in minutes (timed) or days (all day). */
  const span = (e) => (e.allDay ? dayOf(e.end) - dayOf(e.start) : wall(e.end) - wall(e.start));

  /**
   * The occurrences of an event that touch [from, to) (wall-clock strings, dates or date-times).
   * Each: { start, end, occurrence } in the event's own form; `occurrence` is the start of that repeat as stored in `skipped`.
   */
  function occurrences(e, from, to) {
    if (!e || e.deletedAt) return [];
    const timed = !e.allDay, length = span(e);
    const lo = wall(from.length > 10 ? from : from + 'T00:00'), hi = wall(to.length > 10 ? to : to + 'T00:00');
    const startW = (s) => (timed ? wall(s) : dayOf(s) * MIN);
    const lengthW = timed ? length : (length + 1) * MIN;           // an all-day event covers its last day entirely
    const overlaps = (s) => s < hi && (s + lengthW > lo || s >= lo);
    const make = (s) => {
      const startStr = timed ? fromWall(s) : dayIso(Math.floor(s / MIN));
      const endStr = timed ? fromWall(s + length) : dayIso(Math.floor(s / MIN) + length);
      return { start: startStr, end: endStr, occurrence: startStr };
    };
    const rule = e.recurrence;
    if (!rule) return overlaps(startW(e.start)) ? [make(startW(e.start))] : [];
    // A series never happens twice in a day, so the date identifies a repeat: changing its time cannot bring a deleted one back.
    const skipped = new Set((e.skipped || []).map(dayOf));
    const untilW = rule.until ? dayOf(rule.until) * MIN + MIN - 1 : null;      // inclusive: the whole last day
    const interval = Math.max(1, rule.interval || 1);
    const first = startW(e.start), firstDay = Math.floor(first / MIN), timeOfDay = first - firstDay * MIN;
    const out = []; let count = 0;
    const emit = (s) => { if (!skipped.has(Math.floor(s / MIN)) && overlaps(s)) out.push(make(s)); };
    if (rule.frequency === 'weekly' && rule.weekdays && rule.weekdays.length) {
      const ws = rule.weekStart === 2 ? 2 : 1;
      const weekStartDay = firstDay - ((weekday(firstDay) - ws + 7) % 7);
      for (let week = 0; count < LIMITS.occurrences; week++) {
        const base = weekStartDay + week * interval * 7;
        if (base * MIN >= hi) break;
        for (const wd of [...rule.weekdays].sort((a, b) => a - b)) {
          const s = (base + ((wd - ws + 7) % 7)) * MIN + timeOfDay;
          if (s < first || (untilW !== null && s > untilW)) continue;
          emit(s); count++;
        }
      }
      return out.sort((a, b) => (a.start < b.start ? -1 : a.start > b.start ? 1 : 0));
    }
    let day = firstDay;
    while (count < LIMITS.occurrences) {
      const s = day * MIN + timeOfDay;
      if (s >= hi || (untilW !== null && s > untilW)) break;
      emit(s); count++;
      if (rule.frequency === 'monthly') day = addMonths(firstDay, count * interval);
      else if (rule.frequency === 'yearly') day = addMonths(firstDay, count * interval * 12);
      else if (rule.frequency === 'weekly') day += 7 * interval;
      else if (rule.frequency === 'weekdays') { do { day++; } while (weekday(day) === 1 || weekday(day) === 7); }
      else day += interval;
    }
    return out;
  }

  /** Every occurrence on one day (all-day and multi-day events included), ordered all-day first, then by time. */
  function on(events, date) {
    const next = dayIso(dayOf(date) + 1), out = [];
    for (const e of events || []) for (const o of occurrences(e, date, next)) out.push({ event: e, ...o });
    return out.sort((a, b) => (a.event.allDay === b.event.allDay ? (a.start < b.start ? -1 : a.start > b.start ? 1 : 0) : a.event.allDay ? -1 : 1));
  }

  // ---- changes: each returns the new event(s); nothing is edited in place
  const uuid = () => { const b = root.crypto.getRandomValues(new Uint8Array(16)); b[6] = (b[6] & 15) | 64; b[8] = (b[8] & 63) | 128; const h = [...b].map((x) => x.toString(16).padStart(2, '0')).join(''); return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20)}`; };
  /** Moves the date of an occurrence by whole days and gives it a time of day (or none, for all day). */
  const restamp = (s, days, minute) => (minute === null ? dayIso(dayOf(s) + days) : fromWall((dayOf(s) + days) * MIN + minute));
  const minuteOf = (s) => (s.length > 10 ? +s.slice(11, 13) * 60 + +s.slice(14, 16) : 0);
  const shiftWeekdays = (list, days) => list.map((w) => ((w - 1 + days) % 7 + 7) % 7 + 1).sort((a, b) => a - b);
  const endBefore = (e, day) => Object.assign({}, e, { recurrence: Object.assign({}, e.recurrence, { until: dayIso(day - 1) }) });
  /** Which repeats a choice really covers: "this and following" from the first one is all of them. */
  const realScope = (e, occurrence, scope) => (!e.recurrence || (scope === 'following' && dayOf(occurrence) <= dayOf(e.start)) ? 'all' : scope);

  /** Deletes one repeat, it and the later ones, or everything. Returns the event as it should now be stored. */
  function remove(e, occurrence, scope, now) {
    const real = occurrence ? realScope(e, occurrence, scope) : 'all';
    if (real === 'all') return Object.assign({}, e, { deletedAt: now });
    if (real === 'following') return endBefore(e, dayOf(occurrence));
    return Object.assign({}, e, { skipped: [...(e.skipped || []).filter((s) => dayOf(s) !== dayOf(occurrence)), occurrence].slice(-LIMITS.skipped) });
  }

  /**
   * The name of what becomes of one repeat ('this') or of a series from one day on ('from'). It follows from the series and the day, so two
   * devices that change the same repeat before they have heard of each other mean one event, not two (EventSeries.name in Swift).
   */
  function nameOf(kind, id, date) {
    const fnv = (t, h) => { for (let i = 0; i < t.length; i++) h = BigInt.asUintN(64, (h ^ BigInt(t.charCodeAt(i))) * 0x100000001b3n); return h.toString(16).padStart(16, '0'); };
    const seed = `${kind}|${String(id).toLowerCase()}|${date}`, h = fnv(seed, 0xcbf29ce484222325n) + fnv(seed + '|2', 0x84222325cbf29ce4n);
    return `${h.slice(0, 8)}-${h.slice(8, 12)}-8${h.slice(13, 16)}-${((parseInt(h[16], 16) & 3) | 8).toString(16)}${h.slice(17, 20)}-${h.slice(20)}`;
  }
  const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
  /** Whether two events read the same, whatever else is noted beside them (when they were made or changed). */
  const alike = (a, b) => ['title', 'start', 'end', 'allDay', 'notes', 'location', 'category'].every((k) => a[k] === b[k]) && same(a.recurrence || null, b.recurrence || null);

  /**
   * Changes one repeat, it and the later ones, or the whole series. `edit` gets the chosen repeat as an event of its own with the
   * series' rule, and returns it as it should read. Returns { events: what to store, id: the event that now holds that repeat }.
   * A series moves by the days the chosen repeat moved and takes its time and length; repeats that were deleted stay deleted.
   * `all`: every event by id. Something may have arrived since the editor was opened: a repeat somebody changed already is changed further
   * instead of becoming a second one, a series cut in two is followed into its later part, and what was deleted meanwhile comes back when
   * something was really changed. Nexus Desk does the same (EventSeries.swift, Contracts/event-edit-vectors.json).
   */
  function change(e, occurrence, scope, edit, all = {}) {
    if (!e.recurrence) { const next = edit(e); return alike(next, e) ? { events: [], id: e.id } : { events: [Object.assign({}, next, { id: e.id, skipped: [], deletedAt: null })], id: e.id }; }
    const until = e.recurrence.until;
    if (occurrence && until && dayOf(occurrence) > dayOf(until)) { const later = all[nameOf('from', e.id, dayIso(dayOf(until) + 1))]; if (later && later.id !== e.id) return change(later, occurrence, scope, edit, all); }
    // The day says which repeat it is; its time is the one the series has now.
    const at = occurrence ? restamp(occurrence, 0, e.allDay ? null : minuteOf(e.start)) : e.start, date = at.slice(0, 10), real = realScope(e, at, scope), length = span(e);
    const fresh = (kind) => { const n = nameOf(kind, e.id, date); return all[n] && !all[n].deletedAt ? uuid() : n; };      // unless another repeat that once stood on this day has it
    if (real === 'this' && (e.skipped || []).some((s) => dayOf(s) === dayOf(at))) {
      const one = all[nameOf('this', e.id, date)];
      if (one) { const next = edit(one); return alike(next, one) ? { events: [], id: one.id } : { events: [Object.assign({}, next, { id: one.id, recurrence: null, skipped: [], deletedAt: null })], id: one.id }; }
    }
    const chosen = Object.assign({}, e, { start: at, end: e.allDay ? dayIso(dayOf(at) + length) : fromWall(wall(at) + length), skipped: [], recurrence: JSON.parse(JSON.stringify(e.recurrence)) });
    const next = edit(chosen);
    if (e.deletedAt && alike(next, chosen)) return { events: [], id: e.id };
    if (real === 'this') {
      const one = Object.assign({}, next, { id: fresh('this'), recurrence: null, skipped: [], deletedAt: null });
      return { events: e.deletedAt ? [one] : [remove(e, at, 'this'), one], id: one.id };
    }
    let days = dayOf(next.start) - dayOf(at);
    if (real === 'all' && e.recurrence.frequency === 'weekdays') days = 0;      // Monday to Friday stays Monday to Friday
    const rule = next.recurrence ? Object.assign({}, next.recurrence) : null, minute = next.allDay ? null : minuteOf(next.start), size = span(next);
    if (rule && days) {
      const was = e.recurrence;
      if (rule.frequency === 'weekly' && was.weekdays && JSON.stringify(rule.weekdays) === JSON.stringify(was.weekdays)) rule.weekdays = shiftWeekdays(was.weekdays, days);
      if (was.until && rule.until === was.until) rule.until = dayIso(dayOf(was.until) + days);
    }
    const start = restamp(real === 'all' ? e.start : at, days, minute);
    const kept = (e.skipped || []).filter((s) => real === 'all' || dayOf(s) >= dayOf(at)).map((s) => restamp(s, days, minute));
    const out = Object.assign({}, next, { start, end: next.allDay ? dayIso(dayOf(start) + size) : fromWall(wall(start) + size), recurrence: rule, skipped: rule ? kept : [], deletedAt: null });
    if (real === 'all') return { events: [Object.assign(out, { id: e.id })], id: e.id };
    Object.assign(out, { id: fresh('from') });
    return { events: e.deletedAt ? [out] : [endBefore(e, dayOf(at)), out], id: out.id };
  }

  /** What was changed in an editor, and only that: `opened` is the event as it was when the editor opened. When it happens is one choice. */
  function patchOf(edited, opened) {
    const patch = {};
    for (const k of ['title', 'notes', 'location', 'category', 'recurrence']) if (!same(edited[k] || null, opened[k] || null)) patch[k] = edited[k] === undefined ? null : edited[k];
    if (['start', 'end', 'allDay'].some((k) => edited[k] !== opened[k])) for (const k of ['start', 'end', 'allDay']) patch[k] = edited[k];
    return patch;
  }

  /**
   * The values a new event took over unchanged from the series it came out of: { field: the slot whose stamp it keeps }. Without that, the
   * untouched title of one device's change would win over the title that was really changed on the other.
   */
  function inherited(e, before, after, fields) {
    for (const s of Object.values(before)) {
      const now = s.recurrence && after[s.id]; if (!now) continue;
      const until = now.recurrence && now.recurrence.until;
      let day = (now.skipped || []).map((x) => x.slice(0, 10)).find((d) => nameOf('this', s.id, d) === e.id), one = !!day;
      if (!day && until && nameOf('from', s.id, dayIso(dayOf(until) + 1)) === e.id) day = dayIso(dayOf(until) + 1);
      if (!day) continue;
      const start = restamp(day, 0, s.allDay ? null : minuteOf(s.start)), was = fields(Object.assign({}, s, { start, end: s.allDay ? dayIso(dayOf(start) + span(s)) : fromWall(wall(start) + span(s)) })), is = fields(e), out = {};
      for (const f of ['title', 'start', 'end', 'allDay', 'notes', 'location', 'category', ...(one ? [] : ['rule'])]) if (same(was[f], is[f])) out[f] = 'ev:' + s.id + '|' + f;
      return out;
    }
    return {};
  }

  /**
   * What a drag on the calendar means. `mode`: 'move' (start and end are the repeat being moved), 'end' (its lower edge) or 'create'.
   * grabDay and grabMinute are where the pointer went down, day and minute where it is; minute is null where there are no hours (the
   * month), or for a press without a drag. Fifteen-minute steps. Returns { start, end } in the event's own form.
   * Nexus Desk does the same (CalendarDrag.swift, Contracts/calendar-drag-vectors.json).
   */
  function drag({ mode, start, end, grabDay, grabMinute, day, minute }) {
    const STEP = 15, near = (m) => Math.floor(m / STEP + 0.5) * STEP, within = (m) => Math.max(0, Math.min(MIN, m)), d0 = dayOf(grabDay);
    if (mode === 'create') {
      const a = Math.min(MIN - STEP, Math.floor(within(grabMinute) / STEP) * STEP);
      if (minute === null || minute === undefined) return { start: fromWall(d0 * MIN + a), end: fromWall(d0 * MIN + a + 60) };
      const lo = Math.min(MIN - STEP, Math.floor(within(Math.min(grabMinute, minute)) / STEP) * STEP), hi = Math.max(lo + STEP, Math.ceil(within(Math.max(grabMinute, minute)) / STEP) * STEP);
      return { start: fromWall(d0 * MIN + lo), end: fromWall(d0 * MIN + hi) };
    }
    if (mode === 'end') return { start, end: fromWall(Math.max(wall(start) + STEP, d0 * MIN + near(within(minute)))) };
    const days = dayOf(day) - d0;
    if (start.length === 10) return { start: dayIso(dayOf(start) + days), end: dayIso(dayOf(end) + days) };
    let s = wall(start) + days * MIN;
    if (minute !== null && minute !== undefined && grabMinute !== null) {
      s += near(minute - grabMinute);
      if (dayOf(start) === d0) s = Math.max(dayOf(day) * MIN, Math.min(dayOf(day) * MIN + MIN - STEP, s));    // it stays on the day it is dropped on
    }
    return { start: fromWall(s), end: fromWall(s + wall(end) - wall(start)) };
  }

  const text = (v, max) => (typeof v === 'string' ? v.slice(0, max) : '');
  /** A safe copy of anything read from storage or another app; null if it is not an event. */
  function sanitize(v) {
    if (!U.isObject(v) || typeof v.id !== 'string' || !/^[\w-]{1,64}$/.test(v.id)) return null;
    const allDay = v.allDay === true;
    if (!valid(v.start, !allDay) || !valid(v.end, !allDay)) return null;
    const out = { id: v.id.toLowerCase(), title: text(v.title, LIMITS.title) || 'Untitled', start: v.start, end: v.end, allDay,
      notes: text(v.notes, LIMITS.notes), location: text(v.location, LIMITS.location), category: CATEGORIES.includes(v.category) ? v.category : 'personal',
      recurrence: null, skipped: [], deletedAt: Number.isFinite(v.deletedAt) ? v.deletedAt : null };
    if (span(out) < 0) out.end = out.start;
    const r = v.recurrence;
    if (U.isObject(r) && ['daily', 'weekdays', 'weekly', 'monthly', 'yearly'].includes(r.frequency)) {
      out.recurrence = { frequency: r.frequency, interval: Math.min(99, Math.max(1, Math.floor(Number(r.interval)) || 1)) };
      if (r.frequency === 'weekly' && Array.isArray(r.weekdays)) { const w = [...new Set(r.weekdays.map(Number).filter((x) => x >= 1 && x <= 7))].sort(); if (w.length) out.recurrence.weekdays = w; }
      if (r.weekStart === 1 || r.weekStart === 2) out.recurrence.weekStart = r.weekStart;
      if (valid(r.until, false)) out.recurrence.until = r.until;
    }
    if (Array.isArray(v.skipped)) out.skipped = v.skipped.filter((s) => typeof s === 'string' && valid(s, s.length > 10)).slice(0, LIMITS.skipped);
    return out;
  }

  root.NexusEvents = { CATEGORIES, LIMITS, dayOf, dayIso, wall, fromWall, weekday, valid, span, occurrences, on, remove, change, patchOf, inherited, nameOf, drag, sanitize, uuid };
})(globalThis);
