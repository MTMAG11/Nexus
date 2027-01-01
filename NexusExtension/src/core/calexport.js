// Schoolwork in the student's own Google Calendar. A sign-in of its own, with a permission that reaches only the calendars Nexus made itself, so the student's other
// events are out of its reach. What goes in, how an event is known again and what has to change are the same as in the apps (CalendarExport.swift, CalendarExporter.swift;
// Contracts/calendar-export-vectors.json for `plan`). Off until the student turns it on, kept in this browser only, in no backup. docs/calendar.md, "From Nexus to your calendar".
(function (root) {
  'use strict';
  const SCOPES = ['https://www.googleapis.com/auth/calendar.app.created', 'https://www.googleapis.com/auth/calendar.calendarlist.readonly'], KEY = (scope) => 'nx:put:' + (scope || 'here'), HEAD = 'nekus', WORDS = 'Added by Nexus', ABOUT = 'Your schoolwork from Nexus. Made by Nexus, which changes nothing outside this calendar.';
  const KINDS = { work: 'Assignments', tests: 'Tests and quizzes', tasks: 'My tasks', events: 'My events', classes: 'My classes' }, BACK = 14, AHEAD = 200, SOON = 42, MOST = 120, MINUTE = 60000, DAY = 86400000, E = encodeURIComponent, cut = (v, n) => String(v || '').slice(0, n);
  const SAY = { other: 'Another device adds your schoolwork to this calendar already, so this one doesn’t.', emptied: 'Your schoolwork isn’t in this calendar anymore. Nexus won’t put it back unless you say so.', held: 'A lot of work just disappeared, so Nexus is waiting a few hours before taking it out of your calendar.',
    gone: 'The calendar Nexus was adding to isn’t there anymore. Turn this off and on again to start over.', google: 'Google wants you to sign in again. Until then nothing new is added to your calendar.', school: 'Your school doesn’t let Nexus add to this Google calendar. A personal one works.', busy: 'Your calendar couldn’t be reached. Nexus tries again by itself.' };
  const fresh = () => ({ v: 1, settings: { kinds: ['work', 'tests', 'tasks'], without: [], allDay: false }, book: { writer: root.NexusSealed.hex(root.NexusSealed.bytes(3)), turn: 1, space: 'here', written: {}, out: [] }, standing: 'fine', trouble: '' });
  const short = async (t, n) => root.NexusSealed.hex(await root.NexusSealed.sha(new TextEncoder().encode(t))).slice(0, n), space = async (scope) => (scope ? short('nexus-calendar|' + scope, 8) : 'here');
  const readMark = (t) => { const p = String(t || '').split('.'); return p.length === 5 && p.every((x) => /^[A-Za-z0-9]{1,20}$/.test(x)) && /^\d+$/.test(p[3]) && +p[3] > 0 ? { space: p[0], key: p[1], writer: p[2], turn: +p[3], print: p[4] } : null; };
  /** An event that Nexus put into a calendar is not shown in Nexus a second time. */
  const isOurs = (id, notes) => String(id || '').startsWith(HEAD) || /Added by Nexus \[[a-z0-9.]+\]/.test(notes || '');

  /** Everything that belongs into the calendar now, nearest first. `s`: { rows, tasks, cal, courses, clock, now }. */
  async function entries(s, set) {
    const A = root.NexusAssignments, EV = root.NexusEvents, T = root.NexusTimetable, on = new Set(set.kinds), without = new Set((set.without || []).map(String)), names = new Map((s.courses || []).map((c) => [String(c.id), c.name])), out = [];
    const at = (wall) => { const w = EV.wall(wall.length > 10 ? wall : wall + 'T00:00') * MINUTE; return w - s.clock.at(w - s.clock.at(w)); }, today = EV.dayOf(A.nowKey(s.now, s.clock.at(s.now)).slice(0, 10)), iso = EV.dayIso, from = at(iso(today - BACK)), to = at(iso(today + AHEAD)), near = iso(today + SOON), first = iso(today - BACK);
    const put = (key, title, start, end, o = {}) => out.push({ key, title: cut((o.done ? '✓ ' : '') + title, 300), start, end: Math.max(start, end), place: cut(o.place, 300), notes: cut(o.notes, 2000), url: /^https:\/\//.test(o.url || '') ? o.url : '', isFree: !!o.due, ...(o.day || (o.due && set.allDay && o.date) ? { day: o.day || o.date, last: o.last || o.day || o.date } : {}) });
    for (const r of s.rows || []) { if (!r.due || r.instant === null || r.courseHidden || without.has(String(r.courseId)) || !on.has(r.kind === 'assessment' ? 'tests' : 'work') || r.instant < from || r.instant >= to) continue; put('a:' + r.id, r.title, r.instant, r.instant, { due: true, date: r.due.date, ...(r.timeKnown ? {} : { day: r.due.date }), notes: r.courseName, url: r.url, done: A.isFinished(r) }); }
    if (on.has('tasks')) for (const [id, t] of Object.entries(s.tasks || {})) { if (!t.date || without.has(String(t.courseId))) continue; const i = at(t.time ? `${t.date}T${t.time}` : t.date); if (i >= from && i < to) put('t:' + id, t.title, i, i, { due: true, date: t.date, ...(t.time ? {} : { day: t.date }), notes: names.get(String(t.courseId)) || '', done: !!t.doneAt }); }
    const live = s.cal ? root.NexusCalStore.active(s.cal) : { events: [], timetables: [] };
    if (on.has('events')) for (const e of live.events) for (const o of EV.occurrences(e, first, near)) put('e:' + String(e.id).toUpperCase() + (e.recurrence ? '@' + o.occurrence.slice(0, 10) : ''), e.title, at(o.start), at(o.end), { ...(e.allDay ? { day: o.start, last: o.end } : {}), place: e.location, notes: e.notes, url: e.url });
    if (on.has('classes') && live.timetables.length) for (let n = today - BACK; n < today + SOON; n++) { const d = T.day(iso(n), live.timetables); for (const b of d.blocks) { if (b.kind !== 'classPeriod' || !b.classId) continue; const c = String((s.cal.prefs.links || {})[b.classId.toLowerCase()] || ''); if (without.has(c)) continue; const min = (m) => at(`${iso(n)}T${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`); put('c:' + b.id, names.get(c) || b.title, min(b.startMinute), min(b.endMinute), { place: b.room, notes: b.period || '' }); } }
    const seen = new Set(), all = []; for (const e of out) { if (seen.has(e.key)) continue; seen.add(e.key); all.push({ ...e, key: await short(e.key, 16), print: await short([e.title, e.day || e.start, e.last || e.end, e.place, e.notes, e.url, e.isFree ? '1' : '0'].join('\x1f'), 8) }); }
    return all.sort((a, b) => Math.abs(a.start - s.now) - Math.abs(b.start - s.now));
  }

  /** What has to change. want: [[key, print]], found: [{ id, mark, past }]. The same as `CalendarExport.plan`. */
  function plan(want, found, was, now, sure) {
    const b = { ...was, written: { ...was.written }, out: new Set(was.out) }, wanted = new Map(want), close = (p) => ({ add: [], change: {}, remove: [], ...p, book: { ...b, out: [...b.out].sort() } }), size = (o) => Object.keys(o).length;
    if (found.some((f) => f.mark.turn > b.turn || (f.mark.turn === b.turn && f.mark.writer > b.writer))) return close({ standing: 'other' });
    // New here, and somebody else's work is in it already: asked first, never taken over by chance.
    if (!size(b.written) && !b.out.size && found.some((f) => f.mark.turn === b.turn) && !found.some((f) => f.mark.writer === b.writer)) return close({ standing: 'other' });
    if (!found.length && Object.keys(b.written).filter((k) => wanted.has(k) && !b.out.has(k)).length >= 3) return close({ standing: 'emptied' });
    const p = { standing: 'fine', add: [], change: {}, remove: [] }, mine = new Map();
    for (const f of [...found].sort((x, y) => (x.id < y.id ? -1 : 1))) { const first = mine.get(f.mark.key); if (!first) mine.set(f.mark.key, f); else if (f.mark.writer !== b.writer) p.remove.push(f.id); else if (first.mark.writer !== b.writer) { p.remove.push(first.id); mine.set(f.mark.key, f); } }
    for (const [key, print] of want) { const f = mine.get(key); if (f) { b.out.delete(key); b.written[key] = print; if (f.mark.print !== print || f.mark.writer !== b.writer || f.mark.turn !== b.turn) p.change[f.id] = key; } else if (key in b.written) b.out.add(key); else if (!b.out.has(key)) p.add.push(key); }
    const gone = [...mine.values()].filter((f) => !wanted.has(f.mark.key) && !f.past).map((f) => f.id);
    if (!sure && gone.length > 5 && gone.length * 2 >= mine.size && now - (b.heldAt ?? now) < 21600) { b.heldAt = b.heldAt ?? now; p.standing = 'held'; } else { delete b.heldAt; p.remove.push(...gone); }
    p.remove.sort(); for (const k of Object.keys(b.written)) if (!wanted.has(k)) delete b.written[k]; for (const k of b.out) if (!wanted.has(k)) b.out.delete(k); return close(p);
  }

  const trouble = (code) => Object.assign(new Error(SAY[code] || code), { code }), fine = (r) => r.status >= 200 && r.status < 300;
  /** The calendar Nexus made in this account before, on this device or another one, or a new one. */
  async function calendar(place, zone) {
    const all = []; let page = ''; for (let n = 0; n < 10; n++) { const r = await place.go('GET', `/calendar/v3/users/me/calendarList?maxResults=250${page ? '&pageToken=' + E(page) : ''}`), v = r.ok ? await r.json().catch(() => null) : null; if (!v) throw trouble('busy'); all.push(...(v.items || [])); page = v.nextPageToken; if (!page) break; }
    const email = (all.find((c) => c.primary) || {}).id || '';
    for (const c of all.filter((x) => !x.deleted && !x.primary && x.accessRole === 'owner' && String(x.description || '').includes('Made by Nexus')).sort((a, b) => (a.id < b.id ? -1 : 1))) if ((await place.go('GET', `/calendar/v3/calendars/${E(c.id)}`)).status === 200) return { id: c.id, email };
    const r = await place.go('POST', '/calendar/v3/calendars', { headers: { 'content-type': 'application/json' }, body: JSON.stringify({ summary: 'Nexus', description: ABOUT, timeZone: zone }) }), v = r.ok ? await r.json().catch(() => null) : null; if (!v || !v.id) throw trouble('busy'); return { id: v.id, email };
  }
  function shelf(place, id) {
    const path = `/calendar/v3/calendars/${E(id)}/events`, send = (m, p, b) => place.go(m, p, b ? { headers: { 'content-type': 'application/json' }, body: JSON.stringify(b) } : {});
    const body = (e, m, tail) => { const t = (i, d) => (d ? { date: d } : { dateTime: new Date(i).toISOString() }); return { summary: e.title, start: t(e.start, e.day), end: t(e.end, e.day && root.NexusEvents.dayIso(root.NexusEvents.dayOf(e.last) + 1)), location: e.place, status: 'confirmed', transparency: e.isFree ? 'transparent' : 'opaque', reminders: { useDefault: false }, description: (e.notes ? e.notes + '\n\n' : '') + WORDS + (tail || ''), extendedProperties: { private: { nexus: [m.space, e.key, m.writer, m.turn, e.print].join('.'), nexusSpace: m.space } }, ...(e.url ? { source: { title: 'Schoology', url: e.url } } : {}) }; };
    const at = {
      async found(now, spaces) {
        const out = []; for (const one of new Set(spaces)) { let page = ''; do {
          const q = { singleEvents: 'true', maxResults: 2500, timeMin: new Date(now - (BACK + 1) * DAY).toISOString(), timeMax: new Date(now + (AHEAD + 400) * DAY).toISOString(), privateExtendedProperty: 'nexusSpace=' + one, fields: 'nextPageToken,items(id,status,description,end,extendedProperties(private))', ...(page ? { pageToken: page } : {}) }, r = await send('GET', `${path}?${Object.entries(q).map(([k, v]) => `${k}=${E(v)}`).join('&')}`);
          if (r.status === 404 || r.status === 410) throw trouble('gone'); const v = r.ok ? await r.json().catch(() => null) : null; if (!v) throw trouble('busy');
          for (const i of v.items || []) { const m = readMark(((i.extendedProperties || {}).private || {}).nexus); if (i.status === 'cancelled' || !String(i.id).startsWith(HEAD) || !m || m.space !== one) continue; const end = Date.parse((i.end || {}).dateTime || (i.end || {}).date || ''), d = String(i.description || ''), n = d.indexOf(WORDS); out.push({ id: i.id, mark: m, past: end < now - DAY, tail: n < 0 ? '' : d.slice(n + WORDS.length) }); } page = v.nextPageToken;
        } while (page); } return out;
      },
      async add(e, m) { const id2 = HEAD + (await short(m.space + '|' + e.key, 32)), r = await send('POST', path, { ...body(e, m), id: id2 }); if (r.status === 404 || r.status === 410) throw trouble('gone'); if (r.status === 409) return at.change(id2, e, m); if (!fine(r)) throw trouble('busy'); },
      async change(id2, e, m, tail) { if (!id2.startsWith(HEAD)) return; const r = await send('PUT', `${path}/${E(id2)}`, body(e, m, tail)); if (!fine(r) && r.status !== 404 && r.status !== 410) throw trouble('busy'); },
      async remove(id2) { if (!id2.startsWith(HEAD)) return; const r = await send('DELETE', `${path}/${E(id2)}`); if (!fine(r) && r.status !== 404 && r.status !== 410) throw trouble('busy'); },
    }; return at;
  }
  /** One visit: makes the calendar match. `go()` says whether it still may. Gives what is to be kept now, and whether there is more to write. */
  async function visit(k, place, s, scope, go) {
    const at = shelf(place, k.calendar), now = s.now, name = await space(scope), all = await at.found(now, [name, k.book.space]); if (!go()) return null; const want = await entries(s, k.settings), by = new Map(want.map((e) => [e.key, e])), moved = k.book.space !== name;
    const was = { ...k.book, space: name, ...(k.taking ? { turn: Math.max(k.book.turn, 1 + Math.max(0, ...all.map((f) => f.mark.turn))) } : {}) }, p = plan(want.map((e) => [e.key, e.print]), all, was, now / 1000, k.sure); if (moved) for (const f of all) if (f.mark.space !== name && !p.remove.includes(f.id) && by.has(f.mark.key)) p.change[f.id] = f.mark.key;
    const book = p.book, mark = { space: name, writer: book.writer, turn: book.turn }, tails = new Map(all.map((f) => [f.id, f.tail])); let n = 0, more = false, failed = null;
    try { for (const id of p.remove) { await at.remove(id); if (!go()) return null; }
      for (const [id, key] of Object.entries(p.change)) { if (!by.has(key)) continue; if (n >= MOST) { more = true; break; } await at.change(id, by.get(key), mark, tails.get(id)); n++; if (!go()) return null; }
      for (const key of p.add) { if (n >= MOST) { more = true; break; } await at.add(by.get(key), mark); book.written[key] = by.get(key).print; n++; if (!go()) return null; } } catch (e) { failed = e; }
    return { more, failed, kept: { ...k, book, standing: p.standing, trouble: '', ...(failed ? {} : { at: now, ...(p.standing === 'other' ? {} : { taking: false }), ...(more ? {} : { sure: false }) }) } };
  }
  /** Takes out what this browser put there, from yesterday on. */
  async function clear(k, place, scope, now) { const at = shelf(place, k.calendar); for (const f of await at.found(now, [await space(scope), k.book.space])) if (!f.past && f.mark.writer === k.book.writer) await at.remove(f.id); }
  root.NexusCalExport = { KEY, SCOPES, KINDS, SAY, fresh, entries, plan, isOurs, calendar, visit, clear };
})(globalThis);
