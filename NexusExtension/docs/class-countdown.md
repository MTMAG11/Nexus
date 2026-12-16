# Class countdown (1.3.3, optional)

Import a calendar file (.ics) of the school day under Settings, Appearance. The dashboard then shows the current period,
the time left and what is next. Everything is computed on the device from the imported file; no address is fetched and
nothing is shared with Nexus Desk.

Needed in the file: timed events (start and end) for each period or class. Single events and daily or weekly repeats with
excluded or moved dates are understood. All-day entries, monthly or other repeat rules and events over 12 hours are left
out. A file that only marks rotation days ("A day") has no period times, so no countdown can be made from it.

A period is shown with a course name only when its name is exactly a course's, or you choose the course. When the file
has nothing for today or has run out, it says so.

Not yet verified with a real school's calendar file.
