// The student's Google Calendar beside the school's, read only. It has nothing to do with Google Drive: another sign-in, another permission, and it may be another
// Google account. What was read stays in this browser, so it shows without a connection; it is in no backup, goes to no other device and no Schoology page can ask for
// it. After the first reading only what changed is asked for (Google's sync token). The apps' side: GoogleCalendars.swift. docs/calendar.md, "Other calendars".
(function (root) {
  'use strict';
  const SCOPES = ['https://www.googleapis.com/auth/calendar.calendarlist.readonly', 'https://www.googleapis.com/auth/calendar.events.readonly'], DAY = 86400000, BACK = 35, AHEAD = 200, LEAST = 90, MOST = 20000, PACE = 300000;
  const KEY = (scope) => 'nx:days:' + (scope || 'here'), E = encodeURIComponent, tidy = (t) => String(t || '').normalize('NFKD').replace(/\p{M}/gu, '').toLowerCase().replace(/\s+/g, ' ').trim(), text = (v, n) => String(v ?? '').slice(0, n);
  const SAY = { google: 'Google wants you to sign in again. Until then you see what was there last.', school: 'Your school doesn’t let Nexus see this Google calendar. A personal one works.', busy: 'Google Calendar couldn’t be reached. You see what was there last.' };
  /** Nothing of it is offered before the owner's project may ask for calendars (`GOOGLE_CALENDAR` in core/util.js). */
  const offered = (app) => !!app && (root.NexusUtil.GOOGLE_CALENDAR || root.NexusDrive.here(app.drive));
  async function pages(place, path, q) {
    const out = []; let page = ''; for (let n = 0; n < 60 && out.length < MOST; n++) {
      const r = await place.go('GET', `${path}?${Object.entries({ ...q, ...(page ? { pageToken: page } : {}) }).map(([k, v]) => `${k}=${E(v)}`).join('&')}`);
      if (r.status === 410 || r.status === 404) return { gone: r.status }; const v = r.ok ? await r.json().catch(() => null) : null; if (!v) throw new root.NexusDrive.Trouble('busy');
      out.push(...(v.items || [])); page = v.nextPageToken; if (!page) return { items: out, token: v.nextSyncToken || '' };
    } return { items: out, token: '' };
  }
  const DATE = /^\d{4}-\d{2}-\d{2}$/;
  /** Null for what is not shown: cancelled, turned down, or where somebody works. */
  function event(i) {
    if (!i || i.status === 'cancelled' || ['workingLocation', 'birthday'].includes(i.eventType) || root.NexusCalExport.isOurs(i.id, i.description) || (i.attendees || []).some((x) => x.self && x.responseStatus === 'declined') || !i.start) return null;
    const e = { title: text(i.summary ?? 'Busy', 300), ...(i.iCalUID ? { uid: text(i.iCalUID, 300) } : {}), ...(i.location ? { place: text(i.location, 300) } : {}), ...(/^https:\/\//.test(i.htmlLink || '') ? { link: text(i.htmlLink, 1000) } : {}) };
    if (DATE.test(i.start.date || '')) { const last = i.end && DATE.test(i.end.date || '') ? root.NexusEvents.dayIso(root.NexusEvents.dayOf(i.end.date) - 1) : ''; return { ...e, day: i.start.date, last: last > i.start.date ? last : i.start.date }; }
    const a = Date.parse(i.start.dateTime || ''); if (!Number.isFinite(a)) return null; const z = Date.parse((i.end && i.end.dateTime) || ''); return { ...e, from: a, to: Number.isFinite(z) ? Math.max(a, z) : a };
  }
  async function book(place, id, had, now) {
    const path = `/calendar/v3/calendars/${E(id)}/events`, base = { singleEvents: 'true', maxResults: 2500, fields: 'nextPageToken,nextSyncToken,items(id,status,summary,description,location,htmlLink,iCalUID,eventType,start,end,attendees(self,responseStatus))' };
    if (had && had.token && had.until > now + LEAST * DAY) { const r = await pages(place, path, { ...base, syncToken: had.token }); if (r.gone === 404) return null; if (!r.gone) { const events = { ...had.events }; for (const i of r.items) { const e = event(i); if (e) events[i.id] = e; else delete events[i.id]; } return { ...had, token: r.token, events }; } }      // 410: Google forgot what was new, so all of it once more
    const until = now + AHEAD * DAY, r = await pages(place, path, { ...base, timeMin: new Date(now - BACK * DAY).toISOString(), timeMax: new Date(until).toISOString() }); if (r.gone) return null;
    return { token: r.token, until, events: Object.fromEntries(r.items.map((i) => [i.id, event(i)]).filter(([, e]) => e)) };
  }
  /** What is there now: `kept` with its calendars and events brought up to date. */
  async function read(place, kept, now = Date.now()) {
    const l = await pages(place, '/calendar/v3/users/me/calendarList', { maxResults: 250, fields: 'nextPageToken,items(id,summary,summaryOverride,backgroundColor,primary,selected,deleted)' }); if (!l.items) throw new root.NexusDrive.Trouble('busy');
    const list = l.items.filter((c) => !c.deleted), main = list.find((c) => c.primary);
    const sources = list.map((c) => ({ id: c.id, title: text(c.summaryOverride || c.summary || 'Calendar', 200), color: /^#[0-9a-f]{6}$/i.test(c.backgroundColor || '') ? c.backgroundColor : '#8B8D98', main: !!c.primary })).sort((a, b) => b.main - a.main || a.title.localeCompare(b.title));
    // At first what Google's own page shows. Later only what the student ticked: a new calendar appears in the list and nowhere else.
    // One calendar Google has trouble with does not hold up the others: it stays as it was read last.
    let read = 0, missed = null; const chosen = (kept && kept.chosen) || list.filter((c) => c.selected || c.primary).map((c) => c.id), books = {}; for (const id of chosen) if (list.some((c) => c.id === id)) { const had = kept && kept.books && kept.books[id]; try { const b = await book(place, id, had, now); if (b) books[id] = b; read++; } catch (e) { if (e.code !== 'busy') throw e; missed = e; if (had) books[id] = had; } }
    if (missed && (!kept || !kept.books || !read)) throw missed
    return { v: 1, email: (main && main.id) || (kept && kept.email) || '', sources, chosen, books, at: now, ...(missed ? { trouble: 'busy' } : {}) };
  }
  /** For the calendar: on the school's clock, each event once although it lies in two calendars. `clock` is NexusAssignments.schoolClock. */
  function events(kept, clock) {
    const A = root.NexusAssignments, seen = new Set(), out = [], on = new Set((kept && kept.chosen) || []); if (!kept || !kept.books) return out; const wall = (t) => A.nowKey(t, clock.at(t)).slice(0, 16).replace(' ', 'T');
    for (const s of kept.sources || []) if (on.has(s.id)) for (const [id, e] of Object.entries((kept.books[s.id] || {}).events || {})) {
      const start = e.day || wall(e.from), end = e.day ? e.last : wall(e.to), marks = [`${tidy(e.title)}|${start}|${end}`, ...(e.uid ? [`${e.uid}|${start}`] : [])]; if (marks.some((m) => seen.has(m))) continue; for (const m of marks) seen.add(m);
      out.push({ id: 'google:' + id, title: e.title, allDay: !!e.day, start, end, location: e.place || '', link: e.link || '', google: s.title, color: s.color });
    } return out;
  }
  /** Without what Nexus already shows as the student's own event or as a deadline: the same words at the same minute. `due` is the day's rows. */
  const apart = (list, own, due) => { const k = (t, s) => `${tidy(t)}|${s}`, has = new Set([...own.map((o) => k(o.event.title, o.start)), ...due.map((r) => k(r.title, r.due.time ? `${r.due.date}T${r.due.time}` : r.due.date))]); return list.filter((o) => !has.has(k(o.event.title, o.start))); };
  root.NexusGoogleDays = { KEY, SCOPES, SAY, PACE, offered, read, events, apart };
})(globalThis);
