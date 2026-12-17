// The school timetable engine: which timetable applies on a day, where the rotation is, what the day holds.
// It follows NexusDesk's TimetableEngine exactly (same JSON, same rules); docs/schedule-vectors.json holds cases both
// languages must answer the same way. Dates are 'YYYY-MM-DD' in the school's own calendar, weekdays 1 = Sunday … 7 =
// Saturday, times are minutes after midnight. Nothing here knows about time zones: a school day is a wall-clock day.
(function (root) {
  'use strict';
  const DAY = 86400000;
  const low = (s) => String(s == null ? '' : s).toLowerCase();

  // ---- dates
  const parse = (iso) => { const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(iso || '')); return m ? Date.UTC(+m[1], +m[2] - 1, +m[3]) / DAY : null; };
  const iso = (n) => new Date(n * DAY).toISOString().slice(0, 10);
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
    if (e && e.kind === 'closed') { day.state = 'closed'; day.exceptionName = e.name; return day; }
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

  root.NexusTimetable = { parse, iso, weekdayOf, active, resolved, resolve, day, effective, rotationPosition, withException, closing, special, removingException, problems, uuid, starter, STARTERS };
})(globalThis);
