# Timetables

Nexus Desk shows your school's classes in **Schedule** and **Calendar**. Everything about a schedule is set by
you; nothing is read from Schoology and no school's timetable is built in.

## Supported schedules

A timetable has a **pattern**:

- **Rotation** of any length from 1 to 12 days (A/B, Day 1–3, six-day cycle…). Each rotation day points at a day
  schedule, which lists periods, lunch, breaks, advisory, free periods and anything else with its own times.
- **Weekly**: each weekday has its own day schedule, repeating every week, or every 2–6 weeks (alternating
  weeks, a 3-week cycle…). A fixed daily schedule is a weekly timetable with one schedule used on every day.

Other settings: which weekdays are school days (any subset, including Saturday), a start date and optional end
date (the term), period labels of any kind (numbers, letters, names), different period lengths on different days,
several periods per class, and rooms, teachers and colours per class. A class can be linked to a Schoology
course by you; it never happens automatically.

Not supported: schedules that change by something other than the date (for example, a student choosing a
different section each week), and per-student overrides inside one day. Use a special schedule for a single date
instead.

## How the rotation is counted

The rotation day is never `date % length`. A day's position is found by walking forward from the nearest
**anchor** (a date you say has a given rotation day) and counting only the days that *use up* a position.

- A normal school day uses up one position. Weekends and non-school weekdays use up none.
- **No school** has an effect you choose per removal:
  - **Pause**: the removed days use up nothing; the next school day gets the day that was missed.
    Monday is Day 1, Tuesday Day 2: remove Monday and Tuesday becomes Day 1.
  - **Keep going**: the removed day counts as if school had been held; Tuesday stays Day 2.
  - A day that is not a school day anyway (a weekend) never moves the rotation.
- A **special schedule** (early dismissal, assembly, exam day) swaps that day's times and either counts as a
  rotation day or does not. A makeup Saturday can use a rotation day.
- **Correct the rotation** either for one day only (the days after it are unchanged) or from that day on (a new
  anchor; earlier days keep what they had).
- Overlapping changes never count twice: for any date the most recently added change applies. Removing a
  change restores exactly what was there.

Every change is stored as configuration (an exception or an anchor on the timetable), not as one edit per day,
so it is one undo step and a term of 180 days costs nothing to store. Dates before the first anchor are counted
backwards from it.

## Terms

Each timetable is a term. Start a new one from **Schedule › Timetable › Start a New Term**: it copies classes
and schedules, lets you carry the rotation on from where the old term ends or start again, and ends the old one
the day before. Old terms keep their own dates, so past days never change. Overlapping terms are reported and
the one that began last applies. Gaps between terms are days with no school. Terms can be archived or deleted.

## Time zones

School days are plain calendar dates (`LocalDate`) and class times are minutes after midnight in the **school's**
time zone (Settings › Schoology › School time zone). A class at 8:10 stays at 8:10 school time when your Mac is
in another zone, and daylight saving never moves a class. Clock, zone and wake events recompute what is shown
and the pending notifications.

## What Schedule and Calendar share

Classes are generated for the range being looked at from the timetable; they are not stored as events, so
there is nothing to duplicate or go stale. Each has a stable id made of the timetable, the date and the entry.
Classes, deadlines, personal events, Apple Calendar events, work sessions and project deadlines are separate
categories and can be hidden in either view (Show menu). Changing a timetable never changes a Schoology
deadline, personal event, Apple Calendar event, work session or project date. Nothing is written to Apple
Calendar.

## Personal events

Repeat daily, weekly (on chosen weekdays), monthly or yearly, with an optional last day. Editing a repeating
event asks whether the change is for this event, this and the following events, or all of them. Repeating
events do not depend on the rotation.

## Setting up a three-day rotation (example)

Schedule › **Set Up Timetable…**

1. Type **Rotation**, 3 days, the number of periods, start date, school days Monday to Friday, then Next.
2. Name classes (Classes), set each rotation day's periods and times, add lunch (Day schedules). Copy Times
   From another day saves retyping when the bells are the same.
3. On the last step choose a date you are sure of and its rotation day (for example, "Monday 14 December is Day 1").
   Add any holidays you know, choosing Pause or Keep going for each. The preview lists the next two weeks.
4. Create Timetable. When the school adds a snow day later, use **Timetable › Remove This School Day…**. The
   dialog explains both choices, lists the days that would change, and can be undone with ⌘Z.

## Where things are tested

`Tests/NexusCoreTests/TimetableTests.swift` (engine, rotation, exceptions, terms, time zones),
`ScheduleIntegrationTests.swift` (calendar projection, independence of other records, recurrence, completion
counts, migration, backup, undo, class notifications). The interface is checked by hand: see `verification.md`.
