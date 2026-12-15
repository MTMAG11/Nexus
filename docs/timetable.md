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

## Setting up a three-day rotation with seven periods (example)

Schedule › **Set Up Timetable…**. Five steps; the steps along the top are clickable, nothing is lost going back,
and closing the window keeps your draft (the button then reads "Continue Setting Up…").

1. **School days**: Rotating days, 3 days, Monday to Friday (selected days show a tick and a filled chip).
2. **Periods and classes**: 7 periods; type the class for each (Math, English…). Do this once. Optionally pick a
   Schoology course, which copies its colour and lets the class open the course.
3. **Day structure**: lay out 7 class slots with bell times, then add Lunch or Community Time and drag or use the
   arrows to put them in order. Class slots are placeholders; the periods go in next.
4. **Period sequences**: per day, type the periods, for example Day 1 `1 2 3 4 5 6 7`, Day 2 `6 7 1 2 3 4 5`.
   Ranges such as `6-3` wrap around. Too few or too many periods is explained and never silently discarded.
   "Fill Every Day In Order" is an optional shortcut and is never assumed. The preview on the right updates live.
5. **Start and holidays**: pick a date you are sure of and its rotation day; add known breaks and choose whether
   each pauses the rotation or keeps it going. Create Timetable.

## Changing things later

`Edit Day` (and right-clicking a day or class) groups changes by how far they reach:

- **Only this date**: edit this day's schedule, make a custom schedule for this date, use a special schedule,
  mark no school, change the rotation day, restore the normal schedule.
- **Every date like this**: edit the recurring Day N schedule. The editor says how many dates use it, and a
  scope switch limits a change to one date (the rotation position is kept).
- **Whole timetable**: Periods and Classes (changing a class here changes every day using that period), custom
  entries, saved special schedules, terms.

In the day editor: drag entries or use the arrows to reorder (choose whether times stay in place or move with
the entry), **Copy From…** copies another day's entries, times or period sequence (always an independent copy),
"Shift times" moves things earlier or later without ever creating an overlap, and the period sequence box
refills class slots while leaving Lunch and the bell times alone. Rotation days that share one schedule are
marked "shared with…" with a button to make a separate copy.

Custom entries (Community Time, Assembly…) are made in the editor with a name, category, optional colour, usual
length, location and notes, and reused anywhere. Special schedules can start from nothing, from a copy of any day
or from a saved one, and say whether the day counts in the rotation.

## Where things are tested

`Tests/NexusCoreTests/TimetableTests.swift` (engine, rotation, exceptions, terms, time zones),
`ScheduleUsabilityTests.swift` (period mapping, autofill, reordering, copying, single-date and template edits,
special schedules, setup plan), `ScheduleIntegrationTests.swift` (calendar projection, independence of other records, recurrence, completion
counts, migration, backup, undo, class notifications). The interface is checked by hand: see `verification.md`.
