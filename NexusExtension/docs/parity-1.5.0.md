# Feature parity checklist, Extension 1.5.0

Written before the redesign from a reading of every screen of 1.4.50. Each line is checked against the finished build before it is packaged.
`tests/e2e/parity.py` also draws every screen, tab and dialog of both versions with the same invented data and compares every control by name.
Mark: `[x]` checked in the finished build, `[~]` kept but moved or renamed (says where), `[!]` not kept (says why).

Result on 2026-12-30: every line is kept, none is `[!]`. Three ways of looking agree. The page suites and the real Chrome scripts use the functions.
The walk found 1,081 control names in 1.4.50 and 1,402 in 1.5.0; the 567 not met again were read one by one and are pictures and themes further down
the gallery (the gallery loads as it is scrolled), names with a date or a time in them, and the renames below. And of every sentence and label in the source
of 1.4.50, those missing from 1.5.0 are only the renamed ones. Synchronization with Desk was run with a test copy of Desk, not on the owner's own.

## Home
- [x] Header: date, a sentence about the day, search, hide or show grades, customize
- [x] Facts that open what they count (due today, overdue, next event, hidden grades)
- [x] School day: current class, time left, what is next; blocks in proportion, hours, due marks, overlapping blocks side by side, link to the course
- [x] Schedule for the next school day when today is over or free; breaks and closed days say so; school clock note
- [x] "Add your timetable" when there is none
- [x] To do: Prioritized, Overdue, Today, Tomorrow, This week, Later, No date; tick, star, course, time, status to check, link to the assignment
- [x] Undo after a tick, Marked done list, un-tick from it; work the grade report settled is not overdue
- [x] The student's own events in the day and the week
- [x] Next seven days with counts, opening the calendar at the day
- [x] Grades panel: grade by course, sparkline, derived grades marked, covered when hidden
- [x] GPA panel (optional)
- [~] Course cards: cover, name, grade, next work, code, period, badges, Materials / Work / Grades. The heading's "Manage" link is gone; Courses in the navigation is the same page.
- [x] Course card editing: drag to reorder, earlier and later, drop a picture, camera button, menu (colour, icon, nickname, cover, pin, hide)
- [x] Hidden courses, show again
- [x] Reading status: refresh, stop, pause, go on, full reading, what was missed
- [~] Two arrangements (Day, Courses), panels on or off, moved up, down and across, back to usual places. Now one switch, Customize, Layout: To do list on the right, left, first or below. A Home that was Day Line or Courses First keeps its arrangement.
- [x] What's new line, older-data notice, page not allowed notice, ask before reading anything

## Work
- [x] Upcoming, Prioritized, Overdue, To check, Completed, All, with counts
- [x] Filter by words and by course; sort by due, course, title, recent; grouped by day; 300 at a time
- [x] Tick, star, open, status

## Courses
- [x] Every course with its card tools; hidden list

## Calendar
- [x] Month, week, day, agenda; previous, today, next; keys T N M W D A, arrows, Escape
- [x] Filters: due dates, school day, my events, each course
- [x] New event, quick add with a click or a drag, more options
- [x] Event editor: title, all day, start and end, repeats (daily, weekdays, weekly on days, monthly, yearly, interval, end), kind, place, notes, delete
- [x] Repeats: this, this and following, all; drag to move, drag to resize, Escape cancels, undo
- [x] Closed days, rotation day labels, classes behind the events, now line
- [x] Older calendar data: claim or leave

## Grades
- [x] Overview: grade by course, percent / letter / both / as Schoology, report status, refresh, unlinked report courses (link, remove link), earlier readings
- [x] Course: grade typed by hand and cleared; how it is worked out (method, decimals, missing work, letters); categories, weights, lowest dropped
- [x] What-if: scores, left out, invented assignments, invented categories, scenarios saved, opened and deleted; what is needed for a goal
- [x] Report card by period, category what-ifs, scores seen
- [x] Insights: course, period, tables
- [x] GPA: period, included courses, grade, level, credits, courses added by hand, Schoology's grades, weighting, levels, credits, periods
- [x] History: on or off, course or all, range, period, percent or letters, legend, chart readable by keyboard, readings table, changes, clear, set-aside data
- [x] Scales: grading and GPA presets, rows, save, discard, confirm
- [x] Hide grades everywhere

## Search and Library
- [x] Search with kinds, course, recent, clear, jump to a course, where you were, what it covers
- [x] Bookmarks: add, name, remove. Notes: write, change, delete

## Customize (was Make it yours, Studio and Library)
- [~] Themes: built in, own, favourites, search, filters; try on the whole page; apply; undo; cancel. Worlds are called Themes, Shuffle is Surprise me, Discard is Cancel.
- [x] Own themes: save, rename, copy, delete, share as text or file, bring in from text or file, check before it is accepted
- [x] Ready sets of page, surface and text colours; accent; each of 14 colours; contrast warnings with a fix
- [x] Automatic light and dark with the system
- [~] Heading font, text font (15), size of text, weight of headings and text, letter spacing. Pairs of fonts became one tile for each font, for headings and for text.
- [~] Card shape: style (12 kinds), corners, card corners, border, shadow, translucency, blur, texture, controls, density. Glass and texture is now translucency and blur under Cards and simple papers under Backgrounds; Tall, Poster and Slim are the cover height slider.
- [~] Page width, card width, navigation width, navigation full / slim / hidden, cover height. Labels, Icons and Hidden are among seven navigation styles.
- [~] Background: none, colour, gradient, picture, library, web address, upload; strength, blur, fit, position, animate. Backdrop is called Backgrounds.
- [x] Covers: library with categories, search, moving or still, favourites, recent; upload, web address, paste, drop; own library; position, zoom, dim, brightness; colour only; one course or all; back to the theme's
- [x] Pictures from the internet are asked for; default pictures on or off
- [x] Motion: always, under the pointer, never; reduced motion honoured
- [x] Copy one course's look to others; reset one theme's changes; reset all
- [x] Look the same on every device, or each its own

## Settings
- [x] Appearance: home arrangement, navigation, school logo, card height, codes, GPA, web pictures, motion, covers on every page or dashboard only, storage, remove unused, class countdown file, Schoology page (round corners, size, school bar)
- [x] Workspace: panels and places, grade privacy, ten tools on or off
- [x] Schedule: from a school's timetable or a shape, rotation, periods and classes, course links, paste, fill, times by day, overlaps, days off, special days, corrections, usual breaks, terms, remove, undo
- [x] General: mode, off, safe mode, values in notifications, refresh, time zone, tour again, reset
- [x] Data: agreement, counts and clear of each kind, collected data, backup and restore, preferences file, erase, permissions
- [x] Nexus Desk: connect, disconnect, sync, confirm, grade sharing, calendar sharing, check, snapshot
- [x] About: diagnostics, limits, what's new

## First run
- [x] What is read and agreement or not now; look; grades, history and mode; class times; note about Schoology Plus

## On Schoology's pages
- [x] Classic, Enhanced, Redesigned; Show original; protected pages untouched
- [x] Side navigation full, slim or hidden, with Schoology's own places; launcher; quick look panel; page size
- [x] Course header with cover, links, search, next work; assignment header with star, done, bookmark, notes
- [x] Command palette (Cmd K); what-if on Schoology's grade report; two copies never dress one page
- [x] Every page of Schoology still works: materials, updates, messages, handing in, discussions

## Popup, Desk window, older-data page
- [x] Popup: state, look, themes, refresh, open, school, original, hide grades, off, safe mode, sync
- [x] Desk window and older-data page open and work

## Kept through the upgrade
- [x] Theme, own themes and changes to built-in ones, look by device, accent, fonts
- [x] Covers (chosen, uploaded, web), their position, course colours, names, icons, order, hidden, pinned
- [x] Backgrounds, arrangement, navigation, features, refreshing
- [x] Grade history and its changes, typed grades, GPA, scales, scenarios
- [x] Ticks, stars, notes, bookmarks, events, schedule, time zone, Desk and phone connection
- [x] A backup from 1.4.50 restores in 1.5.0, and a new one in a clean profile
