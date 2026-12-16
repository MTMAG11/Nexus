# Nexus Extension: backlog after V1.2.0

V1.2.0 did the dashboard and grades items below except reading the official gradebook automatically (needs sanitized evidence, see `v1.2.0.md`) and the header cohesion work. Order is not a promise.

## Grades and GPA
- Read the official gradebook automatically (**open**: needs verified page structure).
- Letter-only grading, and courses with no numeric percentage.
- Fix inaccurate course grades.
- Redesign the GPA calculator visually, and place GPA inside Grades.
- Optional weighted GPA, with configurable AP / Honors / IB weights.
- Academic periods (term, semester, year).
- Always distinguish official grades from estimated ones; never present an incomplete GPA as authoritative.

## Dashboard and course cards
- Move the card's three-dot menu to the upper right.
- Adjustable cover / GIF panel height: a global preference and a per-course override.
- Upcoming assignments on a card become clickable.
- Mark an assignment complete from a card; completion stays in sync across cards, To Do and Assignments.
- Show the next incomplete assignment on the card.
- Option to hide course codes.
- Better visual cohesion between the Nexus navigation and Schoology's own header.

## Later
- Features inspired by the Better Canvas comparison (see `future-better-canvas.md`).
- Changes driven by tester feedback.
- Chrome Web Store preparation (not started; nothing is submitted).
- Possible Canvas compatibility.

## Roadmap (order agreed December 2026)
1. Stabilise 1.3.x. 2. Identity and data reliability. 3. Sync foundation: one shared model, stable ids, a local
two-way protocol with revisions, conflicts, deletions, offline use and account isolation. 4. Extension calendar and
calendar sync. 5. Sync of more data. 6. Optional study planner. The calendar overhaul comes with step 4.

## Study planner (future, not started)
Optional and off by default, local first, no external AI service, nothing scheduled without being asked. Every
suggestion explainable, dismissible and editable, and the whole thing resettable. No productivity scores, no predictions
of success, and recorded facts kept apart from anything inferred. No model for the sake of saying there is one.
