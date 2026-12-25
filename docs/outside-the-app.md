# Outside the app: timer, widgets, Live Activities, links, reminders

What Nexus shows while it is not open. One rule for all of it: the app works things out, and what is outside only shows them.

## Focus timer

`FocusTimer` (shared core) keeps moments, never a count that has to be running, so it is right after a pause, a restart or a night. One per account on each device
(`focus.json` beside the database). What was worked is filed once, as a finished work session with the timer's own id; a break, or less than a minute, is not filed.
A session travels to the student's other devices (`docs/sync.md`, `ws:`); the running timer does not.

It is opened from work, a link, a Shortcut or Shift-Command-F, not from Today. On iPhone and iPad it is a sheet and, while it runs, a bar above the tabs; on the Mac a small window that can stay on top, a line in the sidebar and whole
minutes in the menu bar.

A moving background is off until chosen under “…” (`focusMoves`, on each device by itself).

## Widgets

Class, Due, Day and Week: `Shared/Widgets/NexusWidgets.swift`, the same source on iPhone, iPad and Mac. The app leaves `glance.json` (`Glance`): ten days of classes, events
and work, with breaks, short days and cancelled classes already taken out, and the theme. A widget never opens the database and says "Open Nexus once" when what it has is too old.
It is redrawn only when a class begins or ends, something becomes late, or a day turns.

- **iPhone:** the file lies in the App Group. On a real phone the group has to be registered once in Xcode by the owner; until then widgets say "Open Nexus once". A tick
  runs in the app, which iOS wakes.
- **Mac:** Desk is signed without a team, so it has no App Group. The extension is sandboxed and may touch one folder, `Glance`, beside Desk's data and not the data. Its tick is a
  note in that folder; Desk files it within five seconds, or when next opened. The widget hides the work at once.
  Checked with a program carrying the same permissions: the summary is readable, a note can be left, the database cannot be opened.

## Live Activities and the Dynamic Island

The focus timer, with pause, stop and break; and, when switched on under Reminders, the class you are in and the next one. The seconds count by themselves: the app
speaks up only when a phase changes. No push server, so classes appear when the app was opened that day or woken by iOS.
When a class ends the activity goes on to the next one by itself, up to about half a minute late; iOS allows one such step, and the one after waits until the app is woken.

## Links

`nexus://today`, `tasks`, `calendar/2026-12-25`, `courses`, `course/<id>`, `assignment/<id>`, `task/<id>`, `focus?minutes=45`, `add?text=…`, `search?text=…`, `appearance`, `reminders`. Anybody can make
a link, so one only opens a place or fills in a form. It never finishes, deletes, starts or saves anything.

## Shortcuts and Siri (iPhone, iPad)

Add a Task, What's Due, Next Class, Start and Stop Focusing, Show Classes on the Lock Screen, Open Nexus.

## Reminders

One plan for every device (`NotificationPlanner`).
- Quiet hours: a deadline's warning waits for the morning, or comes the evening before when morning is too late. Classes, events and tasks with a time come on time, without a sound.
- A second warning; several things at one minute are said once ("3 due soon").
- **Not twice:** a phone says which kinds it gives (`al:`, renewed daily, believed for three days). The Mac leaves those out unless told otherwise in its settings.
- On the alert itself: mark done, or again in an hour.
