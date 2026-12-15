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

## Academic periods

Every timetable is an academic period, and one can sit inside another: a year, semesters inside it, quarters
inside those, or trimesters, or four independent quarters, or any names and dates you choose. Nothing is required:
a year with one timetable needs none of it. Open it from Settings › Schoology › Timetable › **Academic Periods…**
or Schedule › Edit Day › Academic Periods…, or divide the year while setting up (step 1, optional).

- **Inherits** (the default for periods you add inside another): it takes the parent's school days, rotation,
  daily structures, periods, classes and custom entries, and stores only what you change. A period with nothing
  changed is simply a grading period.
- **Independent copy**: a complete timetable of its own, with the parent kept only for nesting.
- **Overrides**: change a period's class in one semester, add a class, hide an inherited period, edit a day's
  schedule or add a holiday there. Only that period is changed; the parent keeps its own. Changes to the parent
  reach every period inside it that has not changed the same thing (periods match by label, classes and
  schedules by id).
- **Rotation**: carries on across a boundary by default; "Start again at the first day" restarts it. Holidays in
  the parent still pause or keep the rotation inside a child.
- **Which period applies to a day**: the innermost one whose dates contain it; periods that merely overlap
  (siblings, or unrelated terms) use the one that starts later. The same input always gives the same answer.
  Overlaps, dates outside the parent, a missing parent or a loop are reported in Academic Periods.
- **History**: a period's own days never change when a later one is edited. To start a new year from an old one
  without any link, use Edit Day › Copy Into a New Period.
- **Terminology**: "period" in Schedule means a class period (Period 1). Semester, quarter and so on are
  academic periods. A grading period needs no different timetable.

Editing says which it reaches: the day editor and the timetable editor name the academic period a change is saved
for, and the date scope switch still limits a change to one date.

## Time zones

School days are plain calendar dates (`LocalDate`) and class times are minutes after midnight in the **school's**
time zone (Settings › Schoology › School time zone). A class at 8:10 stays at 8:10 school time when your Mac is
in another zone, and daylight saving never moves a class. Clock, zone and wake events recompute what is shown
and the pending notifications. Schedule's timeline, its current-time line and its countdowns all use the school's
clock, and a "School time" badge appears next to the date whenever it differs from the Mac's clock (hover for the
two zones). Calendar uses the Mac's clock and says so. So a countdown to a morning class shown on a Mac whose
local clock reads afternoon is correct when the school is many hours behind: 15:00 in India is 01:30 in Los
Angeles, so an 08:00 class is 6 h 30 min away.

## The Schedule timeline

Day and week views draw an hour axis with entries placed at their real start and end times and sized by length,
so a 50-minute class is taller than a 5-minute break and gaps are visible as space. Overlapping entries (classes,
personal events, work sessions, Apple Calendar events) share the width; nothing is hidden or moved. The whole
24 hours are there by default and the day scrolls (it opens at the current time, or at the first entry); the
Timeline menu can limit the view to the hours with something in them, zoom, or fit to the window. Click empty
space to add an event at that time; swipe two fingers sideways or use ⌘← ⌘→ to change day. The red current-time line appears only on today
in the school's zone and never moves the view unless you choose Jump to Now (⌘J). A strip under the title says
what is on and what is next with a countdown only when one is true: before school, in a class, between entries,
after school, holiday, weekend, no timetable. The layout
numbers are in `Timeline.swift` (`DayTimeline`, `ScheduleStatus`) and are unit tested.

## Adding from the timeline

Press on empty time: a block (an hour) appears there; drag to make it shorter or longer, then let go. A small form
opens beside it with **Event** or **To-do**, a title, the times and notes. An event can have a location. A to-do can
be linked to an assignment ("Do math homework" for Math HW 4.2); the link only connects them, so finishing the
to-do never marks the assignment done and changing one never changes the other. A to-do made this way keeps its block
of time: it shows on the timeline and on the Dashboard (To-dos due today) and in Tasks, and is not overdue until the
block is over. The to-do editor has the same link and block fields.

## Custom entries

Name, optional colour, usual length, location and notes. There is no required category. Entries made by earlier
versions keep theirs: it is stored but only decides whether Calendar shows them (breaks and free time are kept
off Calendar), which is now one checkbox, "Keep it off Calendar", under More.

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
`AcademicAndTimelineTests.swift` (academic structure, inheritance, the timeline and the clock),
`ScheduleUsabilityTests.swift` (period mapping, autofill, reordering, copying, single-date and template edits,
special schedules, setup plan), `ScheduleIntegrationTests.swift` (calendar projection, independence of other records, recurrence, completion
counts, migration, backup, undo, class notifications). The interface is checked by hand: see `verification.md`.
