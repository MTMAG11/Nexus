// The school day, from a calendar file the student imports (.ics). It stays on this device, nothing is fetched, and
// nothing is filled in: what the file does not say is not shown. Period names come from the file; which course a period
// is comes from the student, or from a name that is exactly one of their courses.
(function (root) {
  'use strict';
  const U = root.NexusUtil;
  const DAY = 86400000;
  const LIMITS = { fileChars: 3_000_000, events: 3000, names: 80 };
  const WEEKDAYS = ['SU', 'MO', 'TU', 'WE', 'TH', 'FR', 'SA'];

  const unfold = (text) => String(text || '').replace(/\r?\n[ \t]/g, '').split(/\r?\n/);
  const unescape = (v) => v.replace(/\\n/gi, ' ').replace(/\\([,;\\])/g, '$1').replace(/\s+/g, ' ').trim();

  /** "20261216T083000[Z]" -> wall-clock time as a UTC number, plus whether it is absolute. null for dates without times. */
  function stamp(value) {
    const m = /^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})?(Z?)$/.exec(String(value || '').trim());
    return m ? { wall: Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +(m[6] || 0)), utc: m[7] === 'Z' } : null;
  }

  /** UTC, the school's own clock (no zone), or a zone this browser knows. */
  const knownZone = (zone) => !zone || zone === 'UTC' || root.NexusAssignments.zoneOffset(zone, 0) !== null;

  /**
   * { ok, events: [{ n, s, e, z, r, x }], skipped, partial } — s/e are wall-clock numbers in zone z ('' = the school's,
   * 'UTC'). `partial` counts entries that list extra dates (RDATE), which are not read: their other dates are shown.
   */
  function parse(text) {
    if (String(text || '').length > LIMITS.fileChars) return { ok: false, why: 'That file is too large.', events: [] };
    if (!/BEGIN:VCALENDAR/i.test(text)) return { ok: false, why: 'That is not a calendar (.ics) file.', events: [] };
    const events = [], moved = [];
    let cur = null, depth = 0, skipped = 0, unzoned = 0, partial = 0;
    for (const line of unfold(text)) {
      if (/^BEGIN:VEVENT/i.test(line)) { cur = { x: [] }; depth = 0; continue; }
      if (!cur) continue;
      if (/^BEGIN:/i.test(line)) { depth++; continue; }
      if (/^END:VEVENT/i.test(line)) {
        if (cur.s !== undefined && !knownZone(cur.z)) unzoned++;
        else if (cur.s !== undefined && !cur.mixed && cur.e > cur.s && cur.e - cur.s <= 12 * 3600000 && cur.n && cur.status !== 'CANCELLED') {
          if (cur.extra) partial++;
          events.push({ n: cur.n.slice(0, 80), s: cur.s, e: cur.e, z: cur.z, r: cur.r || null, x: cur.x.slice(0, 400), u: cur.u, ...(cur.l ? { l: cur.l } : {}) });
        } else skipped++;
        if (cur.rid !== undefined && cur.u) moved.push([cur.u, cur.rid]);      // one occurrence replaced or cancelled
        cur = null; continue;
      }
      if (/^END:/i.test(line)) { depth--; continue; }
      if (depth > 0) continue;                                                   // alarms and the like
      const at = line.indexOf(':'); if (at < 0) continue;
      const [key, ...params] = line.slice(0, at).split(';'); const value = line.slice(at + 1);
      const zone = (params.find((p) => /^TZID=/i.test(p)) || '').slice(5).replace(/^"|"$/g, '');
      const name = key.toUpperCase();
      if (name === 'SUMMARY') cur.n = unescape(value);
      else if (name === 'LOCATION') cur.l = unescape(value).slice(0, 60);
      else if (name === 'UID') cur.u = value.slice(0, 200);
      else if (name === 'STATUS') cur.status = value.trim().toUpperCase();
      else if (name === 'DTSTART' || name === 'DTEND') {
        const t = stamp(value); if (!t) continue;
        const z = t.utc ? 'UTC' : zone.slice(0, 60);
        if (name === 'DTSTART') { cur.s = t.wall; cur.z = z; } else { cur.e = t.wall; cur.ez = z; }
        // A start and an end in different zones would need both to be worked out; such an entry is left out.
        cur.mixed = cur.ez !== undefined && cur.z !== undefined && cur.ez !== cur.z;
      } else if (name === 'RDATE') cur.extra = true;
      else if (name === 'RECURRENCE-ID') { const t = stamp(value); if (t) cur.rid = t.wall; }
      else if (name === 'EXDATE') { for (const v of value.split(',')) { const t = stamp(v) || stamp(v + 'T000000'); if (t) cur.x.push(Math.floor(t.wall / DAY)); } }
      else if (name === 'RRULE') {
        const p = Object.fromEntries(value.split(';').map((kv) => kv.split('=')));
        const until = stamp(p.UNTIL) || stamp((p.UNTIL || '') + 'T235959');
        // Only the repeats a school timetable uses; anything else is left out rather than half understood.
        if ((p.FREQ === 'DAILY' || p.FREQ === 'WEEKLY') && !p.BYSETPOS && !p.BYMONTH && !p.BYMONTHDAY && !p.BYHOUR && !p.BYMINUTE && !p.BYYEARDAY && !p.BYWEEKNO) {
          cur.r = { f: p.FREQ, i: Math.max(1, Number(p.INTERVAL) || 1), until: until ? until.wall : 0, count: Math.max(0, Number(p.COUNT) || 0), days: (p.BYDAY || '').split(',').map((d) => WEEKDAYS.indexOf(d)).filter((d) => d >= 0), w: WEEKDAYS.indexOf(p.WKST) >= 0 ? WEEKDAYS.indexOf(p.WKST) : 1 };
        } else cur.status = 'CANCELLED';
      }
    }
    for (const [uid, day] of moved) for (const e of events) if (e.u === uid && e.r) e.x.push(Math.floor(day / DAY));
    for (const e of events) delete e.u;
    if (!events.length) return { ok: false, why: unzoned ? 'That calendar names a time zone this browser does not know, so its times cannot be read safely. Export it with standard time zones.' : 'No timed events were found in that file.', events: [] };
    events.sort((a, b) => b.s - a.s);
    return { ok: true, why: '', events: events.slice(0, LIMITS.events), skipped: skipped + unzoned + Math.max(0, events.length - LIMITS.events), unzoned, partial };
  }

  const weekday = (d) => (d + 4) % 7;                           // 1 January 1970 was a Thursday
  /** How far a repeat is ever followed (about 110 years), so that no file can keep the screen busy. */
  const MAX_DAYS = 40000;

  /** Whether the repeat rule puts an occurrence on this day, before exclusions and limits. */
  function fits(ev, d) {
    const r = ev.r, first = Math.floor(ev.s / DAY);
    const days = r.days.length ? r.days : [weekday(first)];
    if (r.f === 'DAILY') return (d - first) % r.i === 0 && (!r.days.length || r.days.includes(weekday(d)));
    // Which day a week starts on matters when it repeats every other week; Monday unless the file says.
    const week = (x) => Math.floor((x - ((weekday(x) - (r.w ?? 1) + 7) % 7)) / 7);
    return days.includes(weekday(d)) && (week(d) - week(first)) % r.i === 0;
  }

  /** The wall-clock starts of one event that fall on the given day (a day number), following its repeat rule. */
  function startsOn(ev, day) {
    const first = Math.floor(ev.s / DAY), time = ev.s - first * DAY;
    if (day < first || day - first > MAX_DAYS) return null;
    if (!ev.r) return day === first ? ev.s : null;
    const r = ev.r;
    if (!fits(ev, day) || ev.x.includes(day)) return null;
    const start = day * DAY + time;
    if (r.until && start > r.until) return null;
    if (r.count) { let n = 0; for (let d = first; d <= day && n <= r.count; d++) if (fits(ev, d)) n++; if (n > r.count) return null; }
    return start;
  }

  /** Whether an event still has a date from this wall-clock moment on. A repeat with a count can have run out. */
  function continuesAfter(ev, wall) {
    if (!ev.r) return ev.s > wall;
    if (ev.r.until && ev.r.until <= wall) return false;
    if (!ev.r.count) return true;
    const first = Math.floor(ev.s / DAY), time = ev.s - first * DAY;
    let left = ev.r.count;
    for (let d = first; left > 0 && d - first <= MAX_DAYS; d++) {
      if (!fits(ev, d)) continue;
      left--;
      if (d * DAY + time > wall && !ev.x.includes(d)) return true;
    }
    return false;
  }

  /** The instant a wall-clock number means: exact for UTC, otherwise in the event's zone, else the school's. */
  function instantOf(wall, zone, clock) {
    if (zone === 'UTC') return wall;
    const offset = zone ? (t) => root.NexusAssignments.zoneOffset(zone, t) : clock.at;
    return wall - offset(wall - offset(wall));
  }

  /** Periods between two instants, in order. */
  function periods(events, from, to, clock) {
    const out = [];
    for (const ev of events || []) {
      if (!knownZone(ev.z)) continue;
      for (let day = Math.floor(from / DAY) - 1; day <= Math.floor(to / DAY) + 1; day++) {
        const start = startsOn(ev, day); if (start === null) continue;
        const s = instantOf(start, ev.z, clock), e = instantOf(start + (ev.e - ev.s), ev.z, clock);
        if (e > from && s < to && !out.some((o) => o.name === ev.n && o.start === s && o.end === e)) out.push({ name: ev.n, start: s, end: e, ...(ev.l ? { room: ev.l } : {}) });
      }
    }
    return out.sort((a, b) => a.start - b.start || a.end - b.end);
  }

  /**
   * Where the day stands. kind: 'class' | 'between' | 'before' | 'after' | 'none' (nothing today) | 'ended' (the file
   * has no dates from now on). `clock` gives the school's offset, so "today" is the school's day.
   */
  function at(schedule, now, clock) {
    const events = (schedule && schedule.events) || [];
    if (!events.length) return null;
    const wall = now + clock.at(now);
    // From one midnight to the next on the school's clock: 23 or 25 hours when the clocks change.
    const day = Math.floor(wall / DAY);
    const dayStart = instantOf(day * DAY, '', clock), dayEnd = instantOf((day + 1) * DAY, '', clock);
    const today = periods(events, dayStart, dayEnd, clock);
    const current = today.filter((p) => p.start <= now && now < p.end);
    const next = today.find((p) => p.start > now) || null;
    if (current.length) return { kind: 'class', current, next, ends: Math.min(...current.map((p) => p.end)) };
    if (next) return { kind: today.some((p) => p.end <= now) ? 'between' : 'before', current: [], next, gap: next.start - Math.max(...today.filter((p) => p.end <= now).map((p) => p.end), now) };
    if (today.length) return { kind: 'after', current: [], next: null };
    if (events.some((ev) => !knownZone(ev.z))) return { kind: 'unreadable', current: [], next: null };
    return { kind: events.some((ev) => continuesAfter(ev, wall)) ? 'none' : 'ended', current: [], next: null };
  }

  /**
   * Today's periods on the school's clock and, for when there is nothing left today, the next day that has any
   * (looking six weeks ahead). `state` is at()'s kind. Nothing is guessed: a day the file leaves empty is empty.
   */
  function dayPlan(schedule, now, clock) {
    const state = at(schedule, now, clock);
    if (!state) return null;
    const day = Math.floor((now + clock.at(now)) / DAY);
    const of = (d) => periods(schedule.events, instantOf(d * DAY, '', clock), instantOf((d + 1) * DAY, '', clock), clock);
    const today = of(day);
    let next = null;
    if (state.kind === 'after' || state.kind === 'none') for (let i = 1; i <= 42 && !next; i++) { const list = of(day + i); if (list.length) next = { inDays: i, wall: (day + i) * DAY, periods: list }; }
    return { state, today, next };
  }

  /** The course a period is: the student's choice, or a period named exactly like one course. '' when not known. */
  function courseFor(schedule, name, courses) {
    const chosen = schedule.map && schedule.map[name];
    if (chosen !== undefined) return courses.some((c) => c.id === chosen) ? chosen : '';
    const plain = (t) => String(t || '').replace(/\s+/g, ' ').trim().toLowerCase();
    const same = courses.filter((c) => [c.original, c.section && `${c.original}: ${c.section}`].some((t) => t && plain(t) === plain(name)));
    return same.length === 1 ? same[0].id : '';
  }

  const minutes = (ms) => { const m = Math.max(1, Math.ceil(ms / 60000)); return m < 60 ? `${m} min` : `${Math.floor(m / 60)} h ${m % 60} min`; };

  /** One or two short lines for the dashboard. */
  function words(schedule, now, clock, courses) {
    const s = at(schedule, now, clock);
    if (!s) return null;
    const label = (p) => { const c = courses.find((x) => x.id === courseFor(schedule, p.name, courses)); return c && c.name !== p.name ? `${c.name} (${p.name})` : p.name; };
    // The school's wall-clock time, written the way this computer writes times (12 or 24 hour).
    const time = (t) => new Date(t + clock.at(t)).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit', timeZone: 'UTC' });
    if (s.kind === 'class') return { main: `${s.current.map(label).join(' and ')} · ends in ${minutes(s.ends - now)}`, sub: s.next ? `Next: ${label(s.next)} at ${time(s.next.start)}` : 'Last one today' };
    if (s.kind === 'between') return { main: `${s.gap <= 15 * 60000 ? 'Passing time' : 'Break'} · ${label(s.next)} in ${minutes(s.next.start - now)}`, sub: '' };
    if (s.kind === 'before') return { main: `${label(s.next)} starts in ${minutes(s.next.start - now)}`, sub: '' };
    if (s.kind === 'after') return { main: 'Classes are over for today', sub: '' };
    if (s.kind === 'unreadable') return { main: 'Your school calendar uses a time zone this browser does not know', sub: 'Import a newer file under Settings.' };
    if (s.kind === 'none') return { main: 'Nothing on your school calendar today', sub: '' };
    return { main: 'Your imported calendar has no dates from today on', sub: 'Import a newer file under Settings.' };
  }

  function sanitize(v) {
    if (!U.isObject(v) || !Array.isArray(v.events)) return null;
    const num = (x) => (Number.isFinite(x) ? x : null);
    const events = v.events.slice(0, LIMITS.events).filter((e) => U.isObject(e) && typeof e.n === 'string' && num(e.s) !== null && num(e.e) !== null && e.e > e.s).map((e) => ({
      n: e.n.slice(0, 80), ...(typeof e.l === 'string' && e.l ? { l: e.l.slice(0, 60) } : {}), s: e.s, e: e.e, z: String(e.z || '').slice(0, 60),      // one that is unknown is kept, and never shown as a time
      r: U.isObject(e.r) && (e.r.f === 'DAILY' || e.r.f === 'WEEKLY') ? { f: e.r.f, i: Math.max(1, num(e.r.i) || 1), until: num(e.r.until) || 0, count: num(e.r.count) || 0, days: (Array.isArray(e.r.days) ? e.r.days : []).filter((d) => d >= 0 && d < 7), w: e.r.w >= 0 && e.r.w < 7 ? e.r.w : 1 } : null,
      x: (Array.isArray(e.x) ? e.x : []).filter((d) => num(d) !== null).slice(0, 400),
    }));
    if (!events.length) return null;
    const map = {};
    if (U.isObject(v.map)) for (const [k, id] of Object.entries(v.map).slice(0, LIMITS.names)) if (/^[\w-]{0,40}$/.test(String(id))) map[String(k).slice(0, 80)] = String(id);
    return { events, map, at: num(v.at) || 0 };
  }

  const names = (schedule) => [...new Set(((schedule && schedule.events) || []).map((e) => e.n))].sort().slice(0, LIMITS.names);

  root.NexusSchedule = { LIMITS, parse, periods, at, dayPlan, words, courseFor, names, sanitize };
})(globalThis);
