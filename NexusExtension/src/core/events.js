// Personal events: the model both Nexus products share, and how repeating ones expand into occurrences.
// An event is wall-clock ("floating"): 09:00 stays 09:00 when the clocks change or you travel. It follows Nexus Desk's
// recurrence rules; Contracts/event-vectors.json holds cases both languages answer identically.
//   { id, title, start, end, allDay, notes, location, category, recurrence, skipped, deletedAt }
//   timed:   start/end 'YYYY-MM-DDTHH:mm'         all day: start/end 'YYYY-MM-DD', end is the LAST day (inclusive)
//   recurrence: { frequency: daily|weekdays|weekly|monthly|yearly, interval, weekdays: [1..7], weekStart: 1|2, until: 'YYYY-MM-DD' }
//   skipped: occurrence starts removed from a repeating event ("delete just this one")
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
    const skipped = new Set((e.skipped || []).map(String));
    const untilW = rule.until ? dayOf(rule.until) * MIN + MIN - 1 : null;      // inclusive: the whole last day
    const interval = Math.max(1, rule.interval || 1);
    const first = startW(e.start), firstDay = Math.floor(first / MIN), timeOfDay = first - firstDay * MIN;
    const out = []; let count = 0;
    const emit = (s) => { if (!skipped.has(make(s).occurrence) && overlaps(s)) out.push(make(s)); };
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
  const shift = (e, deltaMinutes, deltaDays) => {
    const out = Object.assign({}, e);
    if (e.allDay) { out.start = dayIso(dayOf(e.start) + deltaDays); out.end = dayIso(dayOf(e.end) + deltaDays); }
    else { out.start = fromWall(wall(e.start) + deltaMinutes); out.end = fromWall(wall(e.end) + deltaMinutes); }
    return out;
  };
  /** "Delete this one": the occurrence is remembered as skipped. A single event is simply deleted. */
  function skipOccurrence(e, occurrence, now) {
    if (!e.recurrence) return Object.assign({}, e, { deletedAt: now });
    return Object.assign({}, e, { skipped: [...(e.skipped || []), occurrence].slice(-LIMITS.skipped) });
  }
  /** Edit only one repeat: it is skipped in the series and becomes an event of its own. */
  function detach(e, occurrence, edit) {
    const base = Object.assign({}, e, { id: uuid(), recurrence: null, skipped: [], deletedAt: null });
    const moved = e.allDay ? shift(base, 0, dayOf(occurrence) - dayOf(e.start)) : shift(base, wall(occurrence) - wall(e.start), 0);
    return { series: skipOccurrence(e, occurrence), one: edit(moved) };
  }
  /** Edit this and all later repeats: the old series ends the day before, a new one starts here. */
  function splitFuture(e, occurrence, edit) {
    const day = dayOf(occurrence);
    const old = Object.assign({}, e, { recurrence: Object.assign({}, e.recurrence, { until: dayIso(day - 1) }) });
    const moved = e.allDay ? shift(e, 0, day - dayOf(e.start)) : shift(e, wall(occurrence) - wall(e.start), 0);
    const future = edit(Object.assign({}, moved, { id: uuid(), skipped: (e.skipped || []).filter((s) => s >= occurrence), deletedAt: null }));
    return { series: old, future };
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

  root.NexusEvents = { CATEGORIES, LIMITS, dayOf, dayIso, wall, fromWall, weekday, valid, span, occurrences, on, shift, skipOccurrence, detach, splitFuture, sanitize, uuid };
})(globalThis);
