# V1.4.4: Calendar

## What is wrong now

"Run" means reproduced tonight by a probe on a copy of the code. "Read" means found in the source and not exercised.

| # | Fault | Evidence |
|---|---|---|
| 1 | Desk: after moving the Mac from India to Seattle, a 16:00 event shows at 02:30, and an all-day 25 December event shows on the 24th | Run |
| 2 | Desk: a deleted repeat comes back after the same move (skips are compared as moments) | Run |
| 3 | Desk: dragging an event by a day while away sends 02:30 instead of 16:00 to the extension, and wins there | Run |
| 4 | Desk grid: on clock-change days everything is one hour off (10:00 is drawn at 9 in March, at 11 in November) | Run |
| 5 | Extension: dragging an event's end to midnight does nothing | Run |
| 6 | Extension: changing the end of an overnight event on its second day collapses it to the first evening | Run |
| 7 | Extension: dropping at the very bottom of a day puts the event at 00:00 of that day | Run |
| 8 | Extension: a drag puts the event's *start* under the pointer, so it jumps when grabbed in the middle | Read |
| 9 | Desk: dragging one of a repeating series silently detaches it; the extension asks this, later or all | Read |
| 10 | Timed deadlines are on Desk's grid but only in the extension's top strip | Read |
| 11 | Desk has two separate time grids (Calendar and Schedule), with different rules | Read |

Until 1 to 3 are fixed: **do not drag or edit calendar events in Nexus Desk while the Mac is in another time zone.** Looking is safe.

Not a problem: speed. A month with 1,500 assignments and 300 events takes about 5 ms in a debug build.

## Principles (from DESIGN.md, unchanged)

Three kinds, never mixed: deadlines (hollow, read-only), the school day (quiet, behind), your own events (filled, movable). Colour is a
course. No estimated durations or suggested study time. The screens keep their present look; this release changes behaviour, not direction.

## The clock

One rule for Calendar, Schedule and event editing in both products: **the calendar runs on the school's clock.** Own events are written on it;
assignment times, Apple Calendar events and "now" are converted to it. When the device differs, one small control in the header
("School time / Local time") changes the display only. No explanatory sentence.

## Must ship

### A. Correct time (first, no visible change except correct times)

**A1. Own events keep their written time.** In `EventItem`, add an optional `wall`: start and end as `yyyy-MM-ddTHH:mm` (or a date for all-day),
skipped occurrences and the repeat's last day in the same form. This is the truth for hand-made events. `start` and `end` stay, derived from it, so
existing screens keep working. `CalendarSync` sends and receives `wall` directly, and compares `wall`, never moments.
- Events from a feed, which name an exact moment, have no `wall` and stay moments. This distinction must not be lost.
- Clock changes: a time that does not exist (02:30 in March) is drawn at the next valid time but its written text is kept.
- Protocol 3 already carries this text, so the wire format and the extension do not change.

**Migration (schema 7).** The database is copied first, as today. For each hand-made event: if the linked account has shared values for it, take the
written time from there (it was recorded where it was made). Otherwise use the Mac's present zone. If such events exist *and* the Mac is not on the
school's clock, ask once which place they were entered in. Running it twice changes nothing. The same repair runs on restored older backups.

*Done when:* the three probes pass as tests; India, Seattle, Auckland and UTC give identical text; an event edited in each zone reaches the
extension unchanged; every previous Desk database and backup opens with identical titles, times, repeats and skips.

**A2. One day layout.** `DayTimeline` in NexusCore already places by clock time correctly for Schedule. Extend it (overlaps, all-day strip, items crossing
midnight, clock changes, visible range) and use it in Desk's Calendar as well, removing `TimeGrid`'s arithmetic by elapsed seconds. The phone uses the
same type. The extension keeps its JavaScript, held to the same results by a new `Contracts/calendar-layout-vectors.json`.

**A3. Extension drag arithmetic** (faults 5 to 8). Move it from the view into a pure function in `core/events.js`: pointer, grab offset and target
day in, new start and end out. Vectors for midnight, overnight, day bottom, 15-minute snap, clock change.

### B. The same behaviour in both products

1. **Repeats:** any drag or edit asks *This event / This and later / All*. Desk's `EventSeries` already implements all three.
2. **Deadlines** at their minute on the day and week grid, hollow, as Desk does now. Date-only ones in the all-day strip.
3. **Week start** is one shared preference; default from the system.
4. **Filters:** kinds (Desk has this) and courses (the extension has this) in both. Per device, not synced.
5. **Vectors** for travel, clock changes, all three repeat scopes and layout, run by both products.

### C. Interaction on Desk

1. Drag on empty time to create. Drag the lower edge to change the length. Escape cancels. 15-minute steps, as now.
2. One click on a month day selects it and lists it beside the month; a double click opens the day. Now one click loses the month.
3. Open at the first class or event, not always 7:00. Keep the scroll position when changing day.
4. Keys: T today, arrows move, D/W/M/A views, N new. Every drag also possible from the keyboard or menu.
5. Assignment and task popover: open, mark done, and for *tasks only* drag to another day. Assignments never move.
6. Agenda shows due times, and only days that have something. Remove the subtitle text under the Calendar title.
7. Narrow windows: week becomes three days, below that one day.

### D. Apple Calendar and Reminders

Keep what exists: read selected calendars, edit one's own. Add *This event / Future events* for repeating Apple events, which EventKit supports.
Do not copy Nexus events into Apple Calendar automatically: it makes duplicates and a second truth. A one-off "Add to Apple Calendar" is enough.
Reminders stay as they are, with V1.4.3.1's date fix.

## Can wait

| Item | Why |
|---|---|
| Widgets | Need a signed app group and a shared snapshot; build once for Mac and iPhone |
| Merging the Calendar and Schedule screens | Share the layout first (A2). Decide on screens after using it |
| Touch dragging in the extension | Few users; the phone app is the answer |
| Travel events with their own zone | Rare, needs new fields in both products |
| Invitations, several people, free/busy | Not a student planner's job |
| Year view, automatic planning | No use shown; the second is excluded by DESIGN.md |

## Order and size

| Step | Depends on | Relative size |
|---|---|---|
| A1 written time, migration | V1.4.3.1 merged | Large |
| A3 extension drag | none | Small |
| A2 shared layout | A1 | Medium |
| B | A1, A2 | Medium |
| C | A2, B1 | Medium |
| D | A1 | Small |

**The smallest useful release is A and B.** If C runs long, ship without it.
