// The school timetable engine: which timetable applies on a day, where the rotation is, what the day holds.
// It follows NexusDesk's TimetableEngine exactly (same JSON, same rules); Contracts/schedule-vectors.json holds cases both
// languages must answer the same way. Dates are 'YYYY-MM-DD' in the school's own calendar, weekdays 1 = Sunday … 7 =
// Saturday, times are minutes after midnight. Nothing here knows about time zones: a school day is a wall-clock day.
(function (root) {
  'use strict';
  const DAY = 86400000;
  const low = (s) => String(s == null ? '' : s).toLowerCase();

  // ---- dates
  const iso = (n) => new Date(n * DAY).toISOString().slice(0, 10);
  /** The day number of 'YYYY-MM-DD', or null for anything that is not a real date (2026-13-40 does not roll over into 2027). */
  const parse = (text) => { const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(text || '')); if (!m) return null; const n = Date.UTC(+m[1], +m[2] - 1, +m[3]) / DAY; return Number.isFinite(n) && iso(n) === m[0] ? n : null; };
  const weekdayOf = (n) => (((n % 7) + 7) % 7 + 4) % 7 + 1;        // 1 = Sunday
  const mod = (a, n) => ((a % n) + n) % n;

  const all = (t) => (Array.isArray(t) ? t : []);
  const num = (t, k) => (t && Number.isFinite(t[k]) ? t[k] : 0);

  // ---- inheritance
  const isInheriting = (t) => t.inherits === true && !!t.parentID;
  const find = (list, id) => list.find((x) => low(x.id) === low(id));
  function ancestorIds(t, list) {
    const out = []; let cur = t, guard = 0;
    while (cur && cur.parentID && guard++ < 16) { const p = find(list, cur.parentID); if (!p || out.includes(low(p.id))) break; out.push(low(p.id)); cur = p; }
    return out;
  }
  const merge = (base, own, key) => {
    const out = base.slice();
    for (const item of own) { const i = out.findIndex((x) => key(x) === key(item)); if (i >= 0) out[i] = item; else out.push(item); }
    return out;
  };
  /** The complete timetable a period shows: its parent's configuration with its own changes on top. */
  function resolved(t, list, depth) {
    depth = depth || 0;
    const parent = isInheriting(t) && depth < 8 ? find(list, t.parentID) : null;
    if (!parent || low(parent.id) === low(t.id)) return t;
    const base = resolved(parent, list, depth + 1);
    const goneIds = new Set(all(t.removedIDs).map(low)), gonePeriods = new Set(all(t.removedPeriods).map(low));
    const out = Object.assign({}, t);
    out.periods = merge(all(base.periods).filter((p) => !gonePeriods.has(low(p.label))), all(t.periods), (p) => low(p.label));
    for (const k of ['classes', 'activities', 'templates', 'exceptions']) out[k] = merge(all(base[k]).filter((x) => !goneIds.has(low(x.id))), all(t[k]), (x) => low(x.id));
    if (t.ownDays !== true) {
      for (const k of ['pattern', 'schoolWeekdays', 'rotationDays', 'cycleWeeks', 'weeklyTemplates', 'defaultClosure']) out[k] = base[k];
      let anchors = all(base.anchors).length ? all(base.anchors).slice() : [{ id: '', date: base.start, position: 0 }];
      if (t.restartRotation === true) anchors.push({ id: t.id, date: t.start, position: 0 });
      out.anchors = anchors.concat(all(t.anchors));
      out.cycleReference = base.cycleReference || base.start;
    }
    return out;
  }

  const contains = (t, n) => n >= parse(t.start) && (!t.end || n <= parse(t.end));
  /** Which timetable applies on a day: the one whose term holds it; the one that began last if terms overlap; a period inside another wins. */
  function active(n, list) {
    list = all(list);
    const live = list.filter((t) => !t.archivedAt && contains(t, n));
    const outer = new Set(live.flatMap((t) => ancestorIds(t, list)));
    const inner = live.filter((t) => !outer.has(low(t.id)));
    const pool = inner.length ? inner : live;
    if (!pool.length) return null;
    const best = pool.reduce((a, b) => {
      const ka = [parse(a.start), num(a, 'createdAt'), low(a.id)], kb = [parse(b.start), num(b, 'createdAt'), low(b.id)];
      for (let i = 0; i < 3; i++) { if (ka[i] < kb[i]) return b; if (ka[i] > kb[i]) return a; }
      return b;
    });
    return resolved(best, list);
  }

  // ---- one timetable
  const exceptionOn = (t, n) => { const l = all(t.exceptions).filter((e) => n >= parse(e.start) && n <= parse(e.end || e.start)); return l.length ? l[l.length - 1] : null; };
  const heldNormally = (t, n) => all(t.schoolWeekdays).includes(weekdayOf(n));
  const rotationLength = (t) => Math.max(1, all(t.rotationDays).length);
  function consumes(t, n) {
    if (n < parse(t.cycleReference || t.start) || (t.end && n > parse(t.end))) return false;
    const e = exceptionOn(t, n);
    if (!e) return heldNormally(t, n);
    if (e.kind === 'closed') return heldNormally(t, n) && e.rotation === 'keep';
    if (e.kind === 'special') return e.rotation === 'keep';
    return heldNormally(t, n);
  }
  function rotationPosition(t, n) {
    const len = rotationLength(t);
    const anchors = (all(t.anchors).length ? t.anchors : [{ date: t.start, position: 0 }]).slice().sort((a, b) => parse(a.date) - parse(b.date));
    let anchor = anchors[0];
    for (const a of anchors) if (parse(a.date) <= n) anchor = a;
    const from = parse(anchor.date); let count = 0;
    if (n >= from) { for (let d = from; d < n; d++) if (consumes(t, d)) count++; return mod(anchor.position + count, len); }
    for (let d = n; d < from; d++) if (consumes(t, d)) count++;
    return mod(anchor.position - count, len);
  }
  function weekIndex(t, n) {
    const ref = parse(t.cycleReference || t.start);
    const sunday = ref - (weekdayOf(ref) - 1);
    const weeks = Math.floor((n - sunday) / 7), cycle = Math.max(1, t.cycleWeeks || 1);
    return mod(weeks, cycle);
  }
  const template = (t, id) => (id ? find(all(t.templates), id) || null : null);
  const periodOf = (t, label) => (label == null ? null : all(t.periods).find((p) => low(p.label) === low(label)) || null);
  const displayName = (p) => (p.name ? p.name : String(p.label).length <= 2 ? 'Period ' + p.label : p.label);
  /** What an entry shows once its period, class and activity are looked up. */
  function effective(t, raw) {
    const block = Object.assign({}, raw);
    const act = raw.activityID ? find(all(t.activities), raw.activityID) : null;
    if (act) { block.label = act.name; block.kind = act.kind; if (block.room == null && act.location) block.room = act.location; return { block, cls: null, activity: act, periodName: null }; }
    if (raw.kind !== 'classPeriod') return { block, cls: null, activity: null, periodName: null };
    const period = periodOf(t, raw.period);
    const cls = (raw.classID && find(all(t.classes), raw.classID)) || (period && period.classID && find(all(t.classes), period.classID)) || null;
    if (raw.period != null) block.label = period ? displayName(period) : 'Period ' + raw.period;
    return { block, cls, activity: null, periodName: raw.period == null ? null : block.label };
  }
  /** What a day holds in timetable t. state: 'school' | 'closed' | 'none'. */
  function resolve(t, n) {
    const day = { date: iso(n), state: 'none', timetableId: null, label: null, rotationIndex: null, exceptionName: null, templateName: null, blocks: [] };
    if (!contains(t, n)) return day;
    const e = exceptionOn(t, n);
    day.timetableId = t.id;
    if (e && e.kind === 'closed') { day.state = 'closed'; day.exceptionName = e.name; day.span = [e.start, e.end || e.start]; return day; }
    if ((!e || e.kind === 'positionOverride') && !heldNormally(t, n)) return day;
    day.state = 'school'; day.exceptionName = e && e.kind === 'special' ? e.name : null;
    let chosen = null;
    if (t.pattern === 'weekly') {
      const wk = weekIndex(t, n);
      chosen = template(t, (t.weeklyTemplates || {})[wk + '-' + weekdayOf(n)]);
      if ((t.cycleWeeks || 1) > 1) day.label = 'Week ' + (wk + 1);
    } else {
      const position = e && e.kind === 'positionOverride' && Number.isFinite(e.position) ? Math.min(Math.max(0, e.position), rotationLength(t) - 1) : rotationPosition(t, n);
      const rd = all(t.rotationDays)[position] || null;
      if (!e || e.kind !== 'special' || e.rotation === 'keep') { day.rotationIndex = position; day.label = rd ? rd.label : null; }
      chosen = template(t, rd && rd.templateID);
    }
    if (e && e.kind === 'special') { chosen = template(t, e.templateID) || chosen; day.label = [day.label, e.name].filter((x) => x != null).join(' · '); }
    day.templateName = chosen ? chosen.name : null; day.templateId = chosen ? chosen.id : null;
    day.blocks = all(chosen && chosen.blocks).slice().sort((a, b) => a.startMinute - b.startMinute || a.endMinute - b.endMinute).map((raw) => {
      const r = effective(t, raw);
      return { id: t.id + '|' + iso(n) + '|' + raw.id, timetableId: t.id, date: iso(n), label: r.block.label, kind: r.block.kind, startMinute: raw.startMinute, endMinute: raw.endMinute,
               room: r.block.room || (r.cls && r.cls.room) || '', classId: r.cls ? r.cls.id : null, className: r.cls ? r.cls.name : null, color: (r.activity && r.activity.colorHex) || (r.cls && r.cls.colorHex) || null,
               period: r.periodName, title: r.cls ? r.cls.name : r.block.label };
    });
    return day;
  }
  /** The day, whichever timetable applies. */
  function day(date, list) {
    const n = typeof date === 'number' ? date : parse(date);
    const t = active(n, list);
    return t ? resolve(t, n) : { date: iso(n), state: 'none', timetableId: null, label: null, rotationIndex: null, exceptionName: null, templateName: null, blocks: [] };
  }

  // ---- changes (each returns a changed copy)
  const uuid = () => { const b = root.crypto.getRandomValues(new Uint8Array(16)); b[6] = (b[6] & 15) | 64; b[8] = (b[8] & 63) | 128; const h = [...b].map((x) => x.toString(16).padStart(2, '0')).join(''); return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20)}`; };
  const withException = (t, ex) => Object.assign({}, t, { exceptions: all(t.exceptions).concat([Object.assign({ id: uuid(), createdAt: 0 }, ex)]) });
  const closing = (t, from, to, name, rotation) => withException(t, { start: from, end: to || from, name, kind: 'closed', rotation: rotation || t.defaultClosure || 'pause' });
  const special = (t, from, to, name, templateID, rotation) => withException(t, { start: from, end: to || from, name, kind: 'special', rotation: rotation || 'pause', templateID });
  const removingException = (t, id) => Object.assign({}, t, { exceptions: all(t.exceptions).filter((e) => low(e.id) !== low(id)) });

  /** Problems with a timetable, as { message, isError } (the same checks Desk makes that matter while editing). */
  function problems(list) {
    const found = []; list = all(list);
    for (const t of list.filter((x) => !x.archivedAt)) {
      if (t.end && parse(t.end) < parse(t.start)) found.push({ message: `“${t.name}” ends before it starts.`, isError: true });
      if (t.parentID) {
        const p = find(list, t.parentID);
        if (!p) { found.push({ message: `“${t.name}” sits inside a period that no longer exists.`, isError: true }); continue; }
        const far = parse('9999-12-31');
        if (parse(t.start) < parse(p.start) || (t.end ? parse(t.end) : far) > (p.end ? parse(p.end) : far)) found.push({ message: `“${t.name}” goes outside the dates of “${p.name}”.`, isError: false });
      }
    }
    return found;
  }

  // ---- the live school day, in the shape Home's Day Line already draws
  /**
   * Where today stands, from the timetables (live ones only). `clock` gives the school's offset from UTC so "today" is the
   * school's day; the result has the same shape as NexusSchedule.dayPlan. Returns null when no timetable covers today.
   * Passing time between periods is not an entry. Nothing is invented: a day with no school has no entries.
   */
  function dayPlan(list, now, clock) {
    list = all(list);
    if (!list.length) return null;
    const wall = now + clock.at(now), today = Math.floor(wall / DAY);
    const inst = (w) => w - clock.at(w - clock.at(w));
    const of = (d) => {
      const r = day(d, list);
      const periods = r.state !== 'school' ? [] : r.blocks.filter((b) => b.kind !== 'passing').map((b) => ({ name: b.className || b.title, ...(b.classId ? { classId: b.classId } : {}), start: inst(d * DAY + b.startMinute * 60000), end: inst(d * DAY + b.endMinute * 60000),
        ...(b.room ? { room: b.room } : {}), ...(b.color ? { color: b.color } : {}), kind: b.kind, scheduled: true })).sort((a, b) => a.start - b.start || a.end - b.end);
      return { r, periods };
    };
    const t = of(today);
    if (!active(today, list)) return null;
    const current = t.periods.filter((p) => p.start <= now && now < p.end), next = t.periods.find((p) => p.start > now) || null;
    let state;
    if (current.length) state = { kind: 'class', current, next, ends: Math.min(...current.map((p) => p.end)) };
    else if (next) { const done = t.periods.filter((p) => p.end <= now); state = { kind: done.length ? 'between' : 'before', current: [], next, gap: next.start - Math.max(...done.map((p) => p.end), now) }; }
    else state = { kind: t.periods.length ? 'after' : 'none', current: [], next: null };
    if (state.kind === 'none' && t.r.state === 'closed') { state.reason = t.r.exceptionName || 'No school today'; state.span = t.r.span; }
    let after = null;
    if (state.kind === 'after' || state.kind === 'none') for (let i = 1; i <= 110 && !after; i++) { const n = of(today + i); if (n.periods.length) after = { inDays: i, wall: (today + i) * DAY, periods: n.periods }; }
    return { state, today: t.periods, next: after, source: 'schedule' };
  }

  // ---- starting points: blank, editable skeletons (periods labelled in order with even times). Not any school's timetable.
  const STARTERS = [['fixedDaily', 'Same every day'], ['weekly', 'Different each weekday'], ['alternatingDays', 'A / B days'], ['rotation', 'Rotating days'], ['alternatingWeeks', 'Alternating weeks']];
  /** options: { kind, name, start 'YYYY-MM-DD', end, periods=7, rotationLength=3, firstStart=480, periodMinutes=50, gap=5, schoolWeekdays=[2..6] } */
  function starter(o) {
    const kind = o.kind || 'fixedDaily', periods = Math.max(1, Math.min(14, o.periods || 7)), len = o.periodMinutes || 50, gap = o.gap === undefined ? 5 : o.gap;
    const weekdays = (o.schoolWeekdays || [2, 3, 4, 5, 6]).slice().sort();
    const t = { id: uuid(), name: o.name || 'School year', start: o.start, end: o.end || null, pattern: 'rotation', cycleWeeks: 1, schoolWeekdays: weekdays, defaultClosure: 'pause',
      classes: [], periods: [], activities: [], templates: [], rotationDays: [], weeklyTemplates: {}, anchors: [], exceptions: [], createdAt: 0, modifiedAt: 0 };
    for (let p = 1; p <= periods; p++) t.periods.push({ label: String(p) });
    const template = (title) => { let m = o.firstStart === undefined ? 480 : o.firstStart; const blocks = []; for (let p = 1; p <= periods; p++) { blocks.push({ id: uuid(), label: 'Period ' + p, kind: 'classPeriod', startMinute: m, endMinute: m + len, period: String(p) }); m += len + gap; } return { id: uuid(), name: title, blocks }; };
    if (kind === 'fixedDaily') { const d = template('Every day'); t.templates = [d]; t.rotationDays = [{ id: uuid(), label: 'Every day', templateID: d.id }]; }
    else if (kind === 'alternatingDays' || kind === 'rotation') {
      const labels = kind === 'alternatingDays' ? ['A day', 'B day'] : Array.from({ length: Math.max(2, Math.min(10, o.rotationLength || 3)) }, (_, i) => 'Day ' + (i + 1));
      for (const label of labels) { const d = template(label); t.templates.push(d); t.rotationDays.push({ id: uuid(), label, templateID: d.id }); }
      t.anchors = [{ id: uuid(), date: o.start, position: 0 }];
    } else {
      t.pattern = 'weekly'; t.cycleWeeks = kind === 'weekly' ? 1 : 2;
      const names = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
      for (let w = 0; w < t.cycleWeeks; w++) for (const wd of weekdays) { const d = template((kind === 'weekly' ? '' : 'Week ' + (w + 1) + ' ') + names[wd - 1]); t.templates.push(d); t.weeklyTemplates[w + '-' + wd] = d.id; }
    }
    return t;
  }

  /** The periods of one day type, in the order of the day. */
  const slots = (tpl) => all(tpl.blocks).filter((b) => b.kind === 'classPeriod' && b.period != null).sort((a, b) => a.startMinute - b.startMinute || a.endMinute - b.endMinute);
  const periodsOf = (tpl) => slots(tpl).map((b) => b.period);
  /** The periods of ordinary days: not those that only a special schedule has, such as a three-week course. */
  function everydayPeriods(t) {
    const some = (list, label) => list.some((d) => periodsOf(d).some((x) => low(x) === low(label)));
    const special = all(t.templates).filter((d) => d.special), usual = all(t.templates).filter((d) => !d.special);
    return all(t.periods).filter((p) => !some(special, p.label) || some(usual, p.label));
  }
  /** Entries of one day that are at the same time: { id: [{ id, minutes }] }. One that begins when another ends does not overlap it. */
  function overlaps(blocks) {
    const list = all(blocks), out = {};
    list.forEach((a, i) => list.slice(i + 1).forEach((b) => { const m = Math.min(a.endMinute, b.endMinute) - Math.max(a.startMinute, b.startMinute); if (m > 0) { (out[a.id] = out[a.id] || []).push({ id: b.id, minutes: m }); (out[b.id] = out[b.id] || []).push({ id: a.id, minutes: m }); } }));
    return out;
  }
  /** Puts another period in a class's place. Its class and room are the period's own. */
  function setPeriod(block, label) { if (low(block.period) === low(label)) return; block.period = label; block.label = 'Period ' + label; delete block.classID; delete block.room; }
  /**
   * The day types of t when every day has the bell times, lunch and so on of one of them. Which periods meet stays each day's own:
   * a day that already has as many, and not simply the same, keeps them; any other carries on where the day before stopped
   * (7 periods, 5 a day: 1 2 3 4 5, then 6 7 1 2 3, then 4 5 6 7 1), the periods that met least coming first.
   */
  function copyTimes(t, id) {
    const list = JSON.parse(JSON.stringify(all(t.templates))), from = list.findIndex((x) => low(x.id) === low(id)), src = list[from];
    if (!src) return list;
    const labels = everydayPeriods(t).map((p) => p.label), at = (l) => labels.findIndex((x) => low(x) === low(l));
    const met = labels.map(() => 0), first = periodsOf(src); let last = labels.length - 1;
    const count = (l) => { const i = at(l); if (i >= 0) { met[i]++; last = i; } };
    first.forEach(count);
    for (let step = 1; step < list.length; step++) {
      const day = list[(from + step) % list.length]; if (day.special) continue;
      const own = slots(day), keeps = own.length === first.length && periodsOf(day).map(low).join('|') !== first.map(low).join('|');
      day.blocks = JSON.parse(JSON.stringify(all(src.blocks))).map((b) => Object.assign(b, { id: uuid() }));
      const used = new Set();
      slots(day).forEach((b, n) => {
        if (keeps) { for (const k of ['period', 'label', 'classID', 'room']) if (own[n][k] === undefined) delete b[k]; else b[k] = own[n][k]; count(b.period); return; }
        if (!labels.length) return;
        if (used.size >= labels.length) used.clear();
        let best = -1;
        for (let d = 1; d <= labels.length; d++) { const i = (last + d) % labels.length; if (!used.has(i) && (best < 0 || met[i] < met[best])) best = i; }
        used.add(best); setPeriod(b, labels[best]); count(labels[best]);
      });
    }
    return list;
  }

  // ---- schools whose timetable is known: the days, bells and dates a school publishes. Classes are always the student's own.
  // UPrep: the three-day rotation chart on the school's website (read 2026-12-29), the first day on its page of key dates. The last day,
  // winter break and the start of the second semester come from a student. What a day of the January intensive looks like is not known yet, so those weeks have their name and no classes.
  const at = (h, m) => h * 60 + m;
  const uprep = (middle) => {
    const bells = [[at(8, 10), at(9, 10)], [at(9, 15), at(10, 15)], [at(10, 20), at(11, 20)], [at(12, 55), at(13, 55)], [at(14, 0), at(15, 0)]], first = [at(11, 20), at(12, 5)], second = [at(12, 5), at(12, 50)];
    const lunch = ['Lunch', 'lunch', ...(middle ? first : second)], community = ['Community Time', 'advisory', ...(middle ? second : first)];
    return { days: ['12345', '67123', '4567'].map((d, i) => ['Day ' + (i + 1), [...[...d].map((x, n) => [x, 'classPeriod', ...bells[n]]), ...(i === 2 ? [['Flex', 'other', ...bells[4]]] : []), lunch, community]]),
      periods: ['1', '2', '3', '4', '5', '6', '7'], start: '2026-09-02', end: '2027-06-09', anchors: ['2026-09-02', '2027-01-25'], closed: [['Winter break', '2026-12-21', '2027-01-01'], ['Intensive', '2027-01-04', '2027-01-22']] };
  };
  const PRESETS = [{ id: 'uprep-us', name: 'UPrep, Upper School', plan: uprep(false) }, { id: 'uprep-ms', name: 'UPrep, Middle School', plan: uprep(true) }];
  const fromPreset = (id, today, base) => { const found = PRESETS.find((x) => x.id === id); return found ? fromPlan(found.plan, today, base) : null; };
  /**
   * A schedule with a school's days, bells and dates. `base`: a schedule to change; its name, classes, rooms and days off stay, and each period
   * keeps its class. The dates are those of one school year, so once that is over only days and bells are filled in.
   * `p` is one of the plans here or a checked one from others (core/schoolplan.js), which can also be weekly: a day for each school day.
   */
  function fromPlan(p, today, base) {
    const weekly = p.pattern === 'weekly', weekdays = p.weekdays || [2, 3, 4, 5, 6], y = +String(today).slice(0, 4) - (String(today).slice(5) >= '07-01' ? 0 : 1), dated = today <= p.end;
    const t = base ? JSON.parse(JSON.stringify(base)) : starter({ kind: 'rotation', name: 'School year', start: `${y}-09-01`, end: `${y + 1}-06-15`, periods: 1 });
    const block = ([label, kind, startMinute, endMinute]) => (kind === 'classPeriod' ? { id: uuid(), label: String(label).length <= 2 ? 'Period ' + label : label, kind, startMinute, endMinute, period: label } : { id: uuid(), label, kind, startMinute, endMinute });
    const day = ([name, list]) => ({ id: uuid(), name, blocks: list.map(block).sort((a, b) => a.startMinute - b.startMinute) });
    const days = p.days.map(day);
    t.periods = p.periods.map((label) => all(t.periods).find((x) => low(x.label) === low(label)) || { label });
    Object.assign(t, { pattern: weekly ? 'weekly' : 'rotation', cycleWeeks: 1, schoolWeekdays: weekdays.slice(), defaultClosure: 'pause', weeklyTemplates: weekly ? Object.fromEntries(weekdays.map((d, i) => ['0-' + d, days[i].id])) : {}, templates: days, rotationDays: weekly ? [] : days.map((d) => ({ id: uuid(), label: d.name, templateID: d.id })) });
    const kept = all(t.exceptions).filter((e) => e.kind === 'closed' || (e.kind === 'positionOverride' && e.position < days.length));
    if (!dated) { t.exceptions = kept; t.anchors = [{ id: uuid(), date: t.start, position: 0 }]; return t; }
    const closed = ([name, start, end]) => ({ id: uuid(), start, end, name, kind: 'closed', rotation: 'pause', createdAt: 0 });
    Object.assign(t, { start: p.start, end: p.end, anchors: p.anchors.map((date) => ({ id: uuid(), date, position: 0 })) });
    // The student's own days come last: the last one that covers a date counts.
    t.exceptions = [...p.closed.filter(([, a, b]) => !kept.some((e) => e.kind === 'closed' && e.start <= a && (e.end || e.start) >= b)).map(closed), ...kept];
    return t;
  }

  /** Whether a school's schedule is for the year this one is about, so that it can fill it in. One for another year goes beside it. Last year's only brings days and bells, so it fits any. */
  function sameYear(t, p, today) { const s = parse(t.start), e = t.end ? parse(t.end) : s + 300, a = parse(p.start), b = parse(p.end); return today > p.end || (s <= b && e >= a && Math.abs(a - s) < 200); }

  /**
   * What a school publishes, out of a student's schedule, for others at that school: days, bells and dates. Classes, rooms and teachers have no place in
   * it. `closed`: the ids of the days off that are the school's; the others are the student's own and stay here. Null for a schedule of two different weeks.
   */
  function toPlan(t, school, closed) {
    const by = new Map(all(t.templates).map((d) => [low(d.id), d])), weekly = t.pattern === 'weekly'; if (weekly && t.cycleWeeks > 1) return null;
    const weekdays = all(t.schoolWeekdays).slice().sort(), blocks = (d) => all(d && d.blocks).slice().sort((a, b) => a.startMinute - b.startMinute).map((b) => [b.kind === 'classPeriod' ? String(b.period ?? b.label) : b.label, b.kind, b.startMinute, b.endMinute]);
    const days = weekly ? weekdays.map((d) => by.get(low((t.weeklyTemplates || {})['0-' + d]))).map((d, i) => [d ? d.name : 'Day ' + (i + 1), blocks(d)]) : all(t.rotationDays).map((r) => [r.label, blocks(by.get(low(r.templateID)))]);
    return { format: 'nexus-school-days', version: 1, school, start: t.start, end: t.end || '', pattern: weekly ? 'weekly' : 'rotation', weekdays, days, anchors: weekly ? [] : all(t.anchors).filter((a) => !a.position).map((a) => a.date),
      closed: all(t.exceptions).filter((e) => e.kind === 'closed' && closed.includes(e.id)).map((e) => [e.name || 'No school', e.start, e.end || e.start]) };
  }

  // The breaks most schools have, on their likely dates, the next of each (as SchoolDays.usual in the apps). A start to correct, not a claim.
  function usualBreaks(today) {
    const now = parse(today), y0 = +String(today).slice(0, 4), at = (y, m, d) => Date.UTC(y, m - 1, d) / DAY, on = (wd, n) => n + (wd - weekdayOf(n) + 7) % 7, seen = new Set();
    return [y0 - 1, y0, y0 + 1].flatMap((y) => {
      const thu = on(5, at(y, 11, 22)), win = on(2, at(y, 12, 19)), spr = on(2, at(y, 3, 22));
      return [['Thanksgiving break', thu - 1, thu + 1], ['Winter break', win, win + 11], ['Spring break', spr, spr + 4], ['Summer break', on(2, at(y, 6, 8)), on(6, at(y, 8, 14))]];
    }).filter((b) => b[2] >= now).sort((a, b) => a[1] - b[1]).filter((b) => !seen.has(b[0]) && seen.add(b[0])).map(([name, s, e]) => ({ name, start: iso(s), end: iso(e) }));
  }

  root.NexusTimetable = { usualBreaks, parse, iso, weekdayOf, active, resolved, resolve, day, effective, rotationPosition, withException, closing, special, removingException, problems, uuid, starter, periodsOf, setPeriod, everydayPeriods, overlaps, copyTimes, PRESETS, fromPreset, fromPlan, sameYear, toPlan, STARTERS, dayPlan };
})(globalThis);
